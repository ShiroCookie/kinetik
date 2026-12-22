#!/usr/bin/env python3
"""Builds the 3D models in models/: gloves and orbs.

Every model is a set of distance fields ("how far is this point from the
surface?"), one per material. Marching cubes turns them into meshes, which are
then reduced to a few thousand triangles for the headset. The material names
(leather, metal, glow, ...) are looked up in scripts/skins.gd.

Gloves: left hand, palm down. -Z = punch direction, +Y = back of the hand,
+X = thumb side. The right glove is mirrored in the game.
Orbs: +Z is the side that gets hit. All sizes in metres.

    pip install numpy scipy scikit-image fast-simplification
    python3 tools/make_models.py [name ...]
"""
import os
import sys
from multiprocessing import Pool

import numpy as np
from fast_simplification import simplify
from scipy.ndimage import gaussian_filter, map_coordinates
from skimage.measure import marching_cubes

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "models")
STEP = 0.0016


# ---------------------------------------------------------------- shapes

def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)
def smax(a, b, k): return -smin(-a, -b, k)
def cap(P, a, b, ra, rb=None):
    rb = ra if rb is None else rb
    a, b = np.array(a, np.float32), np.array(b, np.float32); ab = b - a
    t = np.clip(sum((P[i] - a[i]) * ab[i] for i in range(3)) / (ab @ ab), 0, 1)
    return np.sqrt(sum((P[i] - a[i] - ab[i] * t) ** 2 for i in range(3))) - (ra + (rb - ra) * t)
def chain(P, pts, k=0.004):
    d = None
    for (a, ra), (b, rb) in zip(pts, pts[1:]):
        c = cap(P, a, b, ra, rb); d = c if d is None else smin(d, c, k)
    return d
def box(P, c, half, r=0.004, rx=0.0, rz=0.0):
    x, y, z = (P[i] - c[i] for i in range(3))
    ca, sa = np.cos(rx), np.sin(rx); y, z = ca * y + sa * z, -sa * y + ca * z
    cb, sb = np.cos(rz), np.sin(rz); x, y = cb * x + sb * y, -sb * x + cb * y
    q = [np.abs(v) - (h - r) for v, h in zip((x, y, z), half)]
    return np.sqrt(sum(np.maximum(v, 0) ** 2 for v in q)) + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - r
def tube(P, z0, z1, r0, r1, flat=0.82, cy=0.0):
    x, y, z = P; t = np.clip((z - z0) / (z1 - z0), 0, 1)
    d = np.sqrt(x ** 2 + ((y - cy) / flat) ** 2) - (r0 + (r1 - r0) * t)
    return smax(d * 0.9, np.maximum(z0 - z, z - z1), 0.004)
def ring(surface, plane, r=0.0016): return np.sqrt(surface ** 2 + plane ** 2) - r


def spline(pts, n):
    """Catmull-Rom through rows of numbers, so shapes have no kinks."""
    p = np.array(pts, float); p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for i in range(1, len(p) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            a, b, c, d = p[i - 1:i + 3]
            out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [p[-2]])
def sweep(P, pts, n=5):
    """Smooth sausage: rows x, y, z, radius."""
    q = spline(pts, n); d = None
    for a, b in zip(q, q[1:]):
        c = cap(P, a[:3], b[:3], a[3], b[3]); d = c if d is None else np.minimum(d, c)
    return d


# ---------------------------------------------------------------- hand and gloves

FX = [0.0315, 0.0108, -0.0102, -0.0300]; FR = [0.0108, 0.0113, 0.0107, 0.0096]
MCP = [(0.015, -0.031), (0.018, -0.035), (0.015, -0.031), (0.009, -0.023)]
PIP = [(-0.020, -0.056), (-0.020, -0.060), (-0.021, -0.056), (-0.023, -0.046)]
def fingers(P):
    d = None
    for x, r, m, p in zip(FX, FR, MCP, PIP):
        f = chain(P, [((x, m[0], m[1]), r * 1.08), ((x, p[0], p[1]), r), ((x * .96, p[0] - .019, p[1] + .026), r * .95), ((x * .95, p[0] - .002, p[1] + .036), r * .85)], .003)
        d = f if d is None else smin(d, f, .0022)
    return d
def thumb(P, g=0.0):
    return chain(P, [((.026, -.008, .032), .016 + g), ((.046, -.020, .002), .0135 + g), ((.043, -.041, -.030), .0122 + g), ((.016, -.050, -.052), .0108 + g)], .005)
