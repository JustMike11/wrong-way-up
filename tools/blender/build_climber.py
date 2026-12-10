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


def limb(name, length, r_top, r_mid, r_end, bands=(), knob=0.0):
    """A limb segment along Godot +Z from its origin: a lathed, tapered rod with rounded
    ends. `bands`: (from, to, radius_add, material) rings (sleeve, sweatband). `knob`: a ball
    of that radius at the far end (elbow / knee), so the joint stays round when it bends."""
    mat = skin()
    if knob > 0.0:
        ellipsoid((0, -length, 0), (knob, knob, knob), mat, segments=18, rows=9)
    prof = [(0.0, 0.0), (r_top * 0.8, 0.0), (r_top, length * 0.08), (r_mid, length * 0.45), (r_end, length * 0.92),
            (r_end * 0.8, length), (0.0, length)]
    obj = kit.lathe(prof, mat, segments=20, smooth=60)
    obj.rotation_euler = (math.pi / 2, 0, 0)    # lathe Z -> -Y (Godot +Z)
    for z0, z1, add, bmat in bands:
        r = r_top + (r_mid - r_top) * min(z0 / (length * 0.45), 1.0) + add
        band = kit.lathe([(0.0, z0), (r, z0), (r, z1), (0.0, z1)], bmat, segments=20, smooth=60)
        band.rotation_euler = (math.pi / 2, 0, 0)
    return kit.finish(name)


def sleeve(name, length, r_top, r_mid, r_end, rib=False, knob=0.0):
    """A limb segment in a long rash-vest sleeve (MAT-tint_vest), with a ribbed cuff at the end
    for the forearm. Only sleeves show in first person: no joins between bare skin pieces."""
    vest = kit.material("MAT-tint_vest", TINT, roughness=0.6)
    if knob > 0.0:
        ellipsoid((0, -length, 0), (knob, knob, knob), vest, segments=18, rows=9)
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
    return sleeve("upper_arm", 0.3, 0.076, 0.068, 0.06, knob=0.062)


def forearm():
    return sleeve("forearm", 0.27, 0.06, 0.062, 0.05, rib=True)


def upper_arm_bare():
    return limb("upper_arm_bare", 0.3, 0.074, 0.066, 0.058, knob=0.06)


def forearm_bare():
    return limb("forearm_bare", 0.27, 0.058, 0.06, 0.047)


def thigh():
    """Thigh with a shorts leg on it (MAT-shorts: navy, or recoloured by the outfit)."""
    shorts = kit.material("MAT-shorts", NAVY, roughness=0.7)
    return limb("thigh", 0.42, 0.125, 0.108, 0.08, bands=[(0.0, 0.19, 0.014, shorts)], knob=0.082)


def thigh_bare():
    return limb("thigh_bare", 0.42, 0.125, 0.108, 0.08, knob=0.082)


def shin():
    """Shin, a bit of calf, and a big bare cartoon foot (pointing forward when the shin hangs
    straight down)."""
    mat = skin()
    prof = [(0.0, 0.0), (0.072, 0.0), (0.082, 0.06), (0.084, 0.15), (0.062, 0.3), (0.05, 0.4), (0.044, 0.42),
            (0.0, 0.42)]
    obj = kit.lathe(prof, mat, segments=20, smooth=60)
    obj.rotation_euler = (math.pi / 2, 0, 0)
    # Foot: at the shin's end (0, -0.42, 0); forward for a hanging shin is Blender -Z.
    ellipsoid((0, -0.43, -0.085), (0.062, 0.05, 0.14), mat, segments=18, rows=9)
    for k, x in enumerate((-0.036, -0.012, 0.012, 0.036)):
        ellipsoid((x * 1.1, -0.44, -0.215 + abs(x) * 0.6), (0.016, 0.018, 0.02), mat, segments=10, rows=6)
    return kit.finish("shin")


# --- The body: torso and head (swimwear and costumes go on top, see build_cosmetics.py) ---
# Body space: feet at the origin, ~1.82 m to the top of the head, facing Godot -Z (Blender +Y).
SHOULDER = (0.21, 0.0, 1.37)   # the game's ClimberBody.SHOULDER (x, height)
HIP = (0.105, 0.0, 0.88)       # ClimberBody.HIP


