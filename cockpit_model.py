"""Build the Vela rally cockpit and its dial artwork.

Run python cockpit_model.py with NumPy, Pillow and trimesh installed.
The lettering uses Bahnschrift and Consolas Bold from Windows Fonts.
Coordinates use metres, with Y up and the driver facing negative Z.
"""

import math
from collections import defaultdict
from pathlib import Path
import numpy as np
import trimesh
from PIL import Image, ImageDraw, ImageFont
from trimesh.visual.material import PBRMaterial
from trimesh.visual.texture import TextureVisuals

OUT = Path(__file__).resolve().parent / "game/vehicles/vela/model"
rng = np.random.default_rng(1989)
v = np.array


def unit(x):
    return x / max(np.linalg.norm(x), 1e-9)


def font(n, mono=False):
    return ImageFont.truetype(
        "C:/Windows/Fonts/" + ("consolab.ttf" if mono else "bahnschrift.ttf"), n
    )


def txt(d, xy, s, n, fill="#dddcca", mono=False):
    d.text(xy, s, font=font(n, mono), fill=fill, anchor="mm")


def color(h):
    return list(bytes.fromhex(h.strip("#"))) + [255]


M = {}


def mat(name, h, r=0.7, m=0, texture=None):
    srgb = np.array(color(h)[:3]) / 255.0
    linear = np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)
    M[name] = PBRMaterial(
        name=name,
        baseColorFactor=[*linear, 1.0],
        roughnessFactor=r,
        metallicFactor=m,
        baseColorTexture=texture,
    )


def grain(name, h, noise, r, velour=False):
    base = np.array(color(h)[:3])
    g = rng.normal(0, noise, (256, 256))
    if velour:
        g = (g + np.roll(g, 1, 0) + np.roll(g, 2, 0)) * 0.7
    pix = np.uint8(np.clip(base[None, None, :] + g[:, :, None], 0, 255))
    mat(name, "ffffff", r, texture=Image.fromarray(pix))


grain("Flocked dash", "333638", 5, 0.97, True)
grain("Moulded vinyl", "383e40", 5, 0.76)
grain("Suede", "28292a", 4.5, 0.89, True)
for args in [
    ("Body", "bd462a", 0.31, 0.26),
    ("Seal", "1c2020", 0.75),
    ("Shadow", "101516", 0.9),
    ("Steel", "919c99", 0.34, 0.68),
    ("Gunmetal", "495155", 0.39, 0.58),
    ("Gold", "aa8950", 0.45, 0.48),
    ("Ivory", "d8d4b9", 0.54),
    ("Orange", "f6803f", 0.48),
    ("Red", "a72f22", 0.47),
    ("Wheel alloy", "697073", 0.46, 0.55),
    ("Lens", "451e14", 0.33),
    ("Amber lamp", "ffae38", 0.26),
    ("Red lamp", "ff4527", 0.26),
    ("Stitch", "837763", 0.82),
]:
    mat(*args)
M["Orange"].emissiveFactor = np.array([0.18, 0.047, 0.009])
for n in ["Red lamp", "Amber lamp"]:
    M[n].emissiveFactor = np.array([0.75, 0.12 if n == "Red lamp" else 0.36, 0.015])
scene = trimesh.Scene()
parts = defaultdict(list)


def mesh(vertices, faces, normals=None, uv=None):
    a = trimesh.Trimesh(vertices=vertices, faces=faces, process=False)
    if normals is not None:
        a.vertex_normals = normals
    a.visual = TextureVisuals(
        uv=np.array(uv) if uv is not None else np.zeros((len(vertices), 2))
    )
    return a


def put(a, c, group="Interior"):
    parts[group, c].append(a)


