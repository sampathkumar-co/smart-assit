"""Build the student GLB with Blender, pinned MPFB source and MakeHuman eye assets."""
import argparse
from math import cos, pi, sin
from pathlib import Path
import sys

import addon_utils
import bpy
from mathutils import Quaternion, Vector

parser = argparse.ArgumentParser()
parser.add_argument("mpfb", type=Path)
parser.add_argument("makehuman", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--blend", type=Path)
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
sys.path.insert(0, str(args.mpfb.resolve() / "src"))

# MPFB's asset-building services can run headlessly from a source checkout.
user_dir = Path(bpy.utils.user_resource("CONFIG", path="mpfb", create=True))
bpy.utils.extension_path_user = lambda *_args, **_kwargs: str(user_dir)
addon_utils.enable("mpfb", default_set=True)
from mpfb.services.humanservice import HumanService
from mpfb.services.targetservice import TargetService

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
macro = TargetService.get_default_macro_info_dict()
macro.update(gender=1.0, age=.31, muscle=.37, weight=.51)
body = HumanService.create_human(macro_detail_dict=macro)
rig = HumanService.add_builtin_rig(body, "game_engine")
rig.name = "Student Rig"


def active(obj):
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)


def material(name, color, roughness=.77):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    return mat


def attach(obj, bone, mat):
    obj.data.materials.append(mat)
    for face in obj.data.polygons:
        face.use_smooth = True
    group = obj.vertex_groups.new(name=bone)
    group.add(range(len(obj.data.vertices)), 1.0, "REPLACE")
    obj.parent = rig
    modifier = obj.modifiers.new("Student skinning", "ARMATURE")
    modifier.object = rig
    return obj


def tube(name, points, radius, bone, mat):
    path = bpy.data.curves.new(name, "CURVE")
    path.dimensions = "3D"
    path.bevel_depth = radius
    path.bevel_resolution = 2
    path.resolution_u = 8
    spline = path.splines.new("BEZIER")
    spline.bezier_points.add(len(points) - 1)
    for handle, position in zip(spline.bezier_points, points):
        handle.co = position
        handle.handle_left_type = "AUTO"
        handle.handle_right_type = "AUTO"
    obj = bpy.data.objects.new(name, path)
    bpy.context.collection.objects.link(obj)
    active(obj)
    bpy.ops.object.convert(target="MESH")
    return attach(bpy.context.object, bone, mat)


def shell(name, center, size, bevel, bone, mat):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    modifier = obj.modifiers.new("Rounded seams", "BEVEL")
    modifier.width = bevel
    modifier.segments = 4
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    modifier = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    return attach(obj, bone, mat)


