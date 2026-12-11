"""Tileable noise textures for the game's shaders -> game/assets/textures/ (needs numpy; no bpy).

    python dragon/blender/gen_textures.py

All of them are generated (deterministic seeds), periodic by construction (FFT-filtered noise, wrapped Voronoi),
so the shaders can tile them in world space without seams. They carry data, not art: the shaders turn them into
stone grain, cracks, gold veins and scale breakup.

  noise_rgba.png  512^2  R: large fbm   G: fine fbm   B: Voronoi crack lines (1 = crack)   A: grain
  wood.png        512^2  wood grain along X with plank seams and knots (albedo multiplier)
  wood_nrm.png    512^2  its normal map
  cells.png       256^2  R: Voronoi F1 distance   G: cell id (random 0..1)   B: F2 - F1   A: 1
"""
import os
import zlib
import struct

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, '..', 'game', 'assets', 'textures'))


def fbm(n, beta, seed, lo=1.0):
    r = np.random.default_rng(seed)
    w = r.standard_normal((n, n))
    f = np.fft.fft2(w)
    kx = np.fft.fftfreq(n)[:, None]
    ky = np.fft.fftfreq(n)[None, :]
    k = np.sqrt(kx * kx + ky * ky) * n
    k[0, 0] = 1.0
    amp = 1.0 / np.power(np.maximum(k, lo), beta / 2.0 + 0.5)
    amp[0, 0] = 0.0
    out = np.real(np.fft.ifft2(f * amp))
    out -= out.min()
    out /= out.max()
    return out


def voronoi(n, cells, seed):
    """Periodic Voronoi on an n x n grid with `cells` x `cells` jittered sites: returns F1, F2, id."""
    r = np.random.default_rng(seed)
    pts = (np.stack(np.meshgrid(np.arange(cells), np.arange(cells), indexing='ij'), -1).reshape(-1, 2)
           + r.uniform(0.1, 0.9, (cells * cells, 2))) / cells
    ids = r.uniform(0, 1, cells * cells)
    ys, xs = np.mgrid[0:n, 0:n] / n
    f1 = np.full((n, n), 9.0)
    f2 = np.full((n, n), 9.0)
    idm = np.zeros((n, n))
    for (px, py), i in zip(pts, ids):
        dx = np.abs(xs - px)
        dy = np.abs(ys - py)
        dx = np.minimum(dx, 1 - dx)
        dy = np.minimum(dy, 1 - dy)
        d = np.sqrt(dx * dx + dy * dy) * cells
        closer = d < f1
        f2 = np.where(closer, f1, np.minimum(f2, d))
        idm = np.where(closer, i, idm)
        f1 = np.where(closer, d, f1)
    return f1, f2, idm


def write_png(path, rgba):
    h, w, _ = rgba.shape
    data = np.clip(rgba * 255.0 + 0.5, 0, 255).astype(np.uint8)
    raw = b''.join(b'\x00' + data[y].tobytes() for y in range(h))

    def chunk(tag, payload):
        c = struct.pack('>I', len(payload)) + tag + payload
        return c + struct.pack('>I', zlib.crc32(tag + payload) & 0xffffffff)

    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(raw, 9)) + chunk(b'IEND', b'')
    with open(path, 'wb') as f:
        f.write(png)
    print('wrote', os.path.relpath(path, os.path.join(HERE, '..')), '%d KB' % (len(png) // 1024))


def main():
    os.makedirs(OUT, exist_ok=True)
    n = 512
    big = fbm(n, 2.4, 1)
    fine = fbm(n, 1.3, 2, lo=6.0)
    f1, f2, _ = voronoi(n, 10, 3)
    crack = np.clip(1.0 - (f2 - f1) / 0.06, 0.0, 1.0) ** 2
    crack *= np.clip(fbm(n, 2.0, 4) * 2.2 - 0.7, 0.0, 1.0)  # cracks fade in and out
    grain = fbm(n, 0.3, 5, lo=40.0)
    write_png(os.path.join(OUT, 'noise_rgba.png'), np.stack([big, fine, crack, grain], -1))
    # Normals of the same noise (tangent-space xy, z rebuilt in the shader): RG = fine relief with the cracks cut
    # in, BA = the grain. Shaders bump with these instead of screen derivatives (which shade texel blocks).
    def slopes(h, k):
        dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * k
        dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * k
        ln = np.sqrt(dx * dx + dy * dy + 1.0)
        return np.clip(0.5 - 0.5 * dx / ln, 0, 1), np.clip(0.5 - 0.5 * dy / ln, 0, 1)
    rx, ry = slopes(fine * 0.8 - crack * 0.35, 40.0)
    gx, gy = slopes(grain, 25.0)
    write_png(os.path.join(OUT, 'noise_nrm.png'), np.stack([rx, ry, gx, gy], -1))
    # Wood: grain running along X (rings bent by noise), darker plank seams every quarter, a few knots. RGB = albedo
    # multiplier (the game tints it), A = 1.
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float64)
    warp = fbm(n, 2.2, 7) * 18.0 + fbm(n, 1.0, 8, lo=8.0) * 3.0
    rings = 0.5 + 0.5 * np.sin((yy + warp) * (2.0 * np.pi / 9.0))
    streak = fbm(n, 0.6, 9, lo=30.0)
    w = 0.78 + 0.16 * rings ** 3 + 0.12 * (streak - 0.5)
    plank = (yy % (n // 4))
    w *= np.where((plank < 2) | (plank > n // 4 - 2), 0.55, 1.0)
    rng = np.random.default_rng(10)
    for _ in range(5):
        kx, ky = rng.uniform(0, n, 2)
        d = np.sqrt(((xx - kx + n / 2) % n - n / 2) ** 2 * 0.35 + ((yy - ky + n / 2) % n - n / 2) ** 2)
        w *= 1.0 - 0.35 * np.exp(-(d / 7.0) ** 2) * (0.5 + 0.5 * np.cos(d * 0.9))
    w = np.clip(w, 0, 1)
    write_png(os.path.join(OUT, 'wood.png'), np.stack([w, w * 0.97, w * 0.93, np.ones((n, n))], -1))
    # Its normal map (OpenGL convention): the grain and the plank seams in relief.
    hgt = w * 1.0
    dx = (np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)) * 0.5 * 6.0
    dy = (np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)) * 0.5 * 6.0
    ln = np.sqrt(dx * dx + dy * dy + 1.0)
    write_png(os.path.join(OUT, 'wood_nrm.png'), np.stack([0.5 - 0.5 * dx / ln, 0.5 + 0.5 * dy / ln, 0.5 + 0.5 / ln,
                                                          np.ones((n, n))], -1))
    m = 256
    c1, c2, cid = voronoi(m, 16, 6)
    write_png(os.path.join(OUT, 'cells.png'), np.stack([np.clip(c1, 0, 1), cid, np.clip(c2 - c1, 0, 1), np.ones((m, m))], -1))


if __name__ == '__main__':
    main()
