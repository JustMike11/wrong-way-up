"""The climbers: first-person hands and arms, and the body teammates see.

    python3.11 tools/blender/build_climber.py -- [--preview DIR] [names...]

Limb pieces are rigid segments the game bends with a two-joint solver (scripts/climber/limb.gd):
each starts at its origin (shoulder, elbow, hip, knee) and runs along Godot +Z (Blender -Y),
so the game can point it at the next joint and stretch it to length.

The hand is Ferrymen's chunky cartoon hand (proportions from its tools/blender/hands.py),
rebuilt here without a skeleton as two fixed poses, open and gripping. Hand space: wrist at the
origin, fingers along Godot +Z (Blender -Y), back of the hand up (Godot +Y). Ferrymen's data is
a RIGHT hand (thumb on +X, which is your left when the fingers point away from you); the left
hands are built as its mirror image.

Materials named MAT-tint_* are recoloured per player in the game (rash vest, swim cap).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import kit  # noqa: E402  (imports bpy first)
from build_park import ellipsoid, WHITE  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

SKIN = (0.93, 0.72, 0.56)
NAVY = (0.08, 0.12, 0.3)
TINT = (0.95, 0.3, 0.25)   # stand-in colour; the game replaces it

# Ferrymen's hand, in its rig units (characters ~3.3 tall); S scales it to metres, a touch
# chunky for first person. Theirs: fingers along +Y, palm towards -X, thumb side +Z.
S = 0.62
FINGERS = {
    "Index": ((0.01, 0.155, 0.068), (0.07, 0.047, 0.042), (0.027, 0.025)),
    "Middle": ((0.01, 0.162, 0.022), (0.076, 0.05, 0.044), (0.028, 0.026)),
    "Ring": ((0.01, 0.157, -0.024), (0.07, 0.048, 0.042), (0.027, 0.025)),
    "Little": ((0.01, 0.145, -0.067), (0.056, 0.039, 0.036), (0.024, 0.022)),
}
THUMB_ROOT = (-0.014, 0.03, 0.042)
THUMB_WAY = (-0.3, 0.72, 0.62)
THUMB_SEGMENTS = (0.09, 0.05, 0.045)
THUMB_RADII = (0.034, 0.028, 0.026)
PALM_HALF_THICK = 0.044
PALM_HALF_WIDE = 0.096
PALM_END = 0.19


def to_ours(v):
    """Ferrymen hand space -> ours (Blender): fingers -Y, back of hand +Z, thumb +X... but
    Ferrymen's palm faces -X, so its +X is the back of the hand: that's our +Z."""
    x, y, z = v
    return Vector((z * S, -y * S, x * S))


def skin():
    return kit.material("MAT-skin", SKIN, roughness=0.6)


JOINTS = {}     # the last hand() call's finger joints: name -> [points], for rigging


def chain(root, way, curl_axis, lengths, radii, curls, mat, name=None):
    """A finger: segments from `root` along `way`, each joint bent by curls[i] (degrees) about
    `curl_axis`, as tapered tubes with round knuckles."""
    at = Vector(root)
    d = Vector(way).normalized()
    pts = [at.copy()]
    for length, curl in zip(lengths, curls):
        d = (Matrix.Rotation(math.radians(curl), 3, curl_axis) @ d).normalized()
        at = at + d * length
        pts.append(at.copy())
    r0, r1 = radii
    r0, r1 = r0 * 1.12, r1 * 1.12   # smoothing (see fuse) slims them a touch
    rs = [r0 + (r1 - r0) * i / (len(pts) - 1) for i in range(len(pts))]
    kit.tube(pts, rs, mat, sides=10, smooth=70)
    if name:
        JOINTS[name] = [q.copy() for q in pts]
    for p, r in zip(pts, rs):
        ellipsoid(tuple(p), (r, r, r), mat, segments=12, rows=6)
    return pts


def hand(name, finger_curl, thumb_curl, spread=1.0, left=False, fat=1.0, mat=None, smooth=12, tris=5000):
    """A hand (or, `fat` and a glove material, a gloved hand), fused into one surface."""
    mat = mat or skin()
    # Palm: a rounded slab from the wrist to over the knuckles, and the wrist.
    ellipsoid((0, -PALM_END * S * 0.55, 0), (PALM_HALF_WIDE * S * 1.05 * fat, PALM_END * S * 0.62, PALM_HALF_THICK * S * 1.1 * fat), mat,
              segments=24, rows=12)
    kit.tube([(0, 0.04, 0), (0, -0.03, 0)], [0.05 * S * 1.1 * fat, 0.06 * S * fat], mat, sides=16)
    # Fingers curl towards the palm (down, -Z): rotate about +X (fingers along -Y).
    axis = Vector((1, 0, 0))
    for fname, (knuckle, lengths, radii) in FINGERS.items():
        k = to_ours(knuckle)
        k.x *= spread
        way = Vector((k.x * 0.25 * (spread - 1.0), -1, 0))
        chain(k, way, axis, [l * S for l in lengths], [r * S * fat for r in radii], finger_curl, mat, fname)
    # Thumb: from the heel of the hand, out and forward, curling across the palm.
    root = to_ours(THUMB_ROOT)
    way = to_ours(THUMB_WAY)
    way.z *= 0.3   # nearer the plane of the palm: Ferrymen's tucks under for its rig's pose
    way = way.normalized()
    curl_axis = way.cross(Vector((0, 0, -1))).normalized()
    chain(root, way, curl_axis, [l * S for l in THUMB_SEGMENTS], [THUMB_RADII[0] * S * fat, THUMB_RADII[2] * S * fat], thumb_curl, mat,
          "Thumb")
    JOINTS["Hand"] = [Vector((0, 0.03, 0)), Vector((0, -PALM_END * S * 0.85, 0))]
    if left:
        # The left hand is the mirror image (built mirrored, rather than mirrored in the game,
        # where a negative scale renders it inside out). finish() flips the normals back.
        import bpy
        bpy.context.view_layer.update()   # parts' matrix_world must include their scale first
        flip = Matrix.Scale(-1, 4, (1, 0, 0))
        for part in kit._parts:
            part.matrix_world = flip @ part.matrix_world
    return fuse(kit.finish(name), smooth=smooth, tris=tris)


RIG_POSE = ((6, 6, 4), (6, 8, 8), 1.1)   # nearly flat: the game curls it


def rigged_hand(name, left=False):
    """A bare cartoon hand like Ferrymen's: one smooth mesh skinned to a bone per finger joint
    (Hand, Index1-3, Middle1-3, Ring1-3, Little1-3, Thumb1-3), so the game can curl each finger
    any amount (scripts/climber/hand_rig.gd). Built nearly flat. Weights are worked out from
    each vertex's distance to the bones (sharper than Blender's heat weights, and reliable on a
    remeshed surface). Returns [mesh, armature]."""
    import bpy
    JOINTS.clear()
    mesh_obj = hand(name, *RIG_POSE, left=left, smooth=22, tris=7000)
    sx = -1.0 if left else 1.0
    joints = {k: [Vector((v.x * sx, v.y, v.z)) for v in pts] for k, pts in JOINTS.items()}
    # Armature.
    arm_data = bpy.data.armatures.new(name + "_rig")
    arm = bpy.data.objects.new(name + "_rig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    bones = {}
    root = arm_data.edit_bones.new("Hand")
    root.head, root.tail = joints["Hand"]
    root.align_roll(Vector((0, 0, 1)))
    bones["Hand"] = (root.head.copy(), root.tail.copy())
    for f in ["Index", "Middle", "Ring", "Little", "Thumb"]:
        pts = joints[f]
        parent = root
        for i in range(3):
            b = arm_data.edit_bones.new(f"{f}{i + 1}")
            b.head, b.tail = pts[i], pts[i + 1]
            b.align_roll(Vector((0, 0, 1)))
            b.parent = parent
            parent = b
            bones[b.name] = (pts[i].copy(), pts[i + 1].copy())
    bpy.ops.object.mode_set(mode="OBJECT")
    # Weights. Each vertex belongs to one finger (its nearest bone's) and only that finger's bones
    # and the palm may move it: otherwise skin between fingers is torn between two of them.
    # Start from a soft distance falloff, then smooth the weights over the surface so joints
    # bend in a rounded curve instead of creasing to a point.
    mesh = mesh_obj.data
    groups = {n: mesh_obj.vertex_groups.new(name=n) for n in bones}

    def seg_dist(p, a, b):
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
        return (p - (a + ab * t)).length

    def chain_of(n):
        return "Hand" if n == "Hand" else n[:-1]

    weights = []
    allowed = []
    for v in mesh.vertices:
        d = {n: seg_dist(v.co, a, b) for n, (a, b) in bones.items()}
        order = sorted(d, key=d.get)
        nearest = order[0]
        f = chain_of(nearest)
        chains = {f}
        # Skin between two fingers (the web of the thumb, between knuckles) follows both.
        second = next((n for n in order[1:] if chain_of(n) not in ("Hand", f)), None)
        if second and d[second] < d[nearest] * 1.35:
            chains.add(chain_of(second))
        ok = {n for n in bones if n == "Hand" or chain_of(n) in chains}
        allowed.append(ok)
        w = {n: 1.0 / max(d[n], 0.003) ** 3 for n in ok}
        total = sum(w.values())
        weights.append({n: x / total for n, x in w.items()})
    nbrs = [[] for _ in mesh.vertices]
    for e in mesh.edges:
        a, b = e.vertices
        nbrs[a].append(b)
        nbrs[b].append(a)
    for _ in range(8):
        new = []
        for i, w in enumerate(weights):
            acc = {n: x * 0.5 for n, x in w.items()}
            if nbrs[i]:
                share = 0.5 / len(nbrs[i])
                for j in nbrs[i]:
                    for n, x in weights[j].items():
                        if n in allowed[i]:
                            acc[n] = acc.get(n, 0.0) + x * share
            total = sum(acc.values()) or 1.0
            new.append({n: x / total for n, x in acc.items()})
        weights = new
    for i, w in enumerate(weights):
        for n, x in w.items():
            if x > 0.01:
                groups[n].add([i], x, "REPLACE")
    mesh_obj.parent = arm
    mod = mesh_obj.modifiers.new("rig", "ARMATURE")
    mod.object = arm
    return [mesh_obj, arm]


def hand_rig_r():
    return rigged_hand("hand_rig_r")


def hand_rig_l():
    return rigged_hand("hand_rig_l", left=True)


GLOVE_FAT = 1.25


def glove(name, pose, left=False):
    """A chunky rubber grip glove: the hand, fatter, in the player's colour (MAT-tint_glove),
    with a dark grippy palm (faces turned towards the palm) and a white cuff at the wrist
    (a second node). Returns [glove, cuff]."""
    finger_curl, thumb_curl, spread = pose
    body = kit.material("MAT-tint_glove", TINT, roughness=0.5)
    obj = hand(name, finger_curl, thumb_curl, spread, left=left, fat=GLOVE_FAT, mat=body)
    palm = kit.material("MAT-glove_palm", (0.1, 0.1, 0.12), roughness=0.95)
    mesh = obj.data
    mesh.materials.append(palm)
    for poly in mesh.polygons:
        # Palm side (down), past the wrist: the grippy rubber.
        if poly.normal.z < -0.35 and poly.center.y < -0.025:
            poly.material_index = 1
    cuff_mat = kit.material("MAT-glove_cuff", WHITE, roughness=0.8)
    r = 0.05 * S * 1.1 * GLOVE_FAT
    cuff = kit.lathe([(0.0, 0.0), (r * 1.18, 0.0), (r * 1.12, 0.02), (r * 1.06, 0.05), (0.0, 0.05)], cuff_mat,
                     segments=24, smooth=50)
    cuff.rotation_euler = (math.pi / 2, 0, 0)
    cuff.location = (0, 0.04, 0)
    return [obj, kit.finish(name + "_cuff")]


def fuse(obj, voxel=0.0028, smooth=12, tris=5000):
    """Melt a model built from parts (tubes, balls) into one organic surface, like a sculpt:
    a voxel remesh joins everything where it overlaps, smoothing blends the joins (knuckles,
    the fingers into the palm), and a decimate brings it back to a game-sized mesh."""
    import bpy
    rem = obj.modifiers.new("fuse", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = voxel
    rem.use_smooth_shade = True
    sm = obj.modifiers.new("blend", "SMOOTH")
    sm.factor = 0.8
    sm.iterations = smooth
    dec = obj.modifiers.new("trim", "DECIMATE")
    depsgraph = bpy.context.evaluated_depsgraph_get()
    faces = len(obj.evaluated_get(depsgraph).data.polygons)
    obj.modifiers.remove(dec)
    if faces > tris:
        dec = obj.modifiers.new("trim", "DECIMATE")
        dec.ratio = tris / faces
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    obj.modifiers.clear()
    old = obj.data
    obj.data = mesh
    bpy.data.meshes.remove(old)
    mesh.shade_smooth()
    if not mesh.materials:
        mesh.materials.append(skin())
    return obj


OPEN = ((10, 12, 8), (5, 10, 10), 1.15)      # reaching: fingers out, a little spread
GRIP = ((75, 85, 60), (20, 30, 25), 1.0)      # holding on: fingers hooked right round


def glove_open_r():
    return glove("glove_open_r", OPEN)


def glove_grip_r():
    return glove("glove_grip_r", GRIP)


def glove_open_l():
    return glove("glove_open_l", OPEN, left=True)


def glove_grip_l():
    return glove("glove_grip_l", GRIP, left=True)


def hand_open_r():
    return hand("hand_open_r", *OPEN)


def hand_grip_r():
    return hand("hand_grip_r", *GRIP)


def hand_open_l():
    return hand("hand_open_l", *OPEN, left=True)


def hand_grip_l():
    return hand("hand_grip_l", *GRIP, left=True)


def limb(name, length, r_top, r_mid, r_end, bands=()):
    """A limb segment along Godot +Z from its origin: a lathed, tapered rod with rounded
    ends. `bands`: (from, to, radius_add, material) rings (sleeve, sweatband)."""
    mat = skin()
    prof = [(0.0, 0.0), (r_top * 0.8, 0.0), (r_top, length * 0.08), (r_mid, length * 0.45), (r_end, length * 0.92),
            (r_end * 0.8, length), (0.0, length)]
    obj = kit.lathe(prof, mat, segments=20, smooth=60)
    obj.rotation_euler = (math.pi / 2, 0, 0)    # lathe Z -> -Y (Godot +Z)
    for z0, z1, add, bmat in bands:
        r = r_top + (r_mid - r_top) * min(z0 / (length * 0.45), 1.0) + add
        band = kit.lathe([(0.0, z0), (r, z0), (r, z1), (0.0, z1)], bmat, segments=20, smooth=60)
        band.rotation_euler = (math.pi / 2, 0, 0)
    return kit.finish(name)


def sleeve(name, length, r_top, r_mid, r_end, rib=False):
    """A limb segment in a long rash-vest sleeve (MAT-tint_vest), with a ribbed cuff at the end
    for the forearm. Only sleeves show in first person: no joins between bare skin pieces."""
    vest = kit.material("MAT-tint_vest", TINT, roughness=0.6)
    prof = [(0.0, 0.0), (r_top * 0.85, 0.0), (r_top, length * 0.08), (r_mid, length * 0.5), (r_end, length * 0.9),
            (r_end * 0.85, length), (0.0, length)]
    obj = kit.lathe(prof, vest, segments=24, smooth=60)
    obj.rotation_euler = (math.pi / 2, 0, 0)
    if rib:
        ribbed = kit.material("MAT-tint_vest_rib", TINT, roughness=0.8)
        for k in range(3):
            z0 = length * 0.84 + k * 0.012
            band = kit.lathe([(0.0, z0), (r_end + 0.005, z0), (r_end + 0.005, z0 + 0.007), (0.0, z0 + 0.007)], ribbed,
                             segments=24, smooth=60)
            band.rotation_euler = (math.pi / 2, 0, 0)
    return kit.finish(name)


def upper_arm():
    return sleeve("upper_arm", 0.3, 0.066, 0.06, 0.052)


def forearm():
    return sleeve("forearm", 0.27, 0.054, 0.055, 0.046, rib=True)


def thigh():
    shorts = kit.material("MAT-shorts", NAVY, roughness=0.7)
    return limb("thigh", 0.42, 0.085, 0.075, 0.055, bands=[(0.0, 0.22, 0.012, shorts)])


def shin():
    """Shin and a bare foot (the foot points forward when the shin hangs straight down)."""
    mat = skin()
    prof = [(0.0, 0.0), (0.045, 0.0), (0.055, 0.04), (0.05, 0.2), (0.035, 0.38), (0.03, 0.42), (0.0, 0.42)]
    obj = kit.lathe(prof, mat, segments=20, smooth=60)
    obj.rotation_euler = (math.pi / 2, 0, 0)
    # Foot: at the shin's end (0, -0.42, 0); forward is Godot -Z for a standing body, which for
    # a shin pointing down (+Z of the segment = down) is the segment's -Y in Godot = Blender -Z.
    ellipsoid((0, -0.43, -0.07), (0.05, 0.045, 0.12), mat, segments=16, rows=8)
    return kit.finish("shin")


def body():
    """Torso, hips and head of a climber (no limbs): feet at the origin, 1.8 m tall, facing
    Godot -Z (Blender +Y). Rash vest and swim cap in the tint colour; goggles on."""
    sk = skin()
    vest = kit.material("MAT-tint_vest", TINT, roughness=0.55)
    cap = kit.material("MAT-tint_cap", TINT, roughness=0.3)
    shorts = kit.material("MAT-shorts", NAVY, roughness=0.7)
    lens = kit.material("MAT-goggle_lens", (0.05, 0.25, 0.4), roughness=0.08, metallic=0.4)
    strap = kit.material("MAT-goggle_strap", (0.1, 0.1, 0.12), roughness=0.5)
    # Torso (rash vest) and shorts.
    ellipsoid((0, 0, 1.18), (0.2, 0.13, 0.3), vest)
    ellipsoid((0, 0, 0.93), (0.18, 0.12, 0.15), shorts)
    # Neck and head.
    kit.tube([(0, 0, 1.42), (0, 0, 1.52)], 0.055, sk, sides=12)
    ellipsoid((0, 0.0, 1.62), (0.12, 0.13, 0.14), sk)
    # Swim cap: the top of the head, a little proud.
    prof = [(math.sin(math.pi / 2 * i / 10) * 1.0, math.cos(math.pi / 2 * i / 10)) for i in range(11)]
    prof = [(0.0, 1.0)] + prof[1:] + [(0.0, 0.0)]
    c = kit.lathe([(r, z) for r, z in prof[::-1]], cap, segments=28, smooth=60)
    c.scale = (0.128, 0.138, 0.12)
    c.location = (0, -0.005, 1.64)
    # Goggles: two lenses on the face (+Y) and a strap round the head.
    for x in (-0.045, 0.045):
        ellipsoid((x, 0.122, 1.635), (0.038, 0.018, 0.028), lens, segments=16, rows=8)
    t = kit.torus(0.13, 0.008, (0, 0, 1.635), strap, segments=40)
    t.scale = (1.0, 1.0, 1.0)
    # Ears and a nose so the face reads.
    for x in (-0.12, 0.12):
        ellipsoid((x, 0.0, 1.6), (0.015, 0.03, 0.035), sk, segments=10, rows=6)
    ellipsoid((0, 0.135, 1.59), (0.02, 0.025, 0.03), sk, segments=10, rows=6)
    return kit.finish("body")


BUILDERS = {
    "hand_rig_r": hand_rig_r,
    "hand_rig_l": hand_rig_l,
    "glove_open_r": glove_open_r,
    "glove_grip_r": glove_grip_r,
    "glove_open_l": glove_open_l,
    "glove_grip_l": glove_grip_l,
    "hand_open_r": hand_open_r,
    "hand_grip_r": hand_grip_r,
    "hand_open_l": hand_open_l,
    "hand_grip_l": hand_grip_l,
    "upper_arm": upper_arm,
    "forearm": forearm,
    "thigh": thigh,
    "shin": shin,
    "body": body,
}

if __name__ == "__main__":
    kit.run(BUILDERS, "climber")
