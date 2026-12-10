"""Things on the slide itself (scripts/slide/features.gd), built in code with the kit.

    python3.11 tools/blender/build_slide.py -- [--preview DIR] [names...]

Same conventions as build_park.py: origin at the bottom centre, front facing Blender -Y
(Godot +Z, which is UP the slope for these: the game lines Godot +Z up the ramp and +Y along
its normal). Exported to assets/models/slide/<name>/<name>.glb. Looks only; the game makes
the collision.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402  (imports bpy first)
from build_park import vinyl, paint, ellipsoid, RED, WHITE, YELLOW, ORANGE, BLUE, GREEN, TEAL, PINK  # noqa: E402

import textures as tex  # noqa: E402
from mathutils import Vector  # noqa: E402


def bump():
    """Inflatable roll lying across the slide: 2 m long, 1.2 m thick, in fat stripes with
    welded seams and rounded ends. The game stretches it to each bump's width."""
    r, half, bands = 0.6, 0.72, 6
    # Bands are lathed rings round the roll's axis (Blender X), flush against each other.
    for k in range(bands):
        z0 = -half + 2 * half * k / bands
        z1 = -half + 2 * half * (k + 1) / bands
        mat = vinyl("bump_" + ("red" if k % 2 else "yellow"), RED if k % 2 else YELLOW)
        band = kit.lathe([(0.0, z0), (r, z0), (r, z1), (0.0, z1)], mat, segments=40, smooth=30)
        band.rotation_euler = (0, math.pi / 2, 0)
        band.location = (0, 0, r)
    seam = vinyl("bump_seam", WHITE)
    # Rounded white ends, like the end of a pool float.
    rows = 10
    for side in (-1, 1):
        prof = [(r * math.cos(math.pi / 2 * i / rows), 0.3 * math.sin(math.pi / 2 * i / rows)) for i in range(rows + 1)]
        prof[-1] = (0.0, 0.3)
        end = kit.lathe(prof, vinyl("bump_end", WHITE), segments=40, smooth=70)
        end.rotation_euler = (0, side * math.pi / 2, 0)
        end.location = (side * half, 0, r)
    # A valve on top, and a white handle strap along the downhill face.
    ellipsoid((0.35, 0, 2 * r - 0.01), (0.05, 0.05, 0.035), seam)
    return kit.finish("bump")


def grip_mat():
    """Round grip pad, 2.5 m across: orange non-slip rubber with a white rim."""
    img = kit.material("MAT-grip_mat", image=tex.to_image("grip_mat", tex.non_slip(ORANGE, 7, dots=40)[0]), roughness=0.85)
    kit.cylinder(1.18, 0.12, (0, 0, 0.06), img, bevel=0.03, segments=48, smooth=40)
    kit.torus(1.2, 0.05, (0, 0, 0.07), paint("grip_rim", WHITE, 0.35), segments=64)
    return kit.finish("grip_mat")


def cargo_net():
    """A rope net pegged flat up the slope: 2.4 m wide, 6 m long (+Y in Godot = -Y here).
    Thick blue cross ropes every 0.9 m from 0.5 m are the handholds the game puts there."""
    rope = kit.material("MAT-rope", (0.86, 0.74, 0.5), roughness=0.9)
    rung = kit.material("MAT-rope_rung", BLUE, roughness=0.7)
    peg = paint("net_peg", YELLOW, 0.35)
    w, length = 1.2, 6.0
    xs = [-w + 2 * w * i / 6 for i in range(7)]
    for x in xs:
        kit.tube([(x, -0.1, 0.06), (x, -length / 2, 0.1), (x, -length + 0.1, 0.06)], 0.025, rope, sides=8)
    y = 0.5
    while y < length - 0.2:
        pts = [(x, -y, 0.15 - 0.05 * abs(x) / w) for x in xs]
        kit.tube(pts, 0.045, rung, sides=10)
        for x in xs:
            ellipsoid((x, -y, 0.13 - 0.05 * abs(x) / w), (0.05, 0.05, 0.04), rope, segments=12, rows=6)
        y += 0.9
    for x in (-w, w):
        for yy in (0.0, -length):
            kit.cylinder(0.07, 0.1, (x, yy, 0.05), peg, segments=16)
    return kit.finish("cargo_net")


def noodle_handle():
    """A pool noodle bent into a handle: a 1 m arch, 0.35 m high, in two white cups."""
    pts = []
    for i in range(13):
        a = math.pi * i / 12
        pts.append((-0.45 * math.cos(a), 0, 0.06 + 0.3 * math.sin(a)))
    kit.tube(pts, 0.065, vinyl("noodle", GREEN), sides=8, smooth=30)
    cup = paint("noodle_cup", WHITE, 0.3)
    for x in (-0.45, 0.45):
        kit.cylinder(0.1, 0.1, (x, 0, 0.05), cup, bevel=0.02, segments=20)
    return kit.finish("noodle_handle")


