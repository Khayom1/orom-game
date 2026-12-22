extends SceneTree
## Exercise repeated real skinned actors (normal mesh, normal humanoid lifecycle)
## with no map, so material ownership warnings can be attributed to this system.
const Actors:=preload("res://game/people/district_actor.gd")
const Pool:=preload("res://game/people/people_art.gd")
const Calendar:=preload("res://game/people/district_schedule.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
	root.size=Vector2i(440,240);var world:=Node3D.new();root.add_child(world)
	var cam:=Camera3D.new();world.add_child(cam);cam.position=Vector3(0,1.1,4);cam.look_at(Vector3(0,.9,0),Vector3.UP);cam.current=true
	var pool:=Pool.new();var actors:Array[CharacterBody3D]=[]
	var ids:={}
	for p:Dictionary in Calendar.PEOPLE.data:
		if p.own_art or not p.category in ["student","worker","adult","elder"] or ids.has(p.art):continue
		ids[p.art]=true;var a:=Actors.new();a.setup(p,"test","study",PackedVector3Array(),pool);world.add_child(a);a.position.x=float(actors.size())*.25;a.set_physics_process(false);actors.append(a)
	var switched:=0
	for step in 12:
		var near:=step%2==1
		for a:CharacterBody3D in actors:
			if OS.get_environment("OROM_LOD_DETAIL")=="1":print("LOD_CHANGE ",step," ",a.person.art," ",a.person.id)
			var loaded:bool=a.update_art(near)
			for tries in 3000:
				if loaded:break
				await process_frame;loaded=a.update_art(near)
			if not loaded:printerr("LOD_NOT_READY ",a.person.id," ",near);quit(3);return
			switched+=1;await process_frame
		if DisplayServer.get_name()!="headless":RenderingServer.force_draw(false,1./60.)
		await process_frame
	if OS.get_environment("OROM_LOD_DETAIL")=="1":print("LOD_FINISH")
	world.queue_free();await process_frame;await process_frame;await process_frame
	print("PEOPLE_LOD ids=",ids.size()," changes=",switched," render=",DisplayServer.get_name());quit(0 if switched>=36 else 1)
