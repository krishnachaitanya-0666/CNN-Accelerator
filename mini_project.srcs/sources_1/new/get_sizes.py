# Usage (normal Command Prompt, in the project folder):   python get_sizes.py
# Writes size_map.csv with each picture's REAL size (no rounding, no mapping):
#     image_number,height,width
# and prints which sizes already have an implementation (impl_HxW.dcp) and which do not.
import os
from PIL import Image

MIN_SIZE, MAX_SIZE = 16, 43      # range the design works for

rows, sizes, outside = [], {}, []
for n in range(1, 101):
    path = f"img{n}.jpg"
    if not os.path.exists(path):
        continue
    w, h = Image.open(path).size
    rows.append(f"{n},{h},{w}")
    sizes.setdefault((h, w), []).append(n)
    if not (MIN_SIZE <= h <= MAX_SIZE and MIN_SIZE <= w <= MAX_SIZE):
        outside.append((n, h, w))

with open("size_map.csv", "w") as f:
    f.write("\n".join(rows) + "\n")

have = sorted(s for s in sizes if os.path.exists(f"impl_{s[0]}x{s[1]}.dcp"))
need = sorted(s for s in sizes if s not in have and s not in [(h, w) for _, h, w in outside])

print(f"size_map.csv written for {len(rows)} images, {len(sizes)} different sizes")
print(f"already implemented ({len(have)}): " + ", ".join(f"{h}x{w}" for h, w in have))
print(f"NOT implemented yet ({len(need)}): " + ", ".join(f"{h}x{w}" for h, w in need))
if outside:
    print(f"outside {MIN_SIZE}-{MAX_SIZE} (these will be skipped): " +
          ", ".join(f"img{n}={h}x{w}" for n, h, w in outside))
