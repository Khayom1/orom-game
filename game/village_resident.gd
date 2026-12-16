extends "res://game/npc.gd"
## A village resident uses the same real capsule, walking and seated arrival as
## the beach guests. The household planner supplies goals, never teleportation.
var household_id := ""
var home_id := ""
var relative_id := ""
var assigned_bed := ""
var daily_activity := "walk"
var goal_id := ""
var reservation_id := ""
var home_need := 0.18
var family_affinity := 0.65
var completed_visits := 0
var arrived := false
var arrived_at := -1.0
var plan_started := -100.0
var plan_until := 0.0
var plan_failures := 0
var next_retry := 0.0
var replica := false
var _arrived_goal := ""
var social_look_target := Vector3.ZERO
var social_look_until := -1.0
var _next_seat_contact_frame := 0

func _ready() -> void:
	super._ready()
	rng.seed = absi(actor_id.hash()) + 13579
	_decision_timer = float(model_index) * 0.117
	set_meta("household_id", household_id)
	set_meta("home_id", home_id)
	set_meta("relative_id", relative_id)
	set_meta("village_resident", true)

func _decide() -> void:
	if not replica and ecosystem != null:
		ecosystem.plan_resident(self)

func lending_offer() -> String:
	if ecosystem == null or ecosystem.lodges == null or not ecosystem.lodges.has_method("vehicle_for_owner"):
		return ""
	var vehicle: Node3D = ecosystem.lodges.vehicle_for_owner(actor_id)
	if vehicle == null or bool(vehicle.get("guest_access")):
		return ""
	return str(vehicle.get("vehicle_id"))

func lending_response(granted: bool) -> void:
	if ecosystem == null: return
	var text := "Албатта. Мошинро боэҳтиёт ронед ва роҳро барои пиёдагардон озод монед." if granted else "Каме мунтазир шавед; ҳоло мошин дастрас нест."
	ecosystem.subtitle_requested.emit(text,display_name,5.0)
	if avatar != null and not seated: avatar.play_action("talk")

func begin_conversation(at: Vector3, clock: float) -> void:
	if ecosystem != null:
		ecosystem.release_reservation(self)
	super.begin_conversation(at, clock)
	daily_activity = "conversation"
	goal_id = ""
	arrived = false
	plan_until = conversation_until

func _physics_process(delta: float) -> void:
	if replica:
		return
	var fatigue_before := fatigue
	var previous_seat := reservation_id if seated else ""
	var was_seated := seated
	super._physics_process(delta)
	if ecosystem == null:
		return
	if seated != was_seated:
		_seat_contact(reservation_id if seated else previous_seat)
	if state in ["rest","shelter"] and route.is_empty() and not seated:
		# A blocked approach is not restorative furniture use.
		fatigue = clampf(fatigue_before + delta*0.0025,0.0,1.0)
	var inside: bool = ecosystem.home_contains(home_id, global_position)
	home_need = clampf(home_need + delta * (-0.011 if inside and route.is_empty() else 0.0014), 0.0, 1.0)
	var close := global_position.distance_to(destination) < (0.06 if has_seat else 0.48)
	arrived = not goal_id.is_empty() and route.is_empty() and close and (seated if has_seat else true)
	if arrived and _arrived_goal != goal_id:
		_arrived_goal = goal_id
		arrived_at = ecosystem.clock_seconds
		completed_visits += 1
		ecosystem.resident_arrived(self)
	elif not arrived:
		_arrived_goal = ""
	if state == "attend" and ecosystem.clock_seconds >= conversation_until:
		_decision_timer = 0.0
	if avatar != null and route.is_empty() and ecosystem.clock_seconds < social_look_until:
		avatar.set_gaze_target(social_look_target)
	# Culling is visual only. Distant people still walk and collide along their
	# route; no position is extrapolated or snapped to a scheduled destination.
	if avatar != null and ecosystem.player != null:
		avatar.visible = global_position.distance_squared_to(ecosystem.player.global_position) < 78.0 * 78.0

func _seat_contact(id: String) -> void:
	# Only a grounded rural actor that completed a physical seating edge.
	# Far poses, snapshot/replica updates, beds and trips have no Foley.
	if id.is_empty() or get("site_id")==null or not is_on_floor() or bool(get_meta("npc_trip_active",false)):
		return
	var frame := Engine.get_physics_frames()
	if frame<_next_seat_contact_frame:return
	var marker: Dictionary = ecosystem.furniture.get(id,{})
	if marker.get("kind")!="seat":return
	var mixer := get_tree().get_first_node_in_group("orom_seat_foley_mixer")
	if mixer==null:return
	_next_seat_contact_frame=frame+roundi(Engine.physics_ticks_per_second*0.85)
	mixer.event(&"rural_seat_contact" if seated else &"rural_seat_release",global_position+Vector3.UP*0.48)

func refresh_replica(delta: float) -> void:
	if avatar == null:
		return
	var near := ecosystem.player == null or global_position.distance_squared_to(ecosystem.player.global_position) < 78.0 * 78.0
	avatar.visible = near
	_animation_timer += delta
	if near and _animation_timer >= (0.0 if ecosystem.player == null or global_position.distance_to(ecosystem.player.global_position) < 18.0 else 0.16):
		avatar.update_motion(_animation_timer, velocity, seated, false, true, facing, false)
		_animation_timer = 0.0
