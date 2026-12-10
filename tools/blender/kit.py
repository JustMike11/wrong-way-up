"""Shared kit for the model build scripts (from Ferrymen, where it was written; also used by
Exhibit A):
mesh parts with UVs, materials, stamps, merging, GLB export and previews.

Each model is built from parts (one material each) that finish() merges into
one mesh, centred on its origin. Blender is Z-up; the exporter converts to
Godot's Y-up, so a Godot size (x, y, z) is (x, z, y) here, and Godot's +Z is
Blender's -Y.
"""

import math
import os
import random
import sys

import bpy  # first: as a Python module (pip bpy), bmesh only exists after bpy
import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import layout  # noqa: E402
import textures as tex  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
UP = Vector((0, 0, 1))
UV = "UVMap"
# Metres of wood covered by one repeat of the wood texture: along, across the grain.
WOOD_SCALE = (1.6, 1.6)
# Random texture offsets, so no two planks show the same grain.
rng = random.Random(1)


def wood_offset(across):
    """A UV offset for a board `across` metres wide: a random spot along the
    grain, inside one randomly chosen shade strip (see textures.WOOD_SHADES)."""
    strips = len(tex.WOOD_SHADES)
    k = rng.randrange(strips)
    margin = across / 2 / WOOD_SCALE[1] + 0.005
    lo, hi = k / strips + margin, (k + 1) / strips - margin
    return rng.random(), rng.uniform(lo, max(lo, hi))


# --- Scene and materials ---------------------------------------------------

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng.seed(1)


