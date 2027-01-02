"""Shared Blender helpers for the model generators (bpy 4.5)."""
import math
import os
import random

import bpy
import bmesh  # only importable after bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "models")

# name: (preview colour, metres covered by one texture repeat)
MATS = {
    "wood_dark": ((0.12, 0.06, 0.03), 1.2), "wood_door": ((0.2, 0.08, 0.05), 1.2), "wood_old": ((0.3, 0.22, 0.15), 1.2),
    "metal_rust": ((0.28, 0.24, 0.22), 0.9), "metal_green": ((0.15, 0.22, 0.19), 0.9), "metal_black": ((0.06, 0.06, 0.06), 0.8),
    "brass": ((0.6, 0.45, 0.17), 0.4), "linen": ((0.55, 0.52, 0.44), 1.0), "blanket": ((0.2, 0.24, 0.3), 1.0),
    "curtain": ((0.22, 0.04, 0.04), 1.0), "cloth_dark": ((0.09, 0.085, 0.08), 0.8), "porcelain": ((0.7, 0.69, 0.64), 1.2),
    "paper": ((0.72, 0.66, 0.5), 1.0), "concrete": ((0.33, 0.32, 0.3), 1.6), "cardboard": ((0.28, 0.19, 0.10), 1.0),
    "black": ((0.008, 0.007, 0.007), 1.0), "bulb": ((1.0, 0.8, 0.5), 1.0), "glass_night": ((0.10, 0.17, 0.30), 1.0),
    "screen": ((0.02, 0.03, 0.03), 1.0), "red_glow": ((1.0, 0.03, 0.02), 1.0), "green_glow": ((0.1, 0.9, 0.3), 1.0),
    "portrait": ((0.4, 0.3, 0.2), 1.0), "mirror": ((0.1, 0.12, 0.13), 1.0), "plastic_red": ((0.25, 0.03, 0.02), 1.0),
    "book_a": ((0.20, 0.05, 0.04), 1.0), "book_b": ((0.05, 0.10, 0.07), 1.0), "book_c": ((0.06, 0.06, 0.12), 1.0),
    "book_d": ((0.25, 0.19, 0.09), 1.0), "fur": ((0.20, 0.13, 0.08), 0.6),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name):
    m = bpy.data.materials.get(name)
    if not m:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        c = MATS[name][0]
        bsdf.inputs["Base Color"].default_value = (*c, 1)
        bsdf.inputs["Roughness"].default_value = 0.7
    return m


def _obj(name, bm, material, smooth=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mat(material))
    for p in me.polygons:
        p.use_smooth = smooth
    return ob


def box_uv(ob, tile):
    """World-scale box projection; u follows the longer side of the part so wood grain runs along boards."""
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    uv = me.uv_layers[0].data
    cos = [v.co for v in me.vertices]
    ext = [max(c[i] for c in cos) - min(c[i] for c in cos) for i in range(3)]
    off = (random.random(), random.random())
    for p in me.polygons:
        n = p.normal
        axis = max(range(3), key=lambda i: abs(n[i]))
        a, b = [i for i in range(3) if i != axis]
        if ext[b] > ext[a]:
            a, b = b, a
        for li in p.loop_indices:
            c = me.vertices[me.loops[li].vertex_index].co
            uv[li].uv = (c[a] / tile + off[0], c[b] / tile + off[1])


def box(size, at, material, bevel=0.008, rot=(0, 0, 0), name="part", segs=1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    b = min(bevel, min(size) * 0.45)
    if b > 0.0005:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=b, segments=segs, affect="EDGES", profile=0.5)
    ob = _obj(name, bm, material)
    box_uv(ob, MATS[material][1])
    _place(ob, at, rot)
    return ob


def _place(ob, at, rot):
    m = Matrix.Translation(at) @ (Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X"))
    ob.data.transform(m)
    ob.data.update()


def cyl(r, h, at, material, segs=12, rot=(0, 0, 0), r2=None, caps=True, smooth=True, name="part"):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=caps, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=h)
    ob = _obj(name, bm, material)
    for p in ob.data.polygons:
        p.use_smooth = smooth and abs(p.normal.z) < 0.9
    box_uv(ob, MATS[material][1])
    _place(ob, at, rot)
    return ob