def torso_parts(mat, inflate=0.0):
    """The torso as overlapping blobs (chest, belly, hips, bum, shoulders, neck), `inflate`
    metres bigger all round (for clothes that sit on the skin)."""
    def e(c, r):
        return ellipsoid(c, tuple(v + inflate for v in r), mat, segments=24, rows=12)
    parts = [
        e((0, 0.0, 1.2), (0.2, 0.135, 0.22)),             # chest
        e((0, 0.02, 1.06), (0.19, 0.15, 0.2)),            # belly (a little round)
        e((0, -0.005, 0.93), (0.18, 0.135, 0.15)),        # hips
        e((0.07, -0.045, 0.9), (0.08, 0.075, 0.085)),     # bum
        e((-0.07, -0.045, 0.9), (0.08, 0.075, 0.085)),
        e((0.2, 0.0, 1.36), (0.085, 0.08, 0.075)),        # shoulders
        e((-0.2, 0.0, 1.36), (0.085, 0.08, 0.075)),
        e((0, -0.01, 1.37), (0.15, 0.09, 0.07)),          # top of the shoulders
        e((0.105, 0.0, 0.85), (0.088, 0.088, 0.08)),      # where the thighs go in
        e((-0.105, 0.0, 0.85), (0.088, 0.088, 0.08)),
    ]
    parts.append(kit.tube([(0, 0, 1.36), (0, 0.005, 1.5)], 0.072 + inflate, mat, sides=16))
    return parts


def torso():
    """The bare torso, one smooth skin surface."""
    kit.fuse(torso_parts(skin()), skin(), voxel=0.009, smoothing=30, keep=0.35)
    return kit.finish("torso")


def head():
    """A big cartoon head: brows (MAT-brow, coloured like your hair), a nose and ears. The eyes
    and mouth are painted (scripts/climber/face_painter.gd, from Ferrymen) onto two thin plates
    shaped to the face, face_eyes and face_mouth, so you can pick them."""
    sk = skin()
    brow = kit.material("MAT-brow", (0.25, 0.15, 0.08), roughness=0.8)
    kit.fuse([ellipsoid((0, 0, 1.67), (0.155, 0.15, 0.165), sk),
              ellipsoid((0, 0.03, 1.59), (0.13, 0.12, 0.09), sk),
              kit.tube([(0, 0, 1.45), (0, 0.005, 1.56)], 0.072, sk, sides=16)], sk, voxel=0.006, smoothing=8, keep=0.4)
    for x in (-0.052, 0.052):
        kit.tube([(x - 0.032 * (1 if x > 0 else -1), 0.13, 1.745), (x + 0.03 * (1 if x > 0 else -1), 0.135, 1.757)],
                 0.009, brow, sides=8)
    ellipsoid((0, 0.158, 1.638), (0.03, 0.032, 0.034), sk, segments=14, rows=7)       # nose
    for x in (-0.153, 0.153):
        ellipsoid((x, 0.0, 1.66), (0.022, 0.036, 0.048), sk, segments=12, rows=6)     # ears
    out = [kit.finish("head")]
    out += face_plates(out[0])
    return out


# Where the painted eyes and mouth go: (name, centre x, centre z, width, height). Width:height
# matches FacePainter's images (eyes 2.6:1, mouth 2:1).
FACE_PLATES = [("face_eyes", 0.0, 1.695, 0.27, 0.104), ("face_mouth", 0.0, 1.575, 0.15, 0.075)]


def face_plates(head_obj):
    """Thin plates lifted off the front of the head, UV'd flat from the front, for painted faces."""
    import bmesh
    out = []
    for name, cx, cz, w, h in FACE_PLATES:
        bm = bmesh.new()
        bm.from_mesh(head_obj.data)
        x0, z0 = cx - w / 2, cz - h / 2
        keep = lambda c: c.y > 0.06 and x0 - 0.01 < c.x < x0 + w + 0.01 and z0 - 0.01 < c.z < z0 + h + 0.01
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
        for v in bm.verts:
            v.co += v.normal * 0.0025
        uv = bm.loops.layers.uv.verify()   # the first (only) UV channel: the one the game uses
        for f in bm.faces:
            for loop in f.loops:
                c = loop.vert.co
                loop[uv].uv = ((c.x - x0) / w, (c.z - z0) / h)
        mesh = bpy_mesh(name, bm)
        mat = kit.material("MAT-" + name, (1, 1, 1), roughness=0.5)
        mesh.data.materials.append(mat)
        out.append(mesh)
    return out


