extends SceneTree
const F = preload("res://extension/environment_input.gd")
const O = preload("res://extension/environment_readback.gd")
const Scene = preload("res://extension/extension.tscn")
const ToyLabel = preload("res://contract/fixture_label.gd")
const CMD := F.Command
const R := O.Result
const ST := O.Stage
const HOST := Transform3D(Basis(Vector3.UP,0.36),Vector3(2.0,1.75,-1.5))
const EPS := 0.00002

var gate := ToyLabel.new()
var errors: Array[String] = []
var trace := PackedStringArray()
var holds := 0
var labels := 0
var property_checks := 0
var native_ticks := 0
var largest_attachment_gap := 0.0
var path := []
var visual
var matrix := {}

class Raw extends RefCounted:
    var touches := 0
    func _get(_property: StringName) -> Variant:
        touches += 1
        return null

func _initialize() -> void:
    call_deferred("run")

func check(ok: bool, name: String) -> void:
    if not ok and not errors.has(name):
        errors.append(name)
        print("REJECTED ",name)

func new_visual() -> Node3D:
    var node := Scene.instantiate() as Node3D
    root.add_child(node)
    node.transform = HOST
    return node

func profile(seq: int, stamp: Dictionary, water_y := 0.78) -> F:
    var frame := F.new()
    frame.sequence = seq
    frame.geometry_sequence = seq
    frame.fixture_id = stamp.fixture_id
    frame.revision = stamp.revision
    frame.water_y = water_y
    frame.water_safe = true
    return frame

func entering(seq: int, stamp: Dictionary, water_y := 0.78) -> F:
    var packet := profile(seq,stamp,water_y)
    packet.command = CMD.ENTER_WATER
    packet.token = 1
    return packet

func synthetic_game(stamp: Dictionary, tick: int) -> Dictionary:
    # Fixtures, not J2 policy outputs. Deliberately no reference to J2 data at runtime.
    var row := {"schema":ToyLabel.GAME_SCHEMA,"status":"advice","reason":"fixture_source_classification_only",
        "mode":"swim","foot_contact_reference":false,"dry_footing_reference":false,"depth":1.5,"immersion":0.96,
        "state":{"schema":ToyLabel.GAME_SCHEMA,"receiver":stamp.receiver,"world":stamp.world,"epoch":stamp.epoch,
            "tick":tick,"role":stamp.role,"wet":true,"active":true,"entries":1,"exits":0}}
    for flag in ToyLabel.AUTHOR_FALSE:
        row[flag] = false
    return row

func packet_record(a: F) -> Dictionary:
    return {"sequence":a.sequence,"geometry_sequence":a.geometry_sequence,"fixture_id":a.fixture_id,
        "revision":a.revision,"water_y":a.water_y,"water_safe":a.water_safe,"delta_us":a.delta_us,
        "command":a.command,"token":a.token,"stroke_effort":a.stroke_effort,"occupancy":a.occupancy}

func pose_record(value: O) -> Dictionary:
    return {"sequence":value.sequence,"fixture_id":value.fixture_id,"stage":value.stage,"result":value.result,
        "fault":value.fault,"seen_token":value.seen_token,"phase_us":value.phase_us,
        "stage_fraction":value.stage_fraction,"contacts":value.contacts,"hand_l":value.hand_l,"hand_r":value.hand_r,
        "sole_l":value.sole_l,"sole_r":value.sole_r,"pelvis_seat":value.pelvis_seat,"head_look":value.head_look}

func render_frame(node: Node3D, a: F) -> O:
    var o: O = node.advance(a)
    native_ticks += 1
    var skel := node.get_node("Motion/Rig/Skeleton3D") as Skeleton3D
    var points := [o.hand_l,o.hand_r,o.sole_l,o.sole_r,o.pelvis_seat,o.head_look]
    var names := ["grip_l","grip_r","sole_l","sole_r","seat_contact","head_look"]
    for j in names.size():
        var marker := skel.get_node(names[j]+"/Anchor") as Marker3D
        var distance := node.to_global(points[j]).distance_to(marker.global_position)
        largest_attachment_gap = maxf(largest_attachment_gap,distance)
        check(distance <= EPS,"same-frame native marker mismatch")
    return o

