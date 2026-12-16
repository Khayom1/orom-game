extends SceneTree
## An independent host shape exercising the shipped ABI without its studio/project.
const F = preload("res://review_components/c5/motion_input.gd")
const R = preload("res://review_components/c5/motion_readback.gd")
const RIG = preload("res://review_components/c5/human_rig.tscn")
var errors: Array[String] = []

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, label: String) -> void:
    if not ok:
        errors.append(label)

func run() -> void:
    var world := Node3D.new()
    world.name = "ForeignHost"
    root.add_child(world)
    var rig := RIG.instantiate() as Node3D
    world.add_child(rig)
    rig.position = Vector3(11.0, -4.0, 3.0)
    var packet := F.new()
    packet.delta_us = 10_000
    packet.command = F.Command.SIT
    packet.token = 1
    packet.seat_local = Vector3(0.0, 0.46, 0.08)
    packet.has_seat = true
    var state: R = rig.advance(packet)
    check(state.outcome == R.Outcome.ACCEPTED and state.stage == R.Stage.LOWER, "typed host command")
    for _i in 48:
        packet = F.new()
        packet.delta_us = 10_000
        state = rig.advance(packet)
    var pelvis := rig.get_node("Rig/Skeleton3D/seat_contact/Anchor") as Marker3D
    check(state.stage == R.Stage.SEATED and state.contacts == 31, "typed host contacts")
    check(pelvis.global_position.distance_to(rig.to_global(state.seat_contact_local)) < 0.00002,
        "external socket is not applied")
    check(rig.position == Vector3(11.0, -4.0, 3.0), "module touched host position")
    check(world.get_child_count() == 1 and root.get_child_count() == 1, "module touched host tree")
    world.free()
    print("NAMESPACED_HOST ", JSON.stringify({"checks":5, "errors":errors}))
    quit(0 if errors.is_empty() else 2)