def ellipsoid(name, location, radii, bone, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = radii
    return attach(obj, bone, mat)


# Use the published eye mesh and its original iris texture.
eye_dir = args.makehuman.resolve() / "makehuman/data/eyes"
eyes = HumanService.add_mhclo_asset(str(eye_dir / "low-poly/low-poly.mhclo"), body,
                                    asset_type="Eyes", subdiv_levels=0)
if isinstance(eyes, tuple):
    eyes = eyes[0]
if eyes:
    eyes.name = "Iris and sclera"
    eyes.data.materials.clear()
    eye_mat = material("Brown iris texture", (1, 1, 1), .4)
    image = eye_mat.node_tree.nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(str(eye_dir / "materials/brown_eye.png"))
    eye_mat.node_tree.links.new(image.outputs["Color"], eye_mat.node_tree.nodes.get("Principled BSDF").inputs["Base Color"])
    eyes.data.materials.append(eye_mat)

skin = material("Warm skin", (.43, .225, .135), .53)
skin_shader = skin.node_tree.nodes.get("Principled BSDF")
skin_shader.inputs["Specular IOR Level"].default_value = .28
lips = material("Muted lip tone", (.35, .13, .102))
cloth = material("Oatmeal cotton", (.52, .425, .323))
ribbing = material("Ribbed cuffs and hem", (.37, .295, .221))
denim = material("Charcoal denim", (.063, .078, .088))
shoe = material("Canvas sneakers", (.045, .058, .067))
sole = material("Rubber sole", (.57, .54, .47))
pack = material("Backpack canvas", (.050, .075, .080))
pack_top = material("Backpack piping", (.094, .127, .128))
hair = material("Dark textured hair", (.037, .024, .017), .69)
hair_highlight = material("Hair highlights", (.058, .037, .023), .71)

active(body)
if body.data.shape_keys:
    bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
mask = next(m for m in body.modifiers if m.type == "MASK")
bpy.ops.object.modifier_move_up(modifier=mask.name)
bpy.ops.object.modifier_apply(modifier=mask.name)
body.name = "Student clothing and skin"
body.data.materials.clear()
for mat in (skin, lips, cloth, ribbing, denim, shoe, sole):
    body.data.materials.append(mat)

bones = rig.data.bones
neck = bones["neck_01"].head_local.z
top = max(v.co.z for v in body.data.vertices)
head_y = bones["head"].tail_local.y
wrist = bones["hand_l"].head_local.x
waist = bones["pelvis"].tail_local.z + .055
for face in body.data.polygons:
    x, y, z = sum((body.data.vertices[i].co for i in face.vertices), Vector()) / len(face.vertices)
    x = abs(x)
    if x >= wrist - .013:
        index = 0
    elif x > .28:
        index = 3 if x > wrist - .041 else 2
    elif z < .024:
        index = 6
    elif z < .105:
        index = 5
    elif z < waist:
        index = 4
    elif z < waist + .034:
        index = 3
    elif z < neck + .026:
        index = 2
    elif .133 < top - z < .158 and x < .027 and y < head_y - .073:
        index = 1
    else:
        index = 0
    face.material_index = index
    face.use_smooth = True

# Round out the garment silhouette around the anatomical mesh. Skin and hand
# vertices retain the original anatomy, while the sleeve ends keep their rig weights.
for vertex in body.data.vertices:
    x, y, z = vertex.co
    if waist < z < neck - .023 and abs(x) < .29:
        vertex.co.y *= 1.12
        vertex.co.x *= 1.06
    elif .12 < z < waist and abs(x) < .28:
        vertex.co.y *= 1.09
    elif abs(x) > .28 and abs(x) < wrist - .023:
        vertex.co.y += .006 if y < -.10 else -.003

# A fitted hood, drawstrings, pocket seam, and a backpack that follow the chest.
torso = "spine_03"
ellipsoid("Folded hood", (0, .063, neck - .015), (.135, .091, .076), torso, cloth)
front = -.111
for side in (-1, 1):
    s = side
    tube("Hood drawstring", [(s*.033, -.078, neck-.014), (s*.047, front, neck-.062),
                              (s*.044, front-.013, neck-.155)], .0036, torso, ribbing)
    tube("Shoulder strap", [(s*.113, .106, neck-.072), (s*.128, .021, neck-.048),
                             (s*.128, front, neck-.105), (s*.142, front-.003, neck-.222),
                             (s*.144, -.088, waist+.03)], .018, torso, pack)
tube("Kangaroo pocket seam", [(-.112, -.116, waist+.066), (-.068, -.136, waist+.048),
                              (.068, -.136, waist+.048), (.112, -.116, waist+.066)],
     .0042, torso, ribbing)
shell("Canvas backpack", (0, .147, 1.235), (.28, .162, .36), .07, torso, pack)
shell("Backpack front pocket", (0, .224, 1.177), (.219, .069, .159), .027, torso, pack_top)
tube("Carry loop", [(-.041, .109, 1.384), (-.031, .126, 1.428), (.031, .126, 1.428),
                    (.041, .109, 1.384)], .006, torso, pack)

for side in ("l", "r"):
    foot = bones[f"foot_{side}"].head_local
    x = foot.x
    # The cap hides toe outlines while keeping the upper ankle deformation.
    ellipsoid("Sneaker upper", (x, -.096, .048), (.069, .142, .052), f"foot_{side}", shoe)
    ellipsoid("Sneaker outsole", (x, -.106, .017), (.072, .145, .019), f"foot_{side}", sole)

# A single asymmetric scalp shell, plus tapered locks along the part.
vertices, faces = [], []
rows, segments = 13, 48
center_z = top - .09
for row in range(rows + 1):
    for index in range(segments):
        angle = 2 * pi * index / segments
        frontness = (1 + cos(angle)) / 2
        edge = 2.09 - .92 * frontness**4 + .12 * sin(angle * 2)
        t = .014 + edge * row / rows
        radius = 1 + .038 * sin(angle * 10 + t * 7) + .038 * cos(angle * 5 - t * 4)
        vertices.append((.097*radius*sin(t)*sin(angle), head_y-.099*radius*sin(t)*cos(angle),
                         center_z+.121*cos(t)+.006*sin(angle)*sin(t)))
for row in range(rows):
    for i in range(segments):
        a = row*segments+i
        b = row*segments+(i+1)%segments
        faces.append((b, a, a+segments, b+segments))
faces.append(tuple(range(segments)))
mesh = bpy.data.meshes.new("Swept scalp")
mesh.from_pydata(vertices, [], faces)
mesh.update()
obj = bpy.data.objects.new("Swept scalp", mesh)
bpy.context.collection.objects.link(obj)
attach(obj, "head", hair)
for i in range(7):
    x = -.063 + i*.013
    obj = ellipsoid("Swept front lock", (x, head_y-.077+.003*i, top-.009+.003*i),
                    (.022, .053, .025), "head", hair_highlight if i in (2,5) else hair)
    obj.rotation_euler.z = -.44


def rotation(bone, axis, angle):
    rest_axis = rig.data.bones[bone].matrix_local.to_3x3().inverted() @ Vector(axis)
    return Quaternion(rest_axis, angle)


# Key an in-place two-step cycle. Godot controls the collision body's travel.
x_axis, y_axis, z_axis = (1, 0, 0), (0, 1, 0), (0, 0, 1)
scene = bpy.context.scene
scene.render.fps = 30
scene.frame_start = 1
scene.frame_end = 37
for frame in range(1, 38, 3):
    phase = (frame - 1) * 2 * pi / 36
    poses = {
        "spine_03": rotation("spine_03", z_axis, .075*sin(phase)),
        "head": rotation("head", z_axis, -.045*sin(phase)),
    }
    for side, sign in (("l", 1), ("r", -1)):
        stride = sign * sin(phase)
        thigh, shin, foot = (f"{part}_{side}" for part in ("thigh", "calf", "foot"))
        arm, forearm = (f"{part}_{side}" for part in ("upperarm", "lowerarm"))
        poses[thigh] = rotation(thigh, y_axis, .095*sign) @ rotation(thigh, x_axis, .265*stride)
        poses[shin] = rotation(shin, x_axis, .08 + .38 * max(0, stride))
        poses[foot] = rotation(foot, x_axis, -.16*stride)
        poses[arm] = rotation(arm, y_axis, .59*sign) @ rotation(arm, x_axis, -.205*stride)
        poses[forearm] = rotation(forearm, x_axis, .48 + .17 * max(0, -stride))
    for name, quaternion in poses.items():
        bone = rig.pose.bones[name]
        bone.rotation_mode = "QUATERNION"
        bone.rotation_quaternion = quaternion
        bone.keyframe_insert(data_path="rotation_quaternion", frame=frame)
    pelvis = rig.pose.bones["pelvis"]
    pelvis.location = bones["pelvis"].matrix_local.to_3x3().inverted() @ Vector((0, 0, .019*(1-cos(2*phase))))
    pelvis.keyframe_insert(data_path="location", frame=frame)

rig.animation_data.action.name = "Walk"
active(body)
decimate = body.modifiers.new("Web mesh reduction", "DECIMATE")
decimate.ratio = .61
bpy.ops.object.modifier_move_up(modifier=decimate.name)
bpy.ops.object.modifier_apply(modifier=decimate.name)
scene.frame_set(1)
print("Student mesh:", len(body.data.vertices), "vertices;", len(rig.data.bones), "bones")
if args.blend:
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(args.blend.resolve()))
bpy.ops.export_scene.gltf(filepath=str(args.output.resolve()), export_format="GLB",
                          export_animations=True, export_animation_mode="ACTIONS",
                          export_image_format="JPEG", export_jpeg_quality=86)