def palm(P):
    d = box(P, (0, -.002, .004), (.040, .019, .040), .016)
    for x, r, m in zip(FX, FR, MCP): d = smin(d, cap(P, (x, m[0], m[1]), (x * .55, .008, .042), r * .95, .013), .008)
    return smin(d, tube(P, .025, .175, .027, .036, .80), .014)
def hand(P): return smin(smin(palm(P), fingers(P), .005), thumb(P), .004)
def pick(*d): return np.maximum.reduce(d)


def glove_boxing(P):
    x, y, z = P
    # Side profile: y, z, thickness, half width.
    q = spline([(.000, .070, .037, .006), (.006, .040, .043, .012), (.012, .005, .049, .017), (.008, -.032, .049, .019), (-.012, -.056, .043, .018), (-.036, -.056, .034, .016), (-.048, -.032, .027, .014), (-.046, -.008, .022, .012)], 5)
    d = None
    for a, b in zip(q, q[1:]):
        ab = b[:2] - a[:2]; t = np.clip(((y - a[0]) * ab[0] + (z - a[1]) * ab[1]) / (ab @ ab), 0, 1)
        d2 = (y - a[0] - ab[0] * t) ** 2 + (z - a[1] - ab[1] * t) ** 2
        s = np.sqrt(d2 + np.maximum(np.abs(x) - (a[3] + (b[3] - a[3]) * t), 0) ** 2) - (a[2] + (b[2] - a[2]) * t)
        d = s if d is None else np.minimum(d, s)
    th = sweep(P, [(.026, -.008, .058, .018), (.052, -.016, .030, .0215), (.066, -.024, -.002, .0225), (.064, -.031, -.034, .0210), (.050, -.036, -.058, .0175)])
    body = smin(d, th, .0050)
    cuff = smax(tube(P, .060, .150, .038, .047, .88), -tube(P, .140, .2, .040, .044, .88), .002)
    strap = smax(tube(P, .084, .122, .0425, .0460, .88), -tube(P, .05, .17, .036, .046, .88), .001)
    tab = box(P, (.010, .0415, .103), (.020, .0032, .0145), .003, -.09)
    body = smin(body, tube(P, .05, .080, .039, .0400, .88), .010)
    out_ = tube(P, .0, .30, .0320, .0620, .88)
    seam = pick(ring(d, np.abs(x) - .031, .0016), -(y + .030), z - .066)
    glow = np.minimum(seam, ring(out_, z - .150, .0024))
    glow = np.minimum(glow, ring(out_, np.abs(z - .103) - .0215, .0015))
    return {"leather": body, "dark": cuff, "strap": np.minimum(strap, tab), "glow": glow}

def glove_mma(P):
    x, y, z = P; h = smax(hand(P), z - .094, .001)
    pad = None
    for i, (fx, r, m, p) in enumerate(zip(FX, FR, MCP, PIP)):
        f = sweep(P, [(fx * .97, m[0] + .009, m[1] + .022, .0095), (fx, m[0] + .008, m[1] - .002, .0128), (fx, (m[0] + p[0]) / 2 + .008, (m[1] + p[1]) / 2 - .008, .0118), (fx, p[0] + .006, p[1] - .006, .0108)], 3)
        pad = f if pad is None else smin(pad, f, .0020)
    back = pick(box(P, (0, .0215, .022), (.031, .0070, .021), .005, .16), (np.abs(x) - .034 + np.maximum(z - .004, 0) * .38) * .93)
    shell = smax(smin(palm(P), thumb(P), .004) - .0030, z - .080, .003)
    shell = smax(shell, -(cap(P, (.041, -.043, -.034), (.008, -.052, -.060), .0175)), .002)
    wrap = smax(tube(P, .042, .100, .0320, .0345, .84), -tube(P, .092, .2, .029, .031, .84), .001)
    tabs = np.minimum(box(P, (.004, .0290, .073), (.019, .0034, .0160), .003, -.03), smax(tube(P, .061, .085, .0338, .0352, .84), -tube(P, .03, .12, .031, .033, .84), .001))
    glow = ring(tube(P, 0, .2, .0303, .0389, .84), np.abs(z - .072) - .0275, .0016)
    glow = np.minimum(glow, pick(np.abs(np.abs(x) - .016 + np.maximum(z - .004, 0) * .25) - .0013, np.abs(y - .0285 + (z - .022) * .16) - .0012, z - .038, .006 - z))
    return {"skin": h, "dark": np.minimum(shell, wrap), "strap": tabs, "leather": np.minimum(pad, back), "glow": glow}