def bpy_mesh(name, bm):
    import bpy
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.shade_smooth()
    return obj


def rig_joints():
    """Joint positions in body space (Blender): shoulder, elbow, wrist; hip, knee, ankle."""
    out = {}
    for tag, side in (("L", -1), ("R", 1)):
        s = Vector((SHOULDER[0] * side, 0.0, SHOULDER[2]))
        d = Vector((ARM_OUT * side, 0.0, -1.0)).normalized()
        out["UpperArm." + tag] = (s, s + d * 0.3)
        out["ForeArm." + tag] = (s + d * 0.3, s + d * 0.58)
        h = Vector((HIP[0] * side, 0.0, HIP[2]))
        out["Thigh." + tag] = (h, h + Vector((0, 0, -0.42)))
        out["Shin." + tag] = (h + Vector((0, 0, -0.42)), h + Vector((0, 0, -0.84)))
    out["Hips"] = (Vector((0, 0, 0.8)), Vector((0, 0, 1.08)))
    out["Chest"] = (Vector((0, 0, 1.08)), Vector((0, 0, 1.45)))
    return out


PARENT = {"Chest": "Hips", "UpperArm.L": "Chest", "UpperArm.R": "Chest", "ForeArm.L": "UpperArm.L",
          "ForeArm.R": "UpperArm.R", "Thigh.L": "Hips", "Thigh.R": "Hips", "Shin.L": "Thigh.L", "Shin.R": "Thigh.R"}


def _chain(a, b, radii, mat, inflate=0.0, step=0.035):
    """Balls along a -> b, radius going through `radii` (evenly spaced), for fusing into a limb."""
    n = max(2, int((b - a).length / step))
    out = []
    for i in range(n + 1):
        t = i / n
        k = t * (len(radii) - 1)
        j = min(int(k), len(radii) - 2)
        r = radii[j] + (radii[j + 1] - radii[j]) * (k - j) + inflate
        out.append(ellipsoid(tuple(a + (b - a) * t), (r, r, r), mat, segments=16, rows=8))
    return out


def _foot_parts(side, mat, inflate=0.0):
    """A big cartoon foot pointing forward (Blender +Y = the way the body faces), toes at the front."""
    ax = HIP[0] * side
    parts = [ellipsoid((ax, 0.075, 0.05), (0.066 + inflate, 0.14 + inflate, 0.052 + inflate), mat, segments=18, rows=9),
             ellipsoid((ax, 0.0, 0.075), (0.058, 0.06, 0.06), mat, segments=14, rows=7)]
    for k, x in enumerate((-0.036, -0.012, 0.012, 0.036)):
        parts.append(ellipsoid((ax + x * 1.15, 0.205 - abs(x) * 0.5, 0.035), (0.018, 0.02, 0.021), mat, segments=10, rows=5))
    return parts


ARM_RADII = [0.074, 0.068, 0.062, 0.058, 0.056, 0.048]        # shoulder -> wrist
LEG_RADII = [0.098, 0.088, 0.076, 0.066, 0.068, 0.056, 0.044]  # hip -> ankle


