import cv2
import numpy as np
import sys

def to_hex_u8(v):
    return f"{int(v) & 0xFF:02x}"

def image_to_hex(img_path, out_path, img_h, img_w):
    img = cv2.imread(img_path, cv2.IMREAD_GRAYSCALE)
    if img is None:
        raise FileNotFoundError(f"Could not read {img_path}")
    img = cv2.resize(img, (img_w, img_h), interpolation=cv2.INTER_AREA)
    with open(out_path, "w") as f:
        for r in range(img_h):
            for c in range(img_w):
                f.write(to_hex_u8(img[r, c]) + "\n")
    print(f"Wrote {out_path} from {img_path} at {img_h}x{img_w}")

if __name__ == "__main__":
    in_path  = sys.argv[1]
    out_path = sys.argv[2]
    img_h    = int(sys.argv[3])
    img_w    = int(sys.argv[4])
    image_to_hex(in_path, out_path, img_h, img_w)
