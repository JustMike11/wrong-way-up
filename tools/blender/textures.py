"""Procedural textures for the models: wood grain, cardboard, painted steel,
and worn ink stamps. Pure numpy, run inside Blender (see build_cargo.py).

Arrays are (height, width, 4) float RGBA in sRGB, bottom row first (Blender's
pixel order). Stamp artwork (text, arrows, icons) is drawn by rendering flat
shapes in a throwaway scene, then roughened so it reads as ink on a surface.
"""

import math
import os
import tempfile

import bpy  # first: as a Python module (pip bpy), bmesh only exists after bpy
import bmesh
import numpy as np

TMP = tempfile.mkdtemp(prefix="ferrymen_tex_")
FONTS = {
    "bold": "/System/Library/Fonts/Supplemental/Arial Black.ttf",
    "impact": "/System/Library/Fonts/Supplemental/Impact.ttf",
    "plain": "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
}
# Not on a Mac (e.g. building in a Linux sandbox): fall back to DejaVu.
_LINUX_FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
FONTS = {k: (v if os.path.exists(v) else _LINUX_FONT) for k, v in FONTS.items()}


# --- Noise -------------------------------------------------------------------

def value_noise(w, h, cells_x, cells_y, rng):
    """Smooth noise in 0..1 that tiles: a random grid of cells_x by cells_y,
    smoothly interpolated up to w by h pixels."""
    cells_x, cells_y = max(1, int(cells_x)), max(1, int(cells_y))
    grid = rng.random((cells_y, cells_x))
    xs = np.arange(w) * cells_x / w
    ys = np.arange(h) * cells_y / h
    x0 = xs.astype(int)
    y0 = ys.astype(int)
    fx = xs - x0
    fy = ys - y0
    fx = fx * fx * (3 - 2 * fx)
    fy = (fy * fy * (3 - 2 * fy))[:, None]
    x1 = (x0 + 1) % cells_x
    y1 = (y0 + 1) % cells_y
    top = grid[np.ix_(y0, x0)] * (1 - fx) + grid[np.ix_(y0, x1)] * fx
    bottom = grid[np.ix_(y1, x0)] * (1 - fx) + grid[np.ix_(y1, x1)] * fx
    return top * (1 - fy) + bottom * fy


def fbm(w, h, cells_x, cells_y, rng, octaves=4):
    """Layered noise (detail on detail), normalised to 0..1."""
    total = np.zeros((h, w))
    amp, norm = 1.0, 0.0
    for i in range(octaves):
        total += amp * value_noise(w, h, cells_x * 2 ** i, cells_y * 2 ** i, rng)
        norm += amp
        amp *= 0.5
    total /= norm
    return (total - total.min()) / max(total.max() - total.min(), 1e-6)


def _rgba(rgb, alpha=None):
    h, w, _ = rgb.shape
    a = np.ones((h, w, 1)) if alpha is None else alpha[:, :, None]
    return np.concatenate([np.clip(rgb, 0, 1), np.clip(a, 0, 1)], axis=2)


def _mix(a, b, t):
    t = t[:, :, None]
    return np.asarray(a) * (1 - t) + np.asarray(b) * t


# --- Surfaces ------------------------------------------------------------------

# Each wood texture is split across the grain into strips of slightly
# different shades; every board samples just one, so they don't all match.
WOOD_SHADES = ((1.0, 1.0, 1.0), (0.9, 0.86, 0.82), (1.06, 1.02, 0.95), (0.84, 0.8, 0.78))


