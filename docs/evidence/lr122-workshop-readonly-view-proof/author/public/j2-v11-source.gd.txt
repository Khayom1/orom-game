extends RefCounted
## Inert LR118/LR119 J2 data-only reducer. No live caller, Node, world, vehicle,
## route/door action, scene hook, inventory change, booking, or checkout.
## A positive record is symbolic geometry only; never freshness, admission, a booking, or a handoff.

const SOURCE := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const SITE := "chashmasor"
const MODE := "synthetic_local_offline_owner_pair"
const BINDING_SCHEMA := "orom.lr119.workshop-fixture-binding/2"
const OBS_SCHEMA := "orom.lr119.workshop-fixture-observation/2"
const OUT_SCHEMA := "orom.lr119.workshop-symbolic-geometry/2"
const MECHANIC := "cha_somon"
const TEA_HOST := "cha_nigina"
const STAFF_GOAL := "chashmasor_staff"
const ASSISTANT_GOAL := "chashmasor_assistant"
const STAFF_AT := Vector3(313.55,92.02,1558.0)
const ASSISTANT_AT := Vector3(311.8,92.02,1556.4)
const COUNTER_AT := Vector3(311.8,92.02,1557.8)
const SHIFT_FROM := 9.0
const SHIFT_TO := 17.5
const STAFF_RADIUS := .65
const COUNTER_REACH := 2.6
const COUNTER_MASK := 17
# Exact stock authored dimensions, not a current-world collision query.
const SLAB_X_MIN := 301.75
const SLAB_X_MAX := 314.45
const SLAB_Z_MIN := 1547.75
const SLAB_Z_MAX := 1560.25
const SLAB_TOP := 92.0
const CEILING_REFERENCE := 94.85
const PLAYER_RADIUS := .29
const PLAYER_HEIGHT := 1.74
const RESIDENT_RADIUS := .30
const RESIDENT_HEIGHT := 1.70
const LINE_Y := 1.2
# Narrow symbolic QA allowances, not physical clearance or owner acceptance.
const FLOOR_BAND := .02
const MAX_SOLE_GAP := .06
const SOLE_XZ_LIMIT := .04
const BODY_PAD := .025
const MIN_LINE_XZ := .10
const REFERENCE_SURFACE := "symbolic_original_shell_slab"
const REFERENCE_VOLUME := "symbolic_empty_aabb"
const SUPPORT_KEYS := ["binding","surface","layer","at","normal"]
const VOLUME_KEYS := ["binding","shape","minimum","maximum"]
const LOS_KEYS := ["binding","start","finish","mask","offset"]
const LIMIT := 2147483647
const BINDING_KEYS := ["schema","mode","source","site","capture_id","frame","world_generation","site_generation","life_generation"]
const OBS_KEYS := ["schema","binding","phase","day","hour","weather","site_built","near_life","staff","access"]
const WEATHER_KEYS := ["rain","wind","fog"]
const ACTOR_KEYS := ["id","site","job","mode","active_body","startup_pending","activity","goal","arrived","route_points","position","trip_active","fixture_body"]
const ACCESS_KEYS := ["observer_position","observer_body","standing","on_floor","ground","public_foot_path","counter_los","support","volume","los"]
const ACTIVITIES := ["","walk","home_rest","night_rest","family_time","tea","phone","conversation","shelter","flee","yield","meal","work","garden","shop"]
const EVIDENCE := ["clear","blocked","unknown"]

static func _keys(value: Variant, wanted: Array) -> bool:
	if not value is Dictionary or value.size()!=wanted.size():
		return false
	for key: Variant in value:
		if not key is String or key not in wanted:
			return false
	return true

static func _strict_int(value: Variant, low: int, high: int) -> bool:
	return value is int and value>=low and value<=high

