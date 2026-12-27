import numpy as np

for k in range(128):
    w = np.exp(-2j * np.pi * k / 256)
    wr = int(np.round(w.real * 32767)) & 0xFFFF
    wi = int(np.round(w.imag * 32767)) & 0xFFFF
    print(f"{wr:04x}{wi:04x}")