func assessment(previous: RefCounted, same_game: RefCounted, same_visual: RefCounted, expected: String, name: String) -> void:
    var verdict := gate.examine(previous,same_game,same_visual)
    validate_verdict(verdict,expected,name)

func validate_verdict(v: Dictionary, expected: String, name: String) -> void:
    check(v.is_read_only() and v.disposition == expected,name)
    if expected == "information_only":
        labels += 1
        check(v.label == "toy_swim_pose_agrees","fixed label changed")
    else:
        holds += 1
        check(v.label == "","hold leaks label")
    for key in ToyLabel.RESULT_FALSE:
        property_checks += 1
        check(typeof(v[key]) == TYPE_BOOL and not v[key],"authority flag changed")
    trace.append(name+"|"+v.disposition+"|"+v.label)

func record(node: Node3D, lane: RefCounted, f: F, clock_tick: int) -> RefCounted:
    var stamp := gate.fixture(lane)
    var r := render_frame(node,f)
    return gate.archive(lane,clock_tick,f.sequence,synthetic_game(stamp,clock_tick),packet_record(f),pose_record(r))

func steady_pair(lane: RefCounted, node: Node3D) -> Array[RefCounted]:
    var stamp := gate.fixture(lane)
    render_frame(node,entering(1,stamp))
    for seq in range(2,58):
        render_frame(node,profile(seq,stamp))
    var a := record(node,lane,profile(58,stamp),300)
    # Gapped visual sequence is valid here. Gameplay tick is still consecutive.
    var b := record(node,lane,profile(60,stamp),301)
    return [a,b]