def glove_armor(P):
    x, y, z = P; h = smax(hand(P), z - .160, .001)
    wedge = pick(box(P, (0, .024, .010), (.040, .0075, .036), .002, .10), (np.abs(x) - .040 + np.maximum(z - .012, 0) * .35 ) * .9, (np.abs(x) * .55 + (y - .038)) * .86)
    core = np.sqrt(x ** 2 + (z - .012) ** 2)
    plates = smax(wedge, -pick(core - .0165, .0305 - y), .0005)
    for fx, r, m, p in zip(FX, FR, MCP, PIP):
        a = np.arctan2(-(p[0] - m[0]), -(p[1] - m[1]))
        cy, cz = (m[0] + p[0]) / 2, (m[1] + p[1]) / 2; n = np.array([np.cos(a), -np.sin(a)])
        plates = np.minimum(plates, box(P, (fx, cy + n[0] * .0115, cz + n[1] * .0115), (.0090, .0045, .0165), .0022, -a))
        plates = np.minimum(plates, box(P, (fx, p[0] - .013, p[1] + .004), (.0082, .0120, .0125), .0025, .55))
    # Thumb guard: a curved shell that follows the thumb.
    plates = np.minimum(plates, smax(thumb(P, .0036), pick(np.abs(z + .006) - .017, .046 - x), .0012))
    guard = tube(P, .058, .172, .038, .053, .84); guard = smax(guard, -tube(P, .04, .2, .0315, .0500, .84), .001)
    guard = pick(guard, -(y + .016 + (z - .06) * -.10))
    ridge = pick(box(P, (0, .0385, .116), (.013, .0085, .050), .002, -.11), (np.abs(x) * .7 + (y - .0535 - (z - .116) * .11)) * .81)
    out_ = tube(P, 0, .3, .0304, .0695, .84)
    glow = pick(ring(out_, np.abs(x) - .025, .0017), -y, .064 - z, z - .166)
    glow = np.minimum(glow, pick(ring(out_, z - .172, .0022), -(y + .018)))
    glow = np.minimum(glow, pick(core - .0085, np.abs(y - .0325) - .004))
    glow = np.minimum(glow, pick(np.abs(core - .0140) - .0010, np.abs(y - .0310) - .003))
    return {"rubber": h, "metal": np.minimum(plates, ridge), "metal2": guard, "glow": glow}

def glove_wraps(P):
    x, y, z = P; h = smax(hand(P), z - .118, .001)
    base = smin(palm(P), smin(cap(P, (.0305, .014, -.034), (-.029, .008, -.026), .0165), cap(P, (.0305, -.004, -.053), (-.029, -.009, -.044), .0150), .014), .006)
    W = .0150
    # A helix, so the edge of the cloth runs around the hand without a break.
    turn = np.arctan2(y, x) / (2 * np.pi)
    s = z / W + turn + 1.3 * x / W * .16
    # Across the knuckles the cloth runs sideways instead of around the hand.
    fade = np.clip((z + .036) / .008, 0, 1)
    d = base - .0018 - .0034 * (s % 1.0) * fade - .0028 * ((-(y + .22 * x) / .0125 + .2) % 1.0) * (1 - fade)
    hw = smax(d, z - .124, .001)
    s2 = (-.55 * z + .8 * y) / .0125
    tw = smax(chain(P, [((.026, -.008, .032), .016), ((.046, -.020, .002), .0135), ((.043, -.041, -.030), .0122)], .005) - .0014 - .0026 * (s2 % 1.0), -(z + .026), .001)
    hw = gaussian_filter(hw, .9)
    cloth = smin(smax(hw, -tube(P, .114, .2, .027, .031, .8), .001), tw, .002)
    near = np.abs((s + .5) % 1.0 - .5) * W
    glow = pick(np.sqrt((base - .0050) ** 2 + near ** 2) - .0014, z - .120, -.034 - z)
    glow = np.where((z > .058) | ((z < .016) & (y > -.01) & (z > -.02)), glow, .5)
    return {"skin": h, "cloth": cloth, "glow": glow}


# ---------------------------------------------------------------- orbs