def float_towel():
    """A striped beach towel laid on a shelf with a little swim ring on it."""
    colours = [TEAL, WHITE, PINK, WHITE, TEAL]
    for k, c in enumerate(colours):
        kit.box((0.9, 0.3, 0.03), (0, -0.6 + 0.3 * k, 0.015), kit.material("MAT-towel_%d" % k, c, roughness=0.95), bevel=0.01)
    for k in range(8):
        a0, a1 = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
        pts = [(0.22 * math.cos(a0 + (a1 - a0) * i / 6), 0.3 + 0.22 * math.sin(a0 + (a1 - a0) * i / 6), 0.12) for i in range(7)]
        kit.tube(pts, 0.09, vinyl("towel_ring_" + ("o" if k % 2 else "w"), ORANGE if k % 2 else WHITE), sides=12, smooth=70)
    return kit.finish("float_towel")


def big_ball():
    """Total Wipeout-style big red ball, radius 1 (the game scales it), glossy, with a white
    seam ring round the middle and a valve."""
    red = vinyl("big_ball", (0.88, 0.06, 0.05))
    ellipsoid((0, 0, 1.0), (1.0, 1.0, 1.0), red, segments=48, rows=24)
    kit.torus(1.0, 0.018, (0, 0, 1.0), vinyl("big_ball_seam", WHITE), segments=64)
    ellipsoid((0.0, -0.35, 1.93), (0.06, 0.06, 0.04), vinyl("big_ball_valve", WHITE))
    return kit.finish("big_ball")


def ball_post():
    """Post that holds a big ball up out of the water: 1 m tall (the game stretches it)."""
    kit.lathe([(0, 0), (0.42, 0), (0.42, 0.06), (0.3, 0.1), (0.3, 1.0), (0, 1.0)], paint("ball_post", WHITE, 0.3), segments=24)
    return kit.finish("ball_post")


def sweeper_arm():
    """Padded sweeper arm, 5.5 m long out from the hub (Godot +Z), foam in red and white bands
    round a steel core, with a fat round end."""
    length, r, bands = 5.5, 0.3, 7
    for k in range(bands):
        y0 = -length * k / bands
        y1 = -length * (k + 1) / bands
        mat = vinyl("sweep_" + ("red" if k % 2 == 0 else "white"), RED if k % 2 == 0 else WHITE)
        band = kit.lathe([(0.0, 0.0), (r, 0.0), (r, length / bands), (0.0, length / bands)], mat, segments=24, smooth=30)
        band.rotation_euler = (math.pi / 2, 0, 0)
        band.location = (0, y0, 0)
    ellipsoid((0, -length, 0), (r * 1.15, r * 1.15, r * 1.15), vinyl("sweep_end", RED))
    kit.tube([(0, 0.2, 0), (0, -0.2, 0)], 0.12, kit.steel(), sides=12)
    return kit.finish("sweeper_arm")


def sweeper_hub():
    """The sweeper's post: 2.4 m, striped, with a motor drum at knee height and a cap."""
    white = paint("hub_white", WHITE, 0.3)
    red = paint("hub_red", RED, 0.3)
    kit.lathe([(0, 0), (0.9, 0), (0.9, 0.08), (0.6, 0.15), (0, 0.15)], white, segments=32)
    for k in range(6):
        z0 = 0.15 + 2.25 * k / 6
        z1 = 0.15 + 2.25 * (k + 1) / 6
        kit.lathe([(0, z0), (0.4, z0), (0.4, z1), (0, z1)], red if k % 2 else white, segments=24, smooth=30)
    kit.lathe([(0, 0.3), (0.62, 0.3), (0.65, 0.55), (0.62, 0.8), (0, 0.8)], kit.material("MAT-hub_drum", YELLOW, roughness=0.35), segments=32)
    ellipsoid((0, 0, 2.4), (0.45, 0.45, 0.2), red)
    return kit.finish("sweeper_hub")


def boxing_glove():
    """A big red boxing glove punching along Godot +Z (Blender -Y), its cuff at the origin."""
    red = vinyl("glove_red", (0.85, 0.06, 0.05))
    white = vinyl("glove_white", WHITE)
    # Cuff (white) then the fist: a fat rounded mitt with the thumb along the top.
    kit.lathe([(0.0, 0.0), (0.16, 0.0), (0.17, 0.06), (0.15, 0.14), (0.0, 0.14)], white, segments=28, smooth=50
              ).rotation_euler = (math.pi / 2, 0, 0)
    ellipsoid((0, -0.36, 0.0), (0.27, 0.3, 0.25), red, segments=32, rows=16)
    ellipsoid((0.0, -0.5, 0.02), (0.24, 0.18, 0.22), red, segments=28, rows=14)
    ellipsoid((0.17, -0.33, 0.12), (0.08, 0.2, 0.09), red, segments=16, rows=8)
    kit.torus(0.165, 0.02, (0, -0.15, 0), white, segments=32).rotation_euler = (math.pi / 2, 0, 0)
    return kit.finish("boxing_glove")


