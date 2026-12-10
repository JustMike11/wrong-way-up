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


# --- Clothes that sit on the torso ---------------------------------------------

def garment(keep, paint, mats, inflate=0.012):
    """A layer over the torso: the torso blobs `inflate` bigger, fused, then only the faces
    where keep(centre) is true, each painted mats[paint(centre)]."""
    obj = kit.fuse(bc.torso_parts(mats[0], inflate), mats[0], voxel=0.009, smoothing=30, keep=0.35)
    for mat in mats[1:]:
        obj.data.materials.append(mat)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    gone = [f for f in bm.faces if not keep(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=gone, context="FACES")
    for f in bm.faces:
        f.material_index = paint(f.calc_center_median())
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def rash_vest():
    """The default: rash vest (player colour) and navy shorts."""
    garment(lambda c: 0.76 < c.z < 1.43, lambda c: 0 if c.z > 0.97 else 1,
            [tint("vest", 0.55), m("shorts", bc.NAVY, 0.7)])
    return kit.finish("rash_vest")


def board_shorts():
    """Baggy board shorts in your colour with white side stripes. Bare chest, proud belly."""
    garment(lambda c: 0.75 < c.z < 1.0, lambda c: 1 if abs(c.x) > 0.165 else 0,
            [tint("shorts", 0.7), m("white", (0.95, 0.95, 0.93), 0.6)], inflate=0.018)
    for x in (-0.025, 0.025):   # drawstring
        kit.tube([(x, 0.165, 0.985), (x * 1.6, 0.172, 0.93)], 0.006, m("white", (0.95, 0.95, 0.93)), sides=6)
    return kit.finish("board_shorts")


def budgie_smugglers():
    """Tiny tight trunks. That's it."""
    garment(lambda c: 0.8 < c.z < 0.95 - 0.04 * max(0.0, -c.y) / 0.1, lambda c: 0, [tint("shorts", 0.3)], inflate=0.006)
    return kit.finish("budgie_smugglers")


def bikini():
    """Bikini in your colour, top and bottoms (on everybody, obviously)."""
    t = tint("shorts", 0.4)

    def keep(c):
        if 0.81 < c.z < 0.94:
            return True     # bottoms
        if 1.17 < c.z < 1.32 and c.y > 0.0:
            for x in (-0.085, 0.085):
                if (c.x - x) ** 2 + ((c.z - 1.235) * 1.1) ** 2 < 0.072 ** 2:
                    return True    # cups
        return 1.2 < c.z < 1.24 and c.y <= 0.02   # band round the back
    garment(keep, lambda c: 0, [t], inflate=0.008)
    for x in (-0.085, 0.085):
        kit.tube([(x, 0.13, 1.3), (x * 1.3, 0.06, 1.42), (x * 1.4, -0.05, 1.38)], 0.008, t, sides=6)   # straps
    kit.tube([(-0.02, 0.15, 1.235), (0.02, 0.15, 1.235)], 0.012, t, sides=6)
    return kit.finish("bikini")


def stripy_swimsuit():
    """An old-timey stripy one-piece, short legs, your colour and white. Very dignified."""
    garment(lambda c: 0.77 < c.z < 1.4 and not (c.z > 1.3 and abs(c.x) < 0.09 and c.y > 0.05),
            lambda c: int(c.z / 0.05) % 2, [tint("shorts", 0.6), m("white", (0.95, 0.95, 0.93), 0.6)])
    return kit.finish("stripy_swimsuit")


def banana_suit():
    """Banana costume: yellow suit, the peel hanging off your shoulders in flaps. (The fruit on
    your head is banana_top.)"""
    yellow = m("banana", (1.0, 0.84, 0.12), 0.55)
    brown = m("banana_spot", (0.4, 0.25, 0.08), 0.7)
    garment(lambda c: 0.74 < c.z < 1.42, lambda c: 1 if (int(c.x * 31 + 7) * 13 + int(c.z * 29) * 7) % 41 == 0 else 0,
            [yellow, brown], inflate=0.03)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        d = Vector((math.cos(a), math.sin(a), 0))
        pts = [Vector((0, 0, 1.48)) + d * 0.1, Vector((0, 0, 1.42)) + d * 0.24, Vector((0, 0, 1.2)) + d * 0.29,
               Vector((0, 0, 1.02)) + d * 0.27]
        flap = kit.tube([tuple(p) for p in pts], 0.06, yellow, sides=10)
        flap.scale = (1.0, 1.0, 1.0)
        ellipsoid(tuple(pts[-1] + Vector((0, 0, -0.02))), (0.055, 0.055, 0.05), brown, segments=10, rows=5)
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
    """Shark costume: grey with a white belly, a dorsal fin and a tail. (The head is shark_hood.)"""
    grey = m("shark", (0.42, 0.5, 0.6), 0.5)
    white = m("white", (0.95, 0.95, 0.93), 0.6)
    garment(lambda c: 0.74 < c.z < 1.42, lambda c: 1 if c.y > 0.06 and abs(c.x) < 0.13 and c.z < 1.3 else 0,
            [grey, white], inflate=0.025)
    fin = ellipsoid((0, -0.2, 1.3), (0.025, 0.12, 0.14), grey, segments=16, rows=8)
    fin.rotation_euler = (math.radians(-35), 0, 0)
    tail = ellipsoid((0, -0.25, 0.86), (0.03, 0.14, 0.05), grey, segments=16, rows=8)
    for s in (-1, 1):
        lobe = ellipsoid((0, -0.36, 0.86 + 0.08 * s), (0.025, 0.05, 0.11), grey, segments=12, rows=6)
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
    """Board shorts, and an inflatable flamingo ring round your waist."""
    pink = m("flamingo", (1.0, 0.45, 0.65), 0.35)
    black = m("eye_pupil", (0.03, 0.03, 0.04), 0.1)
    beak = m("beak_tip", (0.15, 0.12, 0.12), 0.5)
    garment(lambda c: 0.75 < c.z < 1.0, lambda c: 1 if abs(c.x) > 0.165 else 0,
            [tint("shorts", 0.7), m("white", (0.95, 0.95, 0.93), 0.6)], inflate=0.018)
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
    return _band("armbands", 0.072, 0.03, 0.14, m("armband", (1.0, 0.45, 0.05), 0.35))


def giant_armbands():
    """Comically huge. You can barely put your arms down."""
    return _band("giant_armbands", 0.072, 0.1, 0.15, m("armband", (1.0, 0.45, 0.05), 0.35))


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
    return _band("duck_armbands", 0.072, 0.034, 0.14, yellow, duck)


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
    look = list(look) + ["-"] * (4 - len(look))
    outfit, hat, face, arms = look[:4]
    objs = [bc.torso(), bc.head()]
    g = globals()
    for name in (outfit, HOODS.get(outfit, "-"), hat if outfit not in HOODS else "-", face):
        if name != "-":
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
    "rash_vest", "board_shorts", "budgie_smugglers", "bikini", "stripy_swimsuit", "banana_suit", "banana_top",
    "shark_suit", "shark_hood", "flamingo_float",
    "swim_cap", "bucket_hat", "propeller_beanie", "crown", "traffic_cone", "viking_helmet", "rubber_chicken",
    "goggles", "heart_shades", "googly_goggles", "disguise_glasses", "snorkel_mask",
    "armbands", "giant_armbands", "duck_armbands", "prize", "changing_hut",
]}

if __name__ == "__main__":
    kit.run(BUILDERS, "cosmetics")