def wood(light, dark, seed, w=512, h=512):
    """Planed boards: grain runs along the image's width, which tiles. The
    models map 1.6 m by 1.6 m onto it, in len(WOOD_SHADES) strips across."""
    rng = np.random.default_rng(seed)
    v = (np.arange(h) / h)[:, None]
    warp = fbm(w, h, 2, 6, rng)
    # Growth rings seen edge-on: long, gently drifting lines along the board.
    rings = np.sin(2 * math.pi * (v * 52 + warp * 1.2)) * 0.5 + 0.5
    lines = rings ** 10
    streaks = fbm(w, h, 3, 160, rng, octaves=3)
    blotch = fbm(w, h, 2, 2, rng, octaves=3)
    tone = 0.5 + 0.32 * (streaks - 0.5) + 0.2 * (blotch - 0.5)
    rgb = _mix(dark, light, np.clip(tone + 0.35, 0, 1))
    rgb *= (1 - 0.16 * lines)[:, :, None]
    rgb *= (0.96 + 0.08 * rng.random((h, w)))[:, :, None]
    strip = (np.arange(h) * len(WOOD_SHADES) // h)
    rgb *= np.asarray(WOOD_SHADES)[strip][:, None, :]
    return _rgba(rgb)


def cardboard(seed, w=1024, h=1024):
    """Brown corrugated card: faint flute stripes, fibre speckle, scuffs."""
    rng = np.random.default_rng(seed)
    base, dark = (0.80, 0.62, 0.40), (0.62, 0.45, 0.27)
    u = (np.arange(w) / w)[None, :]
    flutes = (np.sin(2 * math.pi * u * 120) * 0.5 + 0.5) ** 2
    blotch = fbm(w, h, 3, 3, rng)
    fibre = fbm(w, h, 64, 64, rng, octaves=2)
    tone = 0.25 * blotch + 0.1 * fibre + 0.05 * flutes + 0.15 * rng.random((h, w))
    return _rgba(_mix(base, dark, np.clip(tone, 0, 1)))


def painted_steel(paint, seed, w=1024, h=512):
    """A painted drum: uneven paint, scratches down to bare steel, grime at
    the bottom and rust spots at the rims. u goes round, v goes up."""
    rng = np.random.default_rng(seed)
    v = (np.arange(h) / h)[:, None] * np.ones((1, w))
    blotch = fbm(w, h, 6, 3, rng)
    rgb = np.asarray(paint) * (0.88 + 0.2 * blotch)[:, :, None]
    steel = np.array((0.62, 0.63, 0.66))
    for _ in range(40):
        x, y = rng.random() * w, rng.random() * h
        angle = rng.normal(0, 0.25)
        length = rng.uniform(6, 30)
        for t in np.linspace(0, 1, int(length)):
            px = int(x + math.cos(angle) * length * t) % w
            py = int(y + math.sin(angle) * length * t) % h
            rgb[py, px] = rgb[py, px] * 0.5 + steel * 0.5
    grime = np.clip(1 - v * 5, 0, 1) * fbm(w, h, 12, 4, rng)
    rgb = _mix(rgb, (0.12, 0.10, 0.08), grime * 0.7)
    rust_mask = (np.clip(np.abs(v - 0.5) * 2 - 0.82, 0, 1) / 0.18) * fbm(w, h, 24, 8, rng)
    rgb = _mix(rgb, (0.42, 0.22, 0.10), np.clip((rust_mask - 0.35) * 3, 0, 1))
    return _rgba(rgb)


def painted_metal(paint, seed, rust=0.3, w=512, h=512):
    """Painted sheet metal that tiles: uneven paint, scuffs and scratches
    down to bare steel, grime, and patches of rust (`rust` 0..1)."""
    rng = np.random.default_rng(seed)
    blotch = fbm(w, h, 4, 4, rng)
    rgb = np.ones((h, w, 3)) * np.asarray(paint) * (0.86 + 0.24 * blotch)[:, :, None]
    steel = np.array((0.6, 0.61, 0.63))
    for _ in range(30):
        x, y = rng.random() * w, rng.random() * h
        angle = rng.uniform(0, math.pi)
        length = rng.uniform(5, 25)
        for t in np.linspace(0, 1, int(length)):
            px = int(x + math.cos(angle) * length * t) % w
            py = int(y + math.sin(angle) * length * t) % h
            rgb[py, px] = rgb[py, px] * 0.45 + steel * 0.55
    grime = fbm(w, h, 6, 6, rng)
    rgb = _mix(rgb, (0.14, 0.12, 0.1), np.clip((grime - 0.6) * 0.8, 0, 0.18))
    if rust > 0:
        spots = fbm(w, h, 10, 10, rng)
        rgb = _mix(rgb, (0.45, 0.24, 0.11), np.clip((spots - (1 - 0.45 * rust)) * 6, 0, 0.9))
    return _rgba(rgb)


def galvanised(seed, w=512, h=512):
    """Galvanised steel: mottled grey zinc crystals with dull water marks."""
    rng = np.random.default_rng(seed)
    crystals = np.floor(value_noise(w, h, 36, 36, rng) * 5) / 5
    mottle = fbm(w, h, 5, 5, rng)
    tone = 0.82 + 0.1 * crystals + 0.12 * (mottle - 0.5)
    rgb = np.ones((h, w, 3)) * np.array((0.64, 0.66, 0.68)) * tone[:, :, None]
    marks = fbm(w, h, 3, 8, rng)
    return _rgba(_mix(rgb, (0.42, 0.42, 0.4), np.clip((marks - 0.6) * 2, 0, 0.5)))


def normal_map(height, strength=2.0):
    """A tangent-space normal map (OpenGL, as glTF uses) from a 0..1 height
    field that tiles."""
    dx = np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)
    dy = np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)
    n = np.stack([-dx * strength, -dy * strength, np.ones_like(height)], axis=2)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return _rgba(n * 0.5 + 0.5)


