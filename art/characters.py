#!/usr/bin/env python3
"""The Tenant and the survivor (co-op teammate): sculpted, rigged and animated from code.
Both face Blender -Y (Godot +Z)."""
import math
import random

import numpy as np

from common import *
from mathutils import Quaternion, noise as mnoise

R = random.Random(44)

PARENT = {"hips": None, "spine": "hips", "chest": "spine", "neck": "chest", "head": "neck"}
for s in ("L", "R"):
    PARENT.update({f"upper_arm.{s}": "chest", f"forearm.{s}": f"upper_arm.{s}", f"hand.{s}": f"forearm.{s}",
                   f"thigh.{s}": "hips", f"shin.{s}": f"thigh.{s}", f"foot.{s}": f"shin.{s}"})


class Body:
    def __init__(self):
        self.spheres = []  # (centre, radius, scale, bone)
        self.joints = {}   # bone -> (head, tail)

    def bone(self, name, head, tail):
        self.joints[name] = (Vector(head), Vector(tail))

    def limb(self, bone, a, b, ra, rb, scale=(1, 1, 1)):
        a, b = Vector(a), Vector(b)
        n = max(2, int((b - a).length / (min(ra, rb) * 0.55)) + 1)
        for i in range(n + 1):
            t = i / n
            self.spheres.append((a.lerp(b, t), ra + (rb - ra) * t, scale, bone))

    def blob(self, bone, c, r, scale=(1, 1, 1)):
        self.spheres.append((Vector(c), r, scale, bone))

    def mesh(self, voxel, faces):
        parts = []
        for c, r, scale, _ in self.spheres:
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
            bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
            bmesh.ops.translate(bm, vec=c, verts=bm.verts)
            me = bpy.data.meshes.new("s")
            bm.to_mesh(me)
            bm.free()
            o = bpy.data.objects.new("s", me)
            bpy.context.scene.collection.objects.link(o)
            parts.append(o)
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        ob = parts[0]
        ob.location = (0, 0, 0) if ob.location.length == 0 else ob.location
        ob.name = "Body"

        def apply(kind, **kw):
            m = ob.modifiers.new(kind, kind)
            for k, v in kw.items():
                setattr(m, k, v)
            bpy.ops.object.modifier_apply(modifier=m.name)

        apply("REMESH", mode="VOXEL", voxel_size=voxel, use_smooth_shade=True)
        apply("SMOOTH", iterations=3, factor=0.6)
        count = sum(len(p.vertices) - 2 for p in ob.data.polygons)
        if count > faces:
            apply("DECIMATE", ratio=faces / count)
        return ob


def simple_mat(name, colour=(0.5, 0.5, 0.5)):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    m.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*colour, 1)
    return m


def ensure_col(ob, default=(1, 1, 1)):
    col = ob.data.color_attributes.get("Col") or ob.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in col.data:
        d.color = (*default, 1)
    ob.data.color_attributes.active_color = col
    return col


def paint(ob, fn):
    """fn(position, normal) -> linear rgb; multiplies whatever is already there (the shadow bake)."""
    col = ob.data.color_attributes["Col"]
    me = ob.data
    cache = {}
    for li, loop in enumerate(me.loops):
        vi = loop.vertex_index
        if vi not in cache:
            v = me.vertices[vi]
            cache[vi] = fn(v.co, v.normal)
        old = col.data[li].color
        c = cache[vi]
        col.data[li].color = (old[0] * c[0], old[1] * c[1], old[2] * c[2], 1)


