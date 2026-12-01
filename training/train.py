"""Train the small digit/reject classifier and export weights for the C++ scanner."""
import argparse
import json
import os
from pathlib import Path

os.environ.setdefault("OPENBLAS_NUM_THREADS", "2")
os.environ.setdefault("OMP_NUM_THREADS", "2")

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from sklearn.metrics import confusion_matrix
from sklearn.neural_network import MLPClassifier

ROOT = Path(__file__).resolve().parents[1]
CPP = ROOT / "hap/entry/src/main/cpp"
WIDTH, HEIGHT = 12, 18
GLYPHS = "0123456789"
OTHER = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz@#%+?=()&中手机号码订单日期联系付款账号总金额地址电话"
TRAIN_FAMILIES = ("DejaVu", "Liberation", "NotoSansCJK", "NimbusSans", "NimbusRoman")
TEST_FAMILIES = ("NotoSerifCJK", "NotoSansMono", "P052", "LiberationSerif")


def find_fonts(directory):
    paths = [p for p in directory.rglob("*") if p.suffix.lower() in {".ttf", ".otf", ".ttc"}]
    holdout = sorted(p for p in paths if p.name.startswith(TEST_FAMILIES))
    train = sorted(p for p in paths if p.name.startswith(TRAIN_FAMILIES) and p not in holdout)
    if not train or not holdout:
        raise SystemExit("Provide fonts for both splits (see TRAIN_FAMILIES and TEST_FAMILIES).")
    return train, holdout


def features(mask):
    ys, xs = np.where(mask)
    if not len(xs):
        return None
    mask = mask[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = mask.shape
    iy = (np.arange(HEIGHT * 2) * 2 + 1) * h // (HEIGHT * 4)
    ix = (np.arange(WIDTH * 2) * 2 + 1) * w // (WIDTH * 4)
    pixels = mask[np.ix_(iy, ix)].reshape(HEIGHT, 2, WIDTH, 2)
    return np.append(pixels.mean(axis=(1, 3)).ravel(), min(w / h, 1.5)).astype(np.float32)


def glyph_image(rng, font, glyph):
    glyph = glyph.translate(str.maketrans(GLYPHS, "０１２３４５６７８９")) if rng.random() < 0.10 and font.path.endswith(".ttc") else glyph
    mask = Image.new("L", (176, 152))
    draw = ImageDraw.Draw(mask)
    box = draw.textbbox((0, 0), glyph, font=font)
    draw.text((40 - box[0], 34 - box[1]), glyph, fill=255, font=font,
              stroke_width=int(rng.random() < 0.12))
    mask = mask.rotate(rng.uniform(-13, 13), resample=Image.Resampling.BICUBIC)
    if rng.random() < 0.27:
        mask = mask.filter(ImageFilter.GaussianBlur(rng.uniform(0.25, 1.25)))
    if rng.random() < 0.12:
        mask = mask.filter(ImageFilter.MinFilter(3))
    array = np.asarray(mask)
    if rng.random() < 0.27:
        height, width = array.shape
        new_width = max(1, round(width * rng.uniform(0.70, 1.25)))
        new_height = max(1, round(height * rng.uniform(0.65, 1.18)))
        array = np.asarray(Image.fromarray(array).resize((new_width, new_height), Image.Resampling.BILINEAR))
    return array >= rng.integers(75, 195)


def dataset(size, files, seed):
    rng = np.random.default_rng(seed)
    fonts = [ImageFont.truetype(str(file), size) for file in files for size in range(12, 57, 4)]
    chinese_fonts = [font for font in fonts if font.path.endswith(".ttc")]
    images, labels = [], []
    while len(labels) < size:
        label = 10 if rng.random() < 0.32 else int(rng.integers(10))
        char = rng.choice(list(OTHER)) if label == 10 else GLYPHS[label]
        pool = chinese_fonts if ord(char) > 127 and chinese_fonts else fonts
        mask = glyph_image(rng, pool[int(rng.integers(len(pool)))], char)
        row = features(mask)
        if row is not None:
            images.append(row)
            labels.append(label)
    return np.array(images), np.array(labels)


def export_cpp(model):
    arrays = {
        "kInputWeights": model.coefs_[0].T.copy(),
        "kHiddenBias": model.intercepts_[0],
        "kOutputWeights": model.coefs_[1].T.copy(),
        "kOutputBias": model.intercepts_[1],
    }
    chunks = ["#pragma once", "", f"constexpr int kHidden = {model.coefs_[0].shape[1]};", ""]
    for name, array in arrays.items():
        flat = array.ravel()
        chunks.append(f"constexpr float {name}[{flat.size}] = {{")
        for start in range(0, flat.size, 8):
            chunks.append("    " + ", ".join(f"{v:.8e}f" for v in flat[start:start + 8]) + ",")
        chunks.extend(["};", ""])
    (CPP / "model_weights.h").write_text("\n".join(chunks), encoding="utf-8")
    np.savez_compressed(ROOT / "training/model.npz", **arrays)
    return sum(array.size for array in arrays.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--train-count", type=int, default=28000)
    parser.add_argument("--test-count", type=int, default=4500)
    parser.add_argument("--epochs", type=int, default=32)
    parser.add_argument("--font-dir", type=Path, default=Path("/usr/share/fonts"))
    args = parser.parse_args()
    train_fonts, test_fonts = find_fonts(args.font_dir)
    print(f"{len(train_fonts)} training fonts, {len(test_fonts)} holdout fonts", flush=True)
    train_x, train_y = dataset(args.train_count, train_fonts, 941)
    test_x, test_y = dataset(args.test_count, test_fonts, 1207)
    model = MLPClassifier(hidden_layer_sizes=(40,), batch_size=256, random_state=19,
                          max_iter=args.epochs, learning_rate_init=0.002, tol=0,
                          n_iter_no_change=args.epochs, verbose=True)
    model.fit(train_x, train_y)
    predicted = model.predict(test_x)
    report = {
        "training_glyphs": len(train_y),
        "held_out_glyphs": len(test_y),
        "training_fonts": [p.name for p in train_fonts],
        "held_out_fonts": [p.name for p in test_fonts],
        "parameters": export_cpp(model),
        "held_out_glyph_accuracy": float((predicted == test_y).mean()),
        "confusion_matrix_label_order": list(GLYPHS) + ["other"],
        "confusion_matrix": confusion_matrix(test_y, predicted, labels=list(range(11))).tolist(),
    }
    (ROOT / "training/glyph_metrics.json").write_text(json.dumps(report, indent=2) + "\n")
    print(json.dumps({key: val for key, val in report.items() if not isinstance(val, list)}, indent=2))


if __name__ == "__main__":
    main()
