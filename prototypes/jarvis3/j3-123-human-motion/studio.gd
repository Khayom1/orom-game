extends Node3D
## Standalone demo host. CharacterBody/world collision is not part of the sample.
const InputFrame = preload("motion_input.gd")
const Readback = preload("motion_readback.gd")
const STATES := ["LOCOMOTION", "TAKEOFF", "AIR", "LAND", "LOWER", "SEATED", "RISE"]
const MODES := ["STAND", "WALK", "RUN", "JUMP", "SIT"]
const SEAT_POS := Vector3(0, 0.46, 0.08)
const END := 878
const GRIP_POS := Vector3(0.247, 1.02, -0.245)
const RIGHTS := ["", "REACH", "LIFT", "HOLD", "PHONE UP", "PHONE", "PHONE DOWN", "RETURN"]
const TICK_US := 16667
@export var seat_mat: StandardMaterial3D
@onready var animator = $HumanMotion
var step := 0
var token := 0
var paused := false
var elapsed := 0.0
var desk: Node3D
var phone: Node3D

func _ready() -> void:
    $Camera.look_at(Vector3(0,1.15,0))
    seat_block(Vector3(0.43,0.055,0.34), SEAT_POS + Vector3(0,-0.0275,0.085))
    for i in 4:
        seat_block(Vector3(0.047,0.405,0.047), Vector3(
            -0.167 if i % 2 == 0 else 0.167, 0.2025, 0.04 if i < 2 else 0.284))
    $Seat.hide()
    desk = Node3D.new()
    add_child(desk)
    shape(desk, Vector3(0.24,0.045,0.20), Vector3(0.25,0.935,-0.246), seat_mat)
    shape(desk, Vector3(0.035,0.91,0.035), Vector3(0.326,0.455,-0.175), seat_mat)
    desk.hide()
    phone = Node3D.new()
    add_child(phone)
    var casing := StandardMaterial3D.new()
    casing.albedo_color = Color("#d6a56e")
    var screen := StandardMaterial3D.new()
    screen.albedo_color = Color("#365b68")
    shape(phone, Vector3(0.062,0.113,0.021), Vector3.ZERO, casing)
    shape(phone, Vector3(0.047,0.087,0.003), Vector3(0,0.005,-0.012), screen)
    phone.hide()

func seat_block(size: Vector3, position_local: Vector3) -> void:
    shape($Seat, size, position_local, seat_mat)

func shape(owner_node: Node3D, size: Vector3, position_local: Vector3, material: StandardMaterial3D) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    mesh.material = material
    var m := MeshInstance3D.new()
    m.mesh = mesh
    m.position = position_local
    owner_node.add_child(m)

func _process(dt: float) -> void:
    if paused:
        return
    elapsed += minf(dt, 0.1)
    while elapsed > 1.0 / 60.0:
        elapsed -= 1.0 / 60.0
        demo_frame()

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_SPACE:
            paused = not paused
        elif event.keycode == KEY_R:
            reload.call_deferred()

func reload() -> void:
    get_tree().reload_current_scene()

func demo_frame() -> void:
    var packet := InputFrame.new()
    packet.delta_us = TICK_US
    if step >= 78 and step < 222:
        packet.speed_mps = 1.3
    elif step >= 222 and step < 322:
        packet.speed_mps = 3.6
    if step == 322:
        packet.command = InputFrame.Command.JUMP
    elif step == 429:
        packet.command = InputFrame.Command.SIT
        packet.has_seat = true
        packet.seat_local = SEAT_POS
    elif step == 580:
        packet.command = InputFrame.Command.STAND
    elif step == 641:
        packet.command = InputFrame.Command.PICKUP
        packet.has_grip_target = true
        packet.grip_target_local = GRIP_POS
    elif step == 698 or step == 773:
        packet.command = InputFrame.Command.PHONE
    elif step == 820:
        packet.command = InputFrame.Command.RELEASE
    if packet.command != InputFrame.Command.NONE:
        token += 1
        packet.token = token
    var lift := 0.0
    if step >= 330 and step < 371:
        packet.grounded = false
        lift = sin(PI * float(step - 330) / 41.0) * 0.62
    animator.position.y = lift
    var b: Readback = animator.advance(packet)
    $Seat.visible = b.mode == Readback.Mode.SIT or step > 417 and step < 615
    desk.visible = step >= 629 and step < 676
    phone.visible = b.held_preview or desk.visible
    if b.held_preview:
        phone.global_transform = animator.body.sockets["grip_r"].global_transform
    else:
        phone.transform = Transform3D(Basis.IDENTITY, GRIP_POS)
    var bits := [("L" if b.contacts & 1 else "·"), ("R" if b.contacts & 2 else "·"),
        ("L" if b.contacts & 4 else "·"), ("R" if b.contacts & 8 else "·")]
    $Overlay/Info.text = "%s  /  %s\nFOOT  %s %s      PALM  %s %s\n%.1f m/s input" % [
        MODES[b.mode], RIGHTS[b.gesture] if b.gesture else STATES[b.stage], bits[0], bits[1], bits[2], bits[3], packet.speed_mps]
    step = (step + 1) % END
