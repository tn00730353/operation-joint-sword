#!/usr/bin/env python3
"""Model the everyday cars of Taiwan's streets in Blender and save them as GLB.

No brand shapes or badges: these are generic bodies sized like the cars most often
seen in Kaohsiung (compact sedan, small hatch, compact SUV, small MPV, yellow cab,
light truck, scooter).

usage (Blender's Python, bpy module):  car_build.py <out dir> [model ...]
"""
import math, os, sys
import bpy, bmesh
from mathutils import Vector, Matrix

OUT = sys.argv[1]
ONLY = sys.argv[2:]
os.makedirs(OUT, exist_ok=True)
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import rider_bake
PEOPLE = os.environ.get("PEOPLE_DIR", os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "godot", "assets", "people"))
# who drives what: a different scanned person in each model
DRIVERS = {"sedan": "Male_Adult_09", "hatch": "Female_Adult_03", "suv": "Business_Male_02", "mpv": "Female_Adult_11",
           "taxi": "Male_Adult_10", "truck": "Male_Adult_07", "scooter": "Sports_Female_02", "scooter_m": "Male_Adult_02"}


def person(name, hips, hands, size, helmet=None, ratio=0.4):
    """A scanned person seated with hips at `hips`; falls back to the simple figure."""
    glb = os.path.join(PEOPLE, DRIVERS[name] + ".glb")
    if not os.path.exists(glb):
        print("no scanned person for", name, "- simple figure", flush=True)
        return None
    objs, head = rider_bake.bake(glb, hands, size=size, ratio=ratio)
    for o in objs:
        o.location = hips
    parts = list(objs)
    if helmet is not None:
        hc = Vector(hips) + head + Vector((-0.01, 0, 0.06))
        bpy.ops.mesh.primitive_uv_sphere_add(segments=10 if LOW else 20, ring_count=6 if LOW else 12, radius=0.155, location=hc)
        hm = bpy.context.active_object
        hm.scale = (1.1, 0.95, 0.95)
        bm = bmesh.new()
        bm.from_mesh(hm.data)
        # open face: drop the front-lower part of the shell
        bad = [v for v in bm.verts if v.co.x > 0.05 and v.co.z < 0.03]
        bmesh.ops.delete(bm, geom=bad, context="VERTS")
        bm.to_mesh(hm.data)
        bm.free()
        set_mat(hm, helmet)
        for p in hm.data.polygons:
            p.use_smooth = True
        sol = hm.modifiers.new("sol", "SOLIDIFY")
        sol.thickness = 0.015
        apply_mods(hm)
        parts.append(hm)
    return parts


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def curve(keys, x):
    """Piecewise smooth interpolation through (x, value) keys sorted by x."""
    if x <= keys[0][0]:
        return keys[0][1]
    for (x0, v0), (x1, v1) in zip(keys, keys[1:]):
        if x <= x1:
            return lerp(v0, v1, smooth((x - x0) / max(x1 - x0, 1e-6)))
    return keys[-1][1]


# ---------------------------------------------------------------- materials
def mat(name, color, rough=0.5, metal=0.0, emit=None, alpha=1.0, clear=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if clear:
        b.inputs["Coat Weight"].default_value = clear
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1.0)
        b.inputs["Emission Strength"].default_value = 1.0
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        m.blend_method = "BLEND"
    return m


def materials():
    return {
        "paint": mat("paint", (0.8, 0.8, 0.8), 0.25, 0.4, clear=1.0),
        "glass": mat("glass", (0.04, 0.05, 0.06), 0.05, 0.0, alpha=0.55),
        "trim": mat("trim", (0.025, 0.025, 0.028), 0.55),
        "chrome": mat("chrome", (0.75, 0.75, 0.77), 0.15, 1.0),
        "lamp_front": mat("lamp_front", (0.85, 0.86, 0.9), 0.08, 0.2, emit=(1.0, 0.97, 0.9)),
        "lamp_rear": mat("lamp_rear", (0.45, 0.02, 0.02), 0.15, emit=(1.0, 0.05, 0.02)),
        "lamp_amber": mat("lamp_amber", (0.8, 0.4, 0.05), 0.15, emit=(1.0, 0.55, 0.05)),
        "tire": mat("tire", (0.03, 0.03, 0.03), 0.9),
        "rim": mat("rim", (0.55, 0.56, 0.58), 0.3, 0.9),
        "plate": mat("plate", (0.92, 0.92, 0.9), 0.4),
        "plate_text": mat("plate_text", (0.02, 0.02, 0.02), 0.5),
        "interior": mat("interior", (0.05, 0.05, 0.055), 0.85),
        "seat": mat("seat", (0.09, 0.085, 0.08), 0.8),
        "skin": mat("skin", (0.62, 0.45, 0.36), 0.6),
        "cloth": mat("cloth", (0.12, 0.13, 0.16), 0.85),
        "hair": mat("hair", (0.02, 0.018, 0.016), 0.5),
        "cargo": mat("cargo", (0.2, 0.32, 0.55), 0.6),
        "sign": mat("sign", (0.95, 0.95, 0.92), 0.3, emit=(0.9, 0.9, 0.85)),
    }


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def new_obj(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def set_mat(ob, m):
    ob.data.materials.clear()
    ob.data.materials.append(m)


def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.selected_objects:
        o.select_set(False)
    ob.select_set(True)
    for md in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)