def _skin_weights(mesh_obj, joints):
    """Weights from each vertex's distance to the bones, kept to its nearest bone, that bone's
    parent and children, then smoothed over the surface so joints bend in a curve. The middle of
    the torso stays on Hips / Chest."""
    mesh = mesh_obj.data
    groups = {n: mesh_obj.vertex_groups.new(name=n) for n in joints}
    kids = {n: [c for c, p in PARENT.items() if p == n] for n in joints}

    def seg_dist(p, a, b):
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
        return (p - (a + ab * t)).length

    weights, allowed = [], []
    for v in mesh.vertices:
        p = v.co
        d = {n: seg_dist(p, a, b) for n, (a, b) in joints.items()}
        if abs(p.x) < 0.15 and p.z > 0.82:
            near = "Chest" if p.z > 1.08 else "Hips"     # the torso doesn't bend
        else:
            near = min(d, key=d.get)
        ok = {near} | set(kids[near])
        if near in PARENT:
            ok.add(PARENT[near])
        w = {n: 1.0 / max(d[n], 0.004) ** 4 for n in ok}
        total = sum(w.values())
        weights.append({n: x / total for n, x in w.items()})
        allowed.append(ok)
    nbrs = [[] for _ in mesh.vertices]
    for e in mesh.edges:
        a, b = e.vertices
        nbrs[a].append(b)
        nbrs[b].append(a)
    for _ in range(6):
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
    return weights


def _copy_weights(obj, src_obj, src_weights, joints):
    """Give each vertex of a clothing layer the weights of the nearest bit of skin under it, so
    the clothes bend exactly with the body (no skin poking through at the joints)."""
    from mathutils.kdtree import KDTree
    tree = KDTree(len(src_obj.data.vertices))
    for i, v in enumerate(src_obj.data.vertices):
        tree.insert(v.co, i)
    tree.balance()
    groups = {n: obj.vertex_groups.new(name=n) for n in joints}
    for v in obj.data.vertices:
        _, i, _ = tree.find(v.co)
        for n, x in src_weights[i].items():
            if x > 0.01:
                groups[n].add([v.index], x, "REPLACE")


def _trim(obj, keep):
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


def body_parts(mat, joints, inflate=0.0, feet=True):
    """The whole body as overlapping blobs: torso, arms to the wrists, legs, (feet)."""
    parts = torso_parts(mat, inflate)
    for side in ("L", "R"):
        parts += _chain(joints["UpperArm." + side][0], joints["ForeArm." + side][1], ARM_RADII, mat, inflate)
        parts += _chain(joints["Thigh." + side][0], joints["Shin." + side][1], LEG_RADII, mat, inflate)
        if feet:
            parts += _foot_parts(-1 if side == "L" else 1, mat, inflate)
    return parts


def body_region(c, joints):
    """Which part of the body (rest pose) a point is on: ("arm", 0 shoulder .. 1 wrist),
    ("leg", 0 hip .. 1 ankle) or ("torso", 0)."""
    for side in ("L", "R"):
        a = joints["UpperArm." + side][0]
        w = joints["ForeArm." + side][1]
        ab = w - a
        t = (c - a).dot(ab) / ab.length_squared
        if t > 0.03 and abs(c.x) > 0.19 and (c - (a + ab * max(0.0, min(1.0, t)))).length < 0.13:
            return "arm", t
    if c.z < 0.84:
        return "leg", (0.86 - c.z) / 0.84
    return "torso", 0.0


WHITE_RGB = (0.95, 0.95, 0.93)


