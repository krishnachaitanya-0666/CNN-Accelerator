"""
Generates 20 synthetic grayscale test images in one run, each at a random
square resolution strictly under 64x64 (so every image stays under the
64-pixel cap you need). Each image gets different random content (shapes,
gradients, noise) so they produce genuinely different pixel data -- useful
for the CNN accelerator pipeline's per-image variance.

Run: python generate_images.py
Output: img1.jpg ... img20.jpg in the current folder
"""

import numpy as np
from PIL import Image, ImageDraw
import random

NUM_IMAGES = 20
MIN_SIZE = 16   # smallest side, pixels
MAX_SIZE = 43   # largest side, pixels (strictly under 64)

  # remove this line if you want a different random set each run

def random_size():
    # square images -- change to (h, w) independently if you want non-square
    s = random.randint(MIN_SIZE, MAX_SIZE)
    return s, s

def make_shapes_image(h, w):
    img = Image.new("L", (w, h), color=random.randint(0, 60))
    draw = ImageDraw.Draw(img)
    for _ in range(random.randint(3, 8)):
        shape = random.choice(["rect", "ellipse", "line"])
        x0, y0 = random.randint(0, w - 1), random.randint(0, h - 1)
        x1, y1 = random.randint(0, w - 1), random.randint(0, h - 1)
        fill = random.randint(100, 255)
        xmin, xmax = sorted([x0, x1])
        ymin, ymax = sorted([y0, y1])
        if xmin == xmax:
            xmax += 1
        if ymin == ymax:
            ymax += 1
        bbox = [xmin, ymin, xmax, ymax]
        if shape == "rect":
            draw.rectangle(bbox, outline=fill, width=1)
        elif shape == "ellipse":
            draw.ellipse(bbox, outline=fill, width=1)
        else:
            draw.line([x0, y0, x1, y1], fill=fill, width=1)
    return img

def make_gradient_image(h, w):
    axis = random.choice(["h", "v", "diag"])
    yy, xx = np.mgrid[0:h, 0:w]
    if axis == "h":
        grad = xx / max(w - 1, 1)
    elif axis == "v":
        grad = yy / max(h - 1, 1)
    else:
        grad = (xx + yy) / max(w + h - 2, 1)
    arr = (grad * 255).astype(np.uint8)
    return Image.fromarray(arr, mode="L")

def make_noise_image(h, w):
    arr = np.random.randint(0, 256, size=(h, w), dtype=np.uint8)
    return Image.fromarray(arr, mode="L")

def make_checker_image(h, w):
    block = random.randint(2, 6)
    yy, xx = np.mgrid[0:h, 0:w]
    pattern = (((xx // block) + (yy // block)) % 2) * 255
    return Image.fromarray(pattern.astype(np.uint8), mode="L")

GENERATORS = [make_shapes_image, make_gradient_image, make_noise_image, make_checker_image]

def main():
    for i in range(81,101):
        h, w = random_size()
        gen = random.choice(GENERATORS)
        img = gen(h, w)
        out_path = f"img{i}.jpg"
        img.save(out_path)
        print(f"Saved {out_path}  size={h}x{w}  generator={gen.__name__}")

    print(f"\nDone: {NUM_IMAGES} images written, all under {MAX_SIZE+1}x{MAX_SIZE+1}.")

if __name__ == "__main__":
    main()
