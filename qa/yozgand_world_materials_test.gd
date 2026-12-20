extends "res://qa/yozgand_sidearm_touch_test.gd"
## Uses the stock title/game/driver/native chassis. Cross-district relocation
## is a test boundary; each measured contact comes from uninterrupted inputs.
const Catalog=preload("res://game/yozgand/world_contact_catalog.gd")
const Sound=preload("res://game/yozgand/district_vehicle_sound.gd")
var actor:CharacterBody3D
var car:RigidBody3D
var sound:Node3D
var tested:Dictionary={}
func ticks(n:int)->void:
	for i in n:await physics_frame
func run()->void:
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"stock title starts Solo with fleet"):await finish();return
	actor=s.visitor;car=s.fleet.cars[0];sound=s.fleet._sound_by_car[car]
	var land:Node3D=s.world
	var panj:Node3D=land.panj
	var house:Node3D=land.family_layer.houses.get(121)
	var civics:=land.get_node("CivicDestinations")
	await tick_at(house.global_position)
	var y_shapes:=0
	for site:String in Catalog.VILLAGE:y_shapes+=audit(civics.get_node(site),Catalog.VILLAGE[site])
	y_shapes+=audit(house,Catalog.HOME[121])
	check(y_shapes==17,"all seventeen declared Yozgand native shapes resolve unique real owner IDs")
	var power:=civics.get_node("power")
	var strut:CollisionShape3D=power.get_node("Static/Hull9")
	var base:CollisionShape3D=power.get_node("Static/Hull8")
	var shell:=power.get_node("Static/Hull1") as CollisionShape3D
	check(strut.get_parent()==base.get_parent() and shell.get_parent()==base.get_parent() and Sound.describe_contact(shell.get_parent(),native_index(shell))=={"source":&"","material":&"masonry"},"unknown shape on mixed power body is conservative; not wire by ancestry")
	check(native_ray(strut,Vector3.RIGHT)==&"y.power.front_w_wire" and native_ray(base,Vector3.RIGHT)==&"y.power.front_w_base","real native rays on one compound distinguish wire and concrete")
	var signs:Node3D=land.solo_route_signs
	var sign_results:=0
	for row:Dictionary in signs.placements:
		var target:MeshInstance3D=row.node
		await tick_at(target.to_global(Vector3(0,.1,1.55)))
		var resident:=target.get_node_or_null("SteelSignContact") as StaticBody3D
		var h:=2.18 if row.spec.style=="blue" else 1.97
		var hit:=ray(target.to_global(Vector3(0,h,.55)),target.to_global(Vector3(0,h,-.55)))
		var data:=Sound.describe_contact(hit.get("collider"),hit.get("shape",-1))
		if resident!=null and hit.get("collider")==resident and data=={"source":StringName("r.sign."+str(row.spec.id)),"material":&"metal"} and not tested.has(data.source):
			sign_results+=1;tested[data.source]=true
	check(sign_results==9,"all nine original RB08 sign identities resolve through physical panels")
	await tick_at(panj.approach_origin)
	for i in 80:
		if panj.built:break
		await physics_frame
	if not check(panj.built,"normal Panj approach starts staged civic construction"):await finish();return
	var p_shapes:=0
	for site:String in Catalog.PANJ:p_shapes+=audit(panj.art.get(site),Catalog.PANJ[site])
	check(p_shapes==19,"all nineteen declared Panj native shapes mount across six stock civic assets")
	var hospital:Node3D=panj.art.hospital
	var rail:=hospital.get_node("HospitalCollision/RailR") as CollisionShape3D
	var pillar:=hospital.get_node("HospitalCollision/ColumnR") as CollisionShape3D
	check(rail.get_parent()==pillar.get_parent() and native_ray(rail,Vector3.RIGHT)==&"p.hospital.rail_r" and native_ray(pillar,Vector3.BACK)==&"p.hospital.column_r","Panj real rays select steel rail vs masonry column on same body")
	var door:Vector3=s.fleet.door_position(car,0)
	await tick_at(door);c._activate(&"context");await ticks(8)
	if not check(s.fleet.is_driver() and s.fleet.current==car,"original stock Opel driver boarded"):await finish();return
	await drive_center("village",house.to_global(Vector3(-1.3675,1.62,5.40)),house.global_basis.z,.11,house.get_node("Static"),&"y.121.painted_post_w",&"wood")
	var sign_row:Dictionary=signs.placements[3]
	var target:MeshInstance3D=sign_row.node
	await relocalize_for_target(target.global_position)
	var sign_body:=target.get_node_or_null("SteelSignContact") as StaticBody3D
	if check(sign_body!=null,"RB08 midpoint post reappears after streaming"):
		var parts:Array=signs._solid_parts(sign_row.spec)
		var post:Vector3=target.to_global(parts[2][0])
		await drive_center("rb08",post,target.global_basis.z,.071*.5,sign_body,&"r.sign.local_choice_w",&"metal")
		await gentle_sign(post,target.global_basis.z,.071*.5,sign_body)
	# Broad front bumper touches the stock landing before it can reach a
	# raised column; the rails/columns are independently proven above by rays.
	await drive_center("panj",pillar.to_global(Vector3(.13,0,0)),pillar.global_basis.z,.15,pillar.get_parent(),&"p.hospital.stone_landing",&"masonry")
	print("WORLD_MATERIALS ",checks-failures,"/",checks)
	await finish()

