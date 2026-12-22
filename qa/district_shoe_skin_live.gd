extends "res://qa/yozgand_world_physics_stress.gd"
## Stock title → Solo, actual mapped road meshes and native collision. Only
## staging at road centers is synthetic; all queries and subsequent gait are live.
const Shoe=preload("res://game/people/shoe_support.gd")
func run():
	if not check(await mount_solo(),"stock title / Solo / actual visitor"):quit(1);return
	var helper:=Shoe.new()
	var sources:=get_nodes_in_group(Shoe.GROUP)
	check(sources.size()>0,"active world registered rendered surfaces")
	var roads:Array=preload("res://game/yozgand/yozgand.json").data.roads
	var hits:=0;var sampled:=0;var skin_max:=0.;var best:=Vector3.ZERO
	for road:Dictionary in roads:
		for j in range(1,road.points.size()):
			var a:=Vector2(road.points[j-1][0],road.points[j-1][1]);var b:=Vector2(road.points[j][0],road.points[j][1])
			var p:Vector2=a.lerp(b,.5);var y:float=world.height_local(p.x,p.y);if not is_finite(y):continue
			var q:=Vector3(p.x,y,p.y)
			var ray:=PhysicsRayQueryParameters3D.create(q+Vector3.UP*.5,q-Vector3.UP*.5,1,[actor.get_rid()])
			var contact:=actor.get_world_3d().direct_space_state.intersect_ray(ray)
			if contact.is_empty():continue
			var phys:Vector3=contact.position
			var dy:=helper.skin_y(actor,phys)-phys.y
			if dy>.055 and dy<.22:
				hits+=1
				if dy>skin_max:skin_max=dy;best=phys
			sampled+=1
			if sampled>=110:break
		if sampled>=110:break
	check(hits>=40,"mapped road triangle height differs from physics at "+str(hits)+"/"+str(sampled)+" sampled sites")
	place(best+Vector3.UP*.08);await ticks(100)
	var av:Node3D=actor.avatar;var center:=actor.global_position
	var target:=helper.skin_y(actor,center)
	print("STOCK_SOLE actor=",center," actual skin gap=",target-center.y," visual lift=",av.body.position.y," mounted sources=",sources.size())
	check(actor.is_on_floor() and av.body.position.y>.05 and absf(av.body.position.y-(target-center.y))<.015,"actual grounded player visual follows mapped road; capsule stays on its original floor")
	quit(int(failures>0))
