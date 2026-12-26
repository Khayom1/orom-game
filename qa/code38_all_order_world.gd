extends SceneTree
## Full mounted real map and actual handset button callbacks. Controlled QA
## relocation between delivery trials is not a player-facing teleport feature.
const Catalog=preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd")
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checks+=1;if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label);return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func finish()->void:
	print("CODE38_ALL_ORDER_WORLD ",checks-failures,"/",checks);quit(1 if failures else 0)
func run()->void:
	root.size=Vector2i(720,480)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
	for i in 120:
		await process_frame
		if is_instance_valid(current_scene):break
	var main:=current_scene
	if not is_instance_valid(main):ck(false,"actual main scene available");quit(1);return
	var solo:=main.find_child("SoloButton",true,false) as Button
	if solo==null:quit(2);return
	solo.pressed.emit()
	for i in 4600:
		await physics_frame
		if is_instance_valid(main.session) and not main._loading and main.mount_stage=="ready":break
	if not ck(is_instance_valid(main.session) and main.mount_stage=="ready","real Solo mount settled"):finish();return
	var session:CanvasLayer=main.session;var actor:CharacterBody3D=session.visitor;var fleet:Node3D=session.fleet;var orders:RefCounted=fleet.orders
	if not ck(fleet.orders_enabled() and fleet.parking_ready and fleet.cars.is_empty(),"private roster begins empty"):finish();return
	var start:Vector3=actor.global_position
	session.handset.toggle();await ticks(12)
	var phone:Node3D=session.handset.phone
	if not ck(is_instance_valid(phone) and phone.district_order_fleet==fleet,"real 3D handset binds the fleet"):finish();return
	var ui:Control=phone.ui;ui.open_app("cars")
	var rows:Array=orders.rows();var buttons:Array[Button]=[]
	for button:Button in ui.content.find_children("*","Button",true,false):
		if button.text=="Фармоиш" and not button.disabled:buttons.append(button)
	if not ck(rows.size()==11 and buttons.size()==rows.size(),"eleven actual enabled phone order buttons, no placeholders"):finish();return
	for i in rows.size():
		var row:Dictionary=rows[i];var button:Button=buttons[i];var model:String=row.model_key;var dims:Vector3=Catalog.get_stage_spec(model).dims
		orders.next_request=0;button.pressed.emit();await ticks(4)
		var car:RigidBody3D=orders.owned(row.instance_id)
		if not is_instance_valid(car):
			# Same bounded production search; test positions are deliberately
			# separated. Never create or force a car if no ground is safe.
			for ring:float in [8.,16.,26.,40.,58.,80.]:
				for angle:float in [0.,60.,120.,180.,240.,300.]:
					var p:=start+Basis(Vector3.UP,deg_to_rad(angle+17.*i)).z*ring
					p.y=session.world.visit_floor_at(p.x,p.z)+.07
					if not session.world.valid_visit_position(p):continue
					actor.global_position=p;actor.last_safe_position=p;actor.reset_motion();session.world.set_visit_focus(p)
					await ticks(6)
					if orders.find_delivery(actor.global_position,actor.yaw,dims,null,model).is_empty():continue
					orders.next_request=0;button.pressed.emit();await ticks(4)
					car=orders.owned(row.instance_id)
					if is_instance_valid(car):break
				if is_instance_valid(car):break
		if not ck(is_instance_valid(car) and car.model_key==model and "омад" in orders.status,"actual handset delivered "+model):continue
		car.far_visual(false)
		ck(car.has_near_visual() and car.get_meta("district_seat_markers",[]).size()>=1 and car.get_node_or_null("FleetVisual")!=null,"native near model and real driver seat "+model)
		ck(car.global_position.distance_to(actor.global_position)>=4.,"production delivery spacing "+model)
		button.pressed.emit();await ticks(2)
		ck(orders.owned(row.instance_id)==car,"no duplicate identity after repeated UI tap "+model)
	ck(fleet.cars.size()==11,"all eleven distinct physical private cars delivered")
	finish()