static func _real(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value>=low and value<=high

static func _text(value: Variant, expected: String) -> bool:
	return value is String and value==expected

static func _label(value: Variant, allowed: Array) -> bool:
	return value is String and value in allowed

static func _token(value: Variant) -> bool:
	if not value is String or value.length()!=32:
		return false
	for index: int in range(32):
		if not "0123456789abcdef".contains(value[index]):
			return false
	return true

static func _binding(value: Variant) -> bool:
	if not _keys(value,BINDING_KEYS):
		return false
	return _text(value["schema"],BINDING_SCHEMA) and _text(value["mode"],MODE) and _text(value["source"],SOURCE) \
		and _text(value["site"],SITE) and _token(value["capture_id"]) and _strict_int(value["frame"],1,LIMIT) \
		and _strict_int(value["world_generation"],1,LIMIT) and _strict_int(value["site_generation"],1,LIMIT) \
		and _strict_int(value["life_generation"],1,LIMIT)

static func _same(a: Variant, b: Variant) -> bool:
	# Only called on strictly validated, shallow primitive dictionaries below.
	if typeof(a)!=typeof(b):
		return false
	if a is Dictionary:
		for key: String in a:
			if not b.has(key) or not _same(a[key],b[key]):
				return false
		return a.size()==b.size()
	return a==b

static func _pos(value: Variant) -> bool:
	return value is Vector3 and value.is_finite() and value.x>=-768 and value.x<768 \
		and value.y> -20 and value.y<500 and value.z>=-24 and value.z<2152

static func _actor(row: Variant, id: String, job: String) -> bool:
	if not _keys(row,ACTOR_KEYS) or not _text(row["id"],id) or not _text(row["site"],SITE) or not _text(row["job"],job) \
		or not _label(row["mode"],["physical","logical","unseen"]) or not row["active_body"] is bool \
		or not row["startup_pending"] is bool or not _label(row["activity"],ACTIVITIES) \
		or not row["goal"] is String or row["goal"].length()>80 or not row["arrived"] is bool \
		or not _strict_int(row["route_points"],0,256) or not row["trip_active"] is bool:
		return false
	if row["mode"]=="unseen":
		return row["position"]==null and row["fixture_body"]==null and not row["active_body"] and not row["startup_pending"] \
			and row["activity"]=="" and row["goal"]=="" and row["arrived"]==false and row["route_points"]==0 and not row["trip_active"]
	if not _pos(row["position"]) or row["activity"]=="":
		return false
	if row["mode"]=="logical":
		return row["fixture_body"]==null and not row["active_body"] and not row["startup_pending"]
	# An active capsule and a pending startup are contradictory.
	return _token(row["fixture_body"]) and not (row["active_body"] and row["startup_pending"])

static func _bound_fixture(value: Variant, wanted: Array, binding: Dictionary) -> bool:
	return _keys(value,wanted) and _binding(value["binding"]) and _same(value["binding"],binding)

static func _access_shape(value: Variant, binding: Dictionary) -> bool:
	if not _keys(value,ACCESS_KEYS) or not value["standing"] is bool or not value["on_floor"] is bool:
		return false
	if not _label(value["ground"],EVIDENCE) or not _label(value["public_foot_path"],EVIDENCE) \
			or not _label(value["counter_los"],EVIDENCE):
		return false
	if value["observer_position"]==null:
		return value["observer_body"]==null and not value["standing"] and not value["on_floor"] \
			and value["ground"]=="unknown" and value["public_foot_path"]=="unknown" and value["counter_los"]=="unknown" \
			and value["support"]==null and value["volume"]==null and value["los"]==null
	if not _pos(value["observer_position"]) or not _token(value["observer_body"]):
		return false
	if (value["ground"]=="clear")!=(value["support"]!=null) \
			or (value["public_foot_path"]=="clear")!=(value["volume"]!=null) \
			or (value["counter_los"]!="unknown")!=(value["los"]!=null):
		return false
	if value["support"]!=null:
		var support: Variant = value["support"]
		if not _bound_fixture(support,SUPPORT_KEYS,binding) or not _text(support["surface"],REFERENCE_SURFACE) \
				or not _strict_int(support["layer"],1,1) or not _pos(support["at"]) or not _vector(support["normal"]):
			return false
	if value["volume"]!=null:
		var volume: Variant = value["volume"]
		if not _bound_fixture(volume,VOLUME_KEYS,binding) or not _text(volume["shape"],REFERENCE_VOLUME) \
				or not _pos(volume["minimum"]) or not _pos(volume["maximum"]):
			return false
	if value["los"]!=null:
		var ray: Variant = value["los"]
		if not _bound_fixture(ray,LOS_KEYS,binding) or not _pos(ray["start"]) or not _pos(ray["finish"]) \
				or not _strict_int(ray["mask"],COUNTER_MASK,COUNTER_MASK) or not _real(ray["offset"],LINE_Y,LINE_Y):
			return false
	return true

static func _vector(value: Variant) -> bool:
	return value is Vector3 and value.is_finite()

static func _horizontal_distance_squared(a: Vector3, b: Vector3) -> float:
	var dx := a.x-b.x
	var dz := a.z-b.z
	return dx*dx+dz*dz

static func _in_slab(p: Vector3, margin: float) -> bool:
	return p.x-margin>=SLAB_X_MIN and p.x+margin<=SLAB_X_MAX \
		and p.z-margin>=SLAB_Z_MIN and p.z+margin<=SLAB_Z_MAX

static func _standing_band(p: Vector3) -> bool:
	return p.y>=SLAB_TOP-FLOOR_BAND and p.y<=SLAB_TOP+FLOOR_BAND+MAX_SOLE_GAP

static func _observer_grounded(at: Vector3, support: Dictionary) -> bool:
	var foot: Vector3 = support["at"]
	var normal: Vector3 = support["normal"]
	var gap := at.y-foot.y
	var normal_squared := normal.x*normal.x+normal.y*normal.y+normal.z*normal.z
	return _in_slab(at,PLAYER_RADIUS+BODY_PAD) and _in_slab(foot,0.0) \
		and absf(foot.y-SLAB_TOP)<=FLOOR_BAND and gap>=0.0 and gap<=MAX_SOLE_GAP \
		and _horizontal_distance_squared(at,foot)<=SOLE_XZ_LIMIT*SOLE_XZ_LIMIT \
		and normal.y>=.99 and normal_squared>=.98 and normal_squared<=1.02

static func _observer_volume(at: Vector3, support: Dictionary, volume: Dictionary) -> bool:
	var lo: Vector3 = volume["minimum"]
	var hi: Vector3 = volume["maximum"]
	var foot: Vector3 = support["at"]
	var r := PLAYER_RADIUS+BODY_PAD
	# Closed enclosing feet-to-head box. Containment in a supplied symbolic
	# volume does not prove that the corresponding native space is empty.
	return _in_slab(lo,0.0) and _in_slab(hi,0.0) and lo.y==foot.y \
		and lo.y<=at.y and hi.y>=at.y+PLAYER_HEIGHT+BODY_PAD and hi.y<=CEILING_REFERENCE \
		and lo.x<=at.x-r and hi.x>=at.x+r and lo.z<=at.z-r and hi.z>=at.z+r

static func _line_status(at: Vector3, ray: Dictionary) -> String:
	var from := Vector3(at.x,at.y+LINE_Y,at.z)
	var to := Vector3(COUNTER_AT.x,COUNTER_AT.y+LINE_Y,COUNTER_AT.z)
	# Reject a vertical or near-zero segment too, not merely identical floats.
	if _horizontal_distance_squared(at,COUNTER_AT)<MIN_LINE_XZ*MIN_LINE_XZ:
		return "degenerate_counter_line"
	if ray["start"]!=from or ray["finish"]!=to:
		return "counter_line_endpoints_mismatch"
	return "symbolic_counter_line"

static func _duplicate_fixture_body(observer: Variant, worker: Dictionary, tea: Dictionary) -> bool:
	return (worker["fixture_body"]!=null and worker["fixture_body"]==tea["fixture_body"]) \
		or (observer!=null and (observer==worker["fixture_body"] or observer==tea["fixture_body"]))

static func _overlap(a: Vector3, b: Vector3, ra: float, rb: float) -> bool:
	# A conservative single-level XZ rule; raising one claimed body cannot
	# buy clearance from another. Actual shapes and other actors are unproved.
	var r := ra+rb+2.0*BODY_PAD
	return _horizontal_distance_squared(a,b)<=r*r

static func _overlapping_bodies(observer: Variant, worker: Dictionary, tea: Dictionary) -> bool:
	if worker["active_body"] and tea["active_body"] \
			and _overlap(worker["position"],tea["position"],RESIDENT_RADIUS,RESIDENT_RADIUS):
		return true
	if observer==null:
		return false
	return (worker["active_body"] and _overlap(observer,worker["position"],PLAYER_RADIUS,RESIDENT_RADIUS)) \
		or (tea["active_body"] and _overlap(observer,tea["position"],PLAYER_RADIUS,RESIDENT_RADIUS))

static func _observation(value: Variant) -> bool:
	if not _keys(value,OBS_KEYS) or not _text(value["schema"],OBS_SCHEMA) or not _binding(value["binding"]) \
		or not _label(value["phase"],["before","after"]) or not _strict_int(value["day"],0,LIMIT) or not _real(value["hour"],0.0,24.0) \
		or not value["site_built"] is bool or not value["near_life"] is bool or not _keys(value["weather"],WEATHER_KEYS) \
		or not _keys(value["staff"],[MECHANIC,TEA_HOST]) or not _access_shape(value["access"],value["binding"]):
		return false
	if value["near_life"] and not value["site_built"]:
		return false
	var weather: Dictionary = value["weather"]
	for key: String in WEATHER_KEYS:
		if not _real(weather[key],0.0,1.0):
			return false
	var staff: Dictionary = value["staff"]
	if not _actor(staff[MECHANIC],MECHANIC,"mechanic") or not _actor(staff[TEA_HOST],TEA_HOST,"tea_host"):
		return false
	if not value["near_life"] and (staff[MECHANIC]["mode"]=="physical" or staff[TEA_HOST]["mode"]=="physical"):
		return false
	return true

static func _same_cut_except_phase(before: Dictionary, after: Dictionary) -> bool:
	for key: String in OBS_KEYS:
		if key!="phase" and not _same(before[key],after[key]):
			return false
	return true

static func _shelter(weather: Dictionary) -> bool:
	# RuralLife._shelter, not Climate.forecast or an invented facility closure.
	return weather["rain"]>.08 or weather["wind"]>.73 or weather["fog"]>.55

static func _worker(row: Dictionary, goal: String, station: Vector3) -> String:
	if row["mode"]!="physical":
		return "physical_presence_unknown"
	if row["startup_pending"] or not row["active_body"]:
		return "awaiting_local_body"
	if row["trip_active"]:
		return "in_transit"
	var activity: String = row["activity"]
	if activity=="meal" or activity=="home_rest":
		return "on_break"
	if activity=="shelter":
		return "sheltering"
	if activity=="conversation":
		return "occupied"
	if activity=="flee" or activity=="yield":
		return "interrupted"
	if activity=="night_rest":
		return "resting"
	if activity!="work" or row["goal"]!=goal:
		return "not_at_assigned_work"
	if not row["arrived"] or row["route_points"]>0:
		return "travelling_to_work"
	if row["position"].distance_to(station)>=STAFF_RADIUS:
		return "outside_work_anchor"
	if not _standing_band(row["position"]) or not _in_slab(row["position"],RESIDENT_RADIUS+BODY_PAD) \
			or row["position"].y+RESIDENT_HEIGHT+BODY_PAD>CEILING_REFERENCE:
		return "work_origin_outside_symbolic_slab"
	return "at_assigned_work_anchor"

static func _access(value: Dictionary) -> String:
	# Observations are supplied as synthetic data only. Never query a world or
	# infer pedestrian access from a path, a sign, a site load or a line alone.
	if value["observer_position"]==null:
		return "approach_unknown"
	if value["observer_position"].distance_to(COUNTER_AT)>COUNTER_REACH:
		return "counter_out_of_reach"
	if value["ground"]=="blocked" or value["public_foot_path"]=="blocked" or value["counter_los"]=="blocked":
		return "approach_blocked"
	if value["ground"]!="clear" or value["public_foot_path"]!="clear" or value["counter_los"]!="clear":
		return "approach_unknown"
	if not value["standing"] or not value["on_floor"] or not _observer_grounded(value["observer_position"],value["support"]):
		return "observer_origin_not_supported_in_symbolic_cut"
	if not _observer_volume(value["observer_position"],value["support"],value["volume"]):
		return "standing_footprint_not_contained_in_symbolic_volume"
	return _line_status(value["observer_position"],value["los"])

static func _output(reason: String, scheduled: Variant, shelter: Variant, worker: String, tea: String, approach: String, candidate: bool) -> Dictionary:
	return {"schema":OUT_SCHEMA,"scope":"source_only_synthetic","site_id":SITE,"service_id":"chashmasor_workshop_inquiry", \
		"hours_in_game_minutes":[540,1050],"closing_exclusive":true,"scheduled":scheduled,"weather_shelter_hold":shelter, \
		"mechanic_id":MECHANIC,"mechanic_state":worker,"tea_host_id":TEA_HOST,"tea_host_state":tea,"access_state":approach, \
		"status":"symbolic_inquiry_geometry_only" if candidate else "held","reason":reason, \
		"producer_authority":"HOLD_NO_INDEPENDENT_PRODUCER","source_authority":"HOLD_NO_LIVE_SOURCE_ATTESTATION", \
		"freshness":"HOLD_NO_OBSERVED_EPOCH","pair_agreement_proves_freshness":false,"handoff_ready":false, \
		"native_architecture_clearance_verified":false,"native_support_verified":false,"native_los_verified":false, \
		"stock_generic_service_open_is_repair_proof":false,"live_availability_verified":false,"appointment_booked":false, \
		"appointment_authorized":false,"repair_authorized":false,"repair_started":false,"placement_authorized":false, \
		"price_or_quote_available":false,"payment_authorized":false,"vehicle_mutation_authorized":false, \
		"body_or_save_mutation_authorized":false,"future_reuse_authorized":false}

static func inspect_fixture(expected: Variant, before: Variant, after: Variant) -> Dictionary:
	if not _binding(expected) or not _observation(before) or not _observation(after):
		return _output("invalid_or_unowned_fixture",null,null,"unknown","unknown","unknown",false)
	if before["phase"]!="before" or after["phase"]!="after":
		return _output("distinct_before_after_fixture_roles_required",null,null,"unknown","unknown","unknown",false)
	if not _same(expected,before["binding"]) or not _same(expected,after["binding"]) or not _same_cut_except_phase(before,after):
		return _output("stale_or_changed_snapshot",null,null,"unknown","unknown","unknown",false)
	var scheduled: bool = before["hour"]>=SHIFT_FROM and before["hour"]<SHIFT_TO
	var shelter: bool = _shelter(before["weather"])
	var worker := _worker(before["staff"][MECHANIC],STAFF_GOAL,STAFF_AT)
	var tea := _worker(before["staff"][TEA_HOST],ASSISTANT_GOAL,ASSISTANT_AT)
	var access := _access(before["access"])
	var actors: Dictionary = before["staff"]
	var request: Dictionary = before["access"]
	if not scheduled:
		return _output("closed_hours",scheduled,shelter,worker,tea,access,false)
	if shelter:
		return _output("weather_shelter_policy",scheduled,shelter,worker,tea,access,false)
	if not before["site_built"] or not before["near_life"]:
		return _output("site_or_staff_representation_unproved",scheduled,shelter,worker,tea,access,false)
	if _duplicate_fixture_body(request["observer_body"],actors[MECHANIC],actors[TEA_HOST]):
		return _output("duplicate_fixture_body_label",scheduled,shelter,worker,tea,access,false)
	if _overlapping_bodies(request["observer_position"],actors[MECHANIC],actors[TEA_HOST]):
		return _output("overlapping_symbolic_footprints",scheduled,shelter,worker,tea,access,false)
	if worker!="at_assigned_work_anchor":
		var reason := "tea_host_only_not_mechanic" if tea=="at_assigned_work_anchor" else worker
		return _output(reason,scheduled,shelter,worker,tea,access,false)
	if access!="symbolic_counter_line":
		return _output(access,scheduled,shelter,worker,tea,access,false)
	return _output("current_symbolic_workshop_geometry_only",scheduled,shelter,worker,tea,access,true)