# ---------------------------------------------------------------- body
def body(spec, M):
    """Loft a car body from side and plan profiles. x is forward (front at +L/2), z up."""
    L = spec["L"]
    N = 40 if LOW else 84
    ue = spec.get("uend", 1.0)
    xs = [L / 2 - L * ue * i / (N - 1) for i in range(N)]
    rows = []
    kinds = []   # per section ring index: which band it belongs to
    for x in xs:
        u = (L / 2 - x) / L          # 0 at the front, 1 at the back
        w = curve(spec["w"], u)
        zb = curve(spec["zb"], u)
        for ax in spec["axles"]:
            ra = spec["r"] + 0.06
            dx = x - ax
            if abs(dx) < ra:
                zb = max(zb, spec["r"] + math.sqrt(ra * ra - dx * dx))
            elif abs(dx) < ra + 0.06:
                zb = max(zb, spec["r"] + 0.02)
        belt = curve(spec["belt"], u)
        top = max(curve(spec["top"], u), belt)
        wr = curve(spec["wr"], u)
        g = top - belt
        s = smooth(g / 0.25)
        ring = [
            (0.0, zb),
            (w * 0.86, zb),
            (w * 0.97, zb + 0.06),
            (w, lerp(zb, belt, 0.3)),
            (w * 0.995, lerp(zb, belt, 0.72)),
            (w * 0.975, belt - 0.03),
            (w * 0.94, belt),
            (lerp(w * 0.94, wr, 0.1 * s), belt + g * 0.06),
            (lerp(w * 0.94, wr, 0.55 * s), belt + g * 0.5),
            (lerp(w * 0.92, wr * 0.95, s), top - g * 0.14),
            (lerp(w * 0.9, wr * 0.93, s), top - g * 0.05),
            (lerp(w * 0.6, wr * 0.62, s), top),
            (0.0, top),
        ]
        rows.append((x, ring))
    bm = bmesh.new()
    vmap = []
    for x, ring in rows:
        half = [bm.verts.new((x, y, z)) for y, z in ring]
        other = [bm.verts.new((x, -y, z)) for y, z in reversed(ring[1:-1])]
        vmap.append(half + other)
    R = len(vmap[0])
    nh = 13   # verts on one side ring incl. centre points
    for i in range(N - 1):
        a, b = vmap[i], vmap[i + 1]
        u = (i + 0.5) / (N - 1) * ue
        for j in range(R):
            k = (j + 1) % R
            if j == R - 1:   # bottom centre joins back to the first point
                pass
            f = bm.faces.new((a[j], a[k], b[k], b[j]))
            # band of this face, counted from the bottom on either side
            jj = j if j < nh - 1 else R - 1 - j
            zf = max(v.co.z for v in f.verts)
            f.material_index = band_mat(spec, u, jj, zf)
    # caps
    for ring, rev in ((vmap[0], True), (vmap[-1], False)):
        f = bm.faces.new(list(reversed(ring)) if rev else ring)
        f.material_index = 0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_obj("body", bm)
    for m in (M["paint"], M["glass"], M["trim"]):
        ob.data.materials.append(m)
    if not LOW:
        sub = ob.modifiers.new("sub", "SUBSURF")
        sub.levels = 1
        sub.render_levels = 1
        apply_mods(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def _unused_paint_lamps(ob, spec):
    """Mark the lamp, grille and bumper faces on the finished body by where they sit and face."""
    lf = spec.get("lamp_f", (0.66, 0.8))
    lr = spec.get("lamp_r", (0.8, 0.95))
    W = spec["W"] / 2
    for p in ob.data.polygons:
        c, n = p.center, p.normal
        ay = abs(c.y)
        if n.x > 0.35 and lf[0] < c.z < lf[1] and W - 0.5 < ay < W - 0.03:
            p.material_index = 3
        elif n.x > 0.35 and lf[0] - 0.09 < c.z < lf[0] - 0.03 and W - 0.3 < ay < W - 0.06:
            p.material_index = 5
        elif n.x > 0.55 and spec.get("grille", (0.42, 0.6))[0] < c.z < spec.get("grille", (0.42, 0.6))[1] and ay < W - 0.42:
            p.material_index = 2
        elif n.x < -0.35 and lr[0] < c.z < lr[1] and W - 0.42 < ay < W - 0.02:
            p.material_index = 4
        elif n.z < -0.6:
            p.material_index = 2


def band_mat(spec, u, jj, zf):
    """0 paint, 1 glass, 2 black trim, chosen by where the face sits on the body."""
    c0, c1 = spec["cabin"]          # glass from A pillar to C pillar (fraction of length)
    top = spec["top"]
    if jj in (7, 8):                 # side windows, cut back from the sloping pillars
        under_roof = curve(top, u - 0.045) > zf + 0.03 and curve(top, u + 0.045) > zf + 0.03
        if c0 < u < c1 and under_roof:
            for bp in spec.get("pillars", []):
                if abs(u - bp) < 0.014:
                    return 2
            return 1
        return 0
    if jj in (6, 9) and c0 < u < c1:  # window rubber and frame
        return 2
    if jj in (10, 11):               # roof: windscreen and rear window
        ws = spec["ws"]
        rw = spec["rw"]
        if ws[0] < u < ws[1] or rw[0] < u < rw[1]:
            return 1
        return 0
    if jj == 0:                      # underside
        return 2
    return 0


def lens(ob, M, m, corners, front, nu=10, nv=5):
    """A lamp lens shaped by four (y, z) corners, pressed onto the body surface."""
    if LOW:
        nu, nv = max(2, nu // 3), max(1, nv // 3)
    bm = bmesh.new()
    vs = []
    x0 = front * 3.0
    for i in range(nv + 1):
        row = []
        t = i / nv
        for j in range(nu + 1):
            s = j / nu
            a = Vector(corners[0]).lerp(Vector(corners[1]), s)
            b = Vector(corners[3]).lerp(Vector(corners[2]), s)
            q = a.lerp(b, t)
            row.append(bm.verts.new((x0, q.x, q.y)))
        vs.append(row)
    for i in range(nv):
        for j in range(nu):
            bm.faces.new((vs[i][j], vs[i][j + 1], vs[i + 1][j + 1], vs[i + 1][j]))
    le = new_obj("lens", bm)
    sw = le.modifiers.new("wrap", "SHRINKWRAP")
    sw.target = ob
    sw.wrap_method = "PROJECT"
    sw.use_project_x = True
    sw.use_negative_direction = True
    sw.use_positive_direction = True
    sw.offset = 0.006
    apply_mods(le)
    # drop any part of the lens whose ray missed the body (it stays out on the start plane)
    bm = bmesh.new()
    bm.from_mesh(le.data)
    bad = [v for v in bm.verts if abs(v.co.x) > 2.9]
    bmesh.ops.delete(bm, geom=bad, context="VERTS")
    bm.to_mesh(le.data)
    bm.free()
    set_mat(le, m)
    for p in le.data.polygons:
        p.use_smooth = True
    if front > 0:
        le.data.flip_normals() if le.data.polygons[0].normal.x < 0 else None
    elif le.data.polygons[0].normal.x > 0:
        le.data.flip_normals()
    return le


# ---------------------------------------------------------------- parts
def box(name, size, loc, m, bevel=0.0, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = size
    bpy.ops.object.transform_apply(scale=True)
    if bevel:
        bv = ob.modifiers.new("bev", "BEVEL")
        bv.width = bevel
        bv.segments = 1 if LOW else 3
        apply_mods(ob)
    set_mat(ob, m)
    for p in ob.data.polygons:
        p.use_smooth = bevel > 0
    return ob


def wheel(M, loc, r, width, side):
    parts = []
    bpy.ops.mesh.primitive_cylinder_add(vertices=12 if LOW else 28, radius=r, depth=width, location=loc, rotation=(math.pi / 2, 0, 0))
    t = bpy.context.active_object
    if not LOW:
        bv = t.modifiers.new("bev", "BEVEL")
        bv.width = 0.045
        bv.segments = 3
        apply_mods(t)
    set_mat(t, M["tire"])
    for p in t.data.polygons:
        p.use_smooth = True
    parts.append(t)
    # rim: a dished disc with five spokes standing out of a dark centre
    rl = (loc[0], loc[1] + side * (width / 2 + 0.002), loc[2])
    bpy.ops.mesh.primitive_cylinder_add(vertices=12 if LOW else 28, radius=r * 0.64, depth=0.02, location=rl, rotation=(math.pi / 2, 0, 0))
    d = bpy.context.active_object
    set_mat(d, M["rim"] if LOW else M["trim"])
    parts.append(d)
    if LOW:
        return parts
    for k in range(0 if LOW else 5):
        a = k * 2 * math.pi / 5
        sp = box("spoke", (0.05, 0.03, r * 0.6), (rl[0] + math.sin(a) * r * 0.3, rl[1] + side * 0.01, rl[2] + math.cos(a) * r * 0.3),
                 M["rim"], rot=(0, a, 0))
        parts.append(sp)
    bpy.ops.mesh.primitive_torus_add(major_radius=r * 0.62, minor_radius=0.022, location=(rl[0], rl[1] + side * 0.01, rl[2]),
                                     rotation=(math.pi / 2, 0, 0), major_segments=28, minor_segments=6)
    ring = bpy.context.active_object
    set_mat(ring, M["rim"])
    parts.append(ring)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.06, depth=0.04, location=(rl[0], rl[1] + side * 0.02, rl[2]), rotation=(math.pi / 2, 0, 0))
    hub = bpy.context.active_object
    set_mat(hub, M["rim"])
    parts.append(hub)
    return parts


def plate(M, x, z, facing, text):
    """Taiwan-style white plate with black characters (made-up numbers)."""
    parts = [box("plate", (0.012, 0.38, 0.16), (x, 0, z), M["plate"], bevel=0.008)]
    if LOW:
        return parts
    bpy.ops.object.text_add(location=(x + facing * 0.008, 0, z - 0.03))
    t = bpy.context.active_object
    t.data.body = text
    t.data.size = 0.085
    t.data.align_x = "CENTER"
    t.data.extrude = 0.002
    t.rotation_euler = (math.pi / 2, 0, math.pi / 2 if facing > 0 else -math.pi / 2)
    bpy.ops.object.convert(target="MESH")
    set_mat(t, M["plate_text"])
    parts.append(t)
    return parts


def surface_y(ob, x, z, side):
    """Where the body's side surface is at (x, z), found by casting a ray inwards."""
    o = Vector((x, side * 3.0, z))
    ok, loc, n, i = ob.ray_cast(o, Vector((0, -side, 0)))
    return loc.y if ok else side * 0.8


def surface_x(ob, y, z, front):
    o = Vector((front * 4.0, y, z))
    ok, loc, n, i = ob.ray_cast(o, Vector((-front, 0, 0)))
    return loc.x if ok else front * 2.0


def driver(M, x, y, z, helmet=None):
    """A seated person: head, hair, neck, torso and arms reaching forward."""
    parts = []
    bpy.ops.mesh.primitive_uv_sphere_add(segments=8 if LOW else 16, ring_count=5 if LOW else 10, radius=0.105, location=(x, y, z + 0.62))
    h = bpy.context.active_object
    h.scale = (1.05, 0.9, 1.15)
    set_mat(h, M["skin"])
    parts.append(h)
    if helmet is not None:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=0.15, location=(x - 0.01, y, z + 0.66))
        hm = bpy.context.active_object
        hm.scale = (1.08, 0.95, 1.0)
        set_mat(hm, helmet)
        parts.append(hm)
        parts.append(box("visor", (0.02, 0.2, 0.08), (x + 0.14, y, z + 0.63), M["glass"], bevel=0.01))
    else:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=8 if LOW else 16, ring_count=5 if LOW else 10, radius=0.112, location=(x - 0.02, y, z + 0.665))
        hr = bpy.context.active_object
        hr.scale = (1.05, 0.95, 0.9)
        set_mat(hr, M["hair"])
        parts.append(hr)
    parts.append(box("torso", (0.24, 0.38, 0.5), (x - 0.03, y, z + 0.27), M["cloth"], bevel=0.07))
    for s in (1, -1):
        parts.append(box("arm", (0.42, 0.09, 0.09), (x + 0.2, y + s * 0.19, z + 0.3), M["cloth"], bevel=0.035, rot=(0, 0.45, 0)))
        parts.append(box("hand", (0.08, 0.07, 0.06), (x + 0.42, y + s * 0.19, z + 0.2), M["skin"], bevel=0.02))
        parts.append(box("thigh", (0.44, 0.15, 0.14), (x + 0.2, y + s * 0.1, z + 0.02), M["cloth"], bevel=0.05))
    return parts