def punch_spring():
    """A chunky coil spring along Godot +Z, 1 m long (the game stretches it as the glove goes)."""
    steel = kit.steel()
    pts = []
    turns, steps = 7, 140
    for i in range(steps + 1):
        a = 2 * math.pi * turns * i / steps
        pts.append((0.1 * math.cos(a), -1.0 * i / steps, 0.1 * math.sin(a)))
    kit.tube(pts, 0.022, steel, sides=8, smooth=60)
    return kit.finish("punch_spring")


def punch_mount():
    """The round hazard-striped plate in the wall the glove comes out of, facing Godot +Z."""
    yellow = paint("mount_yellow", YELLOW, 0.4)
    dark = paint("mount_dark", (0.08, 0.08, 0.1), 0.5)
    kit.lathe([(0.0, 0.0), (0.42, 0.0), (0.42, 0.06), (0.36, 0.09), (0.0, 0.09)], yellow, segments=40
              ).rotation_euler = (math.pi / 2, 0, 0)
    for k in range(6):
        a = 2 * math.pi * k / 6
        kit.box((0.07, 0.02, 0.14), (0.29 * math.cos(a), -0.095, 0.29 * math.sin(a)), dark, bevel=0.005,
                rot=(0, a + math.pi / 4, 0))
    kit.lathe([(0.0, 0.0), (0.2, 0.0), (0.2, 0.1), (0.0, 0.1)], dark, segments=28).rotation_euler = (math.pi / 2, 0, 0)
    return kit.finish("punch_mount")


def foam_cannon():
    """A chunky toy-like foam cannon firing along Godot +Z: barrel ending at the origin (the
    muzzle), on a little turret base."""
    teal = vinyl("cannon_teal", TEAL)
    white = vinyl("cannon_white", WHITE)
    yellow = vinyl("cannon_yellow", YELLOW)
    barrel = kit.lathe([(0.0, 0.0), (0.3, 0.0), (0.34, 0.08), (0.3, 0.2), (0.32, 1.2), (0.36, 1.3), (0.0, 1.3)], teal,
                       segments=32, smooth=40)
    barrel.rotation_euler = (-math.pi / 2, 0, 0)    # lathe +Z -> Blender +Y (Godot -Z, behind the muzzle)
    kit.torus(0.3, 0.05, (0, 0.02, 0), white, segments=32).rotation_euler = (math.pi / 2, 0, 0)
    kit.torus(0.31, 0.04, (0, 0.6, 0), yellow, segments=32).rotation_euler = (math.pi / 2, 0, 0)
    ellipsoid((0, 1.25, 0), (0.42, 0.3, 0.42), teal)
    kit.tube([(0, 1.0, -0.2), (0, 1.0, -0.9)], 0.12, kit.steel(), sides=12)
    kit.cylinder(0.45, 0.12, (0, 1.0, -0.94), yellow, segments=32)
    return kit.finish("foam_cannon")


def foam_ball():
    """A big lumpy ball of foam, radius ~0.8, centred on the origin."""
    foam = kit.material("MAT-foam", (0.97, 0.98, 1.0), roughness=0.95)
    ellipsoid((0, 0, 0), (0.72, 0.72, 0.72), foam, segments=24, rows=12)
    import random
    rnd = random.Random(5)
    for _ in range(14):
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))).normalized()
        r = rnd.uniform(0.2, 0.34)
        ellipsoid(tuple(d * 0.6), (r, r, r), foam, segments=14, rows=7)
    from build_climber import fuse
    return fuse(kit.finish("foam_ball"), voxel=0.03, smooth=6, tris=1600)


BUILDERS = {
    "bump": bump,
    "grip_mat": grip_mat,
    "cargo_net": cargo_net,
    "noodle_handle": noodle_handle,
    "float_towel": float_towel,
    "big_ball": big_ball,
    "ball_post": ball_post,
    "sweeper_arm": sweeper_arm,
    "sweeper_hub": sweeper_hub,
    "boxing_glove": boxing_glove,
    "punch_spring": punch_spring,
    "punch_mount": punch_mount,
    "foam_cannon": foam_cannon,
    "foam_ball": foam_ball,
}

if __name__ == "__main__":
    kit.run(BUILDERS, "slide")
