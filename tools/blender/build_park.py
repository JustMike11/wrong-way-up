"""Water-park dressing models, built in code with the kit (from Ferrymen).

    python3.11 tools/blender/build_park.py -- [--preview DIR] [names...]      # pip bpy, Linux
    /Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup \\
        --python tools/blender/build_park.py -- [--preview DIR] [names...]

Each model stands on the floor (z = 0) with its origin at the bottom centre, front facing
Blender -Y (Godot +Z). Sizes are real-world metres; the game scales the giant ones up.
Exported to assets/models/park/<name>/<name>.glb (see layout.py). Looks only: no collision.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402  (imports bpy first)
import bmesh  # noqa: E402
from mathutils import Vector  # noqa: E402

import textures as tex  # noqa: E402

UV = kit.UV
YELLOW = (1.0, 0.82, 0.1)
ORANGE = (1.0, 0.45, 0.08)
RED = (0.92, 0.16, 0.14)
WHITE = (0.96, 0.96, 0.95)
BLUE = (0.1, 0.45, 0.9)
GREEN = (0.25, 0.75, 0.25)
PINK = (1.0, 0.45, 0.7)
TEAL = (0.1, 0.75, 0.78)


def vinyl(name, color):
    """Glossy inflatable plastic."""
    return kit.material("MAT-vinyl_" + name, color, roughness=0.22)


def paint(name, color, roughness=0.45):
    return kit.material("MAT-paint_" + name, color, roughness=roughness)


def ellipsoid(centre, radii, mat, segments=32, rows=16, smooth=60):
    """A smooth ellipsoid (a lathed sphere, scaled)."""
    profile = [(math.sin(math.pi * i / rows), -math.cos(math.pi * i / rows)) for i in range(rows + 1)]
    profile[0] = (0.0, -1.0)
    profile[-1] = (0.0, 1.0)
    obj = kit.lathe(profile, mat, segments=segments, smooth=smooth)
    obj.scale = radii
    obj.location = centre
    return obj


def sector(radius, a0, a1, mat, rows=16, cols=6, squash=1.0, smooth=60):
    """One gore of a sphere between longitudes a0 and a1 (radians), pole to pole."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    grid = []
    for i in range(rows + 1):
        lat = -math.pi / 2 + math.pi * i / rows
        row = []
        for j in range(cols + 1):
            lon = a0 + (a1 - a0) * j / cols
            row.append(bm.verts.new((radius * math.cos(lat) * math.cos(lon), radius * math.cos(lat) * math.sin(lon),
                                     radius * squash * math.sin(lat))))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            verts = [grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]]
            unique = []
            for v in verts:
                if all((v.co - u.co).length > 1e-6 for u in unique):
                    unique.append(v)
            if len(unique) >= 3:
                face = bm.faces.new(unique)
                for loop in face.loops:
                    loop[uv].uv = (j / cols, i / rows)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return kit._add(kit._object("sector", bm), mat, smooth=smooth)


def arc(radius, a0, a1, z, steps):
    return [(radius * math.cos(a0 + (a1 - a0) * i / steps), radius * math.sin(a0 + (a1 - a0) * i / steps), z)
            for i in range(steps + 1)]


# --- Models -------------------------------------------------------------------

