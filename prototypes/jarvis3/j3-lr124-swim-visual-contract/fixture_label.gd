extends RefCounted
## Information-only witness for a native detached demo. Not a runtime adapter.
## The only result sink is the standalone evidence probe. Never drive a rig from a label.
const LABEL := "toy_swim_pose_agrees"
const GAME_SCHEMA := "orom.lr113.inert-swim-ownership/2"
const MAX_GAME_TICK := 2147483646
const C5_WATER_MASK := 512 | 1024 | 2048
const AUTHOR_FALSE := ["native_observed","may_apply_motion","may_emit_contact",
    "may_write_position_or_save","may_claim_live_authority"]
const RESULT_FALSE := ["may_change_water_state","may_change_player_state","may_change_seat_state",
    "may_move_or_mount","may_take_camera_or_input","may_command_visual","may_emit_effects",
    "may_write_or_save","native_or_integration_admitted"]

# Object identity is a toy join key, not authentication. These ledgers live only
# in this probe object. An opaque sample or lane never contains caller fields.
var _lanes := {}
var _samples := {}
var _player := RefCounted.new()
var _npc := RefCounted.new()

func _init() -> void:
    _lanes[_player] = freeze({"receiver":"toy_player","world":"detached_c5",
        "epoch":7,"role":"local_player","fixture_id":521,"revision":2})
    _lanes[_npc] = freeze({"receiver":"toy_npc","world":"detached_c5",
        "epoch":9,"role":"local_npc","fixture_id":521,"revision":2})

func lane(player: bool) -> RefCounted:
    return _player if player else _npc

func fixture(mark: RefCounted) -> Dictionary:
    return _lanes.get(mark,freeze({}))

static func freeze(row: Dictionary) -> Dictionary:
    # In this limited receipt grammar only scalar fields and a nested map are
    # used; native copy makes old snapshots independent of evolving demo input.
    var result := {}
    for key in row:
        var value = row[key]
        if value is Dictionary:
            result[key] = freeze(value)
        elif typeof(value) in [TYPE_NIL,TYPE_BOOL,TYPE_INT,TYPE_FLOAT,TYPE_STRING,TYPE_VECTOR3]:
            result[key] = value
        else:
            # Objects, arrays, callables and unsupported data are outside this snapshot grammar.
            result[key] = null
    result.make_read_only()
    return result

static func verdict(disposition: String, label := "") -> Dictionary:
    var out := {"disposition":disposition,"label":label}
    for field in RESULT_FALSE:
        out[field] = false
    return freeze(out)

static func hold_raw(_game: Variant,_native_input: Variant,_native_output: Variant) -> Dictionary:
    # Do not even read raw arguments. There is no current-producer bridge.
    return verdict("hold_no_common_producer_scope")

static func integer(v: Variant, lo: int, hi: int) -> bool:
    return typeof(v) == TYPE_INT and lo <= v and v <= hi

static func finite(v: Variant, lo: float, hi: float) -> bool:
    return typeof(v) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(v)) and lo <= float(v) and float(v) <= hi

func archive(lane_id: RefCounted, tick: int, sequence: int, toy_game: Dictionary,
        visual_input: Dictionary, visual_readback: Dictionary) -> RefCounted:
    # Called only by the standalone fixture probe, after its independently
    # scripted rig advance. This API has no reference to a Node or a command.
    if not _lanes.has(lane_id) or not integer(tick,0,MAX_GAME_TICK) or sequence < 1:
        return null
    var sample := RefCounted.new()
    var snap := {"lane":lane_id,"tick":tick,"sequence":sequence,"game":freeze(toy_game),
        "input":freeze(visual_input),"visual":freeze(visual_readback)}
    snap.make_read_only()
    _samples[sample] = snap
    return sample

func view(sample: RefCounted) -> Dictionary:
    if not _samples.has(sample):
        return freeze({})
    return _samples[sample]

