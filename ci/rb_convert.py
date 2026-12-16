"""Turn one Microsoft Rocketbox avatar (MIT) and a set of its animations into a game-ready GLB.

usage (Blender, or python with the bpy module):
  rb_convert.py <avatar.fbx> <textures dir> <out.glb> <meta.json> <name=anim.fbx>...

The avatar keeps its skeleton. Each animation FBX is imported, its action renamed after the
file (walk, idle, ...), trimmed to bone rotations plus the pelvis position (so one body's
proportions don't leak into another's), and added to the avatar. Textures are scaled down
for phones. meta.json gets, for walk and run clips, how fast the clip moves forward.
"""
import bpy, sys, os, json, math
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
AV, TEX, OUT, META = argv[0], argv[1], argv[2], argv[3]
ANIMS = argv[4:]
TEX_SIZE = {"color": 1024, "normal": 512, "opacity": 512}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps = 30
bpy.ops.import_scene.fbx(filepath=AV)
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
meshes = [o for o in bpy.data.objects if o.type == "MESH"]
for o in list(bpy.data.objects):
    if o.type == "EMPTY":
        bpy.data.objects.remove(o)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
arm.animation_data_clear()
# bake the centimetre scale into the data, keep one UV set and drop vertex colours
for o in [arm] + meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
for o in meshes:
    me = o.data
    while len(me.uv_layers) > 1:
        me.uv_layers.remove(me.uv_layers[-1])
    for a in list(me.color_attributes):
        me.color_attributes.remove(a)
bone_names = {b.name for b in arm.data.bones}

def fcurves_of(action):
    out = []
    for layer in getattr(action, "layers", []):
        for strip in layer.strips:
            for cb in strip.channelbags:
                out.append(cb)
    return out

def rest_rel(arm_obj, name):
    b = arm_obj.data.bones[name]
    return (b.parent.matrix_local.inverted() @ b.matrix_local) if b.parent else b.matrix_local.copy()

V_REST = {n: rest_rel(arm, n) for n in bone_names}
ROOT = next(b.name for b in arm.data.bones if b.parent is None)
V_REST_INV = {n: m.inverted() for n, m in V_REST.items()}
scene = bpy.context.scene
clips = {}
travel = {}
for spec in ANIMS:
    # "walk=/path/f_walk_neutral_01.max.fbx", or a bare path
    name, path = spec.split("=", 1) if "=" in spec else (os.path.splitext(os.path.basename(spec))[0], spec)
    before = set(bpy.data.objects)
    before_act = set(bpy.data.actions)
    bpy.ops.import_scene.fbx(filepath=path)
    new_objs = [o for o in bpy.data.objects if o not in before]
    new_acts = [a for a in bpy.data.actions if a not in before_act]
    src_arm = next((o for o in new_objs if o.type == "ARMATURE"), None)
    src = next((a for a in new_acts if a.name.startswith("Bip01") and "Footsteps" not in a.name), None)
    if src_arm is None or src is None:
        print("no action in", path)
        for o in new_objs:
            bpy.data.objects.remove(o)
        continue
    f0, f1 = int(src.frame_range[0]), int(src.frame_range[1])
    shared = [n for n in bone_names if n in src_arm.data.bones]
    a_rest = {n: rest_rel(src_arm, n) for n in shared}
    # the walk's pelvis height against this body's, so the hips sit at the right height
    scene.frame_set(f0)
    src_h = (src_arm.matrix_world @ src_arm.pose.bones[ROOT].head).z
    k = (arm.matrix_world @ arm.data.bones[ROOT].head_local).z / max(src_h, 1e-6) if "sit" not in name and "crouch" not in name else 1.0
    # turn every clip to the body's own rest facing, so one facing fix in the game fits all
    def _yaw(m3, axis):
        v = m3.col[axis]
        return math.atan2(v.y, v.x)
    rest_w = (arm.matrix_world @ arm.data.bones[ROOT].matrix_local).to_3x3()
    axis = max(range(3), key=lambda i: math.hypot(rest_w.col[i].x, rest_w.col[i].y))
    src_w0 = (src_arm.matrix_world @ src_arm.pose.bones[ROOT].matrix).to_3x3()
    turn_back = Matrix.Rotation(_yaw(rest_w, axis) - _yaw(src_w0, axis), 4, "Z")
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data_create()
    arm.animation_data.action = act
    for fr in range(f0, f1 + 1):
        scene.frame_set(fr)
        for n in shared:
            pb = arm.pose.bones[n]
            pb.rotation_mode = "QUATERNION"
            if n == ROOT:
                # the root bone goes through world space, so the clip's facing (kept on the
                # armature object in these files) carries over; forward travel is dropped
                ow = src_arm.matrix_world.translation
                w = turn_back @ Matrix.Translation(-Vector((ow.x, ow.y, 0))) @ src_arm.matrix_world @ src_arm.pose.bones[n].matrix
                loc, rot, _sc = w.decompose()
                loc = Vector((loc.x, loc.y, loc.z * k))
                want = arm.matrix_world.inverted() @ Matrix.LocRotScale(loc, rot, None)
                basis = arm.data.bones[n].matrix_local.inverted() @ want
                pb.location = basis.to_translation()
                pb.keyframe_insert("location", frame=fr - f0 + 1, group=n)
            else:
                basis = V_REST_INV[n] @ (a_rest[n] @ src_arm.pose.bones[n].matrix_basis)
            pb.rotation_quaternion = basis.to_quaternion()
            pb.keyframe_insert("rotation_quaternion", frame=fr - f0 + 1, group=n)
    arm.animation_data.action = None
    # the clip's own forward travel (kept on the armature object) gives its natural speed
    scene.frame_set(f0)
    p0 = src_arm.matrix_world.translation.copy()
    scene.frame_set(f1)
    p1 = src_arm.matrix_world.translation.copy()
    travel[name] = math.hypot(p1.x - p0.x, p1.y - p0.y) / max((f1 - f0) / 30.0, 1e-3)
    for o in new_objs:
        bpy.data.objects.remove(o)
    for a in new_acts:
        bpy.data.actions.remove(a)
    clips[name] = act