def rubber_duck():
    """A classic bath duck, 1 m tall: one moulded vinyl body, orange beak, black eyes."""
    y = vinyl("duck", YELLOW)
    parts = [
        ellipsoid((0, 0.05, 0.36), (0.42, 0.52, 0.34), y),          # body
        ellipsoid((0, -0.2, 0.78), (0.25, 0.25, 0.25), y),          # head
        ellipsoid((0, 0.5, 0.52), (0.14, 0.16, 0.2), y),            # tail, swept up
        ellipsoid((0.33, 0.08, 0.42), (0.12, 0.3, 0.14), y),        # wings
        ellipsoid((-0.33, 0.08, 0.42), (0.12, 0.3, 0.14), y),
    ]
    kit.fuse(parts, y, voxel=0.012, smoothing=8, keep=0.35)
    beak = vinyl("beak", ORANGE)
    ellipsoid((0, -0.46, 0.72), (0.13, 0.12, 0.05), beak)
    ellipsoid((0, -0.43, 0.67), (0.1, 0.09, 0.03), beak)
    black = vinyl("eye", (0.03, 0.03, 0.04))
    white = vinyl("eye_white", WHITE)
    for x in (-0.12, 0.12):
        ellipsoid((x, -0.38, 0.86), (0.055, 0.04, 0.06), white)
        ellipsoid((x * 1.05, -0.41, 0.865), (0.03, 0.025, 0.035), black)
    return kit.finish("rubber_duck")


def rubber_ring():
    """A swim ring, 1.1 m across, in eight red and white panels."""
    major, minor = 0.4, 0.15
    for k in range(8):
        a0, a1 = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
        kit.tube(arc(major, a0, a1, minor, 10), minor, vinyl("ring_" + ("red" if k % 2 else "white"), RED if k % 2 else WHITE),
                 sides=16, smooth=70)
    return kit.finish("rubber_ring")


def beach_ball():
    """A 1 m beach ball: six coloured panels and white caps."""
    colours = [RED, YELLOW, BLUE, WHITE, GREEN, ORANGE]
    for k in range(6):
        sector(0.5, 2 * math.pi * k / 6, 2 * math.pi * (k + 1) / 6, vinyl("ball_%d" % k, colours[k]))
    cap = vinyl("ball_cap", WHITE)
    for z in (-1, 1):
        ellipsoid((0, 0, 0.5 + z * 0.49), (0.09, 0.09, 0.025), cap)
    for obj in kit._parts:
        obj.location.z += 0.5 if obj.location.z == 0 else 0
    return kit.finish("beach_ball")


