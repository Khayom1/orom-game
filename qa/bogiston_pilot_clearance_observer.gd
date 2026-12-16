extends "res://qa/bogiston_infill_test.gd"
## Local read-only diagnostic extension of the unchanged Main test.
## Captures actual collision participants, never changes actions or movement.
var _tick:int=0
var _pilot_contacts:int=0
var _last_tag:String=""
var _samples:Dictionary={}

func _initialize()->void:
	physics_frame.connect(_observe)
	super._initialize()

func _observe()->void:
	_tick+=1
	if not is_instance_valid(game) or not is_instance_valid(game.player):return
	var body:CharacterBody3D=game.player
	if not body.enabled or not Input.is_physical_key_pressed(KEY_W):return
	var roof:Node3D=game.rural_world
	var home:Node3D=null
	var site:Node3D=roof.sites.get("bogiston")
	if is_instance_valid(site):
		var plots:Node3D=site.get_node_or_null("BogistonInfill")
		if is_instance_valid(plots):
			for layout in plots.PLOTS:
				var candidate:Node3D=plots.houses.get(layout.id)
				if is_instance_valid(candidate) and candidate.global_position.distance_squared_to(body.global_position)<100:
					home=candidate;break
	for i in body.get_slide_collision_count():
		var sent:KinematicCollision3D=body.get_slide_collision(i)
		var collider:Variant=sent.get_collider()
		if collider is not CharacterBody3D or not collider.is_in_group("orom_infill_resident"):continue
		_pilot_contacts+=1
		var tag:String=str(collider.actor_id)
		var count:int=int(_samples.get(tag,0))+1
		_samples[tag]=count
		if count in [1,10,60,180,360,720]:
			var player_local:Vector3=home.to_local(body.global_position) if is_instance_valid(home) else body.global_position
			var actor_local:Vector3=home.to_local(collider.global_position) if is_instance_valid(home) else collider.global_position
			var distance:float=Vector2(player_local.x-actor_local.x,player_local.z-actor_local.z).length()
			print("OROM_CLEARANCE_PROBE ",{"sample":_tick,"home":home.name if is_instance_valid(home) else "",
				"player_local":player_local,"actor_local":actor_local,"actor_id":tag,
				"actor_collision_samples":count,"horizontal_distance":distance,
				"player_existing_velocity":body.get_real_velocity(),"actor_existing_velocity":collider.get_real_velocity()})
