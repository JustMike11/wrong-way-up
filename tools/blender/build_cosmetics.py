"""Cosmetics: swimwear, costumes, hats, glasses, armbands; the prize you find them in and the
changing hut. All built in body space (build_climber.py: feet at the origin, facing Godot -Z,
which is Blender +Y), so the game just adds them to the climber. Armbands are in limb space
(along Blender -Y from the shoulder).

    python3.11 tools/blender/build_cosmetics.py -- [--preview DIR] [names...]
    python3.11 tools/blender/preview_climber.py -- DIR banana_suit,crown,heart_shades,armbands

MAT-tint_* materials are recoloured per player in the game (MAT-tint_vest a darker shade).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402  (imports bpy first)
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402
import build_climber as bc  # noqa: E402
from build_park import ellipsoid, sector  # noqa: E402

TINT = bc.TINT
HEAD_C = (0.0, 0.0, 1.67)          # head centre and radii (build_climber.head)
HEAD_R = (0.155, 0.15, 0.165)


def m(name, colour, rough=0.5, metal=0.0):
    return kit.material("MAT-" + name, colour, roughness=rough, metallic=metal)


def tint(name, rough=0.5):
    return kit.material("MAT-tint_" + name, TINT, roughness=rough)


# --- Outfit extras -----------------------------------------------------------------
# The clothes themselves are skinned layers of the body (build_climber.py outfits()), so they
# bend with it. These are the rigid bits that stick out, riding on the torso.

def bikini():
    """Bikini straps and a little bow (the bikini itself is a body layer)."""
    t = tint("swim", 0.3)
    for x in (-0.085, 0.085):
        kit.tube([(x, 0.135, 1.3), (x * 1.3, 0.06, 1.425), (x * 1.4, -0.05, 1.39)], 0.008, t, sides=6)
    for s in (-1, 1):
        ellipsoid((0.018 * s, 0.158, 1.235), (0.016, 0.008, 0.012), t, segments=10, rows=5)
    return kit.finish("bikini")


def banana_suit():
    """The peel, hanging off your shoulders in flaps (the suit is a body layer; the fruit on your
    head is banana_top)."""
    yellow = m("banana", (1.0, 0.84, 0.12), 0.55)
    brown = m("banana_spot", (0.4, 0.25, 0.08), 0.7)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        d = Vector((math.cos(a), math.sin(a) * 0.8, 0))
        pts = [Vector((0, 0, 1.48)) + d * 0.1, Vector((0, 0, 1.43)) + d * 0.25, Vector((0, 0, 1.24)) + d * 0.3,
               Vector((0, 0, 1.08)) + d * 0.28]
        kit.tube([tuple(p) for p in pts], 0.055, yellow, sides=10)
        ellipsoid(tuple(pts[-1] + Vector((0, 0, -0.02))), (0.05, 0.05, 0.045), brown, segments=10, rows=5)
    return kit.finish("banana_suit")


def banana_top():
    """The banana itself, sticking up out of the peel, round your face. Brown tip."""
    cream = m("banana_flesh", (0.98, 0.93, 0.7), 0.6)
    brown = m("banana_spot", (0.4, 0.25, 0.08), 0.7)
    prof = [(0.0, 0.0), (0.175, 0.0), (0.18, 0.08), (0.165, 0.2), (0.11, 0.32), (0.05, 0.4), (0.0, 0.42)]
    top = kit.lathe(prof, cream, segments=28, smooth=60)
    top.location = (0, -0.01, 1.5)
    top.rotation_euler = (math.radians(-6), 0, 0)
    top.scale = (1.0, 1.0, 1.25)
    kit.boolean(top, kit.as_cutter(ellipsoid((0, 0.17, 1.64), (0.125, 0.15, 0.125), cream)))   # your face
    kit.cylinder(0.025, 0.06, (0, -0.07, 2.04), brown, segments=12)
    return kit.finish("banana_top")


def shark_suit():
    """The shark's dorsal fin and tail (the suit is a body layer; the head is shark_hood)."""
    grey = m("shark", (0.42, 0.5, 0.6), 0.5)
    fin = ellipsoid((0, -0.21, 1.3), (0.025, 0.12, 0.14), grey, segments=16, rows=8)
    fin.rotation_euler = (math.radians(-35), 0, 0)
    ellipsoid((0, -0.25, 0.88), (0.03, 0.14, 0.05), grey, segments=16, rows=8)
    for s in (-1, 1):
        lobe = ellipsoid((0, -0.36, 0.88 + 0.08 * s), (0.025, 0.05, 0.11), grey, segments=12, rows=6)
        lobe.rotation_euler = (math.radians(30 * s), 0, 0)
    return kit.finish("shark_suit")


