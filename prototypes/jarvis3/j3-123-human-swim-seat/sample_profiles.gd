extends RefCounted
## Deterministic named anchors shared only by the standalone demo and replay.
const F = preload("environment_input.gd")
const LEVEL := 0.78
const SILL := Vector3(0.4,0.17,-0.018)
const SEAT := Vector3(0.64,0.46,0.06)
const WELL := Vector3(0.65,0.05,-0.38)
const BRACE := Vector3(0.295,1.075,-0.205)

static func dry(seq: int, cmd: F.Command = F.Command.NONE, token := 0) -> F:
    var f := F.new()
    f.sequence = seq
    f.command = cmd
    f.token = token
    return f

static func water(seq: int, cmd: F.Command = F.Command.NONE, token := 0) -> F:
    var f := dry(seq,cmd,token)
    f.fixture_id = 140
    f.revision = 3
    f.geometry_sequence = seq
    f.water_safe = true
    f.water_y = LEVEL
    return f

static func seat(seq: int, cmd: F.Command = F.Command.NONE, token := 0, side := 1.0) -> F:
    var f := dry(seq,cmd,token)
    f.fixture_id = 191 if side > 0 else 192
    f.revision = 8
    f.geometry_sequence = seq
    f.stationary = true
    f.door_clear = true
    f.trajectory_clear = true
    var xform := Vector3(side,1,1)
    f.sill_top = SILL*xform
    f.seat_surface = SEAT*xform
    f.footwell = WELL*xform
    f.brace_grip = BRACE*xform
    return f