def ball(r, at, material, scale=(1, 1, 1), segs=12, name="part"):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=max(6, segs // 2 + 2), radius=r)
    bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
    ob = _obj(name, bm, material, True)
    box_uv(ob, MATS[material][1])
    _place(ob, at, (0, 0, 0))
    return ob


def lathe(profile, at, material, segs=20, rot=(0, 0, 0), name="part"):
    """profile: list of (radius, z)."""
    bm = bmesh.new()
    rings = []
    for r, z in profile:
        rings.append([bm.verts.new((r * math.cos(t), r * math.sin(t), z)) for t in (2 * math.pi * i / segs for i in range(segs))])
    for a, b in zip(rings, rings[1:]):
        for i in range(segs):
            bm.faces.new((a[i], a[(i + 1) % segs], b[(i + 1) % segs], b[i]))
    ob = _obj(name, bm, material, True)
    box_uv(ob, MATS[material][1])
    _place(ob, at, rot)
    return ob


def tube(points, r, material, segs=8, name="part"):
    """A pipe or rod through a list of points."""
    parts = []
    for a, b in zip(points, points[1:]):
        a, b = Vector(a), Vector(b)
        d = b - a
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        ob = cyl(r, d.length, (0, 0, 0), material, segs)
        ob.data.transform(Matrix.Translation((a + b) / 2) @ q.to_matrix().to_4x4())
        parts.append(ob)
    for p in points[1:-1]:
        parts.append(ball(r * 1.05, p, material, segs=segs))
    return join(parts, name)


def sheet(w, d, at, material, nx, ny, fn, name="part", thickness=0.0):
    """A grid in XY displaced by fn(u, v) -> (dx, dy, dz)."""
    bm = bmesh.new()
    vs = []
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            u, v = i / nx, j / ny
            dx, dy, dz = fn(u, v)
            row.append(bm.verts.new(((u - 0.5) * w + dx, (v - 0.5) * d + dy, dz)))
        vs.append(row)
    for j in range(ny):
        for i in range(nx):
            bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
    ob = _obj(name, bm, material, True)
    me = ob.data
    me.uv_layers.new(name="UVMap")
    tile = MATS[material][1]
    for li, loop in enumerate(me.loops):
        k = loop.vertex_index
        i, j = k % (nx + 1), k // (nx + 1)
        me.uv_layers[0].data[li].uv = (i / nx * w / tile, j / ny * d / tile)
    _place(ob, at, (0, 0, 0))
    return ob


def join(objs, name, origin=(0, 0, 0)):
    objs = [o for o in objs if o]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = objs[0]
    ob.name = name
    ob.data.name = name
    # set the pivot without moving the geometry
    delta = Vector(origin) - ob.location
    ob.data.transform(Matrix.Translation(-delta))
    ob.location = Vector(origin)
    return ob


def subdivide(ob, longest=0.28):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for _ in range(3):
        edges = [e for e in bm.edges if e.calc_length() > longest]
        if not edges:
            break
        bmesh.ops.subdivide_edges(bm, edges=edges, cuts=1, use_grid_fill=True)
    bm.to_mesh(ob.data)
    bm.free()


def bake_ao(objs, floor=True, dist=0.45, rays=28, strength=0.75):
    """Soft contact shadows painted into vertex colours (cheap on the phone)."""
    bpy.context.view_layer.update()
    verts, polys = [], []
    for o in objs:
        base = len(verts)
        verts += [o.matrix_world @ v.co for v in o.data.vertices]
        polys += [[base + i for i in p.vertices] for p in o.data.polygons]
    if floor:
        base = len(verts)
        verts += [Vector((-4, -4, -0.002)), Vector((4, -4, -0.002)), Vector((4, 4, -0.002)), Vector((-4, 4, -0.002))]
        polys.append([base, base + 1, base + 2, base + 3])
    tree = BVHTree.FromPolygons(verts, polys)
    rnd = random.Random(7)
    dirs = []
    while len(dirs) < rays:
        v = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
        if 0.05 < v.length <= 1:
            dirs.append(v.normalized())
    for o in objs:
        me = o.data
        col = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        cache = {}
        nmat = o.matrix_world.to_3x3()
        normals = [c.vector.copy() for c in me.corner_normals]
        for p in me.polygons:
            for li in p.loop_indices:
                vi = me.loops[li].vertex_index
                n = (nmat @ normals[li]).normalized()
                key = (vi, round(n.x, 1), round(n.y, 1), round(n.z, 1))
                if key not in cache:
                    start = o.matrix_world @ me.vertices[vi].co + n * 0.006
                    hit = total = 0.0
                    for d in dirs:
                        w = d.dot(n)
                        if w < 0:
                            d, w = -d, -w
                        total += w
                        loc, _, _, t = tree.ray_cast(start, d, dist)
                        if loc is not None:
                            hit += w * (1 - (t / dist) ** 2 * 0.5)
                    cache[key] = max(0.18, 1 - strength * hit / total)
                a = cache[key]
                col.data[li].color = (a, a, a, 1)
        me.color_attributes.active_color = col


def export(name, ao=True, floor=True, animations=False, longest=0.28):
    objs = [o for o in bpy.context.scene.collection.objects if o.type == "MESH"]
    if ao:
        for o in objs:
            subdivide(o, longest)
        bake_ao(objs, floor)
    # every mesh carries vertex colours, so one material setup fits all
    for o in objs:
        if "Col" not in o.data.color_attributes:
            col = o.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
            for d in col.data:
                d.color = (1, 1, 1, 1)
            o.data.color_attributes.active_color = col
    bpy.ops.export_scene.gltf(
        filepath=os.path.join(OUT, name + ".glb"), export_format="GLB", export_yup=True,
        export_vertex_color="ACTIVE", export_animations=bool(animations), export_materials="EXPORT",
        export_image_format="NONE", export_apply=False, export_animation_mode="NLA_TRACKS" if animations else "ACTIONS",
        export_skins=True, export_force_sampling=True)
    tris = sum(len(p.vertices) - 2 for o in objs for p in o.data.polygons)
    print(f"{name}: {tris} tris")
