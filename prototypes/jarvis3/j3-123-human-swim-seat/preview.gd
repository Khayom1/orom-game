extends Node3D
## Synthetic exhibit only, no gameplay floor, water query or vehicle.
const F = preload("environment_input.gd")
const Output = preload("environment_readback.gd")
const P = preload("sample_profiles.gd")
const S := Output.Stage
const PANEL := ["NEUTRAL","WATER ENTRY","FRONT CRAWL","WATER EXIT","SILL ENTRY","SEATED","SILL EXIT","HOLD"]
@onready var rig = $PreviewRig
var marker_stage: Node3D
var water: MeshInstance3D
var seq := 0
var cycle := 0
var token := 0
var paused := false
var accumulator := 0.0

func _ready() -> void:
    $Camera.look_at(Vector3(0.1,0.86,0.09))
    marker_stage = Node3D.new()
    add_child(marker_stage)
    var floor_look := Color("#33525c")
    box(self, Vector3(3.5,0.13,3.6), Vector3(0,-0.065,0), floor_look)
    water = box(self, Vector3(2.35,0.007,2.48), Vector3(0,P.LEVEL,0.08), Color(0.13,0.6,0.73,0.25))
    box(marker_stage, Vector3(0.11,0.17,0.152), P.SILL-Vector3(0,0.085,0), Color("#cc905e"))
    box(marker_stage, Vector3(0.42,0.055,0.36), P.SEAT-Vector3(0,0.0275,-0.045), Color("#9a7351"))
    box(marker_stage, Vector3(0.055,0.41,0.076), P.SEAT-Vector3(0,0.259,-0.075), Color("#53616e"))
    box(marker_stage, Vector3(0.44,0.05,0.335), P.WELL-Vector3(0,0.025,0), Color("#527180"))
    box(marker_stage, Vector3(0.1,0.035,0.075), P.BRACE, Color("#e2b25e"))
    box(marker_stage, Vector3(0.027,1.093,0.027), P.BRACE+Vector3(0.055,-0.52,0.061), Color("#849091"))
    marker_stage.hide()
    water.hide()

func box(parent: Node3D, size: Vector3, at: Vector3, col: Color) -> MeshInstance3D:
    var primitive := BoxMesh.new()
    primitive.size = size
    var mat := StandardMaterial3D.new()
    mat.albedo_color = col
    mat.roughness = 0.88
    if col.a < 1.0:
        mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    primitive.material = mat
    var node := MeshInstance3D.new()
    node.mesh = primitive
    node.position = at
    parent.add_child(node)
    return node

func _process(dt: float) -> void:
    if paused:
        return
    accumulator += minf(dt,0.10)
    while accumulator >= 1.0/60.0:
        accumulator -= 1.0/60.0
        playback()

func _unhandled_key_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
        paused = not paused

func playback() -> void:
    seq += 1
    var f := P.dry(seq)
    if cycle >= 31 and cycle < 244:
        if cycle == 32:
            token += 1
            f = P.water(seq,F.Command.ENTER_WATER,token)
        elif cycle == 194:
            token += 1
            f = P.water(seq,F.Command.EXIT_WATER,token)
        else:
            f = P.water(seq)
        f.shore_clear = cycle >= 194
    elif cycle >= 261 and cycle < 532:
        if cycle == 272:
            token += 1
            f = P.seat(seq,F.Command.ENTER_SEAT,token)
        elif cycle == 415:
            token += 1
            f = P.seat(seq,F.Command.EXIT_SEAT,token)
        else:
            f = P.seat(seq)
        if cycle >= 397:
            f.occupancy = F.Occupancy.THIS_PREVIEW
    f.delta_us = 16667
    var state: Output = rig.advance(f)
    water.visible = cycle >= 26 and cycle < 236
    marker_stage.visible = cycle >= 260 and cycle < 516
    $Exhibit/Telemetry.text = "%s   /   %d%%\nCue bits: %d  •  visual preview" % [
        PANEL[state.stage],roundi(state.stage_fraction*100.0),state.contacts]
    cycle = (cycle+1)%549