def parasol():
    """A beach umbrella, 2.4 m tall, 3 m across: eight panels, scalloped flaps, white pole."""
    pole = paint("pole", WHITE, 0.3)
    kit.tube([(0, 0, 0), (0, 0, 2.45)], 0.025, pole, sides=12)
    kit.lathe([(0, 0), (0.1, 0), (0.09, 0.05), (0, 0.06)], pole, segments=16)
    r, top, rim = 1.5, 2.45, 2.0
    for k in range(8):
        mat = vinyl("parasol_" + ("red" if k % 2 else "white"), RED if k % 2 else WHITE)
        a0, a1 = 2 * math.pi * k / 8, 2 * math.pi * (k + 1) / 8
        bm = bmesh.new()
        uv = bm.loops.layers.uv.new(UV)
        steps = 6
        apex = bm.verts.new((0, 0, top))
        rings = []
        for i in range(1, 5):
            t = i / 4
            # The canopy sags between ribs and droops towards the rim.
            row = []
            for j in range(steps + 1):
                a = a0 + (a1 - a0) * j / steps
                sag = 0.06 * t * math.sin(math.pi * j / steps)
                rr = r * t * (1 - 0.04 * math.sin(math.pi * j / steps))
                row.append(bm.verts.new((rr * math.cos(a), rr * math.sin(a), top - (top - rim) * t ** 1.4 - sag)))
            rings.append(row)
        for j in range(steps):
            f = bm.faces.new((apex, rings[0][j], rings[0][j + 1]))
            for loop in f.loops:
                loop[uv].uv = (j / steps, 0)
        for i in range(len(rings) - 1):
            for j in range(steps):
                f = bm.faces.new((rings[i][j], rings[i + 1][j], rings[i + 1][j + 1], rings[i][j + 1]))
                for loop in f.loops:
                    loop[uv].uv = (j / steps, i / 4)
        # Scalloped flap hanging from the rim.
        flap = [bm.verts.new((v.co.x * 1.0, v.co.y * 1.0, v.co.z - 0.14 - 0.06 * math.sin(math.pi * j / steps)))
                for j, v in enumerate(rings[-1])]
        for j in range(steps):
            bm.faces.new((rings[-1][j], rings[-1][j + 1], flap[j + 1], flap[j]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        kit._add(kit._object("panel", bm), mat, smooth=50)
        # Rib under the seam.
        rib = [(r * t * math.cos(a0), r * t * math.sin(a0), top - (top - rim) * t ** 1.4 - 0.02) for t in (0.0, 0.5, 1.0)]
        kit.tube(rib, 0.012, pole, sides=6)
    kit.lathe([(0, top + 0.12), (0.05, top + 0.08), (0.04, top), (0, top - 0.01)], pole, segments=12)
    return kit.finish("parasol")


def lounger():
    """A sun lounger, 1.9 m long: white tube frame, coloured cushion, back tilted up."""
    frame = paint("frame", WHITE, 0.3)
    cushion = kit.material("MAT-cushion", TEAL, roughness=0.75,
                           image=tex.to_image("cushion", tex.woven_fabric(TEAL, 3, stripes=6)[0]))
    for x in (-0.3, 0.3):
        kit.tube([(x, -0.95, 0.0), (x, -0.9, 0.35), (x, 0.55, 0.35), (x, 0.6, 0.0)], 0.022, frame, sides=10)
        kit.tube([(x, 0.55, 0.35), (x, 0.95, 0.85)], 0.022, frame, sides=10)
    for y in (-0.9, 0.55):
        kit.tube([(-0.3, y, 0.35), (0.3, y, 0.35)], 0.02, frame, sides=10)
    kit.box((0.6, 1.45, 0.08), (0, -0.18, 0.4), cushion, bevel=0.03, segments=3, smooth=40)
    # Backrest along the raised back frame (0.55, 0.35) -> (0.95, 0.85), just above it.
    back = math.atan2(0.5, 0.4)
    kit.box((0.6, 0.64, 0.08), (0, 0.75 - 0.05 * math.sin(back), 0.6 + 0.05 * math.cos(back)), cushion,
            bevel=0.03, segments=3, smooth=40, rot=(back, 0, 0))
    return kit.finish("lounger")


def lifeguard_chair():
    """A tall lifeguard chair, 2.6 m: white-painted timber legs and rungs, red seat and back."""
    wood = kit.material("MAT-lifeguard_wood", roughness=0.6,
                        image=tex.to_image("lifeguard_wood", tex.wood((0.95, 0.94, 0.9), (0.78, 0.76, 0.7), 5)))
    red = paint("lifeguard_red", RED, 0.5)
    for x in (-0.45, 0.45):
        for y in (-0.4, 0.4):
            lean = Vector((x * 0.25, y * 0.25, 0))
            kit.tube([(x + lean.x, y + lean.y, 0), (x, y, 1.75)], 0.045, wood, sides=8)
    for z in (0.45, 0.9, 1.35):
        kit.box((1.0, 0.06, 0.06), (0, -0.45, z), wood, bevel=0.01)
        kit.box((1.0, 0.06, 0.06), (0, 0.45, z), wood, bevel=0.01)
    kit.box((1.05, 0.95, 0.08), (0, 0, 1.78), red, bevel=0.02, segments=2)
    kit.box((1.05, 0.08, 0.8), (0, 0.45, 2.2), red, bevel=0.02, segments=2)
    for x in (-0.5, 0.5):
        kit.box((0.06, 0.8, 0.06), (x, 0.0, 2.05), wood, bevel=0.01)
    # A white cross on the back.
    white = paint("cross", WHITE)
    kit.box((0.36, 0.02, 0.1), (0, 0.4, 2.2), white, bevel=0.0)
    kit.box((0.1, 0.02, 0.36), (0, 0.4, 2.2), white, bevel=0.0)
    return kit.finish("lifeguard_chair")


def palm():
    """A potted palm, 3.2 m: terracotta pot, ringed curving trunk, drooping fronds, coconuts."""
    pot = kit.material("MAT-terracotta", (0.78, 0.4, 0.24), roughness=0.85)
    kit.lathe([(0, 0), (0.32, 0), (0.42, 0.55), (0.47, 0.6), (0.44, 0.62), (0, 0.6)], pot, segments=24, smooth=30)
    soil = kit.material("MAT-soil", (0.25, 0.17, 0.11), roughness=1.0)
    kit.cylinder(0.4, 0.02, (0, 0, 0.58), soil, segments=24)
    bark = kit.material("MAT-palm_bark", (0.55, 0.4, 0.25), roughness=0.9)
    bark_dark = kit.material("MAT-palm_bark_dark", (0.42, 0.3, 0.19), roughness=0.9)
    pts = [(0.25 * (t ** 2), 0.05 * t, 0.6 + 2.5 * t) for t in [i / 10 for i in range(11)]]
    for i in range(10):
        kit.tube([pts[i], pts[i + 1]], [0.13 - i * 0.006, 0.12 - i * 0.006], bark if i % 2 else bark_dark, sides=10)
    top = Vector(pts[-1])
    leaf = kit.material("MAT-palm_leaf", (0.22, 0.62, 0.2), roughness=0.6)
    for k in range(9):
        a = 2 * math.pi * k / 9 + 0.2
        d = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        length = 1.5 + 0.2 * (k % 3)
        rings = []
        for i in range(8):
            t = i / 7
            centre = top + d * length * t + Vector((0, 0, 0.35 * math.sin(math.pi * t * 0.8) - 0.9 * t ** 2))
            w = 0.28 * math.sin(math.pi * min(t * 1.1, 1.0)) + 0.01
            rings.append([centre + side * w, centre + Vector((0, 0, 0.03)), centre - side * w, centre - Vector((0, 0, 0.01))])
        kit.loft(rings, leaf, smooth=40)
    nut = kit.material("MAT-coconut", (0.35, 0.22, 0.12), roughness=0.8)
    for k in range(3):
        a = 2 * math.pi * k / 3
        ellipsoid(top + Vector((0.12 * math.cos(a), 0.12 * math.sin(a), -0.12)), (0.09, 0.09, 0.1), nut)
    return kit.finish("palm")


def flag_pole():
    """A 3.4 m white flagpole with a gold ball on top (the flag itself waves in the game)."""
    white = paint("flagpole", WHITE, 0.3)
    gold = kit.material("MAT-gold", (1.0, 0.78, 0.3), roughness=0.25, metallic=0.9)
    kit.cylinder(0.12, 0.06, (0, 0, 0.03), white, segments=16)
    kit.lathe([(0, 0), (0.035, 0), (0.025, 3.3), (0, 3.3)], white, segments=12)
    ellipsoid((0, 0, 3.36), (0.06, 0.06, 0.06), gold)
    return kit.finish("flag_pole")


def sign_board():
    """A sign 2 m wide on two posts (the game writes on it)."""
    white = paint("signpost", WHITE, 0.3)
    for x in (-0.85, 0.85):
        kit.cylinder(0.04, 2.3, (x, 0, 1.15), white, segments=12)
        kit.lathe([(0, 2.3), (0.06, 2.3), (0.05, 2.36), (0, 2.38)], white, segments=12)
    kit.box((2.0, 0.08, 0.7), (0, 0, 2.0), paint("signboard", (0.95, 0.95, 0.95), 0.4), bevel=0.04, segments=3, smooth=30)
    return kit.finish("sign_board")


BUILDERS = {
    "rubber_duck": rubber_duck,
    "rubber_ring": rubber_ring,
    "beach_ball": beach_ball,
    "parasol": parasol,
    "lounger": lounger,
    "lifeguard_chair": lifeguard_chair,
    "palm": palm,
    "flag_pole": flag_pole,
    "sign_board": sign_board,
}

if __name__ == "__main__":
    kit.run(BUILDERS, "park")
