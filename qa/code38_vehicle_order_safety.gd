extends SceneTree
## Runs the actual delivery search, safety probes, ownership IDs, requests and
## native Stage powertrain on deterministic geometry. No full-map import.
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")

class Visit extends CanvasLayer:
	var primary:=true
	var deliveries:Array[String]=[]
	func accept_delivered_checkpoint_vehicle(car:RigidBody3D)->void:deliveries.append(car.instance_id)
class Walker extends CharacterBody3D:
	var enabled:=true
	var in_water:=false
	var yaw:=0.
class Wet extends Node3D:
	var all_wet:=false
	func solo_surface_at(_x:float,_z:float)->float:return .10 if all_wet else -INF
class Land extends Node3D:
	var allowed:=true
	func valid_visit_position(p:Vector3)->bool:return allowed and p.is_finite() and absf(p.x)<29. and absf(p.z)<29.
class Map extends RefCounted:
	const ROAD_BIN_M:=32.
	var _road_bins:Dictionary={}
	var _fields:Array=[]
	var road:=false
	func shelter_material_at(_p:Vector3)->StringName:return &""
	func outdoor_material_at(_p:Vector3)->StringName:return &"paving" if road else &"earth"
class Art extends RefCounted:
	var models={"opel_astra_g":{},"toyota_corolla_s_2012":{}}
	func attach(car:Node3D,_row:Dictionary)->Dictionary:return {"shim":car}
class FleetFixture extends Node3D:
	var lan_role:=""
	var session:Node
	var land:Node3D
	var actor:CharacterBody3D
	var visual:RefCounted=Art.new()
	var map:=Map.new()
	var condition:=Condition.new(true)
	var cars:Array[RigidBody3D]=[]
	var current:RigidBody3D
	var panj_bmw:RigidBody3D
	var aboard:=false
	func delivery_map_contact()->RefCounted:return map
	func _ground(xz:Vector2,exclude:Array[RID]=[])->Dictionary:
		var q:=PhysicsRayQueryParameters3D.create(Vector3(xz.x,1.8,xz.y),Vector3(xz.x,-1.8,xz.y),1,exclude)
		var hit:=land.get_world_3d().direct_space_state.intersect_ray(q)
		return hit if not hit.is_empty() and hit.normal.y>.94 and absf(hit.position.y)<.45 else {}
	func _place_row(_idx:int,slot:Dictionary,row:Dictionary,_report:bool,_restore:=false)->bool:
		# The production module owns all geometry policy. Fixture only
		# instantiates the same calibrated rigid body without missing art.
		var car:=Stage.new()
		if not car.init_stage(row,visual,condition):car.free();return false
		car.position=Vector3(slot.x,0.,slot.z)-Basis(Vector3.UP,deg_to_rad(slot.yaw_deg))*car.get_visual_datum_local_m()+Vector3.UP*.016
		car.rotation.y=deg_to_rad(slot.yaw_deg);car.freeze=true
		car.collision_layer=16;car.collision_mask=1|2|4|8|16
		add_child(car);cars.append(car);return true

var checks:=0
var failed:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failed+=1
	print("PASS " if ok else "FAIL ",msg)
func frames(n:int):
	for i in n:await physics_frame
func box(world:Node3D,size:Vector3,at:Vector3,layer:=1)->StaticBody3D:
	var body:=StaticBody3D.new();body.collision_layer=layer
	var collider:=CollisionShape3D.new();var shape:=BoxShape3D.new()
	shape.size=size;collider.shape=shape;body.add_child(collider)
	world.add_child(body);body.position=at
	return body