def shark_hood():
    """The shark's head on yours: you look out of its open mouth, past its teeth."""
    grey = m("shark", (0.42, 0.5, 0.6), 0.5)
    white = m("white", (0.95, 0.95, 0.93), 0.6)
    black = m("eye_pupil", (0.03, 0.03, 0.04), 0.1)
    hood = ellipsoid((0, 0.04, 1.73), (0.205, 0.27, 0.2), grey, segments=32, rows=16)
    cut = ellipsoid((0, 0.2, 1.64), (0.15, 0.18, 0.13), grey)
    kit.boolean(hood, kit.as_cutter(cut))
    for k in range(11):   # teeth round the top of the mouth
        a = math.pi * (k / 10)
        p = Vector((0.145 * math.cos(a), 0.22 + 0.04 * math.sin(a), 1.72))
        tooth = kit.lathe([(0.0, 0.0), (0.016, 0.0), (0.0, 0.045)], white, segments=8, smooth=0)
        tooth.location = tuple(p)
        tooth.rotation_euler = (math.pi, 0, 0)
    for x in (-0.19, 0.19):
        ellipsoid((x, 0.16, 1.8), (0.012, 0.025, 0.025), black, segments=10, rows=5)
    return kit.finish("shark_hood")


def flamingo_float():
    """An inflatable flamingo ring round your waist (the board shorts are a body layer)."""
    pink = m("flamingo", (1.0, 0.45, 0.65), 0.35)
    black = m("eye_pupil", (0.03, 0.03, 0.04), 0.1)
    beak = m("beak_tip", (0.15, 0.12, 0.12), 0.5)
    ring = kit.torus(0.3, 0.085, (0, 0, 0.98), pink, segments=40)
    ring.scale = (1.0, 0.95, 1.0)
    neck = [(0, 0.3, 0.98), (0, 0.38, 1.12), (0, 0.36, 1.3), (0, 0.42, 1.42), (0, 0.5, 1.42)]
    kit.tube(neck, 0.05, pink, sides=14)
    ellipsoid((0, 0.5, 1.43), (0.06, 0.075, 0.06), pink, segments=16, rows=8)
    kit.tube([(0, 0.55, 1.43), (0, 0.63, 1.4), (0, 0.66, 1.36)], 0.022, beak, sides=8)
    for x in (-0.05, 0.05):
        ellipsoid((x, 0.52, 1.45), (0.01, 0.012, 0.014), black, segments=8, rows=4)
    return kit.finish("flamingo_float")


# --- Hats ------------------------------------------------------------------------

def swim_cap():
    cap = tint("cap", 0.3)
    prof = [(math.sin(math.pi / 2 * i / 12), math.cos(math.pi / 2 * i / 12)) for i in range(13)]
    prof = [(0.0, 1.0)] + prof[1:] + [(0.0, 0.0)]
    c = kit.lathe([(r, z) for r, z in prof[::-1]], cap, segments=32, smooth=60)
    c.scale = (0.163, 0.158, 0.15)
    c.location = (0, -0.006, 1.69)
    return kit.finish("swim_cap")


def bucket_hat():
    khaki = m("khaki", (0.78, 0.7, 0.5), 0.85)
    band = tint("cap", 0.6)
    kit.lathe([(0.0, 0.0), (0.27, 0.0), (0.265, 0.012), (0.17, 0.05), (0.15, 0.14), (0.13, 0.16), (0.0, 0.165)],
              khaki, segments=36, smooth=50).location = (0, 0, 1.73)
    kit.lathe([(0.0, 0.0), (0.168, 0.0), (0.162, 0.035), (0.0, 0.035)], band, segments=36, smooth=50).location = (0, 0, 1.79)
    return kit.finish("bucket_hat")


def propeller_beanie():
    """Rainbow beanie. The propeller is its own node so the game can spin it."""
    colours = [(0.95, 0.2, 0.2), (1.0, 0.6, 0.1), (1.0, 0.9, 0.15), (0.2, 0.75, 0.3), (0.2, 0.45, 0.95), (0.6, 0.3, 0.85)]
    for k, col in enumerate(colours):
        g = sector(1.0, k * math.tau / 6, (k + 1) * math.tau / 6, m("rainbow%d" % k, col, 0.6), rows=16, cols=6)
        g.scale = (0.165, 0.16, 0.16)
        g.location = (0, -0.005, 1.69)
    kit.cylinder(0.012, 0.06, (0, -0.005, 1.87), m("steel", (0.6, 0.62, 0.64), 0.35, 0.8), segments=12)
    hat = kit.finish("propeller_beanie")
    red = m("rainbow0", colours[0], 0.6)
    for s in (-1, 1):
        blade = ellipsoid((0.09 * s, 0, 0), (0.09, 0.025, 0.006), red, segments=16, rows=6)
        blade.rotation_euler = (0, math.radians(12 * s), 0)
    ellipsoid((0, 0, 0), (0.018, 0.018, 0.014), m("rainbow2", colours[2], 0.6), segments=12, rows=6)
    prop = kit.finish("propeller", origin=(0, 0, 0))
    prop.location = (0, -0.005, 1.905)
    return [hat, prop]