def box(p, size, r, c, group="Interior", ang=0):
    p = v(p)
    half = v(size) / 2
    r = min(r, min(half) * 0.95)
    inner = half - r
    vv = []
    nn = []
    ff = []
    uv = []
    for ax in range(3):
        u = (ax + 1) % 3
        w = (ax + 2) % 3
        for sign in [1, -1]:

            def steps(k):
                return np.r_[
                    -half[k],
                    -inner[k] - 0.5 * r,
                    -inner[k],
                    inner[k],
                    inner[k] + 0.5 * r,
                    half[k],
                ]

            start = len(vv)
            for j in steps(w):
                for i in steps(u):
                    a = np.zeros(3)
                    a[ax] = half[ax] * sign
                    a[u] = i
                    a[w] = j
                    b = np.clip(a, -inner, inner)
                    n = unit(a - b)
                    vv.append(b + r * n)
                    nn.append(n)
                    uv.append((i * 7, j * 7))
            for j in range(5):
                for i in range(5):
                    k = start + j * 6 + i
                    for f in [[k, k + 1, k + 7], [k, k + 7, k + 6]]:
                        ff.append(f if sign == 1 else f[::-1])
    a = mesh(vv, ff, nn, uv)
    if ang:
        a.apply_transform(trimesh.transformations.rotation_matrix(ang, [0, 0, 1]))
    a.apply_translation(p)
    put(a, c, group)


def pipe(points, r, c, group="Interior", sides=14, closed=False):
    pts = np.array(points, float)
    rr = np.broadcast_to(r, (len(pts),))
    vv = []
    nn = []
    ff = []
    uv = []
    for i, p in enumerate(pts):
        prev = pts[(i - 1) % len(pts)] if i or closed else p
        nxt = pts[(i + 1) % len(pts)] if i < len(pts) - 1 or closed else p
        t = unit(nxt - prev)
        ref = v([0.0, 0.0, 1.0]) if abs(t[2]) < 0.85 else v([0.0, 1.0, 0.0])
        e = unit(np.cross(t, ref))
        b = np.cross(t, e)
        for j in range(sides):
            a = 2 * math.pi * j / sides
            n = e * math.cos(a) + b * math.sin(a)
            vv.append(p + n * rr[i])
            nn.append(n)
            uv.append((i * 0.065, j / sides))
        if i < len(pts) - 1 or closed:
            for j in range(sides):
                k = i * sides + j
                l = i * sides + (j + 1) % sides
                m = (k + sides) % (len(pts) * sides)
                o = (l + sides) % (len(pts) * sides)
                ff.extend([[k, l, m], [l, o, m]])
    put(mesh(vv, ff, nn, uv), c, group)


def disc(pos, r, depth, c, group="Interior", sides=48):
    a = trimesh.creation.cylinder(radius=r, height=depth, sections=sides)
    a.visual = TextureVisuals(uv=np.zeros((len(a.vertices), 2)))
    a.apply_translation(pos)
    put(a, c, group)


def ring(pos, r, t, c, group="Interior", arc=(0, 360), steps=80):
    a = np.radians(np.linspace(*arc, steps, endpoint=arc != (0, 360)))
    pts = [np.array(pos) + [r * np.cos(i), r * np.sin(i), 0] for i in a]
    pipe(pts, t, c, group, 12, arc == (0, 360))


def plate(poly, z0, z1, c, group="Interior"):
    # Convex sections, bevels built as concentric lips.
    vv = [(x, y, z) for z in (z0, z1) for x, y in poly]
    n = len(poly)
    ff = []
    for i in range(1, n - 1):
        ff.extend([[0, i + 1, i], [n, n + i, n + i + 1]])
    for i in range(n):
        j = (i + 1) % n
        ff.extend([[i, j, n + j], [i, n + j, n + i]])
    a = mesh(vv, ff)
    a.fix_normals()
    put(a, c, group)


def artwork(name, im):
    surface = im.convert("RGB")
    mat(name, "ffffff", 0.78, texture=surface)
    if name in ["RPM", "KM/H", "WASH", "Telltales", "Horn stamp"]:
        M[name].emissiveTexture = surface
        M[name].emissiveFactor = [0.37, 0.32, 0.24]