func examine(previous: RefCounted, game: RefCounted, visual: RefCounted) -> Dictionary:
    if game != visual or not _samples.has(game):
        return verdict("hold_not_same_harness_sample")
    if not _samples.has(previous):
        return verdict("hold_no_toy_history")
    var a := view(previous)
    var b := view(game)
    if a.lane != b.lane or not _lanes.has(b.lane) or b.tick != a.tick+1 or b.sequence <= a.sequence:
        return verdict("hold_duplicate_out_of_order_or_unknown_toy_history")
    var scope := fixture(b.lane)
    if not game_advice(a,scope) or not game_advice(b,scope):
        return verdict("hold_no_current_j2_swim_advice")
    if not quiet_native(a,scope) or not quiet_native(b,scope) or b.visual.seen_token != a.visual.seen_token:
        return verdict("hold_no_current_quiet_j3_swim")
    return verdict("information_only",LABEL)

func game_advice(sample: Dictionary, scope: Dictionary) -> bool:
    # Receive only fields used by this known detached witness. This is not a
    # duplicate of J2 bathymetry, normals, contact, hysteresis or role policy.
    var g: Dictionary = sample.game
    var s = g.get("state")
    if not s is Dictionary or g.get("schema") != GAME_SCHEMA or g.get("status") != "advice"         or g.get("reason") != "fixture_source_classification_only" or g.get("mode") != "swim":
        return false
    for key in AUTHOR_FALSE:
        if typeof(g.get(key)) != TYPE_BOOL or g[key]:
            return false
    for key in ["foot_contact_reference","dry_footing_reference"]:
        if typeof(g.get(key)) != TYPE_BOOL or g[key]:
            return false
    if not finite(g.get("depth"),1.03,8192.0) or g.depth <= 1.03 or not finite(g.get("immersion"),0.66,8192.0) or g.immersion <= 0.66:
        return false
    if s.get("schema") != GAME_SCHEMA or s.get("receiver") != scope.receiver or s.get("world") != scope.world         or s.get("role") != scope.role or not integer(s.get("epoch"),1,MAX_GAME_TICK) or s.epoch != scope.epoch         or not integer(s.get("tick"),0,MAX_GAME_TICK) or s.tick != sample.tick:
        return false
    if typeof(s.get("wet")) != TYPE_BOOL or typeof(s.get("active")) != TYPE_BOOL or not s.wet or not s.active:
        return false
    return integer(s.get("entries"),1,MAX_GAME_TICK) and integer(s.get("exits"),0,MAX_GAME_TICK) and s.entries-s.exits == 1

func quiet_native(row: Dictionary, scope: Dictionary) -> bool:
    var i: Dictionary = row.input
    var o: Dictionary = row.visual
    # The native harness uses only its predetermined .78 m horizontal toy
    # plane. Even a geometrically valid real relative plane is not admitted.
    if typeof(i.get("water_y")) != TYPE_FLOAT or i.water_y != 0.78 or typeof(i.get("water_safe")) != TYPE_BOOL         or not i.water_safe or not integer(i.get("delta_us"),1,50000) or not integer(i.get("command"),0,0)         or not integer(i.get("token"),0,0) or not finite(i.get("stroke_effort"),0.0,1.0)         or not integer(i.get("occupancy"),0,0):
        return false
    for pair in [[i,"sequence",row.sequence],[i,"geometry_sequence",row.sequence],
            [o,"sequence",row.sequence],[i,"fixture_id",scope.fixture_id],[o,"fixture_id",scope.fixture_id],
            [i,"revision",scope.revision]]:
        if typeof(pair[0].get(pair[1])) != TYPE_INT or pair[0][pair[1]] != pair[2]:
            return false
    if not integer(o.get("stage"),2,2) or not integer(o.get("result"),0,0) or not integer(o.get("fault"),0,0)         or not integer(o.get("seen_token"),1,9223372036854775807) or not integer(o.get("phase_us"),0,999999)         or typeof(o.get("stage_fraction")) != TYPE_FLOAT or o.stage_fraction != 1.0         or not integer(o.get("contacts"),0,C5_WATER_MASK) or (o.contacts & ~C5_WATER_MASK) != 0:
        return false
    for key in ["hand_l","hand_r","sole_l","sole_r","pelvis_seat","head_look"]:
        if typeof(o.get(key)) != TYPE_VECTOR3 or not o[key].is_finite():
            return false
    return true