def crown():
    gold = m("gold", (1.0, 0.78, 0.2), 0.25, 0.9)
    red = m("ruby", (0.85, 0.05, 0.15), 0.1)
    blue = m("sapphire", (0.1, 0.25, 0.9), 0.1)
    kit.lathe([(0.0, 0.0), (0.158, 0.0), (0.162, 0.06), (0.0, 0.06)], gold, segments=40, smooth=50).location = (0, 0, 1.77)
    for k in range(8):
        a = k * math.tau / 8
        spike = kit.lathe([(0.0, 0.0), (0.035, 0.0), (0.0, 0.09)], gold, segments=10, smooth=40)
        spike.location = (0.158 * math.cos(a), 0.158 * math.sin(a), 1.82)
        ellipsoid((0.165 * math.cos(a), 0.165 * math.sin(a), 1.8), (0.016, 0.016, 0.016), red if k % 2 else blue,
                  segments=10, rows=5)
    return kit.finish("crown")


def traffic_cone():
    """Someone put a traffic cone on your head."""
    orange = m("cone", (1.0, 0.4, 0.05), 0.5)
    white = m("white", (0.95, 0.95, 0.93), 0.6)
    kit.box((0.36, 0.36, 0.035), (0, 0, 1.79), orange, bevel=0.01)
    prof = [(0.0, 0.0), (0.15, 0.0), (0.03, 0.45), (0.0, 0.45)]
    kit.lathe(prof, orange, segments=32, smooth=30).location = (0, 0, 1.8)
    for z0 in (0.12, 0.27):
        r0, r1 = 0.15 - 0.12 * z0 / 0.45, 0.15 - 0.12 * (z0 + 0.07) / 0.45
        kit.lathe([(0.0, z0), (r0 + 0.003, z0), (r1 + 0.003, z0 + 0.07), (0.0, z0 + 0.07)], white, segments=32,
                  smooth=30).location = (0, 0, 1.8)
    return kit.finish("traffic_cone")


def viking_helmet():
    """A viking helmet with pool-noodle horns."""
    steel = m("steel", (0.6, 0.62, 0.64), 0.35, 0.8)
    noodle = m("noodle", (0.2, 0.9, 0.4), 0.7)
    prof = [(math.sin(math.pi / 2 * i / 12), math.cos(math.pi / 2 * i / 12)) for i in range(13)]
    prof = [(0.0, 1.0)] + prof[1:] + [(0.0, 0.0)]
    h = kit.lathe([(r, z) for r, z in prof[::-1]], steel, segments=32, smooth=60)
    h.scale = (0.172, 0.167, 0.17)
    h.location = (0, -0.006, 1.68)
    kit.torus(0.168, 0.016, (0, -0.006, 1.69), steel, segments=40)
    for s in (-1, 1):
        kit.tube([(0.15 * s, 0, 1.78), (0.28 * s, 0, 1.84), (0.36 * s, 0, 1.98), (0.34 * s, 0.02, 2.12)], 0.035,
                 noodle, sides=10)
    return kit.finish("viking_helmet")


def rubber_chicken():
    """A rubber chicken lying on your head, its neck flopping down over your face, legs up."""
    yellow = m("chicken", (1.0, 0.85, 0.2), 0.45)
    red = m("comb", (0.9, 0.1, 0.1), 0.5)
    orange = m("cone", (1.0, 0.4, 0.05), 0.5)
    black = m("eye_pupil", (0.03, 0.03, 0.04), 0.1)
    kit.fuse([ellipsoid((0.0, -0.03, 1.87), (0.1, 0.19, 0.085), yellow),
              ellipsoid((0.0, -0.17, 1.9), (0.07, 0.07, 0.06), yellow)], yellow, voxel=0.006, smoothing=6, keep=0.5)
    neck = [(0.0, 0.12, 1.88), (0.02, 0.2, 1.84), (0.04, 0.215, 1.76), (0.05, 0.2, 1.68)]
    kit.tube(neck, 0.028, yellow, sides=10)
    ellipsoid((0.055, 0.205, 1.64), (0.04, 0.045, 0.05), yellow, segments=14, rows=7)
    kit.tube([(0.055, 0.245, 1.63), (0.06, 0.28, 1.61)], 0.014, orange, sides=6)
    ellipsoid((0.055, 0.195, 1.695), (0.01, 0.03, 0.025), red, segments=8, rows=4)
    for x in (0.03, 0.08):
        kit.tube([(x - 0.01, 0.235, 1.65), (x + 0.01, 0.235, 1.65)], 0.004, black, sides=4)   # eyes: x x
    for s in (-1, 1):   # legs in the air
        kit.tube([(0.04 * s, -0.12, 1.92), (0.06 * s, -0.16, 2.04)], 0.012, orange, sides=6)
        for d in (-1, 0, 1):
            kit.tube([(0.06 * s, -0.16, 2.04), (0.06 * s + 0.02 * d, -0.19, 2.07)], 0.006, orange, sides=4)
    return kit.finish("rubber_chicken")


