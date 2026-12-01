#include "scanner.h"
#include "model_weights.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <string>
#include <vector>

namespace phoneguard {
namespace {

constexpr int kGlyphWidth = 12;
constexpr int kGlyphHeight = 18;
constexpr int kInputs = kGlyphWidth * kGlyphHeight + 1;
constexpr int kClasses = 11;

struct Box {
    int x;
    int y;
    int right;
    int bottom;

    int Width() const { return right - x + 1; }
    int Height() const { return bottom - y + 1; }
};

struct Digit {
    char value = '?';
    float confidence = 0;
};

struct Row {
    Box anchor;
    std::vector<Box> boxes;
};

Digit Classify(const Box& box, const std::vector<uint8_t>& mask, int stride)
{
    std::array<float, kInputs> input{};
    for (int y = 0; y < kGlyphHeight; ++y) {
        const int y0 = box.y + (4 * y + 1) * box.Height() / (4 * kGlyphHeight);
        const int y1 = box.y + (4 * y + 3) * box.Height() / (4 * kGlyphHeight);
        for (int x = 0; x < kGlyphWidth; ++x) {
            const int x0 = box.x + (4 * x + 1) * box.Width() / (4 * kGlyphWidth);
            const int x1 = box.x + (4 * x + 3) * box.Width() / (4 * kGlyphWidth);
            const int occupied =
                (mask[y0 * stride + x0] != 0) + (mask[y0 * stride + x1] != 0) +
                (mask[y1 * stride + x0] != 0) + (mask[y1 * stride + x1] != 0);
            input[y * kGlyphWidth + x] = occupied * 0.25f;
        }
    }
    input.back() = std::min(1.5f, static_cast<float>(box.Width()) / box.Height());

    std::array<float, kHidden> hidden{};
    for (int unit = 0; unit < kHidden; ++unit) {
        float sum = kHiddenBias[unit];
        for (int index = 0; index < kInputs; ++index) {
            sum += input[index] * kInputWeights[unit * kInputs + index];
        }
        hidden[unit] = std::max(0.0f, sum);
    }

    std::array<float, kClasses> logits{};
    for (int label = 0; label < kClasses; ++label) {
        float sum = kOutputBias[label];
        for (int unit = 0; unit < kHidden; ++unit) {
            sum += hidden[unit] * kOutputWeights[label * kHidden + unit];
        }
        logits[label] = sum;
    }
    const auto best = std::max_element(logits.begin(), logits.end());
    if (best == logits.end() - 1) {
        return {};
    }
    float denominator = 0;
    for (float logit : logits) {
        denominator += std::exp(logit - *best);
    }
    const float confidence = 1.0f / denominator;
    return {confidence >= 0.48f ? static_cast<char>('0' + (best - logits.begin())) : '?',
            confidence};
}

bool LooksLikeMobile(const std::string& run)
{
    // Mainland China shape screening. This broad prefix test allows future subranges.
    const size_t start = run.size() == 13 && run[0] == '8' && run[1] == '6' ? 2 : 0;
    return run.size() == start + 11 && run[start] == '1' &&
           run[start + 1] >= '3' && run[start + 1] <= '9';
}

Match CheckRow(Row& row, const std::vector<uint8_t>& mask, int stride)
{
    auto& boxes = row.boxes;
    if (boxes.size() < 11) {
        return {};
    }
    std::sort(boxes.begin(), boxes.end(), [](const Box& a, const Box& b) { return a.x < b.x; });
    size_t segment = 0;
    while (segment < boxes.size()) {
        size_t end = segment + 1;
        while (end < boxes.size()) {
            const auto& current = boxes[end];
            const auto& previous = boxes[end - 1];
            const int gap = current.x - previous.right - 1;
            if (gap > std::max(current.Height(), previous.Height()) * 13 / 10) {
                break;
            }
            ++end;
        }

        if (end - segment >= 11) {
            std::string digits;
            size_t start = segment;
            float confidence = 1;
            for (size_t i = segment; i <= end; ++i) {
                const Digit digit = i < end ? Classify(boxes[i], mask, stride) : Digit{};
                if (digit.value == '?') {
                    if (LooksLikeMobile(digits)) {
                        const Box& first = boxes[start];
                        const Box& last = boxes[i - 1];
                        int top = first.y;
                        int bottom = first.bottom;
                        for (size_t j = start + 1; j < i; ++j) {
                            top = std::min(top, boxes[j].y);
                            bottom = std::max(bottom, boxes[j].bottom);
                        }
                        return {true, true, first.x, top, last.right - first.x + 1,
                                bottom - top + 1, confidence};
                    }
                    digits.clear();
                    start = i + 1;
                    confidence = 1;
                } else {
                    digits.push_back(digit.value);
                    confidence = std::min(confidence, digit.confidence);
                }
            }
        }
        segment = end;
    }
    return {};
}

Match FindRows(std::vector<Box>& boxes, const std::vector<uint8_t>& mask, int stride)
{
    std::sort(boxes.begin(), boxes.end(), [](const Box& a, const Box& b) { return a.bottom < b.bottom; });
    std::vector<Row> rows;
    for (const Box& box : boxes) {
        bool placed = false;
        for (auto row = rows.rbegin(); row != rows.rend(); ++row) {
            const Box& anchor = row->anchor;
            const int delta = box.bottom - anchor.bottom;
            const int tall = std::max(anchor.Height(), box.Height());
            const int shortSide = std::min(anchor.Height(), box.Height());
            if (delta > 30) {
                break;
            }
            const int separation = std::abs(box.x - anchor.x);
            const int tiltAllowance = std::min(10, separation / 26);
            if (delta <= std::max(3, shortSide / 5) + tiltAllowance && tall * 10 <= shortSide * 17) {
                row->boxes.push_back(box);
                placed = true;
                break;
            }
        }
        if (!placed) {
            rows.push_back({box, {box}});
        }
    }
    for (Row& row : rows) {
        const Match match = CheckRow(row, mask, stride);
        if (match.found) {
            return match;
        }
    }
    return {};
}

std::vector<uint8_t> Gray(const uint8_t* data, int width, int height, int stride, int channels, bool premultiplied)
{
    std::vector<uint8_t> pixels(static_cast<size_t>(width) * height);
    for (int y = 0; y < height; ++y) {
        const uint8_t* row = data + y * stride;
        for (int x = 0; x < width; ++x) {
            const uint8_t* p = row + x * channels;
            if (channels == 1) {
                pixels[y * width + x] = p[0];
            } else {
                const int luminance = (77 * p[0] + 150 * p[1] + 29 * p[2]) >> 8;
                // Composite transparent pixels on white before detecting contrast.
                const int alpha = p[3];
                const int composited = alpha == 255 ? luminance :
                    (premultiplied ? luminance : luminance * alpha / 255) + 255 - alpha;
                pixels[y * width + x] = static_cast<uint8_t>(std::min(255, composited));
            }
        }
    }
    return pixels;
}

Match ScanPolarity(const std::vector<int8_t>& contrast, int width, int height, int sign)
{
    const int stride = width + 2;
    std::vector<uint8_t> mask(static_cast<size_t>(stride) * (height + 2));
    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            mask[(y + 1) * stride + x + 1] = contrast[y * width + x] == sign;
        }
    }
    std::vector<Box> boxes;
    std::vector<int> pending;
    pending.reserve(256);
    constexpr int kMaxComponents = 18000;
    for (int y = 1; y <= height; ++y) {
        for (int x = 1; x <= width; ++x) {
            const int start = y * stride + x;
            if (mask[start] != 1) {
                continue;
            }
            Box box{x, y, x, y};
            mask[start] = 2;
            pending.push_back(start);
            int area = 0;
            while (!pending.empty()) {
                const int p = pending.back();
                pending.pop_back();
                const int px = p % stride;
                const int py = p / stride;
                box.x = std::min(box.x, px);
                box.y = std::min(box.y, py);
                box.right = std::max(box.right, px);
                box.bottom = std::max(box.bottom, py);
                ++area;
                const std::array<int, 8> neighbors{
                    p - stride - 1, p - stride, p - stride + 1, p - 1, p + 1,
                    p + stride - 1, p + stride, p + stride + 1};
                for (int neighbor : neighbors) {
                    if (mask[neighbor] == 1) {
                        mask[neighbor] = 2;
                        pending.push_back(neighbor);
                    }
                }
            }
            const int h = box.Height();
            const int w = box.Width();
            if (h >= 9 && h <= 100 && w >= 2 && w * 10 <= h * 13 &&
                area >= 12 && area * 8 >= w * h) {
                if (boxes.size() == kMaxComponents) {
                    Match result;
                    result.complete = false;
                    return result;
                }
                boxes.push_back(box);
            }
        }
    }
    Match result = FindRows(boxes, mask, stride);
    if (result.found) {
        // The mask has a one-pixel safety border.
        --result.x;
        --result.y;
    }
    return result;
}

}  // namespace