func role_and_archive() -> void:
    var player := gate.lane(true)
    var npc := gate.lane(false)
    var a_node := new_visual()
    var b_node := new_visual()
    var player_samples := steady_pair(player,a_node)
    var npc_samples := steady_pair(npc,b_node)
    var p0 := player_samples[0]
    var p1 := player_samples[1]
    var n0 := npc_samples[0]
    var n1 := npc_samples[1]
    var native_before := pose_record(a_node.observe(R.NONE))
    assessment(p0,p1,p1,"information_only","local player witness")
    assessment(n0,n1,n1,"information_only","local NPC witness")
    assessment(p0,p1,n1,"hold_not_same_harness_sample","equal native sequence not identity")
    assessment(p0,n1,n1,"hold_duplicate_out_of_order_or_unknown_toy_history","same native fixture numbers cross role")
    assessment(p1,p0,p0,"hold_duplicate_out_of_order_or_unknown_toy_history","old observation")
    assessment(p1,p1,p1,"hold_duplicate_out_of_order_or_unknown_toy_history","duplicate observation")
    assessment(null,p1,p1,"hold_no_toy_history","no invented first observation")
    var foreign := RefCounted.new()
    assessment(p0,foreign,foreign,"hold_not_same_harness_sample","unregistered object")
    var sample := gate.view(p1)
    var fake := gate.archive(player,304,60,synthetic_game(gate.fixture(player),304),sample.input,sample.visual)
    assessment(p0,fake,fake,"hold_duplicate_out_of_order_or_unknown_toy_history","gameplay gap")
    var held := gate.archive(player,301,60,sample.game,sample.input,sample.visual)
    assessment(p0,p1,held,"hold_not_same_harness_sample","separate object same contents")
    var trow: Dictionary = sample.game.duplicate(true)
    var irow: Dictionary = sample.input.duplicate(true)
    var vrow: Dictionary = sample.visual.duplicate(true)
    var sealed := gate.archive(player,301,60,trow,irow,vrow)
    trow.state.role = "local_npc"
    irow.water_y = 0.98999786376953125
    vrow.contacts = 64
    var immutable := gate.view(sealed)
    check(immutable.is_read_only() and immutable.game.is_read_only() and immutable.game.state.is_read_only()
        and immutable.input.is_read_only() and immutable.visual.is_read_only() and gate.fixture(player).is_read_only()
        and immutable.game.state.role == "local_player" and immutable.input.water_y == 0.78
        and immutable.visual.contacts != 64,"snapshot not immutable")
    assessment(p0,sealed,sealed,"information_only","sealed source copy")
    for pair in [["role","local_npc"],["epoch",9],["tick",300],["world","other_fixture"],["receiver","toy_npc"]]:
        var altered: Dictionary = sample.game.duplicate(true)
        altered.state[pair[0]] = pair[1]
        var candidate := gate.archive(player,301,60,altered,sample.input,sample.visual)
        assessment(p0,candidate,candidate,"hold_no_current_j2_swim_advice","wrong "+pair[0])
    for field in ToyLabel.AUTHOR_FALSE + ["foot_contact_reference","dry_footing_reference"]:
        var altered: Dictionary = sample.game.duplicate(true)
        altered[field] = true
        var candidate := gate.archive(player,301,60,altered,sample.input,sample.visual)
        assessment(p0,candidate,candidate,"hold_no_current_j2_swim_advice","bare claim "+field)
    for pair in [["depth",1.03],["immersion",0.66],["depth",NAN],["mode","wade"]]:
        var altered: Dictionary = sample.game.duplicate(true)
        altered[pair[0]] = pair[1]
        var candidate := gate.archive(player,301,60,altered,sample.input,sample.visual)
        assessment(p0,candidate,candidate,"hold_no_current_j2_swim_advice","game input "+pair[0]+" "+str(pair[1]))
    for pair in [["revision",3],["geometry_sequence",59],["fixture_id",999],["water_y",84.5],
            ["water_y",0.98999786376953125],["water_safe",false],["occupancy",1]]:
        var changed: Dictionary = sample.input.duplicate(true)
        changed[pair[0]] = pair[1]
        var candidate := gate.archive(player,301,60,sample.game,changed,sample.visual)
        assessment(p0,candidate,candidate,"hold_no_current_quiet_j3_swim","visual input "+pair[0]+" "+str(pair[1]))
    for pair in [["contacts",64],["contacts",576],["fixture_id",888],["sequence",59],
            ["hand_l",Vector3.INF],["stage_fraction",0.99],["phase_us",1000000]]:
        var changed: Dictionary = sample.visual.duplicate(true)
        changed[pair[0]] = pair[1]
        var candidate := gate.archive(player,301,60,sample.game,sample.input,changed)
        assessment(p0,candidate,candidate,"hold_no_current_quiet_j3_swim","visual readback "+pair[0]+" "+str(pair[1]))
    var raw := Raw.new()
    var a_raw := ToyLabel.hold_raw(raw,raw,raw)
    var b_raw := ToyLabel.hold_raw(sample.game,sample.input,sample.visual)
    validate_verdict(a_raw,"hold_no_common_producer_scope","raw poisoned objects")
    validate_verdict(b_raw,"hold_no_common_producer_scope","raw lookalike dictionaries")
    matrix.raw_admissions = int(a_raw.disposition == "information_only") + int(b_raw.disposition == "information_only")
    matrix.raw_property_reads = raw.touches
    check(raw.touches == 0,"raw lane read a property")
    check(pose_record(a_node.observe(R.NONE)) == native_before and a_node.transform.is_equal_approx(HOST),
        "label caused native changes")
    var f := profile(60,gate.fixture(player))
    var read := render_frame(a_node,f)
    check(read.result == R.STALE_SEQUENCE and read.sequence == 60 and read.phase_us == native_before.phase_us,
        "stale readback control invalid")
    var stale := gate.archive(player,301,60,sample.game,packet_record(f),pose_record(read))
    assessment(p0,stale,stale,"hold_no_current_quiet_j3_swim","native stale echo denied")
    var dup := entering(61,gate.fixture(player))
    read = render_frame(a_node,dup)
    check(read.result == R.DUPLICATE_TOKEN and read.phase_us != native_before.phase_us,
        "duplicate token control invalid")
    var denied := gate.archive(player,302,61,synthetic_game(gate.fixture(player),302),packet_record(dup),pose_record(read))
    assessment(p1,denied,denied,"hold_no_current_quiet_j3_swim","native duplicate token advances only its pose")
    a_node.free()
    b_node.free()