def rig(body, objs, rigid=()):
    """Armature plus weights. objs are skinned from the sphere model; rigid = [(object, bone)]."""
    arm_data = bpy.data.armatures.new("Rig")
    arm = bpy.data.objects.new("Rig", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name in PARENT:
        head, tail = body.joints[name]
        b = arm_data.edit_bones.new(name)
        b.head, b.tail = head, tail
        if PARENT[name]:
            b.parent = arm_data.edit_bones[PARENT[name]]
    bpy.ops.object.mode_set(mode="OBJECT")

    names = list(PARENT)
    centres = np.array([s[0] for s in body.spheres])
    radii = np.array([s[1] * (s[2][0] * s[2][1] * s[2][2]) ** (1 / 3) for s in body.spheres])
    owner = np.array([names.index(s[3]) for s in body.spheres])
    near = {i: [i] for i in range(len(names))}
    for i, n in enumerate(names):
        p = PARENT[n]
        if p:
            near[i].append(names.index(p))
            near[names.index(p)].append(i)

    for ob in objs:
        me = ob.data
        co = np.array([v.co for v in me.vertices])
        W = np.zeros((len(co), len(names)))
        for i, v in enumerate(co):
            d = np.linalg.norm(centres - v, axis=1) - radii
            best = np.full(len(names), 1e9)
            np.minimum.at(best, owner, d)
            b0 = int(np.argmin(best))
            for b in near[b0]:
                W[i, b] = 1.0 / (max(best[b] - best[b0], 0) + 0.02) ** 3
        W /= W.sum(1, keepdims=True)
        edges = np.array([e.vertices[:] for e in me.edges])
        for _ in range(4):
            acc = W.copy()
            cnt = np.ones(len(co))
            np.add.at(acc, edges[:, 0], W[edges[:, 1]])
            np.add.at(acc, edges[:, 1], W[edges[:, 0]])
            np.add.at(cnt, edges[:, 0], 1)
            np.add.at(cnt, edges[:, 1], 1)
            W = acc / cnt[:, None]
        for i in range(len(co)):
            top = np.argsort(W[i])[-4:]
            total = W[i, top].sum()
            for b in top:
                if W[i, b] > 0.001:
                    g = ob.vertex_groups.get(names[b]) or ob.vertex_groups.new(name=names[b])
                    g.add([i], float(W[i, b] / total), "REPLACE")
    for ob, bone in rigid:
        g = ob.vertex_groups.new(name=bone)
        g.add(range(len(ob.data.vertices)), 1.0, "REPLACE")
    everything = list(objs) + [o for o, _ in rigid]
    mesh = join(everything, "Skin") if len(everything) > 1 else everything[0]
    mesh.name = "Skin"
    mesh.parent = arm
    mod = mesh.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    return arm, mesh


def animate(arm, name, length, pose):
    """pose(t in 0..1) -> {bone: (rx, ry, rz)} in armature axes, plus optional 'root': (x, y, z).
    +X rotation: spine leans forward; a hanging arm or leg swings backward."""
    act = bpy.data.actions.new(name)
    arm.animation_data_create()
    arm.animation_data.action = act
    frames = max(2, int(length * 30))
    step = 2
    for f in list(range(0, frames, step)) + [frames]:
        p = pose(f / frames)
        for bone in PARENT:
            pb = arm.pose.bones[bone]
            pb.rotation_mode = "QUATERNION"
            M = pb.bone.matrix_local.to_quaternion()
            rx, ry, rz = p.get(bone, (0, 0, 0))
            world = Quaternion((0, 0, 1), rz) @ Quaternion((0, 1, 0), ry) @ Quaternion((1, 0, 0), rx)
            pb.rotation_quaternion = M.inverted() @ world @ M
            pb.keyframe_insert("rotation_quaternion", frame=f)
        pb = arm.pose.bones["hips"]
        pb.location = pb.bone.matrix_local.to_3x3().inverted() @ Vector(p.get("root", (0, 0, 0)))
        pb.keyframe_insert("location", frame=f)
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0, act)
    arm.animation_data.action = None


def gait(t, stride, knee, lift, arm_swing, lean, arm_fwd=0.0, elbow=0.25, asym=0.0):
    s = math.sin(t * math.tau)
    p = {"root": (0, 0, lift * (abs(math.cos(t * math.tau)) - 0.6)),
         "spine": (lean * 0.5, 0, 0.06 * s), "chest": (lean * 0.5, 0, -0.12 * s),
         "neck": (-lean * 0.4, 0, 0), "head": (-lean * 0.4, asym * math.sin(t * math.tau * 2) , 0.05 * s)}
    for side, k in (("L", 1), ("R", -1)):
        ph = s * k
        swing = math.cos(t * math.tau) * k
        p[f"thigh.{side}"] = (-stride * ph, 0, 0)
        bend = knee * max(0.0, swing) + 0.08
        p[f"shin.{side}"] = (bend, 0, 0)
        p[f"foot.{side}"] = (stride * ph * 0.5 - bend * 0.4, 0, 0)
        hurt = 1.0 - (asym if side == "R" else 0.0)
        p[f"upper_arm.{side}"] = (-arm_fwd + arm_swing * ph * hurt, -0.08 * k, 0)
        p[f"forearm.{side}"] = (-elbow - arm_swing * 0.4 * max(0.0, -ph), 0, 0)
        p[f"hand.{side}"] = (-0.1, 0, 0)
    return p


