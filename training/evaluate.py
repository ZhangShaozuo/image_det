"""Compile and evaluate the exact native scanner used by the HAP."""
import argparse
import ctypes
from io import BytesIO
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory
from time import perf_counter

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from train import ROOT, CPP, find_fonts

WRAPPER = """
#include "scanner.h"
extern "C" int phoneguard_scan(const uint8_t* data, int width, int height) {
    const auto r = phoneguard::Scan(data, static_cast<size_t>(width) * height * 4, width, height, width * 4, 4);
    return !r.complete ? -1 : r.found ? 1 : 0;
}
"""


def make_scanner(directory):
    wrapper = directory / "wrapper.cpp"
    wrapper.write_text(WRAPPER)
    library = directory / "phoneguard.so"
    subprocess.run(["g++", "-std=c++17", "-O3", "-Wall", "-Wextra", "-Werror",
                    "-fPIC", "-shared", "-I", str(CPP), str(wrapper), str(CPP / "scanner.cpp"),
                    "-o", str(library)], check=True)
    function = ctypes.CDLL(str(library)).phoneguard_scan
    function.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int]
    function.restype = ctypes.c_int
    return function


def number(rng, present):
    prefix = f"1{rng.integers(3, 10)}" if present else str(rng.choice(["20", "42", "88", "12"]))
    digits = prefix + "".join(str(x) for x in rng.integers(0, 10, 9))
    form = int(rng.integers(4))
    if present and form == 3:
        return f"+86 {digits}"
    if form in (1, 2):
        sep = "-" if form == 1 else " "
        return sep.join((digits[:3], digits[3:7], digits[7:]))
    if not present and form == 3:
        return f"618{digits}331"
    return digits


def make_scene(rng, fonts, present, kind):
    width, height = (1280, 960) if kind == "photo" else (960, 540)
    dark = kind == "dark"
    bg = 24 if dark else 242
    fg = 237 if dark else 20
    image = Image.new("L", (width, height), bg)
    if kind == "photo":
        gradient = np.linspace(207, 243, width, dtype=np.float32)[None, :]
        noise = rng.normal(0, 4, (height, width))
        image = Image.fromarray(np.clip(gradient + noise, 0, 255).astype(np.uint8))
    draw = ImageDraw.Draw(image)
    font_path = fonts[int(rng.integers(len(fonts)))]
    size = int(rng.integers(23, 41) if kind != "tiny" else rng.integers(11, 16))
    font = ImageFont.truetype(str(font_path), size)
    caption = ImageFont.truetype(str(font_path), 22)
    draw.text((64, 48), "Contact / Receipt", font=caption, fill=fg)
    for row in range(5):
        top = 98 + row * 63
        draw.rounded_rectangle((40, top, width - 40, top + 52), radius=10, fill=bg + (7 if dark else -7))
        label = ["Meeting notes", "Order 992845103154283", "2026-12-01", "Ref MKT K99B", "Total 245.90"][row]
        draw.text((60, top + 9), label, font=caption, fill=fg)
    line = number(rng, present)
    x = int(rng.integers(70, width - 325))
    y = int(rng.integers(440, height - 65))
    if kind == "photo":
        layer = Image.new("L", (640, 100))
        ImageDraw.Draw(layer).text((20, 20), line, font=font, fill=255)
        layer = layer.rotate(float(rng.uniform(-2.5, 2.5)), Image.Resampling.BICUBIC)
        image.paste(fg, (min(x, width - 640), y - 20), layer)
        image = image.filter(ImageFilter.GaussianBlur(float(rng.uniform(0.1, 0.8))))
        buffer = BytesIO()
        image.save(buffer, format="JPEG", quality=int(rng.integers(57, 89)))
        buffer.seek(0)
        return Image.open(buffer).convert("L")
    draw.text((x, y), line, font=font, fill=fg)
    return image


def run_case(scan, image):
    pixels = np.ascontiguousarray(image.convert("RGBA"))
    start = perf_counter()
    result = scan(pixels.ctypes.data, pixels.shape[1], pixels.shape[0])
    return result, (perf_counter() - start) * 1000


def summarize(results):
    labeled = [(expected, found) for expected, found, _ in results]
    positives = sum(expected for expected, _ in labeled)
    negatives = len(labeled) - positives
    tp = sum(expected and found == 1 for expected, found in labeled)
    fp = sum(not expected and found == 1 for expected, found in labeled)
    times = [time for _, _, time in results]
    return {
        "images": len(labeled), "positives": positives, "negatives": negatives,
        "true_positives": tp, "false_positives": fp,
        "positive_recall": tp / positives if positives else None,
        "false_positive_rate": fp / negatives if negatives else None,
        "incomplete": sum(found == -1 for _, found in labeled),
        "native_core_p50_ms": round(float(np.percentile(times, 50)), 3),
        "native_core_p95_ms": round(float(np.percentile(times, 95)), 3),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--per-scenario", type=int, default=100)
    parser.add_argument("--seed", type=int, default=67125)
    parser.add_argument("--font-dir", type=Path, default=Path("/usr/share/fonts"))
    parser.add_argument("--sample-images", action="store_true")
    parser.add_argument("--manifest", type=Path, help='JSON list of {"path": "...", "present": true}')
    parser.add_argument("--output", type=Path, default=ROOT / "training/image_metrics.json")
    args = parser.parse_args()
    if args.per_scenario < 2 or args.per_scenario % 2:
        parser.error("--per-scenario must be a positive even number")
    rng = np.random.default_rng(args.seed)
    all_results = {}
    with TemporaryDirectory() as temp:
        scan = make_scanner(Path(temp))
        if args.manifest:
            records = json.loads(args.manifest.read_text())
            all_results["local"] = []
            for record in records:
                with Image.open(args.manifest.parent / record["path"]) as original:
                    original.thumbnail((1536, 1536))
                    all_results["local"].append((record["present"], *run_case(scan, original)))
        else:
            _, fonts = find_fonts(args.font_dir)
            for kind in ("screenshot", "dark", "photo", "tiny"):
                all_results[kind] = []
                for i in range(args.per_scenario):
                    present = i % 2 == 0
                    image = make_scene(rng, fonts, present, kind)
                    all_results[kind].append((present, *run_case(scan, image)))
                    if args.sample_images and i in (0, 1):
                        suffix = "candidate" if present else "control"
                        image.save(ROOT / "samples" / f"{kind}-{suffix}.png")
    combined = [result for group in all_results.values() for result in group]
    report = {
        "scope": "Local images provided by manifest" if args.manifest else
        "Synthetic holdout scenes with fonts unseen in training. Tiny text is a stress test.",
        "latency_scope": "Linux host native scan with predecoded RGBA pixels. Excludes file read, image decode and HAP.",
        "overall": summarize(combined),
        "by_scenario": {kind: summarize(rows) for kind, rows in all_results.items()},
    }
    args.output.write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