def lamp_on_body(ob, M, name, x0, x1, z0, z1, side, front, m, inset=0.0):
    """A light lens hugging the body corner: a thin bevelled slab placed by ray casts."""
    xc = (x0 + x1) / 2
    zc = (z0 + z1) / 2
    yc = side * (abs(surface_y(ob, xc, zc, side)) - 0.12 - inset)
    xs = surface_x(ob, yc, zc, front)
    return box(name, (abs(x1 - x0) * 0.4 + 0.03, 0.26, abs(z1 - z0)), (xs - front * 0.01, yc, zc), m, bevel=0.012)


# ---------------------------------------------------------------- cars
SPECS = {
    # fractions u run from the front bumper (0) to the rear bumper (1)
    "sedan": dict(L=4.63, W=1.78, r=0.31, axles=(1.38, -1.32), cabin=(0.3, 0.82), pillars=(0.57,),
                  ws=(0.27, 0.46), rw=(0.66, 0.84), plate="AKN-6203", lamp_f=(0.66, 0.78), lamp_r=(0.82, 0.96), grille=(0.38, 0.58),
                  w=[(0, 0.80), (0.06, 0.885), (0.5, 0.89), (0.94, 0.875), (1, 0.82)],
                  wr=[(0, 0.6), (0.3, 0.66), (0.55, 0.7), (0.8, 0.66), (1, 0.6)],
                  zb=[(0, 0.27), (0.07, 0.19), (0.93, 0.19), (1, 0.3)],
                  belt=[(0, 0.72), (0.06, 0.8), (0.29, 0.92), (0.8, 0.99), (0.95, 0.98), (1, 0.9)],
                  top=[(0, 0.72), (0.06, 0.81), (0.28, 0.93), (0.46, 1.43), (0.64, 1.45), (0.84, 1.05), (0.93, 1.0), (1, 0.9)]),
    "hatch": dict(L=4.15, W=1.73, r=0.30, axles=(1.32, -1.22), cabin=(0.3, 0.88), pillars=(0.58,),
                  ws=(0.24, 0.42), rw=(0.87, 0.96), plate="BFR-2871",
                  w=[(0, 0.78), (0.08, 0.86), (0.5, 0.865), (0.95, 0.85), (1, 0.8)],
                  wr=[(0, 0.6), (0.3, 0.67), (0.6, 0.69), (0.9, 0.66), (1, 0.62)],
                  zb=[(0, 0.32), (0.08, 0.2), (0.93, 0.2), (1, 0.34)],
                  belt=[(0, 0.64), (0.08, 0.8), (0.3, 0.94), (0.9, 1.02), (1, 0.98)],
                  top=[(0, 0.62), (0.08, 0.8), (0.24, 0.93), (0.42, 1.48), (0.8, 1.5), (0.92, 1.4), (0.97, 1.1), (1, 0.98)]),
    "suv": dict(L=4.60, W=1.86, r=0.36, axles=(1.42, -1.27), cabin=(0.3, 0.9), pillars=(0.55, 0.78),
                ws=(0.23, 0.4), rw=(0.88, 0.97), plate="RCD-5530",
                w=[(0, 0.84), (0.08, 0.92), (0.5, 0.93), (0.95, 0.92), (1, 0.86)],
                wr=[(0, 0.66), (0.3, 0.74), (0.6, 0.76), (0.92, 0.73), (1, 0.7)],
                zb=[(0, 0.42), (0.08, 0.27), (0.93, 0.27), (1, 0.44)],
                belt=[(0, 0.82), (0.08, 0.98), (0.3, 1.08), (0.9, 1.14), (1, 1.1)],
                top=[(0, 0.8), (0.08, 0.98), (0.23, 1.08), (0.41, 1.66), (0.85, 1.69), (0.95, 1.6), (0.985, 1.25), (1, 1.1)]),
    "mpv": dict(L=4.26, W=1.70, r=0.30, axles=(1.38, -1.17), cabin=(0.22, 0.93), pillars=(0.45, 0.7),
                ws=(0.12, 0.3), rw=(0.92, 0.985), plate="BLK-1692",
                w=[(0, 0.78), (0.08, 0.84), (0.5, 0.85), (0.96, 0.84), (1, 0.8)],
                wr=[(0, 0.66), (0.2, 0.74), (0.6, 0.76), (0.95, 0.75), (1, 0.72)],
                zb=[(0, 0.33), (0.07, 0.21), (0.94, 0.21), (1, 0.34)],
                belt=[(0, 0.7), (0.07, 0.86), (0.2, 0.98), (0.92, 1.04), (1, 1.0)],
                top=[(0, 0.7), (0.07, 0.88), (0.12, 1.0), (0.32, 1.68), (0.92, 1.7), (0.975, 1.6), (1, 1.0)]),
    "truck": dict(L=4.70, W=1.70, r=0.33, axles=(1.25, -1.35), cabin=(0.05, 0.3), pillars=(), uend=0.34,
                  ws=(0.0, 0.1), rw=(2, 2), plate="KLC-0836",
                  w=[(0, 0.82), (0.05, 0.85), (1, 0.85)],
                  wr=[(0, 0.75), (0.1, 0.78), (1, 0.78)],
                  zb=[(0, 0.42), (0.03, 0.4), (1, 0.4)],
                  belt=[(0, 1.02), (0.04, 1.1), (1, 1.12)],
                  top=[(0, 1.02), (0.03, 1.3), (0.09, 1.95), (0.3, 1.98), (1, 1.98)]),
}
SPECS["taxi"] = dict(SPECS["sedan"], plate="TDA-7319")