func audit(site:Node,rows:Dictionary)->int:
	if site==null:return 0
	var ok:=0
	for path:String in rows:
		var shape:=site.get_node_or_null(path) as CollisionShape3D
		if shape==null or shape.shape==null:continue
		var identity:Dictionary=Sound.describe_contact(shape.get_parent(),native_index(shape))
		if identity=={"source":rows[path][1],"material":rows[path][0]} and not tested.has(identity.source):
			ok+=1;tested[identity.source]=true
		else:print("MATERIAL_MISS ",path," ",identity," expected=",rows[path])
	return ok

func native_index(shape:CollisionShape3D)->int:
	var obj:=shape.get_parent() as CollisionObject3D
	for owner_id in obj.get_shape_owners():
		if obj.shape_owner_get_owner(owner_id)==shape:return obj.shape_owner_get_shape_index(owner_id,0)
	return -1

func ray(a:Vector3,b:Vector3)->Dictionary:
	return actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,[actor.get_rid()]))

func native_ray(shape:CollisionShape3D,edge:Vector3)->StringName:
	var d:=shape.global_basis*edge
	var hit:=ray(shape.global_position+d*.67,shape.global_position-d*.16)
	return Sound.describe_contact(hit.get("collider"),hit.get("shape",-1)).source

func tick_at(at:Vector3)->void:
	at.y=s.world.visit_floor_at(at.x,at.z)+.06
	actor.reset_motion();actor.global_position=at;actor.last_safe_position=at
	s.world.set_visit_focus(at);await ticks(22)

func relocalize_for_target(at:Vector3)->void:
	s.world.set_visit_focus(at)
	# A driver session follows its car. Stage the same actual chassis on safe
	# nearby native ground before the focused approach to avoid stream reversal.
	var q:=ray(at+Vector3.UP*3.,at-Vector3.UP*3.)
	if not q.is_empty():
		pose_at(Transform3D(car.global_basis,Vector3(at.x,float(q.position.y)+car.get_spawn_origin_height_m(),at.z)))
	await ticks(2)

func pose_at(pose:Transform3D)->void:
	car.global_transform=pose;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,pose)
	car.resume_after_recovery(pose.origin)