def label(p, w, h, material, group="Interior"):
    x, y, z = p
    put(
        mesh(
            [
                (x - w / 2, y - h / 2, z),
                (x + w / 2, y - h / 2, z),
                (x + w / 2, y + h / 2, z),
                (x - w / 2, y + h / 2, z),
            ],
            [[0, 1, 2], [0, 2, 3]],
            [[0, 0, 1]] * 4,
            [(0, 0), (1, 0), (1, 1), (0, 1)],
        ),
        material,
        group,
    )


def dial_image(kind, maximum):
    s = 512
    im = Image.new("RGB", (s, s), "#22292b")
    d = ImageDraw.Draw(im)
    d.ellipse((9, 9, 503, 503), fill="#181e20", outline="#454949", width=3)
    cx = cy = 256

    def pt(a, r):
        a = math.radians(a)
        return (cx + math.sin(a) * r, cy - math.cos(a) * r)

    steps = (
        maximum if kind == "WASH" else (maximum // 2 if kind == "KM/H" else maximum * 5)
    )
    for i in range(steps + 1):
        a = -130 + 260 * i / steps
        major = i % (10 if kind == "KM/H" else 5) == 0
        col = (
            "#ff7249"
            if (kind == "RPM" and i >= 32) or (kind == "WASH" and i < 4)
            else "#e8e4d3"
        )
        d.line(
            (pt(a, 200 if major else 215), pt(a, 232)),
            fill=col,
            width=6 if major else 3,
        )
        if major:
            value = i * 2 if kind == "KM/H" else i // 5 if kind == "RPM" else i * 5
            txt(d, pt(a, 166), str(value), 44 if kind != "WASH" else 43, col)
    txt(d, (256, 321), {"RPM": "×1000", "KM/H": "km/h", "WASH": "WASH"}[kind], 37)
    if kind == "KM/H":
        d.rounded_rectangle(
            (158, 358, 354, 401), 6, fill="#0a0d0e", outline="#505653", width=2
        )
        txt(d, (256, 377), "019872", 32, "#cecdbc", True)
    else:
        txt(d, (256, 381), "R / S" if kind == "RPM" else "% VOL", 22, "#c99268")
    txt(d, (256, 167), "V E L A", 19, "#aaa998")
    return im


def screw(x, y, z, group="Interior", r=0.006):
    disc((x, y, z), r, 0.004, "Steel", group, 12)
    box((x, y, z + 0.0023), (r * 1.2, r * 0.24, 0.001), 0.0003, "Shadow", group, 0.44)


def badge(name, lines, bg="#23292a"):
    im = Image.new("RGB", (640, 192), bg)
    d = ImageDraw.Draw(im)
    d.rectangle((6, 7, 634, 185), outline="#656966", width=3)
    for i in range(3):
        d.polygon(
            [
                (30 + i * 22, 134),
                (49 + i * 22, 134),
                (85 + i * 22, 53),
                (65 + i * 22, 53),
            ],
            fill=["#aa3625", "#d06337", "#e5ac6f"][i],
        )
    txt(d, (367, 77), lines[0], 75)
    txt(d, (365, 143), lines[1], 26, "#d59a6d")
    artwork(name, im)


badge("Model plate", ["VELA  16V", "G R O U P   A     /     1 9 8 9"])
badge("Horn stamp", ["VELA", "C O R S A"])
# Body panels and the pressed bonnet.
box((0, 0.835, -1.65), (1.67, 0.105, 1.4), 0.048, "Body")
for side in [-1, 1]:
    x = 0.70 * side
    box((x, 0.875, -1.63), (0.205, 0.060, 1.33), 0.026, "Body")
    box((side * 0.592, 0.892, -1.61), (0.004, 0.003, 1.27), 0.001, "Seal")
    box((side * 0.66, 0.908, -1.90), (0.070, 0.006, 0.046), 0.002, "Steel")
    pipe([(side * 0.68, 0.911, -1.916), (side * 0.65, 0.917, -1.89)], 0.004, "Gunmetal")
for x, w, c in [(0.17, 0.13, "Ivory"), (0.255, 0.018, "Gunmetal")]:
    box((x, 0.888, -1.65), (w, 0.003, 1.32), 0.001, c)
# Small stone chips cluster at the leading creases around the bonnet pins.
for sign in [-1, 1]:
    for i in range(13):
        x = sign * (0.626 + rng.uniform(0, 0.108))
        z = rng.uniform(-2.20, -1.70)
        box(
            (x, 0.9054, z),
            (rng.uniform(0.0018, 0.006), 0.0015, rng.uniform(0.004, 0.012)),
            0.00045,
            "Gunmetal",
        )
# Keep the paint, stripes and both pin assemblies together as the bonnet rises.
hinge = v([0, 0.87, -0.97])
for key in list(parts):
    grp, material = key
    for ob in parts.pop(key):
        ob.apply_translation(-hinge)
        parts["Bonnet", material].append(ob)
# Padded fascia, glove compartment, and instrument binnacle.
box((0, 0.782, -0.77), (1.615, 0.297, 0.48), 0.064, "Moulded vinyl")
box((0, 0.891, -0.764), (1.625, 0.103, 0.48), 0.045, "Flocked dash")
box((0, 0.603, -0.704), (1.58, 0.32, 0.29), 0.042, "Shadow")
box((0, 0.835, -0.525), (1.54, 0.014, 0.015), 0.005, "Seal")
box((0.53, 0.757, -0.515), (0.431, 0.139, 0.033), 0.015, "Seal")
box((0.53, 0.757, -0.497), (0.416, 0.129, 0.022), 0.009, "Moulded vinyl")
box((0.53, 0.793, -0.481), (0.084, 0.019, 0.024), 0.007, "Shadow")
label((0.53, 0.87, -0.519), 0.162, 0.047, "Model plate")
# Shroud has a recessed dark back and a continuous U-shaped brow.
path = [
    (-0.665, 0.928),
    (-0.656, 0.997),
    (-0.632, 1.051),
    (-0.603, 1.082),
    (-0.568, 1.094),
    (-0.248, 1.094),
    (-0.207, 1.088),
    (-0.155, 1.06),
    (-0.116, 1.022),
    (-0.099, 0.975),
    (-0.097, 0.928),
]
plate(path, -0.776, -0.614, "Shadow")
# Outer rounded extrusion swept around top and sides, tapers aft into dash.
vv = []
nn = []
ff = []
uv = []
for i, (x, y) in enumerate(path):
    tangent = unit(v(path[min(len(path) - 1, i + 1)]) - path[max(0, i - 1)])
    out = v([-tangent[1], tangent[0]])
    profile = [
        (-0.010, -0.572),
        (-0.005, -0.553),
        (0.004, -0.548),
        (0.012, -0.554),
        (0.020, -0.577),
        (0.017, -0.612),
        (-0.016, -0.733),
        (-0.043, -0.791),
    ]
    for j, (r, z) in enumerate(profile):
        xy = v([x, y]) + r * out
        vv.append([*xy, z])
        uv.append((i * 0.31, j * 0.12))
        if i < len(path) - 1 and j < len(profile) - 1:
            a = i * len(profile) + j
            b = a + len(profile)
            ff.extend([[a, a + 1, b], [a + 1, b + 1, b]])
hood = mesh(vv, ff, uv=uv)
hood.fix_normals()
M["Flocked dash"].doubleSided = True
put(hood, "Flocked dash")
for g, x, y, r, n in [
    ("Speed", -0.536, 1.010, 0.077, 160),
    ("Revs", -0.370, 1.012, 0.075, 8),
    ("Level", -0.226, 0.998, 0.055, 20),
]:
    c = "KM/H" if g == "Speed" else "RPM" if g == "Revs" else "WASH"
    artwork(c, dial_image(c, n))
    disc((x, y, -0.602), r + 0.009, 0.024, "Seal")
    ring((x, y, -0.588), r + 0.001, 0.0032, "Gunmetal")
    # Circular face with UVs occupying the full dial.
    verts = [(x, y, -0.587)]
    uv = [(0.5, 0.5)]
    ff = []
    for i in range(81):
        a = 2 * math.pi * i / 80
        dx, dy = math.cos(a), math.sin(a)
        verts.append((x + dx * r, y + dy * r, -0.587))
        uv.append((0.5 + 0.5 * dx, 0.5 + 0.5 * dy))
        if i:
            ff.append([0, i, i + 1])
    put(mesh(verts, ff, [[0, 0, 1]] * len(verts), uv), c)
    plate(
        [
            (-0.0024, -0.011),
            (0.0024, -0.011),
            (0.00125, r * 0.85),
            (-0.00085, r * 0.87),
        ],
        0,
        0.0018,
        "Orange",
        g,
    )
    disc((0, 0, 0.003), r * 0.099, 0.004, "Seal", g)
    disc((0, 0, 0.005), r * 0.045, 0.003, "Steel", g)
for i, (x, c, g) in enumerate(
    [(-0.268, "Amber lamp", "Low"), (-0.244, "Red lamp", "Fault")]
):
    box((x, 1.063, -0.596), (0.018, 0.009, 0.008), 0.002, "Lens")
    box((0, 0, 0), (0.014, 0.005, 0.003), 0.001, c, g)
# Label the two warning lenses with period screen-printed symbols.
im = Image.new("RGB", (300, 62), "#1b2021")
d = ImageDraw.Draw(im)
txt(d, (72, 31), "WASH", 38, "#d2b98e", True)
txt(d, (220, 31), "STOP", 38, "#d2b98e", True)
artwork("Telltales", im)
label((-0.256, 1.075, -0.594), 0.050, 0.009, "Telltales")


# Interior vents and the bank of rockers.
def vent(x, y, z, w, h):
    box((x, y, z), (w, h, 0.021), 0.009, "Seal")
    box((x, y, z + 0.009), (w - 0.012, h - 0.012, 0.008), 0.003, "Shadow")
    for i in range(4):
        box(
            (x, y - h * 0.31 + i * h * 0.20, z + 0.015),
            (w - 0.021, 0.0045, 0.012),
            0.002,
            "Gunmetal",
        )
    box((x + w * 0.20, y, z + 0.023), (0.013, h * 0.60, 0.011), 0.004, "Moulded vinyl")


for x in [-0.707, 0.014, 0.182, 0.718]:
    vent(x, 0.885, -0.520, 0.132, 0.064)
box((0.135, 0.780, -0.50), (0.370, 0.136, 0.033), 0.013, "Gunmetal")
im = Image.new("RGB", (768, 260), "#303637")
d = ImageDraw.Draw(im)
for i, l in enumerate(["FAN", "PUMP", "LAMP", "HAZ"]):
    txt(d, (114 + i * 177, 55), l, 34, "#e6decb", True)
    d.line((47 + i * 177, 86, 171 + i * 177, 86), fill="#727873", width=2)
artwork("Switch legends", im)
label((0.135, 0.783, -0.482), 0.355, 0.119, "Switch legends")
for i in range(4):
    x = 0.01 + i * 0.083
    box((x, 0.765, -0.475), (0.052, 0.057, 0.017), 0.006, "Seal")
    box(
        (x, 0.766, -0.462),
        (0.038, 0.044, 0.024),
        0.007,
        "Red" if i == 3 else "Moulded vinyl",
    )
    box((x, 0.776, -0.449), (0.016, 0.003, 0.002), 0.0009, "Ivory")
for x in [-0.038, 0.308]:
    for y in [0.730, 0.829]:
        screw(x, y, -0.480, r=0.0038)
# Windscreen seal, painted pillars, separate roll hoop and door cappings.
for s in [-1, 1]:
    base = v([s * 0.798, 0.926, -1.001])
    top = v([s * 0.711, 1.831, -0.690])
    pipe([base, top], 0.041, "Body", sides=18)
    pipe([base + [-s * 0.030, 0.001, 0], top + [-s * 0.030, 0.001, 0]], 0.014, "Seal")
    rb = base + v([s * 0.002, -0.02, 0.126])
    rt = top + v([s * 0.006, -0.055, 0.109])
    pipe(
        [rb, rt, rt + [0, 0.025, 0.08], rt + [0, 0.035, 0.22], rt + [0, 0.034, 0.92]],
        0.026,
        "Gunmetal",
        sides=20,
    )
    axis = rt - rb
    pipe(
        [rb + axis * 0.40, rb + axis * 0.42, rb + axis * 0.84, rb + axis * 0.86],
        [0.027, 0.034, 0.034, 0.027],
        "Suede",
    )
    for f in [0.45, 0.80]:
        pipe([rb + axis * f, rb + axis * (f + 0.012)], 0.035, "Seal")
    box((s * 0.825, 0.75, -0.17), (0.071, 0.41, 1.66), 0.028, "Moulded vinyl")
    box((s * 0.816, 0.945, -0.13), (0.086, 0.047, 1.64), 0.021, "Body")
    box((s * 0.802, 0.96, -0.135), (0.046, 0.025, 1.64), 0.009, "Seal")
    box((s * 0.785, 0.833, -0.16), (0.042, 0.085, 0.198), 0.015, "Shadow")
    pipe(
        [
            (s * 0.760, 0.84, -0.212),
            (s * 0.745, 0.846, -0.193),
            (s * 0.742, 0.846, -0.111),
        ],
        0.008,
        "Steel",
    )
pipe([(-0.718, 1.832, -0.687), (0.718, 1.832, -0.687)], 0.041, "Body")
pipe([(-0.71, 1.803, -0.695), (0.71, 1.803, -0.695)], 0.013, "Seal")
pipe([(-0.71, 1.800, -0.57), (0.71, 1.800, -0.57)], 0.026, "Gunmetal")
box((0, 1.866, -0.08), (1.50, 0.09, 1.24), 0.04, "Flocked dash")
box((0, 0.935, -0.988), (1.60, 0.049, 0.078), 0.019, "Seal")
for x in [-0.46, 0.39]:
    box((x, 0.946, -0.886), (0.348, 0.009, 0.045), 0.004, "Shadow")
    for i in range(13):
        box(
            (x - 0.153 + i * 0.0255, 0.950, -0.886),
            (0.010, 0.007, 0.039),
            0.003,
            "Moulded vinyl",
        )
# Textured grab bar and cast brackets on the navigator side.
for x in [0.423, 0.655]:
    box((x, 0.695, -0.482), (0.045, 0.045, 0.038), 0.009, "Gunmetal")
    screw(x, 0.697, -0.461, r=0.004)
pipe(
    [
        (0.423, 0.692, -0.478),
        (0.426, 0.682, -0.445),
        (0.445, 0.681, -0.433),
        (0.633, 0.681, -0.433),
        (0.651, 0.682, -0.445),
        (0.655, 0.692, -0.478),
    ],
    0.012,
    "Seal",
    sides=16,
)
pipe([(0.452, 0.681, -0.433), (0.627, 0.681, -0.433)], 0.015, "Suede")
# Driver's outside mirror with a cast foot, rolled lip and sky-tinted glass.
pipe(
    [(-0.813, 0.984, -0.643), (-0.856, 1.004, -0.679), (-0.904, 1.042, -0.693)],
    [0.017, 0.014, 0.012],
    "Seal", "MirrorLeft",
    sides=14,
)
box((-0.956, 1.064, -0.703), (0.168, 0.106, 0.086), 0.034, "Body", "MirrorLeft")
box((-0.956, 1.064, -0.660), (0.154, 0.093, 0.018), 0.008, "Seal", "MirrorLeft")
mat("Mirror glass", "7e949c", 0.10, 0.90)
# Mount a rounded rectangular glass insert with full-image, horizontally mirrored UVs.
points = []
for cx, cy, a0 in [(1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)]:
    for deg in np.linspace(a0, a0 + 90, 6):
        a = math.radians(deg)
        points.append(
            (cx * 0.058 + 0.012 * math.cos(a), cy * 0.028 + 0.012 * math.sin(a))
        )
verts = [(-0.956, 1.064, -0.650)] + [(-0.956 + x, 1.064 + y, -0.650) for x, y in points]
uv = [(0.5, 0.5)] + [(0.5 - x / 0.140, 0.5 + y / 0.080) for x, y in points]
faces = [[0, i + 1, (i + 1) % len(points) + 1] for i in range(len(points))]
put(mesh(verts, faces, [[0, 0, 1]] * len(verts), uv), "Mirror glass", "MirrorLeft")
for (group, material), objects in list(parts.items()):
    if group == "MirrorLeft":
        for part in objects:
            reflected = part.copy()
            reflected.apply_transform(np.diag([-1.0, 1.0, 1.0, 1.0]))
            put(reflected, material, "MirrorRight")
# Slightly worn screw bosses enclose the cabin end caps.
for x in [-0.75, 0.75]:
    screw(x, 0.848, -0.517, r=0.0045)
# The upper header carries a narrow padded facing and a visible pinch seam.
pipe([(-0.714, 1.833, -0.655), (0.714, 1.833, -0.655)], 0.027, "Moulded vinyl")
for side in [-1, 1]:
    for i in range(4):
        box(
            (side * 0.782, 0.708 + i * 0.015, -0.26),
            (0.007, 0.006, 0.86),
            0.0025,
            "Seal",
        )
# Steering column, rubber boots and stalks.
pipe([(-0.372, 0.815, -0.621), (-0.372, 0.845, -0.404)], 0.044, "Seal")
for z in [-0.505, -0.49, -0.475, -0.46]:
    disc((-0.372, 0.833, z), 0.047, 0.008, "Moulded vinyl")
for s in [-1, 1]:
    end = (-0.372 + s * 0.176, 0.887, -0.46)
    pipe(
        [(-0.372 + s * 0.028, 0.846, -0.48), (-0.372 + s * 0.068, 0.862, -0.48), end],
        0.0085,
        "Seal",
    )
    box(end, (0.058, 0.023, 0.022), 0.009, "Moulded vinyl", "Interior", s * 0.19)
# Dished alloy wheel, thumb swells, sewn grips and contrasting index wrap.
G = "Wheel"
ang = np.linspace(0, 2 * math.pi, 100, endpoint=False)
radius = 0.161
pipe(
    [(radius * math.cos(a), radius * math.sin(a), 0.015) for a in ang],
    [0.017 + 0.004 * abs(math.cos(a)) ** 7 for a in ang],
    "Suede",
    G,
    20,
    True,
)
ring((0, 0, 0.015), radius, 0.0188, "Orange", G, (86.5, 93.5), 9)
for side in [-1, 1]:
    for deg in np.linspace(-38, 54, 18):
        a = math.radians(deg)
        x = side * math.cos(a) * 0.15
        y = math.sin(a) * 0.15
        pipe(
            [(x - 0.0018, y - 0.0015, 0.030), (x + 0.0018, y + 0.0016, 0.031)],
            0.0008,
            "Stitch",
            G,
            6,
        )
# Each pressed spoke has a long punched slot with a rolled edge.
for deg in [-90, 14, 166]:
    a = math.radians(deg)
    axis = v([math.cos(a), math.sin(a)])
    cross = v([-axis[1], axis[0]])
    vv = []
    ff = []
    count = 48
    for radial, half_length, half_width, z in [
        ("outer", 0.066, 0.017, -0.005),
        ("outer", 0.066, 0.017, 0.003),
        ("outer", 0.064, 0.015, 0.006),
        ("hole", 0.031, 0.0064, 0.006),
        ("hole", 0.030, 0.0053, 0.004),
        ("hole", 0.030, 0.0053, -0.005),
    ]:
        for i in range(count):
            t = 2 * math.pi * i / count
            co = math.cos(t)
            si = math.sin(t)
            if radial == "outer":
                # A rounded-rectangle section tapers toward the handgrip.
                dx = math.copysign(abs(co) ** 0.40, co) * half_length
                dy = (
                    math.copysign(abs(si) ** 0.40, si)
                    * half_width
                    * (1 - 0.23 * dx / half_length)
                )
            else:
                dx = co * half_length
                dy = si * half_width
            xy = axis * (0.090 + dx) + cross * dy
            vv.append([*xy, z])
    for row in range(6):
        for j in range(count):
            a = row * count + j
            b = row * count + (j + 1) % count
            c = (a + count) % len(vv)
            d = (b + count) % len(vv)
            ff.extend([[a, b, d], [a, d, c]])
    spoke = mesh(vv, ff)
    spoke.fix_normals()
    put(spoke, "Wheel alloy", G)
disc((0, 0, 0.004), 0.051, 0.021, "Gunmetal", G)
disc((0, 0, 0.018), 0.035, 0.015, "Seal", G)
ring((0, 0, 0.026), 0.028, 0.0016, "Steel", G)
label((0, 0, 0.027), 0.046, 0.014, "Horn stamp", G)
for i in range(6):
    a = i * math.pi / 3
    screw(0.043 * math.cos(a), 0.043 * math.sin(a), 0.018, G, 0.0036)
# Pantograph blade with arch and steel clips.
G = "Wiper"
disc((0, 0, 0), 0.017, 0.011, "Seal", G)
pipe(
    [(0, 0, 0), (0.035, 0.012, 0.006), (0.16, 0.026, 0.009), (0.34, 0.064, 0.006)],
    [0.009, 0.009, 0.006, 0.004],
    "Gunmetal",
    G,
    10,
)
pipe(
    [
        (0.143, 0.041, 0.002),
        (0.285, 0.058, 0.015),
        (0.36, 0.066, 0.017),
        (0.435, 0.074, 0.014),
        (0.55, 0.087, 0),
    ],
    0.004,
    "Gunmetal",
    G,
    8,
)
pipe([(0.121, 0.037, 0), (0.36, 0.065, 0), (0.575, 0.089, 0)], 0.006, "Seal", G, 10)
for x in [0.18, 0.34, 0.50]:
    box(
        (x, 0.037 + (x - 0.12) * 0.115, 0.005),
        (0.011, 0.012, 0.014),
        0.003,
        "Gunmetal",
        G,
    )
# Export material-batched meshes with separately animatable pivots.
placements = {
    "Bonnet": hinge,
    "Interior": (0, 0, 0),
    "MirrorLeft": (0, 0, 0),
    "MirrorRight": (0, 0, 0),
    "Wheel": (-0.372, 0.846, -0.392),
    "Speed": (-0.536, 1.010, -0.582),
    "Revs": (-0.370, 1.012, -0.582),
    "Level": (-0.226, 0.998, -0.582),
    "Low": (-0.268, 1.063, -0.590),
    "Fault": (-0.244, 1.063, -0.590),
    "Wiper": (-0.06, 0.966, -0.993),
}
for group, p in placements.items():
    m = np.eye(4)
    if group == "Wheel":
        m = trimesh.transformations.rotation_matrix(math.radians(-13), [1, 0, 0])
    if group == "Wiper":
        m = trimesh.transformations.rotation_matrix(math.radians(19), [1, 0, 0])
    m[:3, 3] = p
    scene.graph.update(frame_to=group, matrix=m)
for (group, c), items in parts.items():
    vs = []
    fs = []
    ns = []
    uv = []
    k = 0
    for ob in items:
        vs.extend(ob.vertices)
        fs.extend(ob.faces + k)
        ns.extend(ob.vertex_normals)
        uv.extend(ob.visual.uv)
        k += len(ob.vertices)
    ob = mesh(vs, fs, ns, uv)
    ob.visual.material = M[c]
    scene.add_geometry(
        ob, node_name=group + "_" + c.replace(" ", "_"), parent_node_name=group
    )
scene.export(OUT / "vela_16v.glb")
