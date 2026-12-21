extends "res://qa/yozgand_world_physics_stress.gd"
const Support:=preload("res://game/yozgand/room_road_support.gd")
func floor_sample(at:Vector3,mask:int)->Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at+Vector3.UP*.8,at-Vector3.UP*.8,mask))
func run()->void:
	if not check(await mount_solo(),"native stock world entered"):quit(1);return
	var road:Node3D=world.corridor;var origin:=actor.global_position
	var x:Vector3=road.point_at(3473.)
	place(x+Vector3.UP*.10);await ticks(45)
	var rows:Array=[];var native_road:=0
	for s in range(3373,3574,4):
		for side:float in [-1.48,1.48]:
			var v:Vector3=road.point_at(s);var h:Vector3=road.point_at(s+1)-road.point_at(s-1)
			v+=Vector3(-h.z,0.,h.x).normalized()*side;var hit:=floor_sample(v,1)
			if hit.is_empty():continue
			rows.append([v,hit.position.y]);native_road+=int("Road_" in str(hit.collider.get_path()))
	check(rows.size()==102 and native_road>60,"ordinary streamer owns original sampled highway before test")
	place(origin);await ticks(45)
	var orig_focus:Vector3=road.last_focus;var original_keys:Array=road.roads.keys();original_keys.sort()
	var missing:=0
	for r:Array in rows:missing+=int(floor_sample(r[0],1).is_empty())
	if not check(missing==102,"remote host baseline has no native road support when visual focus remains at home"):quit(1);return
	var s:=Support.new();s.name="RoomTrafficFloors";world.add_child(s);s.setup(road);s.refresh([x],actor.global_position);await ticks(4)
	var max_gap:=0.;var hits:=0;var invisible:=0
	for row:Array in rows:
		var r:=floor_sample(row[0],s.REMOTE_FLOOR)
		if r.is_empty():continue
		hits+=1;max_gap=maxf(max_gap,absf(r.position.y-float(row[1])));invisible+=int(floor_sample(row[0],1).is_empty())
	var after:Array=road.roads.keys();after.sort()
	check(hits==102 and max_gap<.035,"remote support matches original loaded surface, both wheel lines over 200 m")
	check(invisible==102 and original_keys==after and orig_focus==road.last_focus,"host camera/visual stream and all ordinary player's queries stay unchanged")
	check(s.pages.size()>0 and s.pages.size()<=s.LIMIT and s.find_children("*","GeometryInstance3D",true,false).is_empty(),"capped collision-only pages, no visual or compute renderer")
	check(s.feet.size()==1 and s.feet[0].collision_layer==s.REMOTE_FOOT,"fresh observed character only occupies the traffic solver, never player collision")
	var count:=s.pages.size()
	s.refresh([],actor.global_position);await ticks(3)
	check(s.pages.is_empty() and s.feet.is_empty() and floor_sample(x,s.REMOTE_FLOOR).is_empty(),"leaving the road frees all remote support and foot occupancy")
	print("REMOTE_ROAD_MATCH ",{"points":hits,"actual_native_road_hits":native_road,"max_y_error":max_gap,"host_distance":origin.distance_to(x),"caps":s.LIMIT,"pages_at_guest":count,"sum_triangle_pages_created":s.total_faces,"host_focus_unchanged":orig_focus==road.last_focus})
	game.return_to_menu();await ticks(7);print("REMOTE_ROAD_SUPPORT ",checks-failures,"/",checks);quit(0 if failures==0 else 1)
