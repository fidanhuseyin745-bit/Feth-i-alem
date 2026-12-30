#!/usr/bin/env python3
"""Döşenebilir (tileable) zemin ve yapı desenleri üretir. Her kanal ayrı bir gri desen, ortalaması 0.5.

zemin: R çim, G toprak, B kaya, A arnavut kaldırımı
yapi:  R taş duvar, G ahşap, B kiremit, A sıva
Kullanım: python3 dokular.py <cikti_klasoru>
"""
import sys

import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(7)
Y, X = np.mgrid[0:N, 0:N].astype(np.float32)


def noise(cells):
    """Periyodik yumuşak gürültü, 0..1."""
    g = rng.random((cells, cells)).astype(np.float32)
    fx, fy = X * cells / N, Y * cells / N
    ix, iy = fx.astype(int), fy.astype(int)
    u, v = fx - ix, fy - iy
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    a, b = g[iy % cells, ix % cells], g[iy % cells, (ix + 1) % cells]
    c, d = g[(iy + 1) % cells, ix % cells], g[(iy + 1) % cells, (ix + 1) % cells]
    return (a * (1 - u) + b * u) * (1 - v) + (c * (1 - u) + d * u) * v


def fbm(cells, octaves=4):
    out, amp, total = 0.0, 1.0, 0.0
    for o in range(octaves):
        out = out + noise(cells * 2 ** o) * amp
        total += amp
        amp *= 0.55
    return out / total


def stamp(img, cx, cy, a, b, ang, value, alpha=1.0):
    """Kenarlardan sarılan yumuşak elips."""
    r = int(max(a, b)) + 2
    yy, xx = np.mgrid[-r:r + 1, -r:r + 1].astype(np.float32)
    xx += int(cx) - cx
    yy += int(cy) - cy
    c, s = np.cos(ang), np.sin(ang)
    d = np.sqrt(((xx * c + yy * s) / a) ** 2 + ((-xx * s + yy * c) / b) ** 2)
    m = np.clip((1.0 - d) * min(a, b), 0, 1) * alpha
    ys = (np.arange(-r, r + 1) + int(cy)) % N
    xs = (np.arange(-r, r + 1) + int(cx)) % N
    ix = np.ix_(ys, xs)
    img[ix] = img[ix] * (1 - m) + value * m


def worley(cells, jitter=0.85):
    """(en yakın, ikinci) uzaklık ve hücre rengi; periyodik."""
    pts = (rng.random((cells, cells, 2)) - 0.5) * jitter + 0.5
    tone = rng.random((cells, cells))
    wx = X * cells / N + (fbm(8) - 0.5) * 0.35
    wy = Y * cells / N + (fbm(8) - 0.5) * 0.35
    ix, iy = np.floor(wx).astype(int), np.floor(wy).astype(int)
    f1 = np.full((N, N), 9.0)
    f2 = np.full((N, N), 9.0)
    t = np.zeros((N, N))
    gx = np.zeros((N, N))
    gy = np.zeros((N, N))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            cx, cy = (ix + dx) % cells, (iy + dy) % cells
            px = ix + dx + pts[cy, cx, 0] - wx
            py = iy + dy + pts[cy, cx, 1] - wy
            d = np.sqrt(px * px + py * py)
            near = d < f1
            f2 = np.where(near, f1, np.minimum(f2, d))
            t = np.where(near, tone[cy, cx], t)
            gx = np.where(near, px, gx)
            gy = np.where(near, py, gy)
            f1 = np.where(near, d, f1)
    return f1, f2, t, gx, gy


def norm(img, spread):
    """Ortalama 0.5, standart sapma spread."""
    img = (img - img.mean()) / (img.std() + 1e-6)
    return np.clip(0.5 + img * spread, 0.02, 0.98)


def grass():
    img = 0.35 + fbm(6) * 0.3
    for _ in range(2600):
        cx, cy = rng.random(2) * N
        base = img[int(cy), int(cx)]
        tone = rng.choice([-0.22, 0.14, 0.3], p=[0.35, 0.45, 0.2])
        lean = rng.normal(0, 0.45)
        for k in range(3):  # üç yapraklı fırça darbesi
            ang = np.pi / 2 + lean + (k - 1) * 0.5
            ln = rng.uniform(7, 13)
            stamp(img, cx + (k - 1) * 3.0, cy, ln, 1.7, ang, np.clip(base + tone, 0, 1), 0.85)
    return norm(img, 0.13)


def dirt():
    img = 0.3 + fbm(5, 5) * 0.4
    for _ in range(420):
        cx, cy = rng.random(2) * N
        a = rng.uniform(2.5, 7.5) if rng.random() > 0.06 else rng.uniform(9, 15)
        ang = rng.random() * np.pi
        stamp(img, cx + 1.5, cy + 2.5, a, a * 0.7, ang, 0.22, 0.8)  # gölge
        stamp(img, cx, cy, a, a * 0.7, ang, rng.uniform(0.55, 0.85))
    return norm(img + (noise(128) - 0.5) * 0.08, 0.12)