def srgb(c):
    """sRGB 0..1 to linear, which is what Blender's colour inputs take."""
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def material(name, color=(1, 1, 1), roughness=0.8, metallic=0.0, image=None, alpha=False, normal=None):
    """A Principled material, optionally textured. `alpha` makes the texture's
    alpha see-through (stamps and stencils laid over a surface); `normal` is
    a normal map image, for surface relief."""
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*srgb(color), 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    mat.diffuse_color = (*srgb(color), 1.0)
    if image:
        node = nodes.new("ShaderNodeTexImage")
        node.image = image
        mat.node_tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
        if alpha:
            mat.node_tree.links.new(node.outputs["Alpha"], bsdf.inputs["Alpha"])
            if hasattr(mat, "surface_render_method"):
                mat.surface_render_method = "BLENDED"
    if normal:
        node = nodes.new("ShaderNodeTexImage")
        node.image = normal
        normal.colorspace_settings.name = "Non-Color"
        relief = nodes.new("ShaderNodeNormalMap")
        mat.node_tree.links.new(node.outputs["Color"], relief.inputs["Color"])
        mat.node_tree.links.new(relief.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def textured(name, maps, roughness=0.6, metallic=0.0, normal_name=None, alpha=None):
    """A material from a (colour, normal map) pair of arrays (textures.py).
    Materials passing the same `normal_name` share one normal map image.
    `alpha` (0..1) makes it evenly see-through, like a tinted lens."""
    if bpy.data.materials.get("MAT-" + name):
        return bpy.data.materials["MAT-" + name]
    color, relief = maps
    normal_name = normal_name or name + "_normal"
    normal = bpy.data.images.get(normal_name) or tex.to_image(normal_name, relief, data=True)
    mat = material("MAT-" + name, roughness=roughness, metallic=metallic,
                   image=tex.to_image(name, color), normal=normal)
    if alpha is not None:
        mat.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = alpha
        if hasattr(mat, "surface_render_method"):
            mat.surface_render_method = "BLENDED"
    return mat


# Metres of painted metal covered by one repeat of its texture.
METAL_SCALE = (0.5, 0.5)


def painted(name, paint, seed, rust=0.3, roughness=0.5):
    return material(name, roughness=roughness, metallic=0.3,
                    image=tex.to_image(name, tex.painted_metal(paint, seed, rust)))


def printed(name, w, h, draw, seed, paper, ink=(0.05, 0.05, 0.06)):
    """An opaque printed label, w by h metres."""
    mask = tex.artwork(name, w, h, lambda c: draw(c, w, h), px_per_m=2400)
    return material("MAT-" + name, roughness=0.6,
                    image=tex.to_image(name, tex.printed_label(mask, seed, paper, ink)))


def stencil(name, w, h, draw, seed, paint):
    """Paint sprayed through a stencil, w by h metres."""
    mask = tex.artwork(name, w, h, lambda c: draw(c, w, h), px_per_m=1600)
    return material("MAT-" + name, roughness=0.6, alpha=True,
                    image=tex.to_image(name, tex.paint_stencil(mask, seed, paint)))


def steel():
    return material("MAT-steel", (0.6, 0.62, 0.64), roughness=0.35, metallic=0.85)


def rubber():
    return material("MAT-rubber", (0.06, 0.06, 0.06), roughness=0.8)


# --- Parts -----------------------------------------------------------------
# Each part is a separate object with one material; finish() merges them into
# one mesh per model. `smooth` is the angle (degrees) under which edges are
# shaded smooth: 0 keeps every face flat. Every part gets UVs.

_parts = []


def _add(obj, mat, bevel=0.0, segments=1, smooth=0):
    obj.data.materials.append(mat)
    if bevel > 0.0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
    obj["smooth"] = smooth
    _parts.append(obj)
    return obj


def _object(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def box(size, loc, mat, bevel=0.01, rot=(0, 0, 0), uv_scale=WOOD_SCALE, segments=1, smooth=0):
    """A box. Its texture runs along its longest side (the grain of a plank)
    with a random offset; `uv_scale` is the metres one texture repeat covers."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    grain = max(range(3), key=lambda i: size[i])
    if uv_scale == WOOD_SCALE:
        offset = wood_offset(max(size[i] for i in range(3) if i != grain))
    else:
        offset = (rng.random(), rng.random())
    for face in bm.faces:
        normal_axis = max(range(3), key=lambda i: abs(face.normal[i]))
        axes = [a for a in range(3) if a != normal_axis]
        if grain in axes:
            axes = [grain] + [a for a in axes if a != grain]
        for loop in face.loops:
            co = loop.vert.co
            loop[uv].uv = (co[axes[0]] / uv_scale[0] + offset[0], co[axes[1]] / uv_scale[1] + offset[1])
    obj = _object("box", bm)
    obj.location = loc
    obj.rotation_euler = rot
    return _add(obj, mat, bevel, segments, smooth)


def cylinder(radius, depth, loc, mat, bevel=0.01, segments=32, smooth=40, height=1.1, rot=(0, 0, 0)):
    """An upright cylinder. Its sides map once round the texture, and up it
    by `height` metres per repeat; the caps map flat."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments,
                          radius1=radius, radius2=radius, depth=depth)
    circumference = 2 * math.pi * 0.43
    for face in bm.faces:
        if abs(face.normal.z) > 0.9:
            for loop in face.loops:
                loop[uv].uv = (0.5 + loop.vert.co.x / circumference, 0.5 + loop.vert.co.y / height)
            continue
        us = [math.atan2(l.vert.co.y, l.vert.co.x) / (2 * math.pi) % 1.0 for l in face.loops]
        if max(us) - min(us) > 0.5:
            us = [u + 1.0 if u < 0.5 else u for u in us]
        for loop, u in zip(face.loops, us):
            loop[uv].uv = (u, 0.5 + (loop.vert.co.z + loc[2]) / height)
    obj = _object("cyl", bm)
    obj.location = loc
    obj.rotation_euler = rot
    return _add(obj, mat, bevel, 2, smooth)


def lathe(profile, mat, segments=32, smooth=50):
    """A solid of revolution round the Z axis: `profile` is a list of
    (radius, z) points, starting and ending on the axis (radius 0). Its
    texture wraps once round, and runs along the profile in metres."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    widest = max(r for r, _ in profile)
    rings, lengths, travelled = [], [], 0.0
    for i, (r, z) in enumerate(profile):
        if i:
            travelled += math.dist(profile[i - 1], (r, z))
        lengths.append(travelled / (2 * math.pi * widest))
        if r < 1e-6:
            rings.append([bm.verts.new((0, 0, z))] * segments)
        else:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * j / segments),
                                        r * math.sin(2 * math.pi * j / segments), z))
                          for j in range(segments)])
    for i in range(len(rings) - 1):
        a, b = rings[i], rings[i + 1]
        for j in range(segments):
            k = (j + 1) % segments
            corners = [(a[j], j, i), (a[k], j + 1, i), (b[k], j + 1, i + 1), (b[j], j, i + 1)]
            unique, seen = [], set()
            for c in corners:
                if c[0] not in seen:
                    seen.add(c[0])
                    unique.append(c)
            if len(unique) < 3:
                continue
            face = bm.faces.new([c[0] for c in unique])
            for loop, (_, u, row) in zip(face.loops, unique):
                loop[uv].uv = (u / segments, lengths[row])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _add(_object("lathe", bm), mat, smooth=smooth)


def tube(points, radius, mat, sides=8, smooth=60):
    """A round rod or hose following `points`, capped at both ends. `radius`
    is one value, or one per point (to taper it)."""
    radii = radius if isinstance(radius, (list, tuple)) else [radius] * len(points)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    points = [Vector(p) for p in points]
    rings = []
    side = None
    for i, p in enumerate(points):
        ahead = points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]
        ahead.normalize()
        if side is None:
            side = ahead.cross(UP if abs(ahead.z) < 0.9 else Vector((1, 0, 0))).normalized()
        side = (side - ahead * side.dot(ahead)).normalized()
        other = ahead.cross(side)
        rings.append([bm.verts.new(p + (side * math.cos(a) + other * math.sin(a)) * radii[i])
                      for a in (2 * math.pi * j / sides for j in range(sides))])
    # Texture: once round, and along it by length, in circumferences.
    along = [0.0]
    for a, b in zip(points, points[1:]):
        along.append(along[-1] + (b - a).length)
    around = 2 * math.pi * max(radii)
    for i in range(len(rings) - 1):
        for j in range(sides):
            k = (j + 1) % sides
            face = bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
            for loop, (u, v) in zip(face.loops, ((j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1))):
                loop[uv].uv = (u / sides, along[v] / around)
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[-1])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _add(_object("tube", bm), mat, smooth=smooth)


def loft(rings, mat, smooth=40, uv_scale=(0.5, 0.5)):
    """A closed hull through cross-sections: `rings` is a list of closed
    loops of 3D points, all with the same count, capped at both ends. Its
    texture runs round each loop and along the hull, in metres."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    loops = [[bm.verts.new(p) for p in ring] for ring in rings]
    n = len(rings[0])
    for i in range(len(loops) - 1):
        for j in range(n):
            k = (j + 1) % n
            face = bm.faces.new((loops[i][j], loops[i][k], loops[i + 1][k], loops[i + 1][j]))
            for loop in face.loops:
                co = loop.vert.co
                loop[uv].uv = ((co.x + co.z) / uv_scale[0], co.y / uv_scale[1])
    for ring, flip in ((loops[0], True), (loops[-1], False)):
        face = bm.faces.new(list(reversed(ring)) if flip else ring)
        for loop in face.loops:
            loop[uv].uv = (loop.vert.co.x / uv_scale[0], loop.vert.co.z / uv_scale[1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _add(_object("loft", bm), mat, smooth=smooth)


def torus(major, minor, loc, mat, segments=40, height=1.1):
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    ring = 10
    rows = []
    for i in range(segments + 1):
        a = 2 * math.pi * i / segments
        row = []
        for j in range(ring):
            b = 2 * math.pi * j / ring
            r = major + minor * math.cos(b)
            row.append(bm.verts.new((r * math.cos(a), r * math.sin(a), minor * math.sin(b))))
        rows.append(row)
    for i in range(segments):
        for j in range(ring):
            a, b = rows[i], rows[i + 1]
            face = bm.faces.new((a[j], b[j], b[(j + 1) % ring], a[(j + 1) % ring]))
            for loop, (ui, vj) in zip(face.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                loop[uv].uv = (ui / segments, 0.5 + (loc[2] + minor * math.sin(2 * math.pi * vj / ring)) / height)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    obj = _object("torus", bm)
    obj.location = loc
    return _add(obj, mat, smooth=60)


def nail(pos, normal, mat):
    """A round nail head sitting on a surface."""
    bm = bmesh.new()
    bm.loops.layers.uv.new(UV)
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.011, radius2=0.009, depth=0.005)
    obj = _object("nail", bm)
    n = Vector(normal).normalized()
    obj.location = Vector(pos) + n * 0.0025
    obj.rotation_euler = UP.rotation_difference(n).to_euler()
    return _add(obj, mat)


def face_frame(normal, centre):
    """A transform that puts a 2D shape (x right, y up, z out) flat on a face
    whose outward normal is `normal`, centred at `centre`. On the top face,
    up is +Y."""
    n = Vector(normal).normalized()
    right = Vector((1, 0, 0)) if abs(n.z) > 0.9 else UP.cross(n).normalized()
    up = n.cross(right)
    m = Matrix((right, up, n)).transposed().to_4x4()
    return Matrix.Translation(Vector(centre)) @ m


def on_face(normal, depth, angle=0.0):
    """face_frame() for a face `depth` out from the centre, turned `angle`
    radians about its normal."""
    n = Vector(normal)
    return face_frame(n, n * depth) @ Matrix.Rotation(angle, 4, "Z")


def plate(points, depth, frame, mat, uv_map=None, bevel=0.0):
    """A flat convex 2D outline extruded `depth` outwards, placed by `frame`.
    Its texture fills the outline's bounding box, unless `uv_map(x, y)`
    gives the UV for each point."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    x0, y0, w, h = min(xs), min(ys), max(xs) - min(xs), max(ys) - min(ys)
    cx, cy = sum(xs) / len(xs), sum(ys) / len(ys)
    n = len(points)
    flat = {}
    uv_map = uv_map or (lambda x, y: ((x - x0) / w, (y - y0) / h))

    def vert(x, y, z):
        v = bm.verts.new((x, y, z))
        flat[v] = uv_map(x, y)
        return v

    back = [vert(x, y, 0.0) for x, y in points]
    front = [vert(x, y, depth) for x, y in points]
    back_mid, front_mid = vert(cx, cy, 0.0), vert(cx, cy, depth)
    for i in range(n):
        j = (i + 1) % n
        for f in (bm.faces.new((front_mid, front[i], front[j])),
                  bm.faces.new((back_mid, back[j], back[i])),
                  bm.faces.new((back[i], back[j], front[j], front[i]))):
            for loop in f.loops:
                loop[uv].uv = flat[loop.vert]
    obj = _object("plate", bm)
    obj.matrix_world = frame
    return _add(obj, mat, bevel)


def clip(points, nx, ny, d):
    """The part of convex polygon `points` where nx*x + ny*y <= d."""
    out = []
    for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
        da, db = nx * ax + ny * ay - d, nx * bx + ny * by - d
        if da <= 0:
            out.append((ax, ay))
        if (da < 0) != (db < 0) and da != db:
            t = da / (da - db)
            out.append((ax + (bx - ax) * t, ay + (by - ay) * t))
    return out


def rect(w, h, cx=0.0, cy=0.0):
    return [(cx - w / 2, cy - h / 2), (cx + w / 2, cy - h / 2), (cx + w / 2, cy + h / 2), (cx - w / 2, cy + h / 2)]


def decal(frame, w, h, mat, cx=0.0, cy=0.0, bands=None, lift=0.0015):
    """A stamp or stencil: a w by h quad lying just off a surface (placed by
    `frame`, see face_frame()), showing its whole texture. `bands` lists the
    (y0, y1) strips that are solid, e.g. planks, so it isn't drawn over gaps."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    for b0, b1 in bands or [(cy - h / 2, cy + h / 2)]:
        y0, y1 = max(b0, cy - h / 2), min(b1, cy + h / 2)
        if y1 <= y0:
            continue
        corners = [(cx - w / 2, y0), (cx + w / 2, y0), (cx + w / 2, y1), (cx - w / 2, y1)]
        face = bm.faces.new([bm.verts.new((x, y, lift)) for x, y in corners])
        for loop, (x, y) in zip(face.loops, corners):
            loop[uv].uv = ((x - cx + w / 2) / w, (y - cy + h / 2) / h)
    obj = _object("decal", bm)
    obj.matrix_world = frame
    return _add(obj, mat)


def wrapped_decal(radius, angle, z, w, h, mat, columns=12, lift=0.0015):
    """Like decal(), but bent round an upright cylinder of `radius`, centred
    at `angle` (radians round Z) and height `z`."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    r = radius + lift

    def at(x, y):
        a = angle + x / radius
        return bm.verts.new((r * math.cos(a), r * math.sin(a), z + y))

    for i in range(columns):
        xa, xb = -w / 2 + w * i / columns, -w / 2 + w * (i + 1) / columns
        corners = [(xa, -h / 2), (xb, -h / 2), (xb, h / 2), (xa, h / 2)]
        face = bm.faces.new([at(x, y) for x, y in corners])
        for loop, (x, y) in zip(face.loops, corners):
            loop[uv].uv = ((x + w / 2) / w, (y + h / 2) / h)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _add(_object("wrapped", bm), mat, smooth=30)


def fuse(parts, mat, voxel=0.003, smoothing=6, keep=0.25, uv_scale=(0.5, 0.5)):
    """Melt `parts` together into one moulded part with filleted joins (like
    pressed or cast metal): their union is remeshed, smoothed and tidied, then
    textured by projecting from whichever side each face looks towards."""
    global _parts
    depsgraph = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    for part in parts:
        mesh = bpy.data.meshes.new_from_object(part.evaluated_get(depsgraph))
        mesh.transform(part.matrix_world)
        bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
        _parts.remove(part)
        bpy.data.objects.remove(part)
    obj = _object("fused", bm)
    remesh = obj.modifiers.new("Remesh", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = voxel
    smooth = obj.modifiers.new("Smooth", "SMOOTH")
    smooth.factor = 0.6
    smooth.iterations = smoothing
    decimate = obj.modifiers.new("Decimate", "DECIMATE")
    decimate.ratio = keep
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    bpy.data.objects.remove(obj)
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)
    uv = bm.loops.layers.uv.new(UV)
    for face in bm.faces:
        axis = max(range(3), key=lambda i: abs(face.normal[i]))
        a, b = [i for i in range(3) if i != axis]
        for loop in face.loops:
            loop[uv].uv = (loop.vert.co[a] / uv_scale[0], loop.vert.co[b] / uv_scale[1])
    return _add(_object("fused", bm), mat, smooth=180)


def tube_label(centre, axis, out, radius, angle, w, h, mat, lift=0.0015, columns=6, rows=6):
    """A label wrapped onto the outside of a straight tube: `centre` is on
    its axis (running along `axis`), `out` points away from it at the side
    the label faces, and `angle` (radians) turns the label up from there.
    Its width runs along the tube, its height round it."""
    axis, out = Vector(axis).normalized(), Vector(out).normalized()
    up = axis.cross(out)
    if up.z < 0:
        up = -up
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new(UV)
    r = radius + lift

    def at(u, v):
        a = angle + v / radius
        return bm.verts.new(Vector(centre) + axis * u + (out * math.cos(a) + up * math.sin(a)) * r)

    grid = [[at(-w / 2 + w * i / columns, -h / 2 + h * j / rows) for j in range(rows + 1)] for i in range(columns + 1)]
    for i in range(columns):
        for j in range(rows):
            face = bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
            for loop, (a, b) in zip(face.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                loop[uv].uv = (a / columns, b / rows)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _add(_object("label", bm), mat, smooth=40)


def glass(name, color, alpha=0.35, roughness=0.05):
    """See-through glass of one tint: exported as a blended material."""
    mat = material(name, color, roughness=roughness)
    mat.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = alpha
    if hasattr(mat, "surface_render_method"):
        mat.surface_render_method = "BLENDED"
    return mat


# --- Booleans ----------------------------------------------------------------
# A cutter is a part taken out of the model: it only shapes others. The faces
# it cuts into a part take the cutter's material (a window's rubber seal, a
# cabin's trim), so give it the one those faces should have.

def as_cutter(obj, mat=None):
    if obj in _parts:
        _parts.remove(obj)
    if mat is not None:
        obj.data.materials.clear()
        obj.data.materials.append(mat)
    obj.hide_render = True
    obj.hide_viewport = True
    return obj


def boolean(part, cutter, operation="DIFFERENCE"):
    """Cut `cutter` from `part` (or UNION / INTERSECT), applied by finish()."""
    mod = part.modifiers.new("Boolean", "BOOLEAN")
    mod.operation = operation
    mod.object = cutter
    mod.solver = "EXACT"
    mod.material_mode = "TRANSFER"
    return part


def bake(obj):
    """Apply `obj`'s modifiers (its booleans, bevels) into its mesh, so it
    can be copied or cut further."""
    # Hidden objects (cutters) aren't evaluated: show it while baking.
    hidden = obj.hide_viewport
    obj.hide_viewport = False
    bpy.context.view_layer.update()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph))
    obj.hide_viewport = hidden
    obj.modifiers.clear()
    old = obj.data
    obj.data = mesh
    bpy.data.meshes.remove(old)
    return obj


def copy(obj, as_part=True):
    """A copy of `obj` (modifiers baked), a part unless as_part is False."""
    dup = obj.copy()
    dup.data = obj.data.copy()
    dup.modifiers.clear()
    dup.hide_viewport = dup.hide_render = False
    bpy.context.scene.collection.objects.link(dup)
    if as_part:
        dup["smooth"] = obj.get("smooth", 0)
        _parts.append(dup)
    return dup


def prism(points, a0, a1, axis, mat):
    """A 2D outline (any simple polygon, given anticlockwise) extruded from
    a0 to a1 along `axis` (0, 1, 2 for X, Y, Z); the outline's two
    coordinates are the other two axes, in order."""
    others = [i for i in range(3) if i != axis]
    bm = bmesh.new()
    bm.loops.layers.uv.new(UV)

    def vert(p, a):
        co = [0.0, 0.0, 0.0]
        co[others[0]], co[others[1]], co[axis] = p[0], p[1], a
        return bm.verts.new(co)

    lo = [vert(p, a0) for p in points]
    hi = [vert(p, a1) for p in points]
    n = len(points)
    bm.faces.new(list(reversed(lo)))
    bm.faces.new(hi)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _add(_object("prism", bm), mat)


def finish(name, origin=(0, 0, 0)):
    """Merge every part into a single mesh object called `name`, with its
    origin (the point it turns about) at `origin`."""
    global _parts
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mats = []
    bm = bmesh.new()
    for part in _parts:
        mesh = bpy.data.meshes.new_from_object(part.evaluated_get(depsgraph))
        mesh.transform(part.matrix_world)
        if part.matrix_world.is_negative:
            mesh.flip_normals()
        smooth = part["smooth"]
        if smooth > 0:
            mesh.shade_smooth()
            mesh.set_sharp_from_angle(angle=math.radians(smooth))
        else:
            mesh.shade_flat()
        # A part has one material, unless booleans (see boolean()) gave the
        # faces they cut their cutter's.
        own = [m for m in mesh.materials] or [part.data.materials[0]]
        for mat in own:
            if mat not in mats:
                mats.append(mat)
        count = len(bm.faces)
        bm.from_mesh(mesh)
        bm.faces.ensure_lookup_table()
        for face in bm.faces[count:]:
            face.material_index = mats.index(own[min(face.material_index, len(own) - 1)])
        bpy.data.meshes.remove(mesh)
    for part in _parts:
        bpy.data.objects.remove(part)
    _parts = []
    bmesh.ops.translate(bm, vec=-Vector(origin), verts=bm.verts)
    obj = _object(name, bm)
    obj.location = origin
    for mat in mats:
        obj.data.materials.append(mat)
    return obj


# --- Stamps ------------------------------------------------------------------

def stamp(name, w, h, draw, seed, ink=(0.07, 0.065, 0.06)):
    mask = tex.artwork(name, w, h, lambda c: draw(c, w, h))
    image = tex.to_image("stamp_" + name, tex.ink_stamp(mask, seed, ink))
    return material("MAT-stamp_" + name, roughness=0.9, image=image, alpha=True)


# --- Export and preview ----------------------------------------------------

def export(objs, name, out_dir):
    """Export `objs` (one object, or a list kept as separate nodes, e.g. a
    part that moves) to out_dir/name.glb."""
    objs = objs if isinstance(objs, list) else [objs]
    os.makedirs(out_dir, exist_ok=True)
    path = os.path.join(out_dir, name + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True,
                              export_apply=True, export_yup=True, export_animations=False)
    tris = sum(len(p.vertices) - 2 for obj in objs if obj.type == "MESH" for p in obj.data.polygons)
    print(f"EXPORT {name}: {path} tris={tris} size={os.path.getsize(path) // 1024} KB")


def preview(obj, path, direction=(1.0, -1.25, 0.8)):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = int(os.environ.get("PREVIEW_SAMPLES", "48"))
    scene.cycles.use_denoising = True
    scene.render.resolution_x = scene.render.resolution_y = int(os.environ.get("PREVIEW_SIZE", "800"))
    if not scene.world:
        scene.world = bpy.data.worlds.new("World")
        scene.world.use_nodes = True
        bg = scene.world.node_tree.nodes["Background"]
        bg.inputs["Color"].default_value = (*srgb((0.06, 0.09, 0.16)), 1)
        bg.inputs["Strength"].default_value = 1.2
        sun = bpy.data.objects.new("LGT-sun", bpy.data.lights.new("sun", "SUN"))
        sun.data.energy = 3.5
        sun.rotation_euler = (math.radians(50), 0, math.radians(35))
        scene.collection.objects.link(sun)
        fill = bpy.data.objects.new("LGT-fill", bpy.data.lights.new("fill", "SUN"))
        fill.data.energy = 1.2
        fill.rotation_euler = (math.radians(60), 0, math.radians(215))
        scene.collection.objects.link(fill)
        cam = bpy.data.objects.new("CAM-preview", bpy.data.cameras.new("cam"))
        cam.data.lens = 50
        scene.collection.objects.link(cam)
        scene.camera = cam
    cam = scene.camera
    d = Vector(direction).normalized()
    # Aim at the middle of the model, not its origin (tall models stand on their origin).
    corners = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    centre = sum(corners, Vector()) / len(corners)
    cam.location = centre + d * max(obj.dimensions) * 3.0
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print(f"PREVIEW {path}")


def run(builders, category):
    """Build and export each model named on the command line (all of
    `builders` if none) to its folder in assets/models/<category>/ (see
    layout.py), previewing them with --preview DIR."""
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    preview_dir = None
    if "--preview" in argv:
        i = argv.index("--preview")
        preview_dir = argv[i + 1]
        del argv[i:i + 2]
    for name in argv or list(builders):
        reset_scene()
        objs = builders[name]()
        export(objs, name, layout.model_dir(category, name))
        obj = objs[0] if isinstance(objs, list) else objs
        if preview_dir:
            preview(obj, os.path.join(preview_dir, name + ".png"))
            preview(obj, os.path.join(preview_dir, name + "_back.png"), (-1.0, 1.25, 0.8))
            if not os.environ.get("PREVIEW_QUICK"):
                preview(obj, os.path.join(preview_dir, name + "_side.png"), (1.0, -0.05, 0.12))