def rubber_fabric(color, seed, w=256, h=256, relief_size=512):
    """Coated fabric, as inflatable tubes are made of: gentle mottling and
    soft scuffs in the colour, fine grain and a faint weave in the relief.
    Returns (colour, normal map); the normal map is the same for every
    colour, so materials can share it."""
    rng = np.random.default_rng(seed)
    mottle = fbm(w, h, 4, 4, rng)
    speckle = fbm(w, h, w / 4, h / 4, rng, octaves=1)
    rgb = np.ones((h, w, 3)) * np.asarray(color)
    rgb *= (0.93 + 0.1 * mottle + 0.04 * (speckle - 0.5))[:, :, None]
    scuffs = fbm(w, h, 8, 8, rng)
    rgb = _mix(rgb, np.asarray(color) * 0.8 + 0.12, np.clip((scuffs - 0.72) * 2.5, 0, 0.35))
    n = relief_size
    weave_rng = np.random.default_rng(0)
    u = (np.arange(n) / n)[None, :]
    v = (np.arange(n) / n)[:, None]
    grain = fbm(n, n, n / 2, n / 2, weave_rng, octaves=1)
    swell = fbm(n, n, 6, 6, weave_rng)
    weave = (np.sin(2 * math.pi * u * 128) * np.sin(2 * math.pi * v * 128)) * 0.5 + 0.5
    return _rgba(rgb), normal_map(0.4 * grain + 0.15 * weave + 1.2 * swell, strength=0.12)


def non_slip(color, seed, w=512, h=512, dots=48):
    """A moulded non-slip floor: a grid of small raised dots, slightly
    mottled. Returns (colour, normal map)."""
    rng = np.random.default_rng(seed)
    u = (np.arange(w) / w)[None, :]
    v = (np.arange(h) / h)[:, None]
    bumps = np.clip((np.cos(2 * math.pi * u * dots) * np.cos(2 * math.pi * v * dots) - 0.4) * 2.5, 0, 1)
    mottle = fbm(w, h, 5, 5, rng)
    rgb = np.ones((h, w, 3)) * np.asarray(color) * (0.9 + 0.12 * mottle + 0.06 * bumps)[:, :, None]
    return _rgba(rgb), normal_map(bumps, strength=3.0)