def rock():
    f1, f2, t, gx, gy = worley(5)
    g1, g2, t2, _, _ = worley(13)
    img = t * 0.3 + (gx * 0.35 + gy * 0.5) + fbm(12) * 0.45
    img -= np.clip(1 - (f2 - f1) / 0.07, 0, 1) * 0.7
    img -= np.clip(1 - (g2 - g1) / 0.07, 0, 1) * 0.22
    return norm(img, 0.16)


def cobble():
    f1, f2, t, gx, gy = worley(9, 0.6)
    edge = np.clip((f2 - f1) / 0.22, 0, 1)
    img = 0.45 + t * 0.3 + (gy * 0.3 + gx * 0.15) + (fbm(32) - 0.5) * 0.2
    img = img * edge + 0.12 * (1 - edge)
    return norm(img, 0.17)


def bricks():
    img = np.zeros((N, N))
    rows = 4
    rh = N / rows
    wob = (fbm(16) - 0.5) * 5
    for r in range(rows):
        widths = rng.uniform(0.7, 1.35, 3 if r % 2 else 4)
        edges = np.concatenate([[0], np.cumsum(widths) / widths.sum() * N])
        shift = rng.random() * N
        px = (X + shift + wob) % N
        py = Y + wob - r * rh
        row = (py % N >= 0) & (py % N < rh)
        for i in range(len(edges) - 1):
            sel = row & (px >= edges[i]) & (px < edges[i + 1])
            ex = np.minimum(px - edges[i], edges[i + 1] - px)
            ey = np.minimum(py % N, rh - py % N)
            bevel = np.clip((np.minimum(ex, ey) - 3) / 7, 0, 1)
            # PNG'de v aşağı doğru artar: üst kenar aydınlık
            light = np.where(py % N < 14, 0.14, 0.0) - np.where(py % N > rh - 14, 0.1, 0.0)
            val = rng.uniform(0.5, 0.75) + light
            img = np.where(sel, 0.15 + (val - 0.15) * bevel, img)
    return norm(img + (fbm(24) - 0.5) * 0.25, 0.13)


def planks():
    rows = 6
    rh = N / rows
    r = (Y // rh).astype(int)
    tone = rng.uniform(0.4, 0.65, rows)[r]
    shift = rng.random(rows)[r] * N
    grain = noise(6)
    lines = np.sin((Y / N * 56 + grain * 9 + noise(12) * 3) * np.pi * 2)
    img = tone + lines * 0.05 + (noise(48) - 0.5) * 0.08
    img[(Y % rh) < 5] = 0.12
    img[((Y % rh) >= 5) & ((Y % rh) < 9)] += 0.14
    img[((X + shift) % N) < 4] = 0.18
    return norm(img, 0.12)


def tiles():
    rows, cols = 6, 6
    rh, cw = N / rows, N / cols
    img = np.zeros((N, N))
    tone = rng.uniform(-0.08, 0.08, (rows, cols))
    for r in range(rows):
        px = (X + (r % 2) * cw * 0.5) % N
        c = (px // cw).astype(int) % cols
        u = (px % cw) / cw * 2 - 1
        # her sıra alttaki sıranın üstüne yarım yuvarlak sarkar
        for rr, row_y in ((r, r * rh), (r - rows, (r - rows) * rh), (r + rows, (r + rows) * rh)):
            local = Y - row_y
            bottom = rh * (1.0 + 0.3 * np.sqrt(np.clip(1 - u * u, 0, 1))) - 4
            sel = (local >= 0) & (local < bottom)
            val = 0.42 + tone[r][c] + 0.32 * np.clip(local / bottom, 0, 1) - 0.12 * u * u
            val = np.where(bottom - local < 5, 0.2, val)
            val = np.where(np.abs(u) > 0.93, val - 0.18, val)
            img = np.where(sel, val, img)
    img = np.where(img == 0, 0.35, img)
    return norm(img, 0.15)


def plaster():
    img = fbm(5, 5)
    for _ in range(90):
        cx, cy = rng.random(2) * N
        stamp(img, cx, cy, rng.uniform(6, 22), rng.uniform(4, 10), rng.normal(0, 0.3), rng.uniform(0.3, 0.75), 0.35)
    return norm(img, 0.06)


def save(path, channels):
    arr = (np.stack(channels, axis=-1) * 255).astype(np.uint8)
    Image.fromarray(arr, "RGBA").save(path)


out = sys.argv[1]
save(out + "/zemin.png", [grass(), dirt(), rock(), cobble()])
save(out + "/yapi.png", [bricks(), planks(), tiles(), plaster()])