def twitch(t, at, width):
    return math.exp(-((t - at) / width) ** 2)


def skin_colour(pale, vein, blotch):
    def fn(co, n):
        a = mnoise.noise(co * 9.0)
        b = mnoise.noise(co * 27.0 + Vector((3, 1, 7)))
        v = abs(mnoise.noise(co * 6.0 + Vector((11, 5, 2))))
        c = Vector(pale).lerp(Vector(blotch), max(0.0, min(1.0, a * 1.6)))
        c = c.lerp(Vector(vein), max(0.0, 1.0 - v / 0.07) * 0.75)
        return c * (1.0 + b * 0.25)
    return fn


def tenant():
    reset()
    b = Body()
    b.bone("hips", (0, 0.02, 1.10), (0, 0.02, 1.24))
    b.bone("spine", (0, 0.02, 1.24), (0, 0.05, 1.48))
    b.bone("chest", (0, 0.05, 1.48), (0, 0.0, 1.78))
    b.bone("neck", (0, 0.0, 1.78), (0, -0.09, 1.95))
    b.bone("head", (0, -0.09, 1.95), (0, -0.13, 2.20))
    b.limb("hips", (-0.09, 0.02, 1.13), (0.09, 0.02, 1.13), 0.085, 0.085, (1, 0.8, 0.9))
    b.limb("spine", (0, 0.02, 1.18), (0, 0.05, 1.46), 0.075, 0.072, (1.05, 0.75, 1))
    b.blob("chest", (0, 0.035, 1.55), 0.13, (1.15, 0.85, 1.05))
    b.blob("chest", (0, 0.015, 1.66), 0.145, (1.3, 0.8, 1.0))
    b.limb("chest", (-0.19, 0.01, 1.72), (0.19, 0.01, 1.72), 0.065, 0.065)
    b.limb("neck", (0, 0.0, 1.76), (0, -0.09, 1.96), 0.052, 0.042)
    b.blob("head", (0, -0.10, 2.07), 0.105, (0.92, 1.0, 1.25))
    b.blob("head", (0, -0.075, 2.14), 0.095, (0.95, 1.12, 1.0))
    b.blob("head", (0, -0.14, 1.99), 0.062, (0.95, 0.9, 1.25))
    for i in range(10):  # vertebrae
        z = 1.22 + i * 0.062
        b.blob("spine" if z < 1.48 else "chest", (0, 0.10 + 0.03 * math.sin(i * 0.35), z), 0.022, (0.9, 1.3, 0.9))
    for i in range(5):  # ribs
        z = 1.45 + i * 0.055
        for s in (-1, 1):
            pts = [(s * 0.025, 0.12, z + 0.02), (s * 0.15, 0.06, z), (s * 0.145, -0.05, z - 0.03), (s * 0.045, -0.092, z - 0.045)]
            for a, c in zip(pts, pts[1:]):
                b.limb("chest", a, c, 0.0165, 0.0165)
    for s, x in (("L", 1), ("R", -1)):
        sh, el, wr = (x * 0.215, 0.01, 1.72), (x * 0.30, 0.05, 1.19), (x * 0.33, -0.01, 0.68)
        b.bone(f"upper_arm.{s}", sh, el)
        b.bone(f"forearm.{s}", el, wr)
        b.bone(f"hand.{s}", wr, (x * 0.335, -0.02, 0.56))
        b.limb(f"upper_arm.{s}", sh, el, 0.052, 0.032)
        b.blob(f"upper_arm.{s}", el, 0.043)
        b.limb(f"forearm.{s}", el, wr, 0.036, 0.022)
        b.blob(f"hand.{s}", (x * 0.335, -0.015, 0.62), 0.042, (0.65, 1.1, 1.3))
        for i, (dy, ln) in enumerate(((-0.05, 0.22), (-0.017, 0.31), (0.016, 0.29), (0.046, 0.22))):
            a = (x * 0.335, -0.015 + dy * 0.8, 0.60)
            mid = (x * (0.36 + 0.004 * i), -0.015 + dy * 1.5, 0.60 - ln * 0.6)
            tip = (x * (0.34), -0.015 + dy * 1.9 - 0.04, 0.60 - ln)
            b.limb(f"hand.{s}", a, mid, 0.015, 0.012)
            b.limb(f"hand.{s}", mid, tip, 0.012, 0.0075)
        hip, kn, an = (x * 0.095, 0.02, 1.11), (x * 0.125, -0.035, 0.59), (x * 0.13, 0.03, 0.08)
        b.bone(f"thigh.{s}", hip, kn)
        b.bone(f"shin.{s}", kn, an)
        b.bone(f"foot.{s}", an, (x * 0.135, -0.15, 0.03))
        b.limb(f"thigh.{s}", hip, kn, 0.072, 0.042)
        b.blob(f"thigh.{s}", kn, 0.052)
        b.limb(f"shin.{s}", kn, an, 0.042, 0.027)
        b.limb(f"foot.{s}", (x * 0.13, 0.04, 0.045), (x * 0.135, -0.15, 0.028), 0.038, 0.025)
        for k in (-1, 0, 1):
            b.limb(f"foot.{s}", (x * 0.135 + k * 0.022, -0.14, 0.028), (x * 0.135 + k * 0.038, -0.23, 0.014), 0.014, 0.009)
    ob = b.mesh(0.0105, 15000)
    ob.data.materials.clear()
    ob.data.materials.append(simple_mat("skin"))
    ensure_col(ob)

    # hollow sockets and a mouth that opens too far
    eyes = [Vector((-0.040, -0.20, 2.085)), Vector((0.040, -0.20, 2.085))]
    mouth = Vector((0.004, -0.195, 1.985))

    def socket_amount(co):
        e = max(max(0.0, 1 - ((Vector((co.x, 0, co.z)) - Vector((p.x, 0, p.z))).length / 0.034) ** 2) for p in eyes)
        m = max(0.0, 1 - ((co.x - mouth.x) / 0.028) ** 2 - ((co.z - mouth.z) / 0.068) ** 2)
        front = 1.0 if co.y < -0.14 and co.z > 1.9 else 0.0
        return e * front, m * front

    for v in ob.data.vertices:
        e, m = socket_amount(v.co)
        v.co.y += e * 0.05 + m * 0.055
    ob.data.update()
    bake_ao([ob], True, 0.14, 24, 0.85)
    skin = skin_colour((0.33, 0.33, 0.29), (0.07, 0.09, 0.11), (0.20, 0.15, 0.15))

    def colour(co, n):
        c = skin(co, n)
        e, m = socket_amount(co - Vector((0, max(socket_amount(co)) * 0.05, 0)))
        c = c.lerp(Vector((0.006, 0.004, 0.004)), min(1.0, e * 2.2))
        c = c.lerp(Vector((0.045, 0.004, 0.004)), min(1.0, m * 2.0))
        if abs(co.x) > 0.29 and co.z < 0.52:  # blackened fingers
            c = c.lerp(Vector((0.02, 0.016, 0.015)), min(1.0, (0.52 - co.z) * 7))
        if co.z < 0.35:
            c *= 0.55 + co.z
        return c

    paint(ob, colour)
    box_uv(ob, 0.45)

    rigid = []

    def extra(o, material, colour_, bone):
        o.data.materials.clear()
        o.data.materials.append(simple_mat(material, colour_))
        ensure_col(o, colour_)
        rigid.append((o, bone))

    for x in (-0.040, 0.040):
        extra(ball(0.0065, (x, -0.163, 2.085), "black", segs=8), "eyeglow", (1, 1, 1), "head")
    for i in range(14):
        x = -0.019 + (i % 7) * 0.0063 + R.uniform(-0.002, 0.002)
        top = i < 7
        ln = R.uniform(0.012, 0.030)
        z = mouth.z + (0.045 - abs(x) * 0.8) * (1 if top else -1)
        o = cyl(0.0034, ln, (x, -0.163, z + (-ln if top else ln) / 2), "black", 5, rot=(math.pi if top else 0, 0, 0), r2=0.0004, smooth=False)
        extra(o, "teeth", (0.45, 0.40, 0.25), "head")
    for i in range(9):  # lank hair
        t = -0.09 + i * 0.022
        end = 1.86 + R.uniform(-0.12, 0.1)
        o = tube([(t * 0.7, -0.07, 2.235 - abs(t)), (t * 1.3, -0.14 + abs(t) * 0.8, 2.13 - abs(t) * 0.5),
                  (t * 1.45 + R.uniform(-0.02, 0.02), -0.15 + abs(t) + R.uniform(-0.02, 0.02), 2.03 - abs(t) * 0.3),
                  (t * 1.5 + R.uniform(-0.025, 0.025), -0.11 + abs(t) + R.uniform(-0.02, 0.02), (2.0 + end) / 2),
                  (t * 1.6 + R.uniform(-0.035, 0.035), -0.10 + abs(t), end)], 0.0032, "black", 4)
        if abs(t) < 0.03:
            continue
        extra(o, "hair", (0.02, 0.018, 0.015), "head")

    # rags hanging from the waist
    for i in range(16):
        a = i * math.tau / 16 + R.uniform(-0.12, 0.12)
        ln = R.uniform(0.14, 0.46)
        cx, cy = math.sin(a) * 0.125, 0.02 - math.cos(a) * 0.095
        width = R.uniform(0.04, 0.072)
        bm = bmesh.new()
        rows = []
        for j in range(5):
            f = j / 4
            w = width * (1 - f * f * 0.92) / 2
            flare = 1 + f * 0.22
            tx, ty = math.cos(a), math.sin(a)
            lean = R.uniform(-0.016, 0.016) * f
            x, y = cx * flare + tx * lean, (cy - 0.02) * flare + 0.02 + ty * lean
            z = 1.19 - f * ln
            rows.append((bm.verts.new((x - tx * w, y - ty * w, z + R.uniform(-0.02, 0.02) * f)),
                         bm.verts.new((x + tx * w, y + ty * w, z + R.uniform(-0.035, 0.035) * f))))
        for r0, r1 in zip(rows, rows[1:]):
            bm.faces.new((r0[0], r0[1], r1[1], r1[0]))
        from common import _obj
        o = _obj("rag", bm, "cloth_dark", True)
        box_uv(o, 0.5)
        o.data.materials.clear()
        o.data.materials.append(simple_mat("rags"))
        shade = R.uniform(0.75, 1.1)
        ensure_col(o, (0.34 * shade, 0.22 * shade, 0.15 * shade))
        rigid.append((o, "hips"))

    arm, mesh = rig(b, [ob], rigid)

    def idle(t):
        s = math.sin(t * math.tau)
        p = gait(0.25, 0.02, 0.0, 0.0, 0.0, 0.14, 0.02)
        p["root"] = (0, 0, 0.008 * s)
        p["chest"] = (0.10 + 0.035 * s, 0, 0)
        p["head"] = (0.04 * s, 0.55 * twitch(t, 0.62, 0.025) - 0.25 * twitch(t, 0.67, 0.02), 0.25 * twitch(t, 0.3, 0.1))
        p["hand.L"] = (-0.3 * twitch(t, 0.45, 0.03), 0, 0)
        return p

    def walk(t):
        p = gait(t, 0.42, 0.75, 0.035, 0.22, 0.28, 0.10, 0.2, 0.35)
        p["head"] = (-0.1, 0.35 * math.sin(t * math.tau) + 0.3 * twitch(t, 0.7, 0.04), 0)
        return p

    def run(t):
        p = gait(t, 0.80, 1.35, 0.07, 0.25, 0.62, 1.25, 0.35)
        p["head"] = (-0.45, 0.18 * math.sin(t * math.tau * 3), 0)
        p["neck"] = (-0.2, 0, 0)
        for s, k in (("L", 1), ("R", -1)):
            p[f"hand.{s}"] = (-0.4 - 0.3 * math.sin(t * math.tau * 2), 0.2 * k, 0)
        return p

    def search(t):
        s = math.sin(t * math.tau)
        p = gait(0.25, 0.04, 0.05, 0.0, 0.0, 0.3, 0.05)
        p["root"] = (0, 0, -0.03)
        p["chest"] = (0.2, 0, 0.45 * s)
        p["neck"] = (-0.1, 0, 0.45 * s)
        p["head"] = (-0.15 + 0.12 * math.sin(t * math.tau * 4) * max(0, -s), 0.3 * math.sin(t * math.tau * 2), 0.5 * s)
        p["upper_arm.L"] = (-0.3 - 0.25 * max(0, s), -0.1, 0)
        p["forearm.L"] = (-0.6, 0, 0)
        return p

    def attack(t):
        rise = min(1.0, t / 0.3)
        p = gait(0.25, 0.2, 0.2, 0.0, 0.0, 0.25 + 0.45 * rise, 0.0)
        p["root"] = (0, -0.22 * rise, -0.08 * rise)
        shake = math.sin(t * 90) * 0.06 * rise
        for s, k in (("L", 1), ("R", -1)):
            p[f"upper_arm.{s}"] = (-1.55 * rise, -0.35 * k * rise, shake)
            p[f"forearm.{s}"] = (-0.45 * rise, 0, 0)
            p[f"hand.{s}"] = (-0.3 * rise, 0, 0)
        p["head"] = (-0.55 * rise + shake, 0.35 * rise + shake, 0)
        return p

    for name, length, fn in (("idle", 3.2, idle), ("walk", 1.3, walk), ("run", 0.62, run), ("search", 3.6, search), ("attack", 0.9, attack)):
        animate(arm, name, length, fn)
    export("tenant", ao=False, animations="NLA")


