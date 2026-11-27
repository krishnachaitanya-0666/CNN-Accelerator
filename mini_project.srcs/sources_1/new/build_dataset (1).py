import os, re
import cv2
import numpy as np
import pandas as pd

LAST_IMAGE = 100

# Size used for each image, in priority order:
#   1. sizes_used.csv  (written by the batch files: "image_number,size")
#   2. KNOWN_SIZES below (the first images, done earlier)
#   3. the picture's own width x height
KNOWN_SIZES = {
    1: (41, 41), 2: (20, 20), 3: (23, 23), 4: (36, 36), 5: (32, 32),
    6: (41, 41), 7: (30, 30), 8: (23, 23), 9: (43, 43), 10: (16, 16),
    11: (22, 22),
}


def load_sizes_used(path="sizes_used.csv"):
    used = {}
    if os.path.exists(path):
        for line in open(path):
            parts = line.strip().split(",")
            if len(parts) == 2 and parts[0].isdigit() and parts[1].isdigit():
                used[int(parts[0])] = int(parts[1])    # later lines win
    return used


SIZES_USED = load_sizes_used()


def extract_image_features(path):
    img = cv2.imread(path, cv2.IMREAD_GRAYSCALE)
    if img is None:
        raise FileNotFoundError(f"Could not read {path}")
    edges = cv2.Canny(img, 100, 200)
    sx = cv2.Sobel(img, cv2.CV_64F, 1, 0, ksize=3)
    sy = cv2.Sobel(img, cv2.CV_64F, 0, 1, ksize=3)
    hist = cv2.calcHist([img], [0], None, [256], [0, 256]).flatten()
    hist_n = hist / hist.sum()
    entropy = -np.sum(hist_n[hist_n > 0] * np.log2(hist_n[hist_n > 0]))
    return {
        "mean_intensity": float(np.mean(img)),
        "std_intensity": float(np.std(img)),
        "edge_density": float(np.sum(edges > 0) / edges.size),
        "mean_gradient": float(np.mean(np.sqrt(sx ** 2 + sy ** 2))),
        "entropy": float(entropy),
    }, img.shape


def parse_power(rpt_path):
    """Vivado prints tiny values as '<0.001'; those are read as 0.0005."""
    text = open(rpt_path).read()
    fields = {
        "power_W":   r"^\|\s*Total On-Chip Power \(W\)\s*\|\s*(<?)\s*([\d.]+)",
        "dynamic_W": r"^\|\s*Dynamic \(W\)\s*\|\s*(<?)\s*([\d.]+)",
        "static_W":  r"^\|\s*Device Static \(W\)\s*\|\s*(<?)\s*([\d.]+)",
        "signals_W": r"^\|\s*Signals\s*\|\s*(<?)\s*([\d.]+)",
        "logic_W":   r"^\|\s*Logic\s*\|\s*(<?)\s*([\d.]+)",
    }
    out = {}
    for key, pat in fields.items():
        m = re.search(pat, text, re.MULTILINE)
        if not m:
            out[key] = None
        else:
            val = float(m.group(2))
            out[key] = val / 2 if m.group(1) == "<" else val
    return out


def parse_cycles(results_path):
    if not os.path.exists(results_path):
        return None
    text = open(results_path).read()
    m = re.search(r"cycle_count\s*[=:]\s*(\d+)", text, re.IGNORECASE) or \
        re.search(r"cycles\s*[=:]\s*(\d+)", text, re.IGNORECASE)
    return int(m.group(1)) if m else None


def parse_utilization(util_path):
    if not os.path.exists(util_path):
        return {"lut": None, "ff": None, "dsp": None, "bram": None}
    text = open(util_path).read()
    fields = {
        "lut":  r"^\|\s*Slice LUTs\*?\s*\|\s*(\d+)",
        "ff":   r"^\|\s*Slice Registers\s*\|\s*(\d+)",
        "dsp":  r"^\|\s*DSPs\s*\|\s*(\d+)",
        "bram": r"^\|\s*Block RAM Tile\s*\|\s*(\d+)",
    }
    out = {}
    for key, pat in fields.items():
        m = re.search(pat, text, re.MULTILINE)
        out[key] = int(m.group(1)) if m else None
    return out


rows, skipped = [], []
for i in range(1, LAST_IMAGE + 1):
    jpg = f"img{i}.jpg"
    # power report is powerN.rpt (older runs may still be called power_imgN.rpt)
    power_file = f"power{i}.rpt"
    if not os.path.exists(power_file):
        power_file = f"power_img{i}.rpt"
    if not os.path.exists(jpg) or not os.path.exists(power_file):
        skipped.append(i)
        continue

    feats, shape = extract_image_features(jpg)
    if i in SIZES_USED:
        h = w = SIZES_USED[i]
    else:
        h, w = KNOWN_SIZES.get(i, shape)
    tag = f"{h}x{w}"

    row = {"image": jpg, "height": h, "width": w}
    row.update(feats)
    row.update(parse_power(power_file))
    row.update(parse_utilization(f"utilization_{tag}.rpt"))
    row["cycles"] = parse_cycles(f"results_img{i}.txt")
    rows.append(row)

df = pd.DataFrame(rows)
print(f"Images in dataset: {len(df)}")
if skipped:
    print(f"Skipped (missing .jpg or powerN.rpt): {skipped}")

print("\nMissing values per column (should all be 0):")
print(df.isna().sum())

df.to_csv("hw_dataset.csv", index=False)
print("\nSaved hw_dataset.csv")