def metallic_paint(color, seed, w=512, h=512):
    """Glossy car paint over sheet metal: barely-there mottling, a sparkle of
    metal flake, and fine orange peel in the relief. Returns (colour, normal
    map)."""
    rng = np.random.default_rng(seed)
    mottle = fbm(w, h, 3, 3, rng)
    rgb = np.ones((h, w, 3)) * np.asarray(color) * (0.95 + 0.07 * mottle)[:, :, None]
    flake = rng.random((h, w))
    rgb = _mix(rgb, np.minimum(np.asarray(color) * 1.35 + 0.08, 1.0), np.where(flake > 0.985, 0.6, 0.0))
    rgb = _mix(rgb, np.asarray(color) * 0.8, np.where(flake < 0.01, 0.5, 0.0))
    peel = fbm(w, h, 40, 40, rng, octaves=2)
    return _rgba(rgb), normal_map(0.6 * peel + 0.1 * flake, strength=0.08)


def grained_plastic(color, seed, w=512, h=512, cells=40, strength=0.9):
    """Moulded plastic with a leather-like grain (dashboards, bumpers,
    trim): pebbled relief, a slight sheen variation. Returns (colour,
    normal map)."""
    rng = np.random.default_rng(seed)
    pebbles = 1 - np.abs(2 * fbm(w, h, cells, cells, rng, octaves=2) - 1)
    fine = fbm(w, h, cells * 3, cells * 3, rng, octaves=1)
    mottle = fbm(w, h, 4, 4, rng)
    tone = 0.92 + 0.08 * pebbles + 0.05 * (mottle - 0.5)
    rgb = np.ones((h, w, 3)) * np.asarray(color) * tone[:, :, None]
    # The colour hardly varies, so a quarter-size image does for it; the
    # grain is in the normal map.
    return _rgba(rgb[::4, ::4]), normal_map(pebbles ** 2 + 0.3 * fine, strength=strength)


def woven_fabric(color, seed, w=512, h=512, threads=128, stripes=0, strength=1.2):
    """Upholstery cloth: a twill weave (warp and weft threads a shade
    apart), soft fuzz, and optionally `stripes` bands of a darker shade
    along v. Returns (colour, normal map)."""
    rng = np.random.default_rng(seed)
    fx = (np.arange(w) / w * threads)[None, :] * np.ones((h, 1))
    fy = (np.arange(h) / h * threads)[:, None] * np.ones((1, w))
    i, j = np.floor(fx).astype(int), np.floor(fy).astype(int)
    warp_on_top = ((i + j) % 4) < 2
    warp = np.sin(math.pi * (fx - i))
    weft = np.sin(math.pi * (fy - j))
    height = np.where(warp_on_top, 0.5 + 0.5 * warp * (0.6 + 0.4 * weft),
                      0.5 + 0.5 * weft * (0.6 + 0.4 * warp))
    fuzz = fbm(w, h, w / 3, h / 3, rng, octaves=1)
    base = np.asarray(color)
    rgb = np.where(warp_on_top[:, :, None], base * 1.04, base * 0.92)
    rgb = rgb * (0.78 + 0.26 * height + 0.06 * (fuzz - 0.5))[:, :, None]
    if stripes:
        band = (np.floor(np.arange(h) / h * stripes * 2) % 2)[:, None] * np.ones((1, w))
        rgb = _mix(rgb, rgb * 0.78, band * 0.8)
    return _rgba(rgb), normal_map(height + 0.2 * fuzz, strength=strength)


