#!/usr/bin/env python3
"""room360.py OUT.jpg [SEED] [WIDTH]: a 360 degree picture (equirectangular, 2:1) to stand in with the headset on,
different for every seed: sky with clouds of light, stars, a sun or moon, two or three ranges of hills and a floor
with a grid that fades with distance. Everything is a function of the viewing direction, so the picture has no seam.
Show it with `scripts/play360.sh -s OUT.jpg` (hello_xr's HELLO_XR_PHOTO360). Worn on 2027-01-02 as the room between games.
Needs numpy and Pillow. About 25 s for the default 8192x4096. It is a flat picture: nothing in it moves when you lean."""
import sys, time, colorsys
import numpy as np
from PIL import Image

out = sys.argv[1]; seed = int(sys.argv[2]) if len(sys.argv) > 2 else int(time.time()); W = int(sys.argv[3]) if len(sys.argv) > 3 else 8192
H = W // 2; rng = np.random.default_rng(seed)

def hsv(h, s, v): return np.array(colorsys.hsv_to_rgb(h % 1.0, s, v), dtype=np.float32)
hue = rng.random()                                   # the palette of this room
zen, hor = hsv(hue + 0.62, 0.75, 0.10), hsv(hue + 0.04, 0.70, 0.75)
neb1, neb2 = hsv(hue + 0.45, 0.65, 0.9), hsv(hue + 0.85, 0.6, 0.9)
gridc, sunc = hsv(hue + 0.5, 0.55, 1.0), hsv(hue + 0.08, 0.35, 1.0)
sun_az, sun_el = rng.uniform(-np.pi, np.pi), rng.uniform(0.10, 0.45)
nw = 48                                              # clouds: a sum of plane waves in 3D, seamless on the sphere
kf = rng.normal(size=(nw, 3)).astype(np.float32); kf /= np.linalg.norm(kf, axis=1, keepdims=True)
kmag = (1.5 * 2 ** rng.uniform(0, 4.2, nw)).astype(np.float32); kph = rng.uniform(0, 2 * np.pi, nw).astype(np.float32)
nlay = int(rng.integers(2, 4)); lay = []             # hills: periodic in the azimuth
for i in range(nlay):
    m = np.arange(1, 40); a = rng.normal(size=m.size) / m ** rng.uniform(1.1, 1.6); p = rng.uniform(0, 2 * np.pi, m.size)
    lay.append((m, a / np.abs(a).sum(), p, 0.05 + 0.055 * (nlay - 1 - i) + rng.uniform(0, 0.02), 0.16 - 0.03 * i))
ns = 2600; sd = rng.normal(size=(ns, 3)); sd /= np.linalg.norm(sd, axis=1, keepdims=True); sd = sd[sd[:, 1] > 0.02]
sb = rng.random(len(sd)) ** 3; eye = 1.6; cell = rng.choice([1.0, 1.5, 2.0])