# --- Hair -------------------------------------------------------------------------
# On the head (build_climber.head: centre HEAD_C, radii HEAD_R). One colour (MAT-hair, picked
# in the wardrobe). Styles with hair hanging down build it as a separate hair_<id>_hang node:
# under a hat the game hides the top and keeps what hangs.

def hair_mat():
    return m("hair", (0.23, 0.15, 0.09), 0.75)


def _hairline(c):
    """Is this point (on or near the head) where hair grows?"""
    if c.z > 1.77:
        return True
    if c.y > 0.07:
        return False                      # the face
    if abs(c.x) > 0.12 and c.y > -0.06:
        return c.z > 1.71                 # above the ears
    return c.z > 1.57                     # the back of the head


def _scalp(mat, lift, keep=_hairline, extra=()):
    """The head a little bigger, only where hair grows (plus `extra` blobs fused in)."""
    shell = ellipsoid(HEAD_C, tuple(r + lift for r in HEAD_R), mat, segments=40, rows=20)
    parts = [shell] + list(extra)
    obj = kit.fuse(parts, mat, voxel=0.006, smoothing=6, keep=0.12) if extra else shell
    import bmesh
    obj.data.update()
    bm = bmesh.new()
    if extra:
        bm.from_mesh(obj.data)
        mw = obj.matrix_world
    else:
        import bpy
        dg = bpy.context.evaluated_depsgraph_get()
        mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
        mesh.transform(obj.matrix_world)
        bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
        obj.location = (0, 0, 0)
        obj.scale = (1, 1, 1)
        mw = None
    gone = [f for f in bm.faces if not keep((mw @ f.calc_center_median()) if mw else f.calc_center_median())]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def _on_head(u, v, lift=0.0):
    """A point on the head at longitude u (0 = front), latitude v (0 = equator, pi/2 = top)."""
    return Vector((HEAD_C[0] + (HEAD_R[0] + lift) * math.cos(v) * math.sin(u),
                   HEAD_C[1] + (HEAD_R[1] + lift) * math.cos(v) * math.cos(u),
                   HEAD_C[2] + (HEAD_R[2] + lift) * math.sin(v)))


def _strand(top, bottom, r0, r1, mat, bead=0.0):
    """A hanging strand (braid, loc, tail) from `top` to `bottom`, tapering; `bead`: bumpy like a
    braid."""
    top, bottom = Vector(top), Vector(bottom)
    n = max(3, int((bottom - top).length / 0.022))
    for i in range(n + 1):
        t = i / n
        r = r0 + (r1 - r0) * t
        p = top.lerp(bottom, t) + Vector((0, -0.03 * math.sin(t * math.pi), 0))
        ellipsoid(tuple(p), (r, r, r * (1.0 + bead)), mat, segments=8, rows=4)


def _out(name, hang_builder=None):
    top = kit.finish("hair_" + name)
    if hang_builder is None:
        return top
    hang_builder()
    return [top, kit.finish("hair_" + name + "_hang")]


def hair_buzz():
    _scalp(hair_mat(), 0.004)
    return _out("buzz")


def hair_curly():
    mat = hair_mat()
    curls = []
    for k in range(70):   # curls scattered over where hair grows
        u = k * 2.399963
        v = math.asin(1 - (k + 0.5) / 70)
        p = _on_head(u, v, 0.012)
        if _hairline(p) and v > -0.2:
            curls.append(ellipsoid(tuple(p), (0.03, 0.03, 0.028), mat, segments=10, rows=5))
    _scalp(mat, 0.012, extra=curls)
    return _out("curly")


def hair_afro():
    mat = hair_mat()
    blobs = [ellipsoid((0, -0.025, 1.75), (0.235, 0.225, 0.215), mat, segments=32, rows=16)]
    for k in range(40):
        u = k * 2.399963
        v = math.asin(1 - (k + 0.5) / 40)
        d = Vector((math.cos(v) * math.sin(u), math.cos(v) * math.cos(u), math.sin(v)))
        blobs.append(ellipsoid(tuple(Vector((0, -0.025, 1.75)) + Vector((d.x * 0.22, d.y * 0.21, d.z * 0.2))),
                               (0.05, 0.05, 0.05), mat, segments=10, rows=5))
    _scalp(mat, 0.0, keep=lambda c: not (c.y > 0.05 and c.z < 1.775) and c.z > 1.56, extra=blobs)
    return _out("afro")


def hair_puffs():
    mat = hair_mat()
    puffs = []
    for s in (-1, 1):
        for k in range(14):
            u = k * 2.399963
            v = math.asin(1 - (k + 0.5) / 14)
            d = Vector((math.cos(v) * math.sin(u), math.cos(v) * math.cos(u), math.sin(v)))
            puffs.append(ellipsoid(tuple(Vector((0.14 * s, -0.03, 1.83)) + d * 0.075), (0.035, 0.035, 0.035), mat,
                                   segments=10, rows=5))
        puffs.append(ellipsoid((0.14 * s, -0.03, 1.83), (0.085, 0.085, 0.08), mat, segments=16, rows=8))
    _scalp(mat, 0.006, extra=puffs)
    return _out("puffs")