func gentle_sign(target:Vector3,face:Vector3,radius:float,body:StaticBody3D)->void:
	var d:=face.slide(Vector3.UP).normalized()
	var bumper:=car.get_node("LowerCollision") as CollisionShape3D
	var nose:=-(bumper.position.z-(bumper.shape as BoxShape3D).size.z*.5)
	var level:=Basis.looking_at(-d)
	var counts:Dictionary=sound.diagnostic().events
	var metal_count:=int(counts.get("impact_metal",0))
	var stayed_quiet:=true
	for gap:float in [-.018,.028]:
		var base:=target+d*(radius+nose+gap)
		var ground:=ray(base+Vector3.UP*3.,base-Vector3.UP*3.)
		if ground.is_empty():
			check(false,"RB08 gentle case has native ground");return
		pose_at(Transform3D(level,Vector3(base.x,float(ground.position.y)+car.get_spawn_origin_height_m(),base.z)))
		var touched:=false;var before_contact_speed:=0.
		if gap>0.:await ticks(33);c.keyboard_keys[KEY_W]=true
		for t in 65:
			await physics_frame
			before_contact_speed=maxf(before_contact_speed,Vector2(car.linear_velocity.x,car.linear_velocity.z).length())
			if body in car.get_colliding_bodies():
				touched=true;break
		c.keyboard_keys.erase(KEY_W);c.keyboard_keys[KEY_SPACE]=true;await ticks(24);c.keyboard_keys.erase(KEY_SPACE)
		var quiet:=int(sound.diagnostic().events.get("impact_metal",0))==metal_count
		print("MATERIAL_GENTLE rb08 gap_m=",gap," approach_m_s=",before_contact_speed," native_body_contact=",touched," quiet=",quiet)
		stayed_quiet=stayed_quiet and touched and before_contact_speed<.68 and quiet
	check(stayed_quiet,"anchored post rejects real stationary and very slow bumper contacts")

func drive_center(label:String,target:Vector3,face:Vector3,radius:float,body:CollisionObject3D,source:StringName,material:StringName)->void:
	var approach:=face.slide(Vector3.UP).normalized()
	var direction:= -approach
	var ground_point:=target+approach*(radius+5.)
	s.world.set_visit_focus(ground_point)
	var base:=ray(ground_point+Vector3.UP*3.,ground_point-Vector3.UP*3.)
	if not check(not base.is_empty() and base.normal.y>.89,label+" grounded approach exists"):return
	var pose:=Transform3D(Basis.looking_at(direction),Vector3(ground_point.x,float(base.position.y)+car.get_spawn_origin_height_m(),ground_point.z))
	pose_at(pose);await ticks(65)
	var before:Dictionary=sound.diagnostic().hits
	var begin:=car.global_position
	var reached:=false;var max_speed:=0.;var hits:Dictionary={};var ground_frames:=0
	c.keyboard_keys[KEY_W]=true
	for i in 315:
		await physics_frame
		max_speed=maxf(max_speed,Vector2(car.linear_velocity.x,car.linear_velocity.z).length())
		if body in car.get_colliding_bodies():reached=true
		if car.observed().contact_count>=3:ground_frames+=1
		var result:Dictionary=sound.diagnostic().hits
		if result!=before:
			hits=result
			if result.get("source")==source:break
	c.keyboard_keys.erase(KEY_W);c.keyboard_keys[KEY_SPACE]=true;await ticks(16);c.keyboard_keys.erase(KEY_SPACE)
	var dist:float=begin.distance_to(car.global_position)
	var audible_body:=instance_from_id(int(hits.get("collider_id",0))) as Node
	var native_owner:=Sound._impact_owner(audible_body,int(hits.get("shape",-1)))
	print("MATERIAL_HIT_ID ",label," expected_body=",body.get_path()," actual_body=",audible_body.get_path() if is_instance_valid(audible_body) else "<none>"," owner=",native_owner.name if is_instance_valid(native_owner) else "<none>")
	print("MATERIAL_DRIVE ",label," distance_m=",dist," grounded_frames=",ground_frames," speed_m_s=",max_speed," native_body_contact=",reached," hits=",hits," from=",begin," end=",car.global_position," held=",car.observed().hold," bodies=",car.get_colliding_bodies().map(func(b):return b.name))
	check(reached and audible_body==body and dist>1.5 and ground_frames>40 and hits.get("source")==source and hits.get("material")==material,label+" new actual driven contact dispatches named material")
