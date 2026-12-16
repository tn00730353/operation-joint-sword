"""Pose one of the game's scanned people (Rocketbox, MIT) as a driver or scooter rider and
freeze them into a plain mesh, for car_build.py.

The person comes from the converted GLB in godot/assets/people: its "sit" clip seats them,
then IK pulls the hands to the wheel or the handlebars. The result faces +X with the hips
at the origin, ready to drop onto a seat.
"""
import math
import bpy
from mathutils import Vector


def _shrink_images(objs, size):
    done = set()
    for o in objs:
        for m in o.data.materials:
            if not m or not m.use_nodes:
                continue
            for n in m.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and n.image.name not in done:
                    im = n.image
                    done.add(im.name)
                    if max(im.size) > size:
                        im.scale(size, size)
                        im.pack()


def bake(glb, hands, size=512, ratio=0.4, frame=30, tag="rider"):
    """hands: (forward, side, up) of the left hand relative to the hips; right is mirrored."""
    before = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=glb)
    new = [o for o in bpy.context.scene.objects if o not in before]
    arm = next(o for o in new if o.type == "ARMATURE")
    meshes = [o for o in new if o.type == "MESH" and o.find_armature() == arm]
    for o in new:
        if o not in meshes and o is not arm:
            bpy.data.objects.remove(o)
    new = [arm] + meshes
    ad = arm.animation_data
    sit = bpy.data.actions["sit"]
    for t in list(ad.nla_tracks):
        ad.nla_tracks.remove(t)
    ad.action = sit
    if hasattr(ad, "action_slot") and sit.slots:
        ad.action_slot = sit.slots[0]
    bpy.context.scene.frame_set(frame)
    bpy.context.view_layer.update()
    pb = arm.pose.bones
    W = arm.matrix_world
    hips = W @ pb["Bip01 Pelvis"].head
    knee = (W @ pb["Bip01 L Calf"].head + W @ pb["Bip01 R Calf"].head) / 2
    fwd = Vector((knee.x - hips.x, knee.y - hips.y, 0)).normalized()
    left_dir = (W @ pb["Bip01 L Thigh"].head - W @ pb["Bip01 R Thigh"].head)
    left_dir.z = 0
    left_dir.normalize()
    up = Vector((0, 0, 1))
    # hands onto the wheel or bars: two-bone IK solved here, elbows down and out
    from mathutils import Matrix
    Wi = W.inverted()

    def turn(bone, pivot, v_old, v_new):
        q = v_old.rotation_difference(v_new)
        m = Matrix.Translation(pivot) @ q.to_matrix().to_4x4() @ Matrix.Translation(-pivot)
        pb[bone].matrix = m @ pb[bone].matrix
        bpy.context.view_layer.update()

    for key in ("L", "R"):
        side = 1 if (W @ pb["Bip01 %s UpperArm" % key].head - hips).dot(left_dir) > 0 else -1
        T = Wi @ (hips + fwd * hands[0] + left_dir * hands[1] * side + up * hands[2])
        S = pb["Bip01 %s UpperArm" % key].head.copy()
        E = pb["Bip01 %s Forearm" % key].head.copy()
        H = pb["Bip01 %s Hand" % key].head.copy()
        la, lb = (E - S).length, (H - E).length
        d = min((T - S).length, la + lb - 0.01)
        n = (T - S).normalized()
        x = (la * la - lb * lb + d * d) / (2 * d)
        h = math.sqrt(max(la * la - x * x, 0.0))
        pole = Wi.to_3x3() @ (-up * 0.8 + left_dir * side * 0.5 - fwd * 0.15)
        perp = (pole - n * pole.dot(n)).normalized()
        E2 = S + n * x + perp * h
        turn("Bip01 %s UpperArm" % key, S, E - S, E2 - S)
        E = pb["Bip01 %s Forearm" % key].head.copy()
        H = pb["Bip01 %s Hand" % key].head.copy()
        turn("Bip01 %s Forearm" % key, E, H - E, (S + n * d) - E)
    bpy.context.view_layer.update()
    import os
    if os.environ.get("RB_DEBUG"):
        for key in ("L", "R"):
            print("hand", key, tuple(round(v, 2) for v in (W @ pb["Bip01 %s Hand" % key].head - hips)),
                  "fwd", tuple(round(v, 2) for v in fwd), "left", tuple(round(v, 2) for v in left_dir))
    head = W @ pb["Bip01 Head"].head
    # freeze the pose into the mesh
    out = []
    for o in meshes:
        bpy.context.view_layer.objects.active = o
        for x in bpy.context.selected_objects:
            x.select_set(False)
        o.select_set(True)
        for md in list(o.modifiers):
            if md.type == "ARMATURE":
                bpy.ops.object.modifier_apply(modifier=md.name)
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
        dec = o.modifiers.new("dec", "DECIMATE")
        dec.ratio = ratio
        bpy.ops.object.modifier_apply(modifier="dec")
        out.append(o)
    for o in new:
        if o not in out:
            bpy.data.objects.remove(o)
    # face +X with the hips at the origin
    ang = math.atan2(fwd.y, fwd.x)
    for o in out:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in out:
        me = o.data
        for v in me.vertices:
            p = v.co - hips
            c, s = math.cos(-ang), math.sin(-ang)
            v.co = Vector((p.x * c - p.y * s, p.x * s + p.y * c, p.z))
        me.update()
        o.name = tag
    _shrink_images(out, size)
    hp = head - hips
    c, s = math.cos(-ang), math.sin(-ang)
    head_local = Vector((hp.x * c - hp.y * s, hp.x * s + hp.y * c, hp.z))
    return out, head_local