def hair_braids():
    mat = hair_mat()
    rows = [kit.tube([tuple(_on_head(x * 0.0, v, 0.008) + Vector((x, 0, 0))) for v in
                      (0.6, 0.9, 1.2, 1.5)] + [tuple(_on_head(math.pi, v, 0.008) + Vector((x, 0, 0))) for v in (1.2, 0.8, 0.3)],
                     0.012, mat, sides=8) for x in (-0.09, -0.06, -0.03, 0.0, 0.03, 0.06, 0.09)]
    _scalp(mat, 0.005, extra=rows)

    def hang():
        for k in range(12):
            u = math.pi * (0.45 + 1.1 * k / 11)
            top = _on_head(u, 0.15, 0.01)
            bottom = top + Vector((math.sin(u) * 0.06, math.cos(u) * 0.05 - 0.02, -0.33))
            _strand(top, bottom, 0.016, 0.012, mat, bead=0.35)
    return _out("braids", hang)


def hair_locs():
    mat = hair_mat()
    roots = [ellipsoid(tuple(_on_head(k * 2.399963, math.asin(1 - (k + 0.5) / 30), 0.01)), (0.026, 0.026, 0.024),
                       mat, segments=10, rows=5) for k in range(30)
             if _hairline(_on_head(k * 2.399963, math.asin(1 - (k + 0.5) / 30), 0.01))]
    _scalp(mat, 0.008, extra=roots)

    def hang():
        for k in range(10):
            u = math.pi * (0.4 + 1.2 * k / 9)
            top = _on_head(u, 0.25, 0.015)
            bottom = top + Vector((math.sin(u) * 0.08, math.cos(u) * 0.06 - 0.03, -0.26))
            _strand(top, bottom, 0.026, 0.02, mat)
    return _out("locs", hang)


def hair_bun():
    mat = hair_mat()
    bun = [ellipsoid((0, -0.075, 1.86), (0.075, 0.07, 0.065), mat, segments=20, rows=10)]
    _scalp(mat, 0.008, extra=bun)
    kit.torus(0.06, 0.012, (0, -0.07, 1.83), m("scrunchie", (0.95, 0.3, 0.55), 0.6), segments=24)
    return _out("bun")


def hair_ponytail():
    mat = hair_mat()
    _scalp(mat, 0.008)

    def hang():
        kit.torus(0.03, 0.01, (0, -0.16, 1.74), m("scrunchie", (0.95, 0.3, 0.55), 0.6), segments=20) \
            .rotation_euler = (math.pi / 2, 0, 0)
        blobs = []
        for i in range(10):
            t = i / 9
            blobs.append(ellipsoid((0, -0.17 - 0.06 * math.sin(t * 2.5), 1.73 - 0.28 * t),
                                   (0.045 - 0.025 * t, 0.04 - 0.02 * t, 0.05), mat, segments=12, rows=6))
        kit.fuse(blobs, mat, voxel=0.006, smoothing=6, keep=0.2)
    return _out("ponytail", hang)


def _bob_keep(c):
    return c.z > 1.77 or (c.y < 0.09 and c.z > 1.555)


def hair_bob():
    _scalp(hair_mat(), 0.022, keep=_bob_keep)
    return _out("bob")


def hair_long():
    mat = hair_mat()
    _scalp(mat, 0.02, keep=_bob_keep)

    def hang():
        blobs = []
        for xi in range(5):
            x = -0.11 + xi * 0.055
            for i in range(8):
                t = i / 7
                blobs.append(ellipsoid((x * (1.0 + 0.2 * t), -0.1 - 0.04 * t, 1.6 - 0.32 * t), (0.04, 0.035, 0.05),
                                       mat, segments=10, rows=5))
        kit.fuse(blobs, mat, voxel=0.006, smoothing=6, keep=0.2)
    return _out("long", hang)


def hair_mohawk():
    mat = hair_mat()
    _scalp(mat, 0.003, keep=lambda c: _hairline(c) and abs(c.x) < 0.03 or (_hairline(c) and c.z < 1.0))
    for k in range(9):
        v = 0.55 + (math.pi - 1.1) * k / 8      # front, over the top, to the back
        u = 0.0 if v < math.pi / 2 else math.pi
        vv = v if v < math.pi / 2 else math.pi - v
        base = _on_head(u, vv, 0.0)
        normal = (base - Vector(HEAD_C)).normalized()
        spike = kit.lathe([(0.0, 0.0), (0.03, 0.0), (0.0, 0.11)], mat, segments=10, smooth=40)
        spike.scale = (0.5, 1.0, 1.0)
        spike.rotation_euler = Vector((0, 0, 1)).rotation_difference(normal).to_euler()
        spike.location = tuple(base)
    return _out("mohawk")