def tyre_tread(seed, w=1024, h=128, blocks=56):
    """A road tyre's tread: u runs round the tyre, v across it. Two grooves
    run round, slanted sipes cut across into blocks. Returns (colour,
    normal map)."""
    rng = np.random.default_rng(seed)
    u = (np.arange(w) / w)[None, :] * np.ones((h, 1))
    v = (np.arange(h) / h)[:, None] * np.ones((1, w))
    ribs = np.clip(np.minimum(np.abs(v - 0.34), np.abs(v - 0.66)) / 0.035, 0, 1)
    # Slanted cuts across the outer ribs, staggered on the middle one.
    slant = u * blocks + np.where(v < 0.5, v, 1 - v) * 1.4
    slant = np.where((v > 0.34) & (v < 0.66), u * blocks + 0.5, slant)
    cuts = np.clip(np.abs((slant % 1.0) - 0.5) / 0.08, 0, 1)
    height = np.minimum(ribs, np.where((v > 0.1) & (v < 0.9), cuts, 1.0))
    grain = fbm(w, h, 60, 8, rng, octaves=2)
    tone = 0.75 + 0.25 * height + 0.08 * (grain - 0.5)
    rgb = np.ones((h, w, 3)) * np.array((0.07, 0.07, 0.075)) * tone[:, :, None]
    return _rgba(rgb), normal_map(height + 0.1 * grain, strength=2.2)


def rubber(seed, color=(0.07, 0.07, 0.075), w=512, h=512):
    """Matt moulded rubber: a fine grain, faint mould lines. Returns (colour,
    normal map)."""
    rng = np.random.default_rng(seed)
    grain = fbm(w, h, 120, 120, rng, octaves=2)
    mottle = fbm(w, h, 5, 5, rng)
    rgb = np.ones((h, w, 3)) * np.asarray(color) * (0.9 + 0.12 * mottle + 0.08 * (grain - 0.5))[:, :, None]
    return _rgba(rgb), normal_map(grain, strength=0.2)


def prism_lens(color, w=256, h=256, cells=24):
    """A moulded lamp lens: rows of little domed prisms that break up the
    light, tinted `color`, lighter on each dome. Returns (colour, normal
    map)."""
    fx = (np.arange(w) / w * cells)[None, :] * np.ones((h, 1))
    fy = (np.arange(h) / h * cells)[:, None] * np.ones((1, w))
    d = np.hypot(fx - np.floor(fx) - 0.5, fy - np.floor(fy) - 0.5)
    dome = np.sqrt(np.clip(1 - (2 * d) ** 2, 0, 1))
    rgb = np.ones((h, w, 3)) * np.asarray(color) * (0.82 + 0.22 * dome)[:, :, None]
    return _rgba(rgb), normal_map(dome, strength=2.5)


# --- Stamp artwork ---------------------------------------------------------------