# NLA track per clip, so the glTF exporter writes them all
arm.animation_data_create()
for name, act in clips.items():
    tr = arm.animation_data.nla_tracks.new()
    tr.name = name
    st = tr.strips.new(name, int(act.frame_range[0]), act)
    st.name = name
    tr.mute = False

meta = {"clips": {}}
for name, act in clips.items():
    f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
    meta["clips"][name] = {"frames": f1 - f0, "seconds": round((f1 - f0) / 30.0, 3)}
    if travel.get(name, 0.0) > 0.2:
        meta["clips"][name]["speed"] = round(travel[name], 3)

# textures: smaller, and material settings that read well in Godot
for img in bpy.data.images:
    if not img.filepath:
        continue
    fn = os.path.basename(bpy.path.abspath(img.filepath)).replace("\\", "/").split("/")[-1]
    local = os.path.join(TEX, fn)
    if os.path.exists(local):
        img.filepath = local
        img.reload()
    if img.size[0] == 0:
        continue
    kind = "normal" if "normal" in fn else ("opacity" if "opacity" in fn else "color")
    s = TEX_SIZE[kind]
    if img.size[0] > s:
        img.scale(s, s)
    img.pack()
    img.name = os.path.splitext(fn)[0]

for m in bpy.data.materials:
    nt = m.node_tree
    bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
    if bsdf is None:
        continue
    # specular maps from 3ds Max don't translate; a plain roughness looks better
    for inp in ("Specular IOR Level", "Specular", "Roughness"):
        if inp in bsdf.inputs:
            for l in list(bsdf.inputs[inp].links):
                nt.links.remove(l)
    bsdf.inputs["Roughness"].default_value = 0.62 if "head" in m.name else 0.8
    for l in list(bsdf.inputs["Metallic"].links):
        nt.links.remove(l)
    bsdf.inputs["Metallic"].default_value = 0.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.35
    for n in list(nt.nodes):
        if n.type == "TEX_IMAGE" and n.image and "specular" in n.image.name:
            nt.nodes.remove(n)

for o in meshes:
    o.name = "body"
arm.name = "Rig"

bpy.ops.export_scene.gltf(
    filepath=OUT, export_format="GLB", export_animations=True,
    export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_frame_step=1,
    export_image_format="WEBP", export_image_quality=82, export_yup=True,
    export_skins=True, export_def_bones=False, export_optimize_animation_size=True,
    export_extras=False, export_apply=False)
json.dump(meta, open(META, "w"), indent=1)
print("done", OUT, meta)