def hair_pigtails():
    mat = hair_mat()
    _scalp(mat, 0.008)

    def hang():
        for s in (-1, 1):
            blobs = []
            for i in range(8):
                t = i / 7
                blobs.append(ellipsoid((s * (0.16 + 0.09 * t), -0.04, 1.72 - 0.2 * t), (0.04 - 0.015 * t, 0.04, 0.045),
                                       mat, segments=10, rows=5))
            kit.fuse(blobs, mat, voxel=0.006, smoothing=6, keep=0.2)
            kit.torus(0.028, 0.009, (s * 0.165, -0.04, 1.71), m("scrunchie", (0.95, 0.3, 0.55), 0.6), segments=16) \
                .rotation_euler = (0, math.pi / 2, 0)
    return _out("pigtails", hang)


# --- Faces ------------------------------------------------------------------------

def goggles():
    lens = m("goggle_lens", (0.05, 0.25, 0.4), 0.08, 0.4)
    strap = m("goggle_strap", (0.1, 0.1, 0.12), 0.5)
    for x in (-0.052, 0.052):
        ellipsoid((x, 0.15, 1.69), (0.045, 0.02, 0.035), lens, segments=16, rows=8)
    kit.torus(0.16, 0.009, (0, -0.003, 1.69), strap, segments=44)
    return kit.finish("goggles")


def heart_shades():
    pink = m("heart_lens", (1.0, 0.15, 0.45), 0.1, 0.2)
    frame = m("goggle_strap", (0.1, 0.1, 0.12), 0.5)
    for x in (-0.06, 0.06):
        for dx in (-0.018, 0.018):
            ellipsoid((x + dx, 0.165, 1.705), (0.026, 0.01, 0.024), pink, segments=12, rows=6)
        tip = kit.lathe([(0.0, 0.0), (0.04, 0.0), (0.0, 0.045)], pink, segments=4, smooth=0)
        tip.scale = (1.0, 0.25, 1.0)
        tip.location = (x, 0.165, 1.703)
        tip.rotation_euler = (math.pi, 0, math.radians(45))
    kit.tube([(-0.025, 0.168, 1.705), (0.025, 0.168, 1.705)], 0.006, frame, sides=6)
    for s in (-1, 1):
        kit.tube([(0.1 * s, 0.16, 1.705), (0.155 * s, 0.06, 1.7), (0.158 * s, -0.02, 1.68)], 0.006, frame, sides=6)
    return kit.finish("heart_shades")


def googly_goggles():
    """Big googly eyes on a strap. The pupils are their own nodes: the game rattles them."""
    white = m("eye_white", (0.97, 0.97, 0.95), 0.25)
    black = m("eye_pupil", (0.03, 0.03, 0.04), 0.1)
    strap = m("goggle_strap", (0.1, 0.1, 0.12), 0.5)
    for x in (-0.062, 0.062):
        ellipsoid((x, 0.165, 1.7), (0.058, 0.022, 0.058), white, segments=24, rows=12)
    kit.torus(0.16, 0.009, (0, -0.003, 1.69), strap, segments=44)
    out = [kit.finish("googly_goggles")]
    for side, x in (("l", -0.062), ("r", 0.062)):
        ellipsoid((0, 0, 0), (0.026, 0.008, 0.026), black, segments=14, rows=7)
        p = kit.finish("googly_pupil_" + side)
        p.location = (x, 0.188, 1.69)
        out.append(p)
    return out


def disguise_glasses():
    """Round glasses, a big pink nose, bushy eyebrows and a moustache. Nobody will know."""
    frame = m("goggle_strap", (0.1, 0.1, 0.12), 0.5)
    pink = m("fake_nose", (1.0, 0.62, 0.6), 0.5)
    hair = m("moustache", (0.18, 0.1, 0.05), 0.9)
    lens = kit.glass("disguise_lens", (0.8, 0.9, 1.0), alpha=0.25)
    for x in (-0.055, 0.055):
        kit.torus(0.04, 0.006, (x, 0.165, 1.69), frame, segments=24).rotation_euler = (math.pi / 2, 0, 0)
        ellipsoid((x, 0.166, 1.69), (0.037, 0.003, 0.037), lens, segments=16, rows=8)
        kit.fuse([ellipsoid((x + dx, 0.16, 1.745 + 0.004 * k), (0.022, 0.015, 0.014), hair, segments=8, rows=4)
                  for k, dx in enumerate((-0.025, 0.0, 0.025))], hair, voxel=0.004, smoothing=4, keep=0.5)
    kit.tube([(-0.015, 0.168, 1.69), (0.015, 0.168, 1.69)], 0.005, frame, sides=6)
    for s in (-1, 1):
        kit.tube([(0.095 * s, 0.165, 1.69), (0.155 * s, 0.06, 1.69), (0.158 * s, -0.02, 1.67)], 0.005, frame, sides=6)
    ellipsoid((0, 0.19, 1.64), (0.035, 0.045, 0.04), pink, segments=16, rows=8)
    blobs = [ellipsoid((x, 0.17, 1.605 - abs(x) * 0.25), (0.035, 0.022, 0.02), hair, segments=10, rows=5)
             for x in (-0.06, -0.03, 0.0, 0.03, 0.06)]
    kit.fuse(blobs, hair, voxel=0.004, smoothing=5, keep=0.5)
    return kit.finish("disguise_glasses")