img = np.empty((H, W, 3), dtype=np.uint8); az = ((np.arange(W) + 0.5) / W * 2 - 1) * np.pi
ca, sa = np.cos(az).astype(np.float32), np.sin(az).astype(np.float32)
ridge = [base + amp * (np.sin(np.outer(az, m) + p) @ a) for m, a, p, base, amp in lay]
for y0 in range(0, H, 128):
    el = (0.5 - (np.arange(y0, min(y0 + 128, H)) + 0.5) / H) * np.pi; ce, se = np.cos(el).astype(np.float32)[:, None], np.sin(el).astype(np.float32)[:, None]
    dx, dy, dz = ce * sa[None, :], np.broadcast_to(se, (len(el), W)), ce * ca[None, :]
    t = np.clip(dy, 0, 1) ** 0.45; col = hor[None, None, :] * (1 - t[..., None]) + zen[None, None, :] * t[..., None]
    n = np.zeros((len(el), W), dtype=np.float32)
    for i in range(nw): n += np.sin(kmag[i] * (dx * kf[i, 0] + dy * kf[i, 1] + dz * kf[i, 2]) + kph[i]) / kmag[i] ** 0.9
    n = np.clip(n * 0.9 + 0.1, -1, 1); c1 = np.clip(n, 0, 1) ** 1.6; c2 = np.clip(-n, 0, 1) ** 1.6; up = np.clip(dy * 3, 0, 1)[..., None]
    col = col + up * (c1[..., None] * neb1 * 0.55 + c2[..., None] * neb2 * 0.40)
    cs = dx * (np.cos(sun_el) * np.sin(sun_az)) + dy * np.sin(sun_el) + dz * (np.cos(sun_el) * np.cos(sun_az))
    col = col + sunc * (np.clip((cs - 0.9990) / 0.0006, 0, 1)[..., None] * 1.5 + (np.clip(cs, 0, 1) ** 60)[..., None] * 0.45 + (np.clip(cs, 0, 1) ** 6)[..., None] * 0.12)
    e2 = np.broadcast_to(el[:, None], (len(el), W))
    for i, r in enumerate(ridge):                   # far ranges first, paler with distance
        d = (r[None, :] - e2) / 0.0015; m_ = np.clip(d, 0, 1)[..., None]; f = 0.25 + 0.75 * i / max(nlay - 1, 1)
        hc = hor * (1 - f) * 0.55 + hsv(hue + 0.6, 0.5, 0.05) * f; col = col * (1 - m_) + hc * m_
    g = dy < -1e-3                                   # floor: plane at the height of the eyes below the viewer
    if g.any():
        tt = eye / np.maximum(-dy, 1e-3); gx, gz = dx * tt / cell, dz * tt / cell; dist = tt
        wd = 0.012 + 0.0009 * dist                   # lines get wider with distance so they do not shimmer
        lx = np.abs(gx - np.round(gx)); lz = np.abs(gz - np.round(gz))
        line = np.clip(1 - np.minimum(lx, lz) / wd, 0, 1) ** 2 * np.exp(-dist / 22.0)
        fog = np.exp(-dist / 30.0)[..., None]; floor = hsv(hue + 0.62, 0.6, 0.035)[None, None, :] * fog + hor * 0.5 * (1 - fog)
        floor = floor + line[..., None] * gridc * 0.9; gm = np.clip(-dy / 0.004, 0, 1)[..., None]; col = col * (1 - gm) + floor * gm
    img[y0:y0 + len(el)] = np.clip(255 * (np.clip(col, 0, None) ** (1 / 2.2)), 0, 255).astype(np.uint8)
    del dx, dz, col, n
A = np.asarray(img).copy()                            # stars: round on the sphere, so wider near the top of the picture
for (x, y, z), b in zip(sd, sb):
    e, a = np.arcsin(y), np.arctan2(x, z); py, px = int((0.5 - e / np.pi) * H), int((a / np.pi + 1) / 2 * W) % W
    if e < max(r[px] for r in ridge) + 0.01: continue
    ry = 1 + int(b * 2.2 * W / 8192 + 0.5); rx = min(int(ry / max(np.cos(e), 0.05)), W // 64)
    ys = np.arange(max(py - ry, 0), min(py + ry + 1, H)); xs = np.arange(px - rx, px + rx + 1) % W
    w = np.exp(-(((ys[:, None] - py) / max(ry, 1)) ** 2 + ((np.arange(-rx, rx + 1)[None, :]) / max(rx, 1)) ** 2) * 2.5) * (0.35 + 0.65 * b)
    A[np.ix_(ys, xs)] = np.clip(A[np.ix_(ys, xs)].astype(np.float32) + 255 * w[..., None], 0, 255).astype(np.uint8)
Image.fromarray(A).save(out, quality=90, subsampling=0); print(f"{out} seed {seed} {W}x{H} hue {hue:.2f} ranges {nlay} cell {cell} m")
