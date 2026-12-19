extends SceneTree
## Load the real district. Steer a test camera through two authored stalls,
## recording when genuine high detail is instantiated independently of cars.
var checked:=0
var failed:=0
func _initialize()->void:go.call_deferred()
func check(ok:bool,label:String)->void:
	checked+=1
	if not ok:
		failed+=1
		printerr("CAR_VIEW_FAIL ",label)
func frames(n:int)->void:
	for i in n:await process_frame
func wait(test:Callable,seconds:float)->bool:
	var end:=Time.get_ticks_msec()+int(seconds*1000.)
	while not bool(test.call()) and Time.get_ticks_msec()<end:
		await create_timer(.03,true,false,true).timeout
	return bool(test.call())
func go()->void:
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(4)
	var game:Node3D=current_scene
	var solo:=game.find_child("SoloButton",true,false) as Button
	solo.pressed.emit()
	for _i in 1600:
		await physics_frame
		if is_instance_valid(current_scene.session) and not current_scene._loading and is_instance_valid(current_scene.session.fleet) and current_scene.session.fleet.parking_ready:break
	if not is_instance_valid(current_scene.session) or current_scene._loading or not is_instance_valid(current_scene.session.fleet):
		printerr("Staged Solo scene did not become ready")
		quit(2);return
	var s:CanvasLayer=game.session
	var fleet:Node3D=s.fleet
	check(await wait(func()->bool:return fleet.cars.size()==4,4.),"four physical bodies initialized")
	if fleet.cars.size()!=4:quit(2);return
	var a:RigidBody3D=fleet.cars[0]
	var b:RigidBody3D=fleet.cars[1]
	var c:=Camera3D.new()
	c.fov=54.
	s.viewport.add_child(c)
	var mid:Vector3=a.global_position.lerp(b.global_position,.5)
	var eye:=mid+Vector3(0.,2.25,-3.4)
	c.global_position=eye
	c.look_at(mid+Vector3(0.,2.25,-40.))
	c.current=true
	var collider_a:=a.get_rid()
	var collider_b:=b.get_rid()
	var xform_a:=a.global_transform
	var xform_b:=b.global_transform
	check(await wait(func()->bool:return not a.has_near_visual() and not b.has_near_visual(),3.),"both cars outside the viewing pyramid mount only their cheap physical silhouettes")
	check(is_instance_valid(a.get_node("FleetVisual")) and is_instance_valid(b.get_node("FleetVisual")), "fallback visuals never disappear")
	var count:int=fleet.detail_promotions
	await create_timer(.34,true,false,true).timeout
	check(fleet.detail_promotions==count,"holding the view away does not build more near models")
	c.look_at(a.global_position+Vector3.UP*.6)
	check(await wait(func()->bool:return a.has_near_visual(),2.),"looking at first Opel mounts its real cabin and wheel assemblies")
	check(not b.has_near_visual(),"Opel behind camera stays inexpensive")
	check((a._art.near as Array).size()>=5,"full body and four wheels actually instantiated")
	c.look_at(b.global_position+Vector3.UP*.6)
	check(await wait(func()->bool:return b.has_near_visual(),2.),"a rapid turn upgrades the second car")
	check(await wait(func()->bool:return not a.has_near_visual(),3.),"first near assembly released beyond the grace, not on first missed frame")
	check(not (a._art.far as Array).is_empty() and not (b._art.near as Array).is_empty(),"every LOD transition retains a model")
	check(a.get_rid()==collider_a and b.get_rid()==collider_b and a.freeze and b.freeze 		and a.global_transform.is_equal_approx(xform_a) and b.global_transform.is_equal_approx(xform_b),"physics identity, pose and parking unchanged")
	check(fleet._sound_by_car[a].get_parent()==a and fleet._sound_by_car[b].get_parent()==b,"both positional sounds still attached")
	c.look_at(mid+Vector3(0.,2.25,-40.))
	check(await wait(func()->bool:return not b.has_near_visual(),3.),"both near instances gone when again looking away")
	print("OROM_CAR_VIEW ",checked-failed,"/",checked," promoted=",fleet.detail_promotions," released=",fleet.detail_releases)
	game.queue_free()
	await frames(30)
	quit(1 if failed else 0)