def outfits():
    """Every outfit's clothing layer: id -> (inflate, keep(c, part, t), paint(c, part, t), mats).
    Built over the whole body so it bends with it; extras that stick out (banana peel, shark fin,
    flamingo ring) are rigid models in build_cosmetics.py."""
    vest = kit.material("MAT-tint_vest", TINT, roughness=0.55)
    navy = kit.material("MAT-shorts", NAVY, roughness=0.7)
    tint = kit.material("MAT-tint_shorts", TINT, roughness=0.6)
    tint_shiny = kit.material("MAT-tint_swim", TINT, roughness=0.3)
    white = kit.material("MAT-white", WHITE_RGB, roughness=0.6)
    banana = kit.material("MAT-banana", (1.0, 0.84, 0.12), roughness=0.55)
    spot = kit.material("MAT-banana_spot", (0.4, 0.25, 0.08), roughness=0.7)
    shark = kit.material("MAT-shark", (0.42, 0.5, 0.6), roughness=0.5)

    def cups(c):
        return 1.17 < c.z < 1.32 and c.y > 0.0 and any(
            (c.x - x) ** 2 + ((c.z - 1.235) * 1.1) ** 2 < 0.072 ** 2 for x in (-0.085, 0.085))

    def outer_stripe(c, part):
        return (abs(c.x) > 0.165) if part == "torso" else (abs(c.x) > HIP[0] + 0.06)

    return {
        "rash_vest": (0.014, lambda c, p, t: (p == "torso" and 0.7 < c.z < 1.43) or (p == "arm" and t < 0.92)
                      or (p == "leg" and t < 0.3),
                      lambda c, p, t: 0 if p == "arm" or (p == "torso" and c.z > 0.97) else 1, [vest, navy]),
        "board_shorts": (0.02, lambda c, p, t: (p == "torso" and 0.7 < c.z < 1.0) or (p == "leg" and t < 0.34),
                         lambda c, p, t: 1 if outer_stripe(c, p) else 0, [tint, white]),
        "flamingo_float": (0.02, lambda c, p, t: (p == "torso" and 0.7 < c.z < 1.0) or (p == "leg" and t < 0.34),
                           lambda c, p, t: 1 if outer_stripe(c, p) else 0, [tint, white]),
        "budgie_smugglers": (0.007, lambda c, p, t: p == "torso" and 0.79 < c.z < 0.95 - 0.04 * max(0.0, -c.y) / 0.1,
                             lambda c, p, t: 0, [tint_shiny]),
        "bikini": (0.007, lambda c, p, t: p == "torso" and (0.8 < c.z < 0.94 or cups(c) or (1.2 < c.z < 1.24 and c.y <= 0.02)),
                   lambda c, p, t: 0, [tint_shiny]),
        "stripy_swimsuit": (0.012, lambda c, p, t: (p == "torso" and 0.7 < c.z < 1.4
                                                    and not (c.z > 1.3 and abs(c.x) < 0.09 and c.y > 0.05))
                            or (p == "leg" and t < 0.2),
                            lambda c, p, t: int(c.z / 0.05) % 2, [tint, white]),
        "banana_suit": (0.028, lambda c, p, t: (p == "torso" and 0.7 < c.z < 1.42) or (p == "arm" and t < 0.92)
                        or (p == "leg" and t < 0.12),
                        lambda c, p, t: 1 if (int(c.x * 31 + 7) * 13 + int(c.z * 29) * 7) % 41 == 0 else 0, [banana, spot]),
        "shark_suit": (0.024, lambda c, p, t: (p == "torso" and 0.7 < c.z < 1.42) or (p == "arm" and t < 0.92)
                       or (p == "leg" and t < 0.12),
                       lambda c, p, t: 1 if p == "torso" and c.y > 0.06 and abs(c.x) < 0.13 and c.z < 1.3 else 0,
                       [shark, white]),
    }


# Clean hems: where each outfit is cut, so its edges are straight lines, not ragged triangles.
# heights (z) cut across the body; arm cuts at t along the arm; leg cuts at t down the leg.
def _leg_z(t):
    return 0.86 - t * 0.84


HEMS = {
    "rash_vest": {"z": [1.43, 0.97, 0.7, _leg_z(0.3)], "arm": [0.92]},
    "board_shorts": {"z": [1.0, 0.7, _leg_z(0.34)]},
    "flamingo_float": {"z": [1.0, 0.7, _leg_z(0.34)]},
    "budgie_smugglers": {"z": [0.79, 0.95, 0.91]},
    "bikini": {"z": [0.8, 0.94, 1.2, 1.24, 1.17, 1.32]},
    "stripy_swimsuit": {"z": [1.4, 1.3, 0.7, _leg_z(0.2)] + [k * 0.05 for k in range(13, 28)]},
    "banana_suit": {"z": [1.42, 0.7, _leg_z(0.12)], "arm": [0.92]},
    "shark_suit": {"z": [1.42, 1.3, 0.7, _leg_z(0.12)], "arm": [0.92]},
}


def _hem(bm, co, no):
    import bmesh
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)


