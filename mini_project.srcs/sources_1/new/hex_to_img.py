
import sys
import numpy as np
from PIL import Image

WIDTH = 28
HEIGHT = 28

i = sys.argv[1]
hex_file = f"output_img{i}.hex"

with open(hex_file, "r") as f:
    values = [int(line.strip(), 16) for line in f if line.strip()]

print(f"Total values read: {len(values)}")

arr = np.array(values, dtype=np.int32).reshape((HEIGHT, WIDTH),order='F')

arr_min, arr_max = arr.min(), arr.max()
if arr_max > arr_min:
    arr_norm = ((arr - arr_min) / (arr_max - arr_min) * 255).astype(np.uint8)
else:
    arr_norm = np.zeros_like(arr, dtype=np.uint8)

img = Image.fromarray(arr_norm, mode="L")
img = img.resize((256, 256), Image.BICUBIC)
out_name = f"output_img{i}.png"
img.save(out_name)
print(f"Saved {out_name}")
print(f"Raw value range: min={arr_min}, max={arr_max}")