def build_car(name):
    clear_scene()
    M = materials()
    spec = SPECS[name]
    ob = body(spec, M)
    parts = [ob]
    L, W, r = spec["L"], spec["W"], spec["r"]
    for wx in spec["axles"]:
        for side in (1, -1):
            parts += wheel(M, (wx, side * (W / 2 - 0.12), r), r, 0.2, side)
    front, back = L / 2, -L / 2
    zf = curve(spec["belt"], 0.06) - 0.12
    zr = curve(spec["belt"], 0.97) - 0.08
    hw = W / 2
    lf = spec.get("lamp_f", (zf - 0.06, zf + 0.06))
    lr = spec.get("lamp_r", (zr - 0.07, zr + 0.07))
    gz = spec.get("grille", (lf[0] - 0.22, lf[0] - 0.04))
    parts.append(lens(ob, M, M["trim"], [(-hw + 0.5, gz[0]), (hw - 0.5, gz[0]), (hw - 0.42, gz[1]), (-hw + 0.42, gz[1])], 1, nu=12, nv=3))
    for side in (1, -1):
        y0, y1 = side * (hw - 0.47), side * (hw - 0.06)
        parts.append(lens(ob, M, M["lamp_front"], [(y0, lf[0] + 0.02), (y1, lf[0] + 0.05), (y1, lf[1]), (y0, lf[1] - 0.03)], 1))
        parts.append(lens(ob, M, M["lamp_amber"], [(side * (hw - 0.32), lf[0] - 0.08), (side * (hw - 0.08), lf[0] - 0.07), (side * (hw - 0.08), lf[0] - 0.03), (side * (hw - 0.32), lf[0] - 0.04)], 1, nu=6, nv=2))
        parts.append(lens(ob, M, M["lamp_rear"], [(side * (hw - 0.42), lr[0]), (side * (hw - 0.03), lr[0]), (side * (hw - 0.03), lr[1]), (side * (hw - 0.42), lr[1] - 0.02)], -1))
        # door mirror
        mx = front - L * spec["cabin"][0] - 0.12
        mz = curve(spec["belt"], spec["cabin"][0] + 0.02) + 0.06
        my = abs(surface_y(ob, mx, mz - 0.05, side))
        parts.append(box("mirror", (0.12, 0.2, 0.13), (mx, side * (my + 0.09), mz), M["paint"], bevel=0.04))
        parts.append(box("mirror_glass", (0.01, 0.17, 0.1), (mx - 0.065, side * (my + 0.1), mz), M["chrome"]))
        # door handles
        for hu in (0.45, 0.62) if name != "truck" else (0.2,):
            hx = front - L * hu
            hz = curve(spec["belt"], hu) - 0.08
            hy = abs(surface_y(ob, hx, hz, side))
            parts.append(box("handle", (0.16, 0.02, 0.03), (hx, side * (hy + 0.004), hz), M["trim"], bevel=0.008))
    # grille and number plates
    px = surface_x(ob, 0, curve(spec["zb"], 0.02) + 0.18, 1)
    parts += plate(M, px + 0.012, curve(spec["zb"], 0.02) + 0.18, 1, spec["plate"])
    if name != "truck":
        rx = surface_x(ob, 0, zr - 0.2, -1)
        parts += plate(M, rx - 0.012, zr - 0.2, -1, spec["plate"])
    # cabin inside: dark shell, two front seats, someone at the wheel (right-hand traffic: left seat)
    c0, c1 = spec["cabin"]
    xa = front - L * (c0 + 0.1)
    floor = curve(spec["zb"], 0.5) + 0.08
    hip_z = curve(spec["zb"], 0.5) + (0.3 if name != "truck" else 0.42)
    seat_x = xa - 0.55 if name != "truck" else front - L * 0.2
    for s in (1, -1):
        parts.append(box("seat", (0.5, 0.5, 0.14), (seat_x, s * 0.38, hip_z - 0.16), M["seat"], bevel=0.04))
        parts.append(box("seat_back", (0.13, 0.5, 0.66), (seat_x - 0.27, s * 0.38, hip_z + 0.2), M["seat"], bevel=0.05, rot=(0, -0.2, 0)))
    parts.append(box("dash", (0.45, W - 0.35, 0.22), (xa + 0.05, 0, curve(spec["belt"], c0 + 0.02) - 0.08), M["interior"], bevel=0.05))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.18, minor_radius=0.018, location=(seat_x + 0.47, 0.38, hip_z + 0.27),
                                     rotation=(0, math.pi / 2 - 0.45, 0), major_segments=24, minor_segments=6)
    wr_ = bpy.context.active_object
    set_mat(wr_, M["trim"])
    parts.append(wr_)
    parts.append(box("column", (0.32, 0.06, 0.06), (seat_x + 0.62, 0.38, hip_z + 0.2), M["trim"], rot=(0, -0.45, 0)))
    who = None if LOW else person(name, (seat_x - 0.04, 0.38, hip_z), (0.46, 0.16, 0.27), 256)
    parts += who if who else driver(M, seat_x - 0.02, 0.38, hip_z - 0.1)
    if name == "taxi":
        rt = curve(spec["top"], 0.52)
        parts.append(box("taxi_sign", (0.42, 0.24, 0.14), (front - L * 0.5, 0, rt + 0.07), M["sign"], bevel=0.03))
    if name == "truck":
        bed_x0, bed_x1 = front - L * 0.36, back
        bz = 0.75
        parts.append(box("bed", (bed_x0 - bed_x1, W, 0.08), ((bed_x0 + bed_x1) / 2, 0, bz), M["trim"]))
        for s in (1, -1):
            parts.append(box("side_gate", (bed_x0 - bed_x1, 0.04, 0.42), ((bed_x0 + bed_x1) / 2, s * (W / 2 - 0.02), bz + 0.25), M["paint"], bevel=0.01))
        parts.append(box("tail_gate", (0.04, W, 0.42), (bed_x1 + 0.02, 0, bz + 0.25), M["paint"], bevel=0.01))
        parts.append(box("cargo", (1.3, 1.2, 0.6), ((bed_x0 + bed_x1) / 2 + 0.2, 0, bz + 0.34), M["cargo"], bevel=0.03))
        parts.append(box("chassis", (bed_x0 - bed_x1, 0.8, 0.18), ((bed_x0 + bed_x1) / 2, 0, 0.55), M["trim"]))
        for s in (1, -1):
            parts.append(box("tail_r", (0.04, 0.2, 0.1), (bed_x1 - 0.01, s * 0.7, 0.62), M["lamp_rear"]))
        parts += plate(M, bed_x1 - 0.02, 0.45, -1, spec["plate"])
    return finish(name, parts)


