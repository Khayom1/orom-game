extends Node3D
## In-place rigid animation, not an actor or a movement controller.
## All poses use the original J3-014 local pivots, never the preceding pose.

const LOOP_US := 8_000_000
const FLAP_US := 500_000
const STRIDE_US := 1_000_000
const BREATH_US := 2_000_000
const STEP_US := 25_000
const STANCE := 0.625
const LEG := 0.68
const HALF_HOOF := 0.075

@onready var bird: Node3D = $Rigs/Bird
@onready var left: Node3D = $Rigs/Bird/LeftWing
@onready var right: Node3D = $Rigs/Bird/RightWing
@onready var tail: Node3D = $Rigs/Bird/Tail
@onready var sheep: Node3D = $Rigs/Sheep
@onready var head: Node3D = $Rigs/Sheep/Head
@onready var legs: Array[Node3D] = [
    $Rigs/Sheep/Leg0, $Rigs/Sheep/Leg1, $Rigs/Sheep/Leg2, $Rigs/Sheep/Leg3
]

var start_us := 0
var playhead_us := 0
var playing := true
var bird_rest: Vector3
var sheep_rest: Vector3
var hips: Array[Vector3] = []

func _ready() -> void:
    bird_rest = bird.position
    sheep_rest = sheep.position
    for leg in legs:
        hips.append(leg.position)
    $Camera.look_at(Vector3(-0.31, 0.87, 0.0))
    pose(0)
    start_us = Time.get_ticks_usec()

func _process(_delta: float) -> void:
    if playing:
        pose(Time.get_ticks_usec() - start_us)

func _unhandled_key_input(event: InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_SPACE:
            playing = not playing
            start_us = Time.get_ticks_usec() - playhead_us
        KEY_LEFT, KEY_RIGHT:
            playing = false
            pose(playhead_us + (STEP_US if event.keycode == KEY_RIGHT else -STEP_US))
        KEY_HOME:
            pose(0)
            start_us = Time.get_ticks_usec()

func pose(time_us: int) -> void:
    # Reduce the signed integer clock before conversion; no accumulating Euler drift.
    playhead_us = posmod(time_us, LOOP_US)
    var beat := TAU * float(playhead_us % FLAP_US) / FLAP_US
    var flap := deg_to_rad(8.0 + 34.0 * sin(beat) + 3.0 * sin(2.0 * beat))
    bird.position = bird_rest + Vector3.UP * (0.045 * sin(beat - 1.3))
    left.rotation.z = flap
    right.rotation.z = -flap
    tail.rotation.x = deg_to_rad(7.0 * sin(beat - 0.85))

    var t := float(playhead_us) / 1_000_000.0
    var walk := smoothstep(1.5, 2.0, t) * (1.0 - smoothstep(7.0, 7.5, t))
    var breath := TAU * float(playhead_us % BREATH_US) / BREATH_US
    var stride := float(playhead_us % STRIDE_US) / STRIDE_US
    var bob := lerpf(0.007 * sin(breath), 0.011 * sin(2.0 * TAU * stride), walk)
    sheep.position = sheep_rest + bob * Vector3.UP
    head.rotation.x = deg_to_rad(lerpf(5.5 * sin(breath - 0.55), 3.0 * sin(2.0 * TAU * stride - 0.7), walk))
    head.rotation.y = deg_to_rad(4.0 * cos(breath) * (1.0 - walk))

    # Leg order: -X front, -X hind, +X front, +X hind. Quarter-turn
    # offsets give a four-beat gait, not a pairwise trot. Positive X tilt
    # moves the hoof towards -Z, the direction the authored head faces.
    for i in 4:
        var phase := fposmod(stride + 0.25 * i, 1.0)
        var swing := clampf((phase - STANCE) / (1.0 - STANCE), 0.0, 1.0)
        var sweep := 1.0 - 2.0 * smoothstep(0.0, STANCE, phase) + 2.0 * smoothstep(0.0, 1.0, swing)
        var angle := deg_to_rad(14.0) * walk * sweep
        var clearance := 0.067 * walk * pow(sin(PI * swing), 2)
        # The lowest corner, not the hoof centre, bears weight. Slide the
        # embedded pivot vertically so rigid feet clear the plinth at y=0.
        var reach := LEG * cos(angle) + HALF_HOOF * absf(sin(angle))
        legs[i].position = hips[i] + Vector3.UP * (reach - LEG + clearance - bob)
        legs[i].rotation.x = angle
