"""Makes the water shaders' tiling textures (assets/textures/water/):

- ripples_normal.png: small wind ripples, a tangent-space normal map.
- foam.png: foam's breakup: lacy bubbles and streaks (grey, 0 none .. 1 thick).
- caustics.png: the bright net light makes on a bed under rippling water
  (grey); the shaders lay two copies drifting different ways and take the
  lesser, so it seems to move.

All tile seamlessly. They're made from FFT height fields, so they need numpy:
run with Blender's own Python, which has it:

    /Applications/Blender.app/Contents/Resources/*/python/bin/python3.* \
        tools/water/make_water_textures.py
"""

import os
import struct
import zlib

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "textures", "water")
SIZE = 512


def write_png(path, pixels):
    """pixels: uint8 array (h, w) grey or (h, w, 3) RGB."""
    h, w = pixels.shape[:2]
    channels = 1 if pixels.ndim == 2 else pixels.shape[2]
    colour_type = {1: 0, 3: 2, 4: 6}[channels]
    raw = b"".join(b"\x00" + pixels[y].tobytes() for y in range(h))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, colour_type, 0, 0, 0)))
        f.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        f.write(chunk(b"IEND", b""))


def spectrum_field(rng, size, peak, spread, wind=None, wind_bias=0.0):
    """A tiling height field: random phases, energy round wavenumber `peak`
    (cycles per tile), optionally favouring one direction."""
    k = np.fft.fftfreq(size) * size
    kx, ky = np.meshgrid(k, k)
    kk = np.sqrt(kx * kx + ky * ky)
    amp = np.exp(-((np.log(np.maximum(kk, 1e-6)) - np.log(peak)) ** 2) / (2 * spread * spread))
    amp[0, 0] = 0.0
    if wind is not None:
        c = (kx * wind[0] + ky * wind[1]) / np.maximum(kk, 1e-6)
        amp *= (1.0 - wind_bias) + wind_bias * c * c
    phase = rng.uniform(0, 2 * np.pi, (size, size))
    field = np.real(np.fft.ifft2(amp * np.exp(1j * phase)))
    return field / np.abs(field).max()


def normals_from(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * 0.5 * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * 0.5 * strength
    n = np.stack([-dx, -dy, np.ones_like(height)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def ripples(rng):
    h = spectrum_field(rng, SIZE, 9.0, 0.5, wind=(1.0, 0.25), wind_bias=0.6) \
        + 0.2 * spectrum_field(rng, SIZE, 26.0, 0.45)
    n = normals_from(h, 4.0)
    # Godot reads normal maps as OpenGL-style (green up).
    return np.clip((n * 0.5 + 0.5) * 255.0 + 0.5, 0, 255).astype(np.uint8)


def worley(rng, size, cells):
    """Tiling distance to the nearest of `cells`^2 jittered points (0..1)."""
    pts = (np.stack(np.meshgrid(np.arange(cells), np.arange(cells)), -1) + rng.uniform(0, 1, (cells, cells, 2))) / cells
    pts = pts.reshape(-1, 2)
    y, x = np.mgrid[0:size, 0:size] / size
    best = np.full((size, size), 9.0)
    for px, py in pts:
        dx = np.abs(x - px)
        dy = np.abs(y - py)
        dx = np.minimum(dx, 1 - dx)
        dy = np.minimum(dy, 1 - dy)
        best = np.minimum(best, np.sqrt(dx * dx + dy * dy))
    return best * cells


def foam(rng):
    # Bubbles: bright rims round dark cells, at two sizes, broken up by a
    # streaky fractal so it doesn't read as a grid of rings.
    big = 1.0 - np.clip(worley(rng, SIZE, 10) * 1.25, 0, 1)
    small = 1.0 - np.clip(worley(rng, SIZE, 26) * 1.3, 0, 1)
    rims = np.clip(big ** 3 * 1.4 + small ** 3 * 0.9, 0, 1)
    streak = spectrum_field(rng, SIZE, 6.0, 0.6, wind=(0.0, 1.0), wind_bias=0.8) * 0.5 + 0.5
    lace = 1.0 - np.clip(worley(rng, SIZE, 18) * 1.1, 0, 1)
    f = np.clip(rims * 0.6 + lace * 0.35 + streak * 0.55 - 0.25, 0, 1)
    f = (f - f.min()) / (f.max() - f.min())
    return (f * 255 + 0.5).astype(np.uint8)


def caustics(rng):
    # Light through a rippling surface, onto a bed below: each ray's bent by
    # the surface's slope and lands displaced; the bright net is where they
    # bunch up.
    n = 1024
    h = spectrum_field(rng, n, 7.0, 0.45) + 0.35 * spectrum_field(rng, n, 15.0, 0.4)
    gy, gx = np.gradient(h)
    depth = 34.0
    y, x = np.mgrid[0:n, 0:n].astype(np.float64)
    lx = (x + gx * depth * n / 40.0) % n
    ly = (y + gy * depth * n / 40.0) % n
    ix = (lx * SIZE / n).astype(int) % SIZE
    iy = (ly * SIZE / n).astype(int) % SIZE
    acc = np.zeros((SIZE, SIZE))
    np.add.at(acc, (iy, ix), 1.0)
    # A little blur (wrapping), so the lines are soft rather than speckled.
    k = np.fft.fftfreq(SIZE)
    kx, ky = np.meshgrid(k, k)
    blur = np.exp(-(kx * kx + ky * ky) * (SIZE * 0.0065) ** 2 * 12.0)
    acc = np.real(np.fft.ifft2(np.fft.fft2(acc) * blur))
    acc /= acc.mean()
    c = np.clip((acc - 0.75) / 3.0, 0, 1) ** 1.1
    return (c * 255 + 0.5).astype(np.uint8)


def main():
    os.makedirs(OUT, exist_ok=True)
    rng = np.random.default_rng(7)
    write_png(os.path.join(OUT, "ripples_normal.png"), ripples(rng))
    write_png(os.path.join(OUT, "foam.png"), foam(rng))
    write_png(os.path.join(OUT, "caustics.png"), caustics(rng))
    print("wrote", OUT)


if __name__ == "__main__":
    main()
