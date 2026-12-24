extends SceneTree
const BMW:=preload("res://game/yozgand/bmw_m5_cs.gd")
const Vehicle:=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual:=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Store:=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
var bad:=0
func ticks(n:int)->void:
	for i in n:await physics_frame
func ck(ok:bool,what:String)->void:
	if not ok:bad+=1
	print("SLOPE37_","PASS " if ok else "FAIL ",what)
func _initialize()->void:run.call_deferred()
func run()->void:
	var c:=Vehicle.new();var art:=Visual.new();var conditions:=Store.new(true)
	ck(c.init_stage(BMW.ROW,art,conditions),"stock BMW from live fleet")
	var ground:=StaticBody3D.new();var col:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(50,2,100);col.shape=box;col.position.y=-1;ground.add_child(col)
	ground.rotation.x=atan(.08);root.add_child(ground)
	c.transform=Transform3D(ground.basis,ground.basis*Vector3.UP*(float(c.get_vehicle_spec().cg)+.03))
	root.add_child(c);c.collision_layer=16;c.collision_mask=1;c.road_query_mask=1;c.begin_driver_range()
	await ticks(300)
	for value in [0,1,-1]:
		ck(c.select_driver_range(value),"select "+str(value));c.request_control(0.,0.,0.,false,0.)
		var initial:=Vector2(c.global_position.x,c.global_position.z)
		await ticks(600)
		var moved:=initial.distance_to(Vector2(c.global_position.x,c.global_position.z))
		ck(moved<.03 and c.observed().contact_count>=3,"10s on 8% incline, P/D/R="+str(value)+", horizontal drift m="+str(moved))
	c.request_control(-1.,0.,0.,false,0.);await ticks(65)
	ck(c.get_longitudinal_speed_mps()<-.2,"gas releases R incline hold")
	c.request_control(0.,1.,0.,false,0.);await ticks(150)
	ck(c.select_driver_range(2),"select N")
	c.request_control(0.,0.,0.,false,0.)
	var before:=Vector2(c.global_position.x,c.global_position.z)
	await ticks(240)
	var roll:=before.distance_to(Vector2(c.global_position.x,c.global_position.z))
	ck(roll>.12 and not c._auto_hold and absf(c.observed().applied_total_wheel_nm)<.001,"neutral freely rolls on incline: "+str(roll)+" m")
	print("SLOPE37_DONE fail=",bad);quit(1 if bad else 0)