def survivor():
    reset()
    b = Body()
    b.bone("hips", (0, 0.0, 0.92), (0, 0.0, 1.05))
    b.bone("spine", (0, 0, 1.05), (0, 0, 1.24))
    b.bone("chest", (0, 0, 1.24), (0, 0, 1.48))
    b.bone("neck", (0, 0, 1.48), (0, -0.01, 1.57))
    b.bone("head", (0, -0.01, 1.57), (0, -0.01, 1.80))
    b.limb("hips", (-0.08, 0, 0.95), (0.08, 0, 0.95), 0.10, 0.10, (1, 0.85, 1))
    b.limb("spine", (0, 0, 1.0), (0, 0, 1.24), 0.125, 0.135, (1.05, 0.72, 1))
    b.blob("chest", (0, 0, 1.33), 0.165, (1.08, 0.72, 1.0))
    b.limb("chest", (-0.15, 0, 1.43), (0.15, 0, 1.43), 0.075, 0.075)
    b.limb("neck", (0, 0, 1.45), (0, -0.01, 1.57), 0.052, 0.05)
    b.blob("head", (0, -0.012, 1.675), 0.105, (0.93, 1.0, 1.12))
    b.blob("head", (0, -0.112, 1.665), 0.017)
    for s, x in (("L", 1), ("R", -1)):
        sh, el, wr = (x * 0.215, 0, 1.43), (x * 0.265, 0.01, 1.15), (x * 0.28, -0.01, 0.89)
        b.bone(f"upper_arm.{s}", sh, el)
        b.bone(f"forearm.{s}", el, wr)
        b.bone(f"hand.{s}", wr, (x * 0.285, -0.015, 0.80))
        b.limb(f"upper_arm.{s}", sh, el, 0.064, 0.047)
        b.limb(f"forearm.{s}", el, wr, 0.047, 0.033)
        b.blob(f"hand.{s}", (x * 0.283, -0.012, 0.835), 0.042, (0.75, 0.9, 1.3))
        hip, kn, an = (x * 0.095, 0, 0.93), (x * 0.11, -0.01, 0.50), (x * 0.115, 0.01, 0.09)
        b.bone(f"thigh.{s}", hip, kn)
        b.bone(f"shin.{s}", kn, an)
        b.bone(f"foot.{s}", an, (x * 0.12, -0.14, 0.04))
        b.limb(f"thigh.{s}", hip, kn, 0.088, 0.062)
        b.limb(f"shin.{s}", kn, an, 0.064, 0.048)
        b.limb(f"foot.{s}", (x * 0.115, 0.03, 0.055), (x * 0.12, -0.14, 0.045), 0.062, 0.05)
    ob = b.mesh(0.014, 6500)
    ob.data.materials.clear()
    ob.data.materials.append(simple_mat("outfit"))
    ensure_col(ob)
    bake_ao([ob], True, 0.18, 22, 0.7)

    def colour(co, n):
        skin = Vector((0.36, 0.20, 0.12))
        hair = Vector((0.025, 0.015, 0.01))
        jacket = Vector((0.045, 0.095, 0.11))
        jeans = Vector((0.035, 0.045, 0.085))
        boot = Vector((0.018, 0.014, 0.012))
        weave = 1 + mnoise.noise(co * 40) * 0.25
        if co.z > 1.55:
            if (co.z > 1.735 or (co.y > -0.02 and co.z > 1.62)):
                return hair * weave
            for ex in (-0.035, 0.035):
                if (Vector((co.x - ex, 0, co.z - 1.69))).length < 0.014 and co.y < -0.08:
                    return Vector((0.01, 0.008, 0.008))
            return skin
        if co.z < 0.13:
            return boot
        if abs(co.x) > 0.24 and co.z < 0.90:
            return skin * 0.9
        if co.z < 1.0 and abs(co.x) < 0.24:
            return jeans * weave
        if abs(co.x) < 0.008 and co.y < 0 and 1.02 < co.z < 1.47:
            return Vector((0.2, 0.2, 0.2))
        return jacket * weave

    paint(ob, colour)
    box_uv(ob, 0.5)
    torch = join([cyl(0.022, 0.16, (-0.285, -0.075, 0.83), "metal_black", rot=(math.pi / 2, 0, 0)),
                  cyl(0.033, 0.04, (-0.285, -0.17, 0.83), "metal_black", rot=(math.pi / 2, 0, 0))], "torch")
    torch.data.materials.clear()
    torch.data.materials.append(simple_mat("torch"))
    ensure_col(torch, (0.04, 0.04, 0.045))
    arm, mesh = rig(b, [ob], [(torch, "hand.R")])

    def hold(p):
        p["upper_arm.R"] = (-0.35, -0.05, 0)
        p["forearm.R"] = (-1.15, 0, 0)
        p["hand.R"] = (-0.05, 0, 0)
        return p

    def idle(t):
        p = gait(0.25, 0.01, 0.0, 0.0, 0.0, 0.03)
        p["chest"] = (0.02 + 0.025 * math.sin(t * math.tau), 0, 0)
        return hold(p)

    for name, length, fn in (("idle", 3.0, idle),
                             ("walk", 1.05, lambda t: hold(gait(t, 0.45, 0.8, 0.035, 0.35, 0.08))),
                             ("run", 0.66, lambda t: hold(gait(t, 0.8, 1.3, 0.06, 0.6, 0.3, 0.0, 1.1)))):
        animate(arm, name, length, fn)

    def crouch(t):
        p = gait(0.25, 0.0, 0.0, 0.0, 0.0, 0.55)
        s = math.sin(t * math.tau)
        p["root"] = (0, 0.05, -0.36)
        for side, k in (("L", 1), ("R", -1)):
            p[f"thigh.{side}"] = (-1.25 - 0.25 * s * k, 0, 0)
            p[f"shin.{side}"] = (1.85, 0, 0)
            p[f"foot.{side}"] = (-0.55, 0, 0)
        return hold(p)

    animate(arm, "crouch", 1.4, crouch)
    export("survivor", ao=False, animations="NLA")


if __name__ == "__main__":
    tenant()
    survivor()