def snorkel_mask():
    rim = m("mask_rim", (0.1, 0.55, 0.85), 0.4)
    tube = m("snorkel", (1.0, 0.45, 0.05), 0.4)
    glass = kit.glass("mask_glass", (0.75, 0.9, 1.0), alpha=0.3)
    ellipsoid((0, 0.16, 1.67), (0.11, 0.035, 0.075), glass, segments=24, rows=12)
    kit.torus(0.105, 0.014, (0, 0.165, 1.67), rim, segments=36).rotation_euler = (math.pi / 2, 0, 0)
    kit.torus(0.16, 0.012, (0, -0.003, 1.68), rim, segments=44)
    kit.tube([(0.14, 0.08, 1.6), (0.17, 0.06, 1.75), (0.17, 0.04, 1.95)], 0.017, tube, sides=10)
    kit.cylinder(0.026, 0.05, (0.17, 0.04, 1.97), rim, segments=12)
    return kit.finish("snorkel_mask")


# --- Armbands (limb space: along Blender -Y from the shoulder) --------------------

def _band(name, r_in, fat, at, mat, extra=None):
    prof = [(r_in, -fat), (r_in + fat * 0.9, -fat * 0.9), (r_in + fat * 1.2, 0.0), (r_in + fat * 0.9, fat * 0.9),
            (r_in, fat)]
    b = kit.lathe(prof, mat, segments=28, smooth=60)
    b.rotation_euler = (math.pi / 2, 0, 0)
    b.location = (0, -at, 0)
    ellipsoid((r_in + fat * 1.15, -at, 0.0), (0.012, 0.012, 0.012), m("white", (0.95, 0.95, 0.93), 0.6),
              segments=8, rows=4)   # valve
    if extra:
        extra(r_in, fat, at)
    return kit.finish(name)


def armbands():
    return _band("armbands", 0.088, 0.03, 0.14, m("armband", (1.0, 0.45, 0.05), 0.35))


def giant_armbands():
    """Comically huge. You can barely put your arms down."""
    return _band("giant_armbands", 0.088, 0.1, 0.15, m("armband", (1.0, 0.45, 0.05), 0.35))


def duck_armbands():
    yellow = m("chicken", (1.0, 0.85, 0.2), 0.45)
    orange = m("cone", (1.0, 0.4, 0.05), 0.5)
    black = m("eye_pupil", (0.03, 0.03, 0.04), 0.1)

    def duck(r_in, fat, at):
        top = r_in + fat
        ellipsoid((top + 0.025, -at, 0.0), (0.035, 0.035, 0.032), yellow, segments=14, rows=7)
        kit.tube([(top + 0.05, -at, 0.0), (top + 0.075, -at, 0.0)], 0.012, orange, sides=6)
        for z in (-0.016, 0.016):
            ellipsoid((top + 0.045, -at - 0.01, z), (0.005, 0.005, 0.005), black, segments=6, rows=3)
    return _band("duck_armbands", 0.088, 0.034, 0.14, yellow, duck)


# --- Finding and changing ---------------------------------------------------------

def prize():
    """A floating present: you'll be wearing whatever's in it. Stripy paper, bow on top.
    Centred on the origin."""
    paper = m("prize_paper", (0.3, 0.75, 1.0), 0.5)
    stripe = m("prize_stripe", (1.0, 0.95, 0.4), 0.5)
    ribbon = m("ribbon", (1.0, 0.2, 0.45), 0.35)
    kit.box((0.5, 0.5, 0.42), (0, 0, 0), paper, bevel=0.02)
    for k in range(-2, 3):
        kit.box((0.505, 0.06, 0.425), (0, k * 0.1, 0), stripe, bevel=0.005)
    kit.box((0.51, 0.08, 0.43), (0, 0, 0), ribbon, bevel=0.005)
    kit.box((0.08, 0.51, 0.43), (0, 0, 0), ribbon, bevel=0.005)
    for s in (-1, 1):
        loop = kit.torus(0.07, 0.022, (0.07 * s, 0, 0.27), ribbon, segments=20)
        loop.rotation_euler = (math.pi / 2, math.radians(25 * s), 0)
    return kit.finish("prize")