def build_scooter(name="scooter"):
    """A 125cc step-through scooter with its rider in a helmet."""
    clear_scene()
    M = materials()
    parts = []
    r = 0.24
    for x in (0.62, -0.58):
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=r, depth=0.11, location=(x, 0, r), rotation=(math.pi / 2, 0, 0))
        t = bpy.context.active_object
        bv = t.modifiers.new("bev", "BEVEL")
        bv.width = 0.035
        bv.segments = 3
        apply_mods(t)
        set_mat(t, M["tire"])
        parts.append(t)
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=r * 0.6, depth=0.12, location=(x, 0, r), rotation=(math.pi / 2, 0, 0))
        h = bpy.context.active_object
        set_mat(h, M["rim"])
        parts.append(h)
    # body shell: a lofted tube from the front apron to the tail
    bm = bmesh.new()
    st = [(0.78, 0.48, 0.11, 0.62), (0.7, 0.36, 0.17, 1.02), (0.55, 0.3, 0.2, 1.05), (0.42, 0.28, 0.12, 0.36),
          (0.1, 0.27, 0.15, 0.34), (-0.05, 0.3, 0.2, 0.72), (-0.35, 0.36, 0.2, 0.84), (-0.7, 0.5, 0.16, 0.8), (-0.88, 0.64, 0.08, 0.76)]
    rings = []
    for x, z0, w, z1 in st:
        ring = []
        for k in range(12):
            a = k / 12 * 2 * math.pi
            ring.append(bm.verts.new((x, math.sin(a) * w, (z0 + z1) / 2 - math.cos(a) * (z1 - z0) / 2)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(12):
            bm.faces.new((a[k], a[(k + 1) % 12], b[(k + 1) % 12], b[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    sh = new_obj("shell", bm)
    set_mat(sh, M["paint"])
    sd = sh.modifiers.new("sub", "SUBSURF")
    sd.levels = 1 if LOW else 2
    apply_mods(sh)
    for p in sh.data.polygons:
        p.use_smooth = True
    parts.append(sh)
    parts.append(box("seat", (0.66, 0.3, 0.1), (-0.3, 0, 0.86), M["seat"], bevel=0.04))
    parts.append(box("floor", (0.36, 0.34, 0.05), (0.2, 0, 0.36), M["trim"], bevel=0.01))
    parts.append(box("fork", (0.05, 0.06, 0.62), (0.66, 0, 0.62), M["trim"], rot=(0, -0.35, 0)))
    parts.append(box("stem", (0.36, 0.14, 0.09), (0.47, 0, 1.03), M["paint"], bevel=0.035, rot=(0, 0.2, 0)))
    parts.append(box("bars", (0.06, 0.68, 0.05), (0.32, 0, 1.09), M["trim"], bevel=0.02))
    for sgn in (1, -1):
        parts.append(box("grip", (0.05, 0.12, 0.05), (0.32, sgn * 0.33, 1.09), M["tire"], bevel=0.02))
        parts.append(box("mirror", (0.03, 0.1, 0.07), (0.34, sgn * 0.32, 1.34), M["chrome"], bevel=0.015))
        parts.append(box("mirror_arm", (0.015, 0.015, 0.24), (0.33, sgn * 0.31, 1.21), M["trim"]))
    parts.append(box("headlamp", (0.06, 0.2, 0.1), (0.71, 0, 0.92), M["lamp_front"], bevel=0.03))
    parts.append(box("tail", (0.04, 0.18, 0.07), (-0.89, 0, 0.76), M["lamp_rear"], bevel=0.015))
    parts.append(box("box", (0.28, 0.32, 0.26), (-0.72, 0, 1.06), M["trim"], bevel=0.05))
    parts += plate(M, -0.93, 0.6, -1, "MKR-3082")[:1]
    helmet = mat("helmet", (0.85, 0.85, 0.85) if name == "scooter" else (0.1, 0.1, 0.11), 0.3, clear=1.0)
    who = person(name, (-0.13, 0, 0.94), (0.44, 0.31, 0.15), 256 if LOW else 512, helmet=helmet, ratio=0.12 if LOW else 0.4)
    if who:
        parts += who
    else:
        parts += driver(M, -0.2, 0, 0.82, helmet=helmet)
        for s in (1, -1):
            parts.append(box("shin", (0.12, 0.12, 0.4), (0.18, s * 0.13, 0.58), M["cloth"], bevel=0.04, rot=(0, 0.2, 0)))
            parts.append(box("shoe", (0.24, 0.1, 0.08), (0.26, s * 0.13, 0.4), M["trim"], bevel=0.03))
    if name == "scooter":
        parts = [p for p in parts if p.name != "box"]
    return finish(name, parts)


def finish(name, parts):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Godot is Y-up with -Z forward; the glTF exporter turns Z-up into Y-up, then we turn
    # the car so its nose points down -Z
    ob.rotation_euler = (0, 0, math.pi / 2)
    bpy.ops.object.transform_apply(rotation=True)
    path = os.path.join(OUT, name + ("_far" if LOW else "") + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_image_format="WEBP", export_image_quality=80)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("done", path, "tris", tris, "kb", os.path.getsize(path) // 1024, flush=True)


LOW = False
for LOW in (False, True):
    for n in ["sedan", "hatch", "suv", "mpv", "taxi", "truck", "scooter", "scooter_m"]:
        if ONLY and n not in ONLY:
            continue
        if n.startswith("scooter"):
            build_scooter(n)
        else:
            build_car(n)
