extends Node3D
## Authored rest transforms in metres: -Z forward, +Y up, +X actor-right.
## No imported assets, textures, dynamic bodies, world queries or external callbacks.
const L_THIGH := 0.435
const L_SHIN := 0.43
const L_ARM := 0.275
const L_FOREARM := 0.265
const ANKLE_Y := 0.083
const HIP_Y := 0.932
const SEAT_OFFSET := Vector3(0, -0.115, 0)
const SOLE_OFFSET := Vector3(0, -ANKLE_Y, -0.055)
const GRIP_OFFSET := Vector3(0, -0.105, 0)
const BONES := ["pelvis", "spine", "chest", "neck", "head",
    "upper_arm_l", "forearm_l", "hand_l", "upper_arm_r", "forearm_r", "hand_r",
    "thigh_l", "shin_l", "foot_l", "toe_l", "thigh_r", "shin_r", "foot_r", "toe_r"]
const PARENTS := [-1, 0, 1, 2, 3, 2, 5, 6, 2, 8, 9, 0, 11, 12, 13, 0, 15, 16, 17]
const REST := [Vector3(0,HIP_Y,0), Vector3(0,0.13,0), Vector3(0,0.23,0),
    Vector3(0,0.188,0), Vector3(0,0.068,0),
    Vector3(-0.204,0.125,0), Vector3(0,-L_ARM,0), Vector3(0,-L_FOREARM,0),
    Vector3(0.204,0.125,0), Vector3(0,-L_ARM,0), Vector3(0,-L_FOREARM,0),
    Vector3(-0.101,0,0), Vector3(0,-L_THIGH,0), Vector3(0,-L_SHIN,0), Vector3(0,-0.016,-0.123),
    Vector3(0.101,0,0), Vector3(0,-L_THIGH,0), Vector3(0,-L_SHIN,0), Vector3(0,-0.016,-0.123)]
const PALETTE := {
    &"jacket": Color("#26796f"), &"jacket_shadow": Color("#19584f"),
    &"canvas": Color("#b39e71"), &"canvas_shadow": Color("#8d7e5d"),
    &"sole": Color("#202d36"), &"boot": Color("#435663"),
    &"skin": Color("#b87f58"), &"skin_shadow": Color("#9d654a"),
    &"hair": Color("#35312d"), &"trim": Color("#e4b66b"),
    &"face": Color("#353233")
}
var skeleton: Skeleton3D
var pose_globals: Array[Transform3D] = []
var sockets: Dictionary = {}
var surfaces: Array[MeshInstance3D] = []
var materials: Dictionary = {}
var visuals: Dictionary = {}
var attachments: Array[BoneAttachment3D] = []

func _ready() -> void:
    skeleton = Skeleton3D.new()
    skeleton.name = "Skeleton3D"
    add_child(skeleton)
    for i in BONES.size():
        skeleton.add_bone(BONES[i])
        skeleton.set_bone_parent(i, PARENTS[i])
        skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, REST[i]))
        pose_globals.append(Transform3D.IDENTITY)
    skeleton.reset_bone_poses()
    add_socket("head_look", 4, Vector3(0, 0.107, -0.101))
    add_socket("grip_l", 7, GRIP_OFFSET)
    add_socket("grip_r", 10, GRIP_OFFSET)
    add_socket("sole_l", 13, SOLE_OFFSET)
    add_socket("sole_r", 17, SOLE_OFFSET)
    add_socket("seat_contact", 0, SEAT_OFFSET)
    make_shell()

func add_socket(socket_name: String, bone: int, point: Vector3) -> void:
    var attach := BoneAttachment3D.new()
    attach.bone_name = BONES[bone]
    attach.name = socket_name
    skeleton.add_child(attach)
    attachments.append(attach)
    var marker := Marker3D.new()
    marker.name = "Anchor"
    marker.position = point
    attach.add_child(marker)
    sockets[socket_name] = marker

func socket_in_rig(socket_name: String) -> Vector3:
    var marker := sockets[socket_name] as Marker3D
    var attach := marker.get_parent() as BoneAttachment3D
    return skeleton.get_bone_global_pose(attach.bone_idx) * marker.position

func bone_world(i: int, point: Vector3, basis := Basis.IDENTITY) -> void:
    var goal := Transform3D(basis, point)
    pose_globals[i] = goal
    var relative := goal if PARENTS[i] < 0 else pose_globals[PARENTS[i]].affine_inverse() * goal
    skeleton.set_bone_pose_position(i, relative.origin)
    skeleton.set_bone_pose_rotation(i, relative.basis.get_rotation_quaternion())

func apply() -> void:
    skeleton.force_update_all_bone_transforms()
    # Same-frame consumer sockets must match the post-blend pose even before
    # the normal Skeleton3D visual update signal at the next engine frame.
    for attachment in attachments:
        attachment.on_skeleton_update()