func _initialize()->void:run.call_deferred()
func run()->void:
	var world:=Land.new();root.add_child(world)
	var ground:=box(world,Vector3(56,1,56),Vector3(0,-.5,0))
	var wet:=Wet.new();wet.name="DocumentedWaterPoints";world.add_child(wet)
	var session:=Visit.new();root.add_child(session)
	var actor:=Walker.new();world.add_child(actor);actor.collision_layer=2
	var c:=CollisionShape3D.new();var capsule:=CapsuleShape3D.new();capsule.radius=.29;capsule.height=1.74;c.shape=capsule;c.position.y=.88;actor.add_child(c)
	var fleet:=FleetFixture.new();world.add_child(fleet);fleet.session=session;fleet.land=world;fleet.actor=actor
	var real_art:bool="--real-art" in OS.get_cmdline_user_args()
	if real_art:
		var Visual=load("res://game/yozgand/fleet/runtime/stage/stage_visual.gd") as Script
		if not Visual:quit(3);return
		fleet.visual=Visual.new()
	var orders:=Orders.new();orders.setup(fleet)
	await frames(3)
	var model="opel_astra_g";var dims:Vector3=Catalog.get_spec(model).dims
	ck(orders.enabled() and fleet.cars.is_empty(),"Solo begins without a private parking car")
	ck(orders.rows().size()>=3 and orders.available(orders._row_for("bmw_m5_cs"))==real_art,"actual imported model admission matches loaded visual catalog")
	ck(not orders.validate(Vector3(8,0,0),0.,dims).is_empty(),"flat dry free footprint accepted")
	var barrier:=box(world,Vector3(4,2,5),Vector3(8,1,0),16);await frames(2)
	ck(orders.validate(Vector3(8,0,0),0.,dims).is_empty(),"occupied footprint rejected")
	barrier.queue_free();await frames(3)
	var roof:=box(world,Vector3(8,.3,8),Vector3(8,5,0));await frames(2)
	ck(orders.validate(Vector3(8,0,0),0.,dims).is_empty(),"building roof rejected even when vehicle fits underneath")
	ck(not orders.validate(Vector3(8,0,0),0.,dims,null,false).is_empty(),"legitimate saved car under high roof remains restorable")
	var low_roof:=box(world,Vector3(8,.3,8),Vector3(8,1.2,0));await frames(2)
	ck(orders.validate(Vector3(8,0,0),0.,dims,null,false).is_empty(),"saved car still cannot intersect a low awning")
	low_roof.queue_free();await frames(2)
	roof.queue_free();await frames(3)
	wet.all_wet=true
	ck(orders.validate(Vector3(8,0,0),0.,dims).is_empty(),"water anywhere in footprint rejected")
	wet.all_wet=false;fleet.map.road=true
	ck(orders.find_delivery(Vector3.ZERO,0.,dims).is_empty(),"no order on active road material")
	fleet.map.road=false
	fleet.map._road_bins[Vector2i.ZERO]=[[Vector2(8,-10),Vector2(8,10),3.,&"earth"]]
	ck(orders.validate(Vector3(8,0,0),0.,dims).is_empty(),"unsealed dirt lane rejected")
	fleet.map._road_bins.clear()
	world.allowed=false
	ck(orders.find_delivery(Vector3.ZERO,0.,dims).is_empty(),"outside authored playable domain rejected")
	world.allowed=true
	ck(orders.validate(Vector3(0,0,0),0.,dims).is_empty(),"no summon onto player")
	orders.request(model);orders.tick();await frames(2)
	ck(fleet.cars.size()==1 and orders.owned("yozgand_parked_01")!=null and "омад" in orders.status,"one native calibrated Opel is created, stable ID")
	ck(session.deliveries==["yozgand_parked_01"],"save backend gets successful stable ID only after native materialization")
	if fleet.cars.is_empty():quit(1);return
	var original:=fleet.cars[0];var before:=original.global_position
	orders.request(model);orders.tick()
	ck(fleet.cars.size()==1 and "интизор" in orders.status,"cooldown and second request no duplicate")
	ck(session.deliveries.size()==1,"rejected request cannot consume dormant checkpoint")
	actor.global_position=Vector3(-9,0.,0.);await frames(2);orders.next_request=0
	orders.request(model);orders.tick();await frames(2)
	ck(fleet.cars.size()==1 and fleet.cars[0]==original and original.global_position.distance_to(before)>3.,"same instance relocates preserving unique identity")
	fleet.aboard=true;fleet.current=original;orders.next_request=0;before=original.global_position
	orders.request(model);orders.tick()
	ck(original.global_position==before and orders.pending.is_empty(),"occupied driver cannot be teleported")
	fleet.aboard=false;fleet.current=null
	fleet.lan_role="host"
	orders.request(model);orders.tick()
	ck(original.global_position==before and orders.pending.is_empty() and "LAN" in orders.status,"unnegotiated LAN summon fails closed")
	fleet.lan_role=""
	actor.enabled=true
	var restored:=orders.restore("yozgand_corolla_01",Vector3(-6,0.,0.),0.)
	ck(restored!=null and restored.instance_id=="yozgand_corolla_01","nearby validated parked save ID can rehydrate during walking without user-order spacing")
	ck(orders.restore("unknown-id",Vector3(18,0.,0.),0.)==null,"unknown save model blocked")
	if restored:
		ck(orders.restore("yozgand_corolla_01",Vector3(17,0.,0.),0.)==restored and fleet.cars.size()==2,"duplicate save ID not respawned")
	var bad:=orders.restore("panj_bmw_m5_cs",Vector3(10.,-30.,0.),0.)
	ck(bad==null,"unavailable or malformed saved model rejected")
	if real_art:
		ck(original.get_node_or_null("FleetVisual")!=null,"ordered Opel has actual loaded vehicle visual")
		original.far_visual(false)
		ck(original.has_near_visual(),"ordered Opel upgrades to authored near/cabin visual")
		if restored:
			restored.far_visual(false)
			ck(restored.has_near_visual() and restored.get_node_or_null("FleetVisual")!=null,"restored Corolla has actual authored near/cabin visual")
		actor.enabled=true
		actor.global_position=Vector3(3,0,-11);await frames(2);orders.next_request=0
		orders.request("bmw_m5_cs");orders.tick();await frames(2)
		var bmw:=orders.owned("panj_bmw_m5_cs")
		ck(is_instance_valid(bmw) and fleet.panj_bmw==bmw,"actual imported BMW delivered through same native request")
		if is_instance_valid(bmw):
			bmw.far_visual(false)
			ck(bmw.has_near_visual() and bmw.get_node_or_null("FleetVisual")!=null,"BMW retains native imported near body and wheel art")
	# Actual Stage controls, engine/physics; the test art is a fixture only.
	actor.enabled=true;original.freeze=false
	original.begin_driver_range()
	await frames(70)
	ck(original.select_driver_range(1),"ordered rigid body accepts drive range")
	original.request_control(1.,0.,0.,false,0.)
	await frames(70)
	ck(original.observed().engine_running and original.linear_velocity.length()>.2,"ordered stage engine actually propels native chassis")
	print("CODE38_ORDER_SAFETY ",checks-failed,"/",checks);quit(1 if failed else 0)
