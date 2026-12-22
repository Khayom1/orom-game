extends RefCounted
## Local animation and a single arcade scenery contact. Never changes a player,
## NPC, camera, floor, or vehicle. No persistent colliders / per-object polling.
const DURATION := .42
const CONTACT_TIME := .15
const REACH := .95
var elapsed := -1.

func active()->bool:
	return elapsed>=0.

func start()->void:
	if not active():elapsed=0.

func cancel(actor:CharacterBody3D)->void:
	elapsed=-1.
	actor.avatar.solo_punch_weight=0.
	actor.avatar.solo_gesture_shape=0.

func tick(delta:float,owner:CanvasLayer,ceramics:Node3D)->void:
	var actor:CharacterBody3D=owner.visitor
	var before:=elapsed
	elapsed+=delta
	# In chase view the character may be facing across the camera while moving.
	# The short gesture follows the actual animated body, not the chase lens.
	var facing:float=actor.yaw
	if not actor.first_person and Vector2(actor.velocity.x,actor.velocity.z).length_squared()>.04:
		facing=atan2(-actor.velocity.x,-actor.velocity.z)
	var basis:Basis=actor.avatar.global_basis.orthonormalized() if actor.avatar.ready_for_animation else Basis(Vector3.UP,facing+PI)
	var origin:Vector3=actor.global_position+Vector3.UP*1.21
	var direction:Vector3=(basis.z*cos(actor.pitch)+Vector3.UP*sin(actor.pitch)).normalized()
	var travel:=smoothstep(.035,CONTACT_TIME,elapsed)*(1.-smoothstep(CONTACT_TIME,.33,elapsed))
	# The presented animation traces a distinct pickup, arc and settling beat.
	# These visual offsets never feed the scenery contact or change gameplay.
	var pickup:=smoothstep(0.,.044,elapsed)*(1.-smoothstep(.045,.13,elapsed))
	var settle:=smoothstep(.19,.27,elapsed)*(1.-smoothstep(.27,.41,elapsed))
	var arc:=sin(PI*travel)
	actor.avatar.solo_gesture_shape=travel-.34*pickup-.18*settle
	actor.avatar.solo_punch_target=origin-basis.x*(lerpf(.26,.15,travel)+.035*pickup+.033*arc)+direction*(lerpf(.19,.59,travel)-.048*pickup)+Vector3.UP*(.22+.035*arc-.034*settle)
	# Render the closed hand above the bottom edge of the gameplay lens.
	actor.avatar.solo_punch_basis=Basis(direction,basis.x.cross(direction).normalized(),basis.x)
	actor.avatar.solo_punch_weight=smoothstep(0.,.07,elapsed)*(1.-smoothstep(.22,DURATION,elapsed))
	if before<CONTACT_TIME and elapsed>=CONTACT_TIME:
		_contact(actor,owner.world,ceramics,origin,direction)
	if elapsed>=DURATION:cancel(actor)

func _contact(actor:CharacterBody3D,world:Node3D,ceramics:Node3D,origin:Vector3,direction:Vector3)->void:
	var exclusions:Array[RID]=[actor.get_rid()]
	var query:=PhysicsRayQueryParameters3D.create(origin,origin+direction*REACH,0xffffffff,exclusions)
	query.hit_from_inside=true
	var hit:=actor.get_world_3d().direct_space_state.intersect_ray(query)
	var other:=hit.get("collider") as CollisionObject3D
	if not is_instance_valid(other) or not world.is_ancestor_of(other):return
	if other.is_in_group(&"orom_solo_window") and other.has_method(&"contact"):
		other.call(&"contact",&"punch",int(hit.get("shape",-1)),hit.position)
	elif other.is_in_group(&"orom_solo_reactive") and other.has_method(&"apply_solo_impact"):
		other.call(&"apply_solo_impact",&"punch",direction,.35)
	elif is_instance_valid(ceramics) and ceramics.is_ancestor_of(other) and other.is_in_group(&"orom_curated_breakable") and other.has_method(&"try_break_prop"):
		other.call(&"try_break_prop")