class Canvas:
    """Flat shapes in a throwaway scene, rendered to a coverage mask.
    Coordinates are metres, (0, 0) at the centre of the artwork."""

    def __init__(self, scene):
        self.scene = scene
        self.mat = bpy.data.materials.new("stamp_ink")
        self.mat.use_nodes = True
        nodes = self.mat.node_tree.nodes
        nodes.clear()
        out = nodes.new("ShaderNodeOutputMaterial")
        emit = nodes.new("ShaderNodeEmission")
        self.mat.node_tree.links.new(emit.outputs[0], out.inputs[0])
        # Anything drawn with this punches a hole in what's under it.
        self.cut_mat = bpy.data.materials.new("stamp_cut")
        self.cut_mat.use_nodes = True
        nodes = self.cut_mat.node_tree.nodes
        nodes.clear()
        out = nodes.new("ShaderNodeOutputMaterial")
        hold = nodes.new("ShaderNodeHoldout")
        self.cut_mat.node_tree.links.new(hold.outputs[0], out.inputs[0])

    def _link(self, obj, cut=False):
        obj.data.materials.append(self.cut_mat if cut else self.mat)
        if cut:
            obj.location.z = 0.01  # above the ink, nearer the camera
        self.scene.collection.objects.link(obj)

    def text(self, body, x, y, size, font="bold", max_width=None):
        """Centred text; shrunk to fit `max_width` metres if it's wider."""
        curve = bpy.data.curves.new("text", "FONT")
        curve.body = body
        curve.size = size
        curve.align_x = "CENTER"
        curve.align_y = "CENTER"
        path = FONTS.get(font)
        if path and os.path.exists(path):
            curve.font = bpy.data.fonts.load(path, check_existing=True)
        obj = bpy.data.objects.new("text", curve)
        obj.location = (x, y, 0)
        self._link(obj)
        if max_width:
            depsgraph = self.scene.view_layers[0].depsgraph
            depsgraph.update()
            width = obj.evaluated_get(depsgraph).dimensions.x
            if width > max_width:
                obj.scale = (max_width / width,) * 3

    def polys(self, outlines, cut=False):
        """Filled convex outlines; with `cut`, erased instead of inked."""
        mesh = bpy.data.meshes.new("shape")
        bm = bmesh.new()
        for points in outlines:
            bm.faces.new([bm.verts.new((px, py, 0)) for px, py in points])
        bm.to_mesh(mesh)
        bm.free()
        self._link(bpy.data.objects.new("shape", mesh), cut)

    def line(self, points, width, cut=False):
        """A thick polyline, with a square on each joint to fill the elbows."""
        quads = []
        for (ax, ay), (bx, by) in zip(points, points[1:]):
            dx, dy = bx - ax, by - ay
            length = math.hypot(dx, dy)
            nx, ny = -dy / length * width / 2, dx / length * width / 2
            quads.append([(ax + nx, ay + ny), (ax - nx, ay - ny), (bx - nx, by - ny), (bx + nx, by + ny)])
        for x, y in points[1:-1]:
            r = width / 2
            quads.append([(x - r, y - r), (x + r, y - r), (x + r, y + r), (x - r, y + r)])
        self.polys(quads, cut)

    def rect(self, w, h, cx=0.0, cy=0.0):
        self.polys([[(cx - w / 2, cy - h / 2), (cx + w / 2, cy - h / 2),
                     (cx + w / 2, cy + h / 2), (cx - w / 2, cy + h / 2)]])

    def border(self, w, h, t, cx=0.0, cy=0.0):
        self.rect(w, t, cx, cy + (h - t) / 2)
        self.rect(w, t, cx, cy - (h - t) / 2)
        self.rect(t, h, cx - (w - t) / 2, cy)
        self.rect(t, h, cx + (w - t) / 2, cy)

    def ring(self, r_out, r_in, cx=0.0, cy=0.0, segments=64):
        quads = []
        for i in range(segments):
            a, b = 2 * math.pi * i / segments, 2 * math.pi * (i + 1) / segments
            quads.append([(cx + r_in * math.cos(a), cy + r_in * math.sin(a)),
                          (cx + r_out * math.cos(a), cy + r_out * math.sin(a)),
                          (cx + r_out * math.cos(b), cy + r_out * math.sin(b)),
                          (cx + r_in * math.cos(b), cy + r_in * math.sin(b))])
        self.polys(quads)

    def arrow(self, cx, cy, w, h):
        """An up arrow: a triangular head on a shaft."""
        head = h * 0.45
        self.polys([[(cx - w / 2, cy + h / 2 - head), (cx + w / 2, cy + h / 2 - head), (cx, cy + h / 2)]])
        self.rect(w * 0.36, h - head + 0.002, cx, cy - head / 2)

    def glass(self, cx, cy, s):
        """A broken wine glass (the fragile symbol), `s` metres tall."""
        # A U-shaped bowl: steep sides, round bottom.
        bowl = [(cx + 0.27 * s * math.cos(t), cy + s * (0.5 - 0.48 * math.sin(t) ** 0.6))
                for t in (math.pi * i / 24 for i in range(25))]
        self.polys([bowl])
        self.rect(0.055 * s, 0.44 * s, cx, cy - 0.2 * s)
        self.rect(0.4 * s, 0.06 * s, cx, cy - 0.43 * s)
        crack = [(0.07, 0.53), (-0.03, 0.41), (0.08, 0.31), (-0.02, 0.19), (0.04, 0.1)]
        self.line([(cx + x * s, cy + y * s) for x, y in crack], 0.045 * s, cut=True)


