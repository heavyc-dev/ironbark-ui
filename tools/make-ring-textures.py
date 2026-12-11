"""Make the party circle textures (IronbarkUI/Media/ring_*.tga).

Run:  python -I tools/make-ring-textures.py

All white / grey with alpha, tinted in game. Radii are fractions of the
circle's radius and must match RINGS in IronbarkUI/PartyRings.lua.
Bands are shaded like Blizzard's bar texture bent round: a light band near
the outer edge (the bar's top), darker toward the inner edge.
"""
import os
import numpy as np
from PIL import Image

SIZE = 256
SS = 4  # supersampling per axis
OUT = os.path.join(os.path.dirname(__file__), "..", "IronbarkUI", "Media")

# a grid of points over the square, -1..1, y up; supersampled
n = SIZE * SS
c = (np.arange(n) + 0.5) / n * 2 - 1
X, Y = np.meshgrid(c, -c)
R = np.hypot(X, Y)


def down(a):
    """average SSxSS blocks back to SIZE"""
    return a.reshape(SIZE, SS, SIZE, SS).mean(axis=(1, 3))


def save(name, alpha, shade=None):
    a = down(alpha)
    g = down(shade * alpha) / np.maximum(a, 1e-6) if shade is not None else np.ones_like(a)
    rgba = np.zeros((SIZE, SIZE, 4), dtype=np.uint8)
    v = np.clip(g * 255 + 0.5, 0, 255).astype(np.uint8)
    rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = v
    rgba[..., 3] = np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)
    os.makedirs(OUT, exist_ok=True)
    Image.fromarray(rgba, "RGBA").save(os.path.join(OUT, name + ".tga"))


def band(r0, r1):
    return ((R >= r0) & (R < r1)).astype(float)


def bar_shade(r0, r1):
    """across the band: t = 0 at the outer edge, 1 at the inner"""
    t = np.clip((r1 - R) / (r1 - r0), 0, 1)
    # UI-StatusBar-like: a highlight a little in from the top, falling off below
    s = 0.62 + 0.38 * np.exp(-((t - 0.22) / 0.2) ** 2) - 0.12 * t
    return np.clip(s, 0, 1)


# fills (and their dark tracks): two rings, and the split ring
for name, r0, r1 in (("ring_health", 0.68, 0.93), ("ring_power", 0.50, 0.65), ("ring_split", 0.62, 0.93)):
    save(name, band(r0, r1), bar_shade(r0, r1))

# the rim around the whole circle: bronze, recolored for threat / dispel
save("ring_rim", band(0.93, 1.0), 0.75 + 0.25 * np.clip((1.0 - R) / 0.07, 0, 1))

# bronze lines between the pieces
lines = np.maximum(band(0.65, 0.68), band(0.47, 0.50))
save("ring_lines", lines)
seam = ((np.abs(X) < 0.02) & (R >= 0.62) & (R < 0.93)).astype(float)
save("ring_lines_split", np.maximum(band(0.59, 0.62), seam))

# the mask that reveals a fill: the left half opaque (rotated in game)
save("ring_half", (X < 0).astype(float))

# the spark at the fill's end: a soft radial line, straight up from the center
spark = np.exp(-(X / 0.025) ** 2) * (Y > 0)
save("ring_spark", np.clip(spark, 0, 1))

# immersive mode's health / mana bars beside the character (Immersive.lua):
# a shallow curve like a bracket, thin, tapering to its ends. Tall textures
# (a vertical status bar crops them from the bottom up as it fills).
# _l bulges left, _r is its mirror; arc_back is the dark track behind.
AW, AH = 64, 512
ax = (np.arange(AW * SS) + 0.5) / (AW * SS)            # 0..1 across
ay = 1 - (np.arange(AH * SS) + 0.5) / (AH * SS) * 2    # 1 (top) .. -1 (bottom)
AX, AY = np.meshgrid(ax, ay)
center = 0.2 + 0.6 * AY ** 2                            # the curve's middle line
taper = 1 - 0.55 * AY ** 2


def save_arc(name, alpha, shade=None):
    def dn(a):
        return a.reshape(AH, SS, AW, SS).mean(axis=(1, 3))
    a = dn(alpha)
    g = dn(shade * alpha) / np.maximum(a, 1e-6) if shade is not None else np.ones_like(a)
    for side, flip in (("l", False), ("r", True)):
        rgba = np.zeros((AH, AW, 4), dtype=np.uint8)
        v = np.clip(g * 255 + 0.5, 0, 255).astype(np.uint8)
        rgba[..., 0] = rgba[..., 1] = rgba[..., 2] = v
        rgba[..., 3] = np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)
        if flip:
            rgba = rgba[:, ::-1]
        Image.fromarray(rgba, "RGBA").save(os.path.join(OUT, "%s_%s.tga" % (name, side)))


dist = np.abs(AX - center)
half = 0.07 * taper                                     # the fill: about 9px of 64 at its middle
# lit along the outer (bulging) edge, like a bar's top
lit = np.clip(0.72 + 0.28 * (center - AX) / np.maximum(half, 1e-6), 0.5, 1)
save_arc("arc_fill", (dist < half).astype(float), lit)
save_arc("arc_back", (dist < half + 0.03).astype(float))

print("wrote", sorted(f for f in os.listdir(OUT) if f.startswith(("ring_", "arc_"))))