def body_rig():
    """The skinned body: [body_skin, outfit_<id> clothing layers..., armature]. The game shows the
    one clothing layer for your outfit. Clothes are the body's own shape a little fatter, with
    each vertex weighted like the skin under it, so they bend together."""
    import bpy
    import bmesh
    joints = rig_joints()
    sk = skin()
    kit.fuse(body_parts(sk, joints), sk, voxel=0.009, smoothing=24, keep=0.14)
    body = kit.finish("body_skin")
    layers = []
    for oid, (inflate, keep, paint, mats) in outfits().items():
        kit.fuse(body_parts(mats[0], joints, inflate, feet=False), mats[0], voxel=0.009, smoothing=24, keep=0.14)
        layer = kit.finish("outfit_" + oid)
        for m in mats[1:]:
            layer.data.materials.append(m)
        bm = bmesh.new()
        bm.from_mesh(layer.data)
        hems = HEMS.get(oid, {})
        for z in hems.get("z", []):
            _hem(bm, Vector((0, 0, z)), Vector((0, 0, 1)))
        for t in hems.get("arm", []):
            for side in ("L", "R"):
                a = joints["UpperArm." + side][0]
                w = joints["ForeArm." + side][1]
                _hem(bm, a + (w - a) * t, (w - a).normalized())
        gone = []
        for f in bm.faces:
            c = f.calc_center_median()
            part, t = body_region(c, joints)
            if keep(c, part, t):
                f.material_index = paint(c, part, t)
            else:
                gone.append(f)
        bmesh.ops.delete(bm, geom=gone, context="FACES")
        bm.to_mesh(layer.data)
        bm.free()
        layers.append(layer)
    # Armature.
    arm_data = bpy.data.armatures.new("body_rig")
    arm = bpy.data.objects.new("body_rig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    made = {}
    for n in ["Hips", "Chest", "UpperArm.L", "UpperArm.R", "ForeArm.L", "ForeArm.R", "Thigh.L", "Thigh.R",
              "Shin.L", "Shin.R"]:
        b = arm_data.edit_bones.new(n)
        b.head, b.tail = joints[n]
        b.align_roll(Vector((0, 1, 0)))
        if n in PARENT:
            b.parent = made[PARENT[n]]
            b.use_connect = False
        made[n] = b
    bpy.ops.object.mode_set(mode="OBJECT")
    weights = _skin_weights(body, joints)
    for obj in [body] + layers:
        if obj is not body:
            _copy_weights(obj, body, weights, joints)
        obj.parent = arm
        mod = obj.modifiers.new("rig", "ARMATURE")
        mod.object = arm
    return [body] + layers + [arm]


def _pose_limb(obj, joint, direction):
    """Point a limb segment (built along Blender -Y) from `joint` along `direction`."""
    d = Vector(direction).normalized()
    obj.rotation_euler = Vector((0, -1, 0)).rotation_difference(d).to_euler()
    obj.location = joint
    return obj


def mannequin():
    """Preview only: the whole climber standing, arms a little out (not used by the game)."""
    objs = [torso()] + head()
    for side in (-1, 1):
        sx, hx = SHOULDER[0] * side, HIP[0] * side
        ua = _pose_limb(upper_arm(), (sx, 0, SHOULDER[2]), (0.35 * side, 0.05, -1))
        elbow = Vector((sx, 0, SHOULDER[2])) + Vector((0.35 * side, 0.05, -1)).normalized() * 0.3
        fa = _pose_limb(forearm(), elbow, (0.25 * side, 0.3, -1))
        th = _pose_limb(thigh(), (hx, 0, HIP[2]), (0.06 * side, 0, -1))
        knee = Vector((hx, 0, HIP[2])) + Vector((0.06 * side, 0, -1)).normalized() * 0.42
        sh = _pose_limb(shin(), knee, (0.0, -0.02, -1))
        objs += [ua, fa, th, sh]
    return objs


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
    "upper_arm_bare": upper_arm_bare,
    "forearm_bare": forearm_bare,
    "thigh": thigh,
    "thigh_bare": thigh_bare,
    "shin": shin,
    "torso": torso,
    "head": head,
    "body_rig": body_rig,
}

if __name__ == "__main__":
    kit.run(BUILDERS, "climber")