func mat(key: StringName) -> StandardMaterial3D:
    if not materials.has(key):
        var out := StandardMaterial3D.new()
        out.albedo_color = PALETTE[key]
        out.roughness = 0.87
        materials[key] = out
    return materials[key]

func part(bone: int, label: String, primitive: PrimitiveMesh, loc: Vector3, color: StringName) -> void:
    if not visuals.has(bone):
        var attach := BoneAttachment3D.new()
        attach.bone_name = BONES[bone]
        attach.name = "visual_" + BONES[bone]
        skeleton.add_child(attach)
        attachments.append(attach)
        visuals[bone] = attach
    var item := MeshInstance3D.new()
    item.name = label
    primitive.material = mat(color)
    item.mesh = primitive
    item.position = loc
    visuals[bone].add_child(item)
    surfaces.append(item)

func box(bone: int, label: String, size: Vector3, loc: Vector3, color: StringName) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    part(bone, label, mesh, loc, color)

func loft(bone: int, label: String, upper: float, lower: float, width: float,
        depth: float, bottom_y: float, height: float, color: StringName) -> void:
    var mesh := CylinderMesh.new()
    mesh.top_radius = upper
    mesh.bottom_radius = lower
    mesh.height = height
    mesh.radial_segments = 6
    mesh.rings = 0
    var attach_index := surfaces.size()
    part(bone, label, mesh, Vector3(0, bottom_y + height * 0.5, 0), color)
    surfaces[attach_index].scale = Vector3(width, 1, depth)
    surfaces[attach_index].rotate_y(PI / 6.0)

func make_shell() -> void:
    loft(0, "hips", 0.157, 0.143, 1.17, 0.76, -0.115, 0.214, &"canvas_shadow")
    loft(1, "jacket_hem", 0.176, 0.159, 1.14, 0.76, -0.09, 0.35, &"jacket")
    loft(2, "jacket_yoke", 0.165, 0.186, 1.15, 0.70, 0.015, 0.174, &"jacket")
    box(2, "name_tab", Vector3(0.083, 0.035, 0.014), Vector3(-0.075,0.112,-0.115), &"trim")
    loft(3, "neck", 0.051, 0.06, 1, 0.94, -0.037, 0.120, &"skin_shadow")
    loft(4, "face", 0.091, 0.069, 1.08, 1.03, -0.019, 0.173, &"skin")
    loft(4, "hair", 0.079, 0.093, 1.11, 1.02, 0.126, 0.052, &"hair")
    box(4, "nose", Vector3(0.032,0.03,0.024), Vector3(0,0.067,-0.09), &"skin_shadow")
    for i in 2:
        var side := -1.0 if i == 0 else 1.0
        var suffix := "_l" if i == 0 else "_r"
        box(4, "eye" + suffix, Vector3(0.022,0.012,0.013), Vector3(side*0.04,0.095,-0.082), &"face")
        box(4, "ear" + suffix, Vector3(0.025,0.041,0.03), Vector3(side*0.083,0.062,0), &"skin_shadow")
        var arm := 5 + i * 3
        loft(arm, "rolled_sleeve" + suffix, 0.078, 0.064, 1, 1, -0.20, 0.243, &"jacket_shadow")
        loft(arm, "upper_arm" + suffix, 0.055, 0.052, 1, 1, -L_ARM, 0.130, &"skin")
        loft(arm + 1, "forearm" + suffix, 0.052, 0.042, 1, 1, -L_FOREARM, L_FOREARM, &"skin")
        box(arm + 2, "palm" + suffix, Vector3(0.081,0.112,0.051), Vector3(0,-0.049,0), &"skin_shadow")
        var leg := 11 + i * 4
        loft(leg, "thigh" + suffix, 0.101, 0.072, 1, 0.98, -L_THIGH - 0.015, L_THIGH + 0.025, &"canvas")
        loft(leg + 1, "shin" + suffix, 0.076, 0.058, 1, 0.94, -L_SHIN + 0.014, L_SHIN, &"canvas_shadow")
        box(leg + 2, "heel" + suffix, Vector3(0.129,0.114,0.171), Vector3(0,-0.012,-0.018), &"boot")
        box(leg + 2, "tread" + suffix, Vector3(0.131,0.025,0.174), Vector3(0,-0.0705,-0.018), &"sole")
        box(leg + 3, "toe" + suffix, Vector3(0.129,0.071,0.093), Vector3(0,-0.018,-0.014), &"boot")
        box(leg + 3, "toe_tread" + suffix, Vector3(0.131,0.025,0.095), Vector3(0,-0.0545,-0.013), &"sole")