def orb_core(P):
    x, y, z = P; r = np.sqrt(x*x + y*y + z*z) + 1e-6; rho = np.sqrt(x*x + y*y); th = np.arctan2(rho, z); phi = np.arctan2(y, x)
    shell = smax(r - .120, .096 - r, .002)
    shell = smax(shell, (.88 - th) * .11, .004)
    seg = np.pi / 3; near = np.abs((phi / seg + .5) % 1.0 - .5) * seg * rho
    shell = smax(shell, -pick(near - .0035, .1085 - r, th - 2.45), .0015)
    shell = smax(shell, -pick(np.abs(th - 1.72) * r - .0035, .1085 - r), .0015)
    shell = smax(shell, -pick(np.abs(th - 2.45) * r - .0035, .1085 - r), .0015)
    seam = pick(np.abs(r - .1075) - .0022, (.95 - th) * .11)
    rim = np.sqrt((r - .1135) ** 2 + ((th - .88) * .11) ** 2) - .0052
    return {"metal2": shell, "glow": np.minimum(seam, rim), "core": r - .070}
def orb_pad(P):
    x, y, z = P; rho = np.sqrt(x*x + y*y)
    d = np.sqrt(np.maximum(rho - .082, 0) ** 2 + np.maximum(np.abs(z) - .010 - .012 * np.cos(np.clip(rho / .082, 0, 1) * 1.57) * (z > 0), 0) ** 2) - .040
    d = gaussian_filter(d, 2)
    pipe = np.minimum(ring(d, z - .022, .0030), ring(d, z + .022, .0030))
    mark = pick(np.abs(d) - .0014, np.minimum(np.abs(rho - .064) - .0065, rho - .026), .02 - z)
    c = np.sqrt((y / .9) ** 2 + (z + .040) ** 2)
    strap = pick(c - .048, .043 - c, np.abs(x) - .026, z + .042)
    return {"leather": d, "glow": pipe, "mark": mark, "dark": strap}


# ---------------------------------------------------------------- meshes

GLOVE_BOX = ((-.075, -.095, -.115), (.100, .080, .185))
ORB_BOX = ((-.15,) * 3, (.15,) * 3)
# name: (function, box, smoothing of padding, triangles per material)
MODELS = {
    "glove_boxing": (glove_boxing, GLOVE_BOX, 3.0, {"leather": 2600, "dark": 500, "strap": 500, "glow": 1300}),
    "glove_mma": (glove_mma, GLOVE_BOX, 1.3, {"skin": 1800, "dark": 1500, "strap": 500, "leather": 1500, "glow": 600}),
    "glove_armor": (glove_armor, GLOVE_BOX, 0, {"rubber": 1800, "metal": 2400, "metal2": 700, "glow": 1200}),
    "glove_wraps": (glove_wraps, GLOVE_BOX, 0, {"skin": 1200, "cloth": 3600, "glow": 1400}),
    "orb_core": (orb_core, ORB_BOX, 0, {"metal2": 1500, "glow": 800, "core": 320}),
    "orb_pad": (orb_pad, ORB_BOX, 0, {"leather": 700, "glow": 600, "mark": 450, "dark": 160}),
}


def build(name):
    fn, (lo, hi), smooth, budget = MODELS[name]
    axes = [np.arange(a, b, STEP, dtype=np.float32) for a, b in zip(lo, hi)]
    points = np.meshgrid(*axes, indexing="ij")
    lines = ["# made by tools/make_models.py", "o " + name]
    offset = 1
    total = 0
    for material, field in fn(points).items():
        if material == "leather" and smooth:
            field = gaussian_filter(field, smooth)
        v, f, _, _ = marching_cubes(field, 0.0, spacing=(STEP,) * 3, gradient_direction="ascent")
        if len(f) > budget[material]:
            v, f = simplify(v.astype(np.float32), f.astype(np.int32), target_count=budget[material])
        # Normals come from the field itself, so the reduced mesh still looks smooth.
        n = np.stack([map_coordinates(g, (v / STEP).T, order=1, mode="nearest") for g in np.gradient(field, STEP)], 1)
        n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
        a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
        if np.sum(np.cross(b - a, c - a) * n[f[:, 0]]) < 0:
            f = f[:, ::-1]
        v = v + np.array([axis[0] for axis in axes])
        lines += ["v %.5f %.5f %.5f" % tuple(p) for p in v]
        lines += ["vn %.3f %.3f %.3f" % tuple(p) for p in n]
        lines.append("usemtl " + material)
        lines += ["f " + " ".join("%d//%d" % (i + offset, i + offset) for i in t) for t in f]
        offset += len(v)
        total += len(f)
    with open(os.path.join(OUT, name + ".obj"), "w") as o:
        o.write("\n".join(lines) + "\n")
    print("%-14s %5d triangles, %d kB" % (name, total, sum(map(len, lines)) // 1000))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with Pool(4) as pool:
        pool.map(build, sys.argv[1:] or list(MODELS), chunksize=1)