Match Scan(const uint8_t* data, size_t bytes, int width, int height, int stride, int channels, bool premultiplied)
{
    if (data == nullptr || width <= 0 || height <= 0 || width > 4096 || height > 4096 ||
        width * height > 4500000 || (channels != 1 && channels != 4) || stride < width * channels ||
        bytes < static_cast<size_t>(stride) * height) {
        Match invalid;
        invalid.complete = false;
        return invalid;
    }
    const auto gray = Gray(data, width, height, stride, channels, premultiplied);
    const int pitch = width + 1;
    std::vector<int> integral(static_cast<size_t>(pitch) * (height + 1));
    for (int y = 0; y < height; ++y) {
        int sum = 0;
        for (int x = 0; x < width; ++x) {
            sum += gray[y * width + x];
            integral[(y + 1) * pitch + x + 1] = integral[y * pitch + x + 1] + sum;
        }
    }

    std::vector<int8_t> contrast(gray.size());
    constexpr int radius = 13;
    constexpr int threshold = 20;
    for (int y = 0; y < height; ++y) {
        const int top = std::max(0, y - radius);
        const int bottom = std::min(height, y + radius + 1);
        const int* topRow = integral.data() + pitch * top;
        const int* bottomRow = integral.data() + pitch * bottom;
        for (int x = 0; x < width; ++x) {
            const int left = std::max(0, x - radius);
            const int right = std::min(width, x + radius + 1);
            const int count = (bottom - top) * (right - left);
            const int localSum = bottomRow[right] - bottomRow[left] - topRow[right] + topRow[left];
            const int deviation = static_cast<int>(gray[y * width + x]) * count - localSum;
            contrast[y * width + x] = deviation > threshold * count ? 1 : deviation < -threshold * count ? -1 : 0;
        }
    }

    const Match dark = ScanPolarity(contrast, width, height, -1);
    if (dark.found) {
        return dark;
    }
    Match light = ScanPolarity(contrast, width, height, 1);
    if (!light.found) {
        light.complete = light.complete && dark.complete;
    }
    return light;
}

}  // namespace phoneguard