def changing_hut():
    """A striped beach changing hut, open at the front, a mirror inside. Floor at the origin,
    open side facing Blender +Y (Godot -Z)."""
    wood = m("hut_white", (0.95, 0.95, 0.92), 0.7)
    stripe = m("hut_stripe", (0.2, 0.55, 0.95), 0.6)
    roof = m("hut_roof", (0.95, 0.3, 0.25), 0.6)
    mirror = m("mirror", (0.9, 0.95, 1.0), 0.02, 1.0)
    W, D, H = 2.4, 2.0, 2.4
    kit.box((W, D, 0.12), (0, 0, 0.06), wood, bevel=0.01)
    for k in range(8):   # striped back and side walls
        mat = stripe if k % 2 else wood
        x = -W / 2 + W * (k + 0.5) / 8
        kit.box((W / 8, 0.08, H), (x, -D / 2, H / 2), mat, bevel=0.0)
    for s in (-1, 1):
        for k in range(7):
            mat = stripe if k % 2 else wood
            y = -D / 2 + D * (k + 0.5) / 7
            kit.box((0.08, D / 7, H), (s * W / 2, y, H / 2), mat, bevel=0.0)
    kit.box((W + 0.4, D + 0.4, 0.1), (0, 0, H + 0.05), roof, bevel=0.02)
    peak = kit.lathe([(0.0, 0.0), (1.0, 0.0), (0.0, 0.6)], roof, segments=4, smooth=0)
    peak.scale = (W * 0.75, D * 0.75, 1.0)
    peak.rotation_euler = (0, 0, math.radians(45))
    peak.location = (0, 0, H + 0.1)
    kit.box((0.9, 0.03, 1.6), (0, -D / 2 + 0.06, 1.2), mirror, bevel=0.0)
    kit.box((1.0, 0.05, 1.7), (0, -D / 2 + 0.05, 1.2), m("hut_frame", (0.6, 0.4, 0.2), 0.7), bevel=0.01)
    return kit.finish("changing_hut")


# --- Preview: a whole climber in a look ------------------------------------------

LIMBS = {   # outfit -> (sleeves, legs): vest / bare / colour-sleeve, band / bare
    "rash_vest": ("vest", "band"), "board_shorts": ("bare", "band"), "budgie_smugglers": ("bare", "bare"),
    "bikini": ("bare", "bare"), "stripy_swimsuit": ("bare", "band"), "banana_suit": ("vest", "bare"),
    "shark_suit": ("vest", "bare"), "flamingo_float": ("bare", "band"),
}
HOODS = {"banana_suit": "banana_top", "shark_suit": "shark_hood"}


def dressed(look):
    """Build a standing climber wearing look = [outfit, hat, face, arms] (names, "-" = none)."""
    look = list(look) + ["-"] * (5 - len(look))
    outfit, hat, face, arms, hair = look[:5]
    objs = [bc.torso()] + bc.head()
    g = globals()
    for name in (outfit, HOODS.get(outfit, "-"), hat if outfit not in HOODS else "-", face,
                 "hair_" + hair if hair != "-" else "-"):
        if name != "-" and name in g and callable(g[name]):
            made = g[name]()
            objs += made if isinstance(made, list) else [made]
    sleeves, legs = LIMBS.get(outfit, ("vest", "band"))
    for side in (-1, 1):
        sx, hx = bc.SHOULDER[0] * side, bc.HIP[0] * side
        down = (0.35 * side, 0.05, -1)
        ua = bc._pose_limb(bc.upper_arm() if sleeves == "vest" else bc.upper_arm_bare(), (sx, 0, bc.SHOULDER[2]), down)
        elbow = Vector((sx, 0, bc.SHOULDER[2])) + Vector(down).normalized() * 0.3
        fa = bc._pose_limb(bc.forearm() if sleeves == "vest" else bc.forearm_bare(), elbow, (0.25 * side, 0.3, -1))
        th = bc._pose_limb(bc.thigh() if legs == "band" else bc.thigh_bare(), (hx, 0, bc.HIP[2]), (0.06 * side, 0, -1))
        knee = Vector((hx, 0, bc.HIP[2])) + Vector((0.06 * side, 0, -1)).normalized() * 0.42
        sh = bc._pose_limb(bc.shin(), knee, (0.0, -0.02, -1))
        objs += [ua, fa, th, sh]
        if arms != "-":
            band = g[arms]()
            objs.append(bc._pose_limb(band, (sx, 0, bc.SHOULDER[2]), down))
    return objs


BUILDERS = {n: globals()[n] for n in [
    "bikini", "banana_suit", "banana_top", "shark_suit", "shark_hood", "flamingo_float",
    "swim_cap", "bucket_hat", "propeller_beanie", "crown", "traffic_cone", "viking_helmet", "rubber_chicken",
    "goggles", "heart_shades", "googly_goggles", "disguise_glasses", "snorkel_mask",
    "hair_buzz", "hair_curly", "hair_afro", "hair_puffs", "hair_braids", "hair_locs", "hair_bun", "hair_ponytail",
    "hair_bob", "hair_long", "hair_mohawk", "hair_pigtails",
    "armbands", "giant_armbands", "duck_armbands", "prize", "changing_hut",
]}

if __name__ == "__main__":
    kit.run(BUILDERS, "cosmetics")