func coordinate_controls() -> void:
    var stamp := gate.fixture(gate.lane(true))
    var lake := 0.0-Vector3(0,-1.04,-8).y
    var creek := 84.5-Vector3(420,83.51,1472.5).y
    var table := {}
    for pair in [["raw_lake",0.0],["local_deep_lake",lake],["raw_creek",84.5]]:
        var node := new_visual()
        var out := render_frame(node,entering(1,stamp,pair[1]))
        check(out.result == R.INVALID_GEOMETRY and out.stage == ST.IDLE,"raw or out-of-envelope plane")
        table[pair[0]] = out.result
        node.free()
    var node := new_visual()
    var a := render_frame(node,entering(1,stamp,creek))
    check(a.result == R.ACCEPTED and a.stage == ST.ENTER_WATER,"coordinate contrast controls")
    # Local-coordinate negative experiment, not a producer-to-rig conversion.
    node.position += Vector3(0,0.00002,0)
    var b := render_frame(node,profile(2,stamp,creek-Vector3(0,0.00002,0).y))
    check(b.stage == ST.FAULT_HOLD and b.result == R.REVISED and b.contacts == 0 and b.hand_l == a.hand_l,
        "shifted plane fail-closed")
    table["compatible_local_control"] = a.result
    table["shifted_local_control"] = b.result
    table["lake_immersion_um"] = roundi(lake*1e6)
    table["creek_immersion_um"] = roundi(creek*1e6)
    table["synthetic_actor_shift_um"] = 20
    matrix.coordinates = table
    node.free()

func oscillation() -> void:
    var stamp := gate.fixture(gate.lane(true))
    var node := new_visual()
    render_frame(node,entering(1,stamp))
    for i in range(2,59):
        render_frame(node,profile(i,stamp))
    var min_head := INF
    var high_l := -INF
    var low_l := INF
    var high_r := -INF
    var low_r := INF
    var phase := 0
    var wraps := 0
    for i in range(59,259):
        var r := render_frame(node,profile(i,stamp))
        check(r.stage == ST.SWIMMING and r.result == R.NONE and r.contacts & ~ToyLabel.C5_WATER_MASK == 0,
            "visual trace not steady")
        var values := [roundi((r.hand_l.y-0.78)*1e6),roundi((r.hand_r.y-0.78)*1e6),
            roundi((r.head_look.y-0.78)*1e6)]
        path.append(values)
        min_head = minf(min_head,values[2])
        high_l = maxf(high_l,values[0])
        low_l = minf(low_l,values[0])
        high_r = maxf(high_r,values[1])
        low_r = minf(low_r,values[1])
        wraps += int(r.phase_us < phase)
        phase = r.phase_us
    check(high_l > 56000 and high_r > 56000 and low_l < -230000 and low_r < -230000 and min_head > 55000
        and wraps >= 2,"actual native motion absent")
    matrix.trace_values = path.size()
    matrix.trace_head_min_um = int(min_head)
    matrix.trace_palm_ranges_um = [int(high_l-low_l),int(high_r-low_r)]
    matrix.trace_phase_wraps = wraps
    matrix.trace_sha256 = JSON.stringify(path).sha256_text()
    check(node.transform.is_equal_approx(HOST),"visual trace moved host")
    node.free()

func run() -> void:
    role_and_archive()
    coordinate_controls()
    oscillation()
    matrix.native_ticks = native_ticks
    matrix.labels = labels
    matrix.holds = holds
    matrix.false_rights_checks = property_checks
    matrix.verdict_sha256 = "\n".join(trace).sha256_text()
    matrix.socket_max_error_um = roundi(largest_attachment_gap*1e6)
    if errors.is_empty():
        var svg: String = load("res://diagram.gd").new().make(path)
        matrix.diagram_sha256 = svg.sha256_text()
        var f := FileAccess.open("res://trace.svg",FileAccess.WRITE)
        f.store_string(svg)
        f.close()
    print("VISUAL_CONTRACT ",JSON.stringify({"summary":matrix,"errors":errors}))
    quit(0 if errors.is_empty() else 2)
