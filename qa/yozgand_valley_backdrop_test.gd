extends SceneTree

var checked:=0
var failed:=0
func _initialize()->void:run.call_deferred()

func check(ok:bool,what:String)->void:
	checked+=1
	if not ok:
		failed+=1
		printerr("VALLEY_FAIL ",what)

func run()->void:
	var scene:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(scene)
	await physics_frame
	check(scene.build_ok,"whole authored district built")
	var valley:Node3D=scene.get_node_or_null("RegionalVisualOnlyTerrain")
	check(is_instance_valid(valley),"district creates the visual valley")
	if not is_instance_valid(valley):
		quit(1);return
	var m:MeshInstance3D=valley.get_node_or_null("VisualValleyRing")
	check(is_instance_valid(m) and m.mesh.get_surface_count()==1,"one visible ring")
	check(valley.find_children("*","CollisionObject3D",true,false).is_empty(),"no substitute collision")
	var box:AABB=m.get_aabb()
	check(box.position.x==-4800. and box.end.x==4800. and box.position.z==-4800. and box.end.z==4800.,"outer bounds")
	for j in range(-960,961,30):
		for p:Vector2 in [Vector2(j,-960.),Vector2(j,960.),Vector2(-960.,j),Vector2(960.,j)]:
			check(is_equal_approx(valley.stitched_height(p),scene.height_local(p.x,p.y)),"original terrain edge unchanged")
	var verge:Node3D=scene.get_node_or_null("LaneUnderstory")
	check(is_instance_valid(verge) and int(scene.counts.get("verge_clusters",0))>30,"grounded visual clusters mounted")
	if is_instance_valid(verge):
		check(verge.find_children("*","CollisionObject3D",true,false).is_empty(),"verge dressing has no obstruction")
	var first:Vector3=scene.arrival_marker()
	scene.set_visit_focus(first)
	var old_keys:Array=scene.corridor.fields.keys()
	for tile:Vector2i in old_keys:
		check(valley._mask_image.get_pixel(tile.x+20,tile.y+20).r==1.,"actual stream tile has rendering priority")
	var p:Vector3=scene.corridor.point_at(2300.)
	scene.set_visit_focus(p)
	for tile:Vector2i in scene.corridor.fields.keys():
		if tile.x>=-20 and tile.x<20 and tile.y>=-20 and tile.y<20:
			check(valley._mask_image.get_pixel(tile.x+20,tile.y+20).r==1.,"priority follows current ground tiles")
	for tile:Vector2i in old_keys:
		if not scene.corridor.fields.has(tile):
			check(valley._mask_image.get_pixel(tile.x+20,tile.y+20).r==0.,"unloaded tile reveals the distant backdrop")
	print("YOZGAND_VISUAL_VALLEY ",checked-failed,"/",checked)
	scene.free()
	quit(0 if failed==0 else 1)