def artwork(name, w_m, h_m, draw, px_per_m=900):
    """Render `draw(canvas)` to a coverage mask of w_m by h_m metres."""
    scene = bpy.data.scenes.new("STAMP-" + name)
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.cycles.use_denoising = False
    scene.render.film_transparent = True
    scene.render.resolution_x = int(w_m * px_per_m)
    scene.render.resolution_y = int(h_m * px_per_m)
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = max(w_m, h_m)
    cam.location = (0, 0, 5)
    scene.collection.objects.link(cam)
    scene.camera = cam
    draw(Canvas(scene))
    path = os.path.join(TMP, "art_" + name + ".png")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True, scene=scene.name)
    img = bpy.data.images.load(path)
    w, h = img.size
    px = np.empty(w * h * 4, dtype=np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    for obj in list(scene.collection.objects):
        bpy.data.objects.remove(obj)
    bpy.data.scenes.remove(scene)
    return px.reshape(h, w, 4)[:, :, 3].astype(np.float64)


def ink_stamp(mask, seed, ink=(0.07, 0.065, 0.06), density=0.88):
    """Turn a clean mask into a hand stamp: blotchy ink, ragged edges and
    dropouts where the stamp didn't touch. Transparent elsewhere."""
    rng = np.random.default_rng(seed)
    h, w = mask.shape
    grit = fbm(w, h, w / 6, h / 6, rng, octaves=2)
    edges = np.clip((mask - 0.5 + (grit - 0.5) * 0.7) * 5 + 0.5, 0, 1)
    pressure = fbm(w, h, 3, 3, rng)
    pressure = np.clip(0.55 + pressure * 0.7, 0, 1)
    specks = fbm(w, h, w / 3, h / 3, rng, octaves=1) > 0.22
    alpha = edges * pressure * specks * density
    return _rgba(np.ones((h, w, 3)) * np.asarray(ink), alpha)


def paint_stencil(mask, seed, paint=(0.93, 0.92, 0.88)):
    """Sprayed paint through a stencil, worn and chipped."""
    rng = np.random.default_rng(seed)
    h, w = mask.shape
    grit = fbm(w, h, w / 8, h / 8, rng, octaves=2)
    edges = np.clip((mask - 0.5 + (grit - 0.5) * 0.4) * 6 + 0.5, 0, 1)
    chips = fbm(w, h, w / 20, h / 20, rng) > 0.18
    return _rgba(np.ones((h, w, 3)) * np.asarray(paint), edges * chips * 0.95)


def printed_label(mask, seed, paper=(0.95, 0.94, 0.90), ink=(0.05, 0.05, 0.06)):
    """A printed paper label: crisp `ink` on `paper`."""
    rng = np.random.default_rng(seed)
    h, w = mask.shape
    sheet = np.ones((h, w, 3)) * np.asarray(paper)
    sheet *= (0.97 + 0.04 * fbm(w, h, 20, 20, rng, octaves=2))[:, :, None]
    return _rgba(_mix(sheet, ink, np.clip(mask, 0, 1)))


def to_image(name, rgba, data=False):
    """Save an RGBA array as a PNG and load it as a Blender image. `data`
    marks it as non-colour data, e.g. a normal map."""
    h, w, _ = rgba.shape
    img = bpy.data.images.new(name, w, h, alpha=True, is_data=data)
    img.pixels.foreach_set(rgba.astype(np.float32).ravel())
    img.filepath_raw = os.path.join(TMP, name + ".png")
    img.file_format = "PNG"
    img.save()
    return img
