#pragma once

#include <cstddef>
#include <cstdint>

namespace phoneguard {

struct Match {
    bool found = false;
    bool complete = true;
    int x = 0;
    int y = 0;
    int width = 0;
    int height = 0;
    float confidence = 0;
};

Match Scan(const uint8_t* data, size_t bytes, int width, int height, int stride, int channels,
           bool premultiplied = false);

}  // namespace phoneguard
