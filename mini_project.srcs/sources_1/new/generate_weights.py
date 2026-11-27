import numpy as np

KERNEL_SIZE, IN_CH, OUT_CH, ACC_WIDTH = 3, 1, 1, 32

def to_hex_u8(v):  return f"{int(v) & 0xFF:02x}"
def to_hex_s32(v): return f"{int(v) & 0xFFFFFFFF:08x}"

sobel_x = np.array([[-1,0,1],[-2,0,2],[-1,0,1]])
bias = 2

with open("weights.hex", "w") as f:
    for oc in range(OUT_CH):
        for ic in range(IN_CH):
            for kr in range(KERNEL_SIZE):
                for kc in range(KERNEL_SIZE):
                    f.write(to_hex_u8(sobel_x[kr, kc]) + "\n")

with open("bias.hex", "w") as f:
    for oc in range(OUT_CH):
        f.write(to_hex_s32(bias) + "\n")

print("Wrote weights.hex and bias.hex")
