extends SceneTree
## Fast isolated physical-gate fixture; native small-school colliders, native
## actors/animations, a flat external verge. No handset or full-world claim.
const Director=preload("res://game/people/district_people.gd")
const Campus=preload("res://game/people/village_classroom.gd")
const Motion=preload("res://game/people/village_passage.gd")
class Flat extends Node3D:
	func visit_floor_at(_x:float,_z:float)->float:return 0.
	func valid_visit_position(_v:Vector3)->bool:return true
var errors:=0
var checked:=0
func check(ok:bool,context:String)->void:
	checked+=1
	if not ok:errors+=1;printerr("VILLAGE_ROUTE_FAIL ",context)
func _initialize()->void:run.call_deferred()
func run()->void:
	var d:=Director.new();root.add_child(d);d.set_physics_process(false)
	var w:=Flat.new();root.add_child(w);d.land=w;d._shape.radius=.28;d._shape.height=1.73
	var pl:=CharacterBody3D.new();root.add_child(pl);pl.position=Vector3(-8.,0,8.);d.player=pl
	var civic:=Node3D.new();civic.name="CivicDestinations";w.add_child(civic)
	var sc:Node3D=load("res://assets/panj_yozgand/small_school/school.tscn").instantiate()
	sc.name="school";civic.add_child(sc)
	var ground:=StaticBody3D.new();var cs:=CollisionShape3D.new();var shape:=BoxShape3D.new();shape.size=Vector3(180,.2,180)
	cs.shape=shape;ground.add_child(cs);ground.position.y=-.2;w.add_child(ground)
	var c:=Campus.new();d.add_child(c)
	check(c.bind(w,d.pool),"original 24 chair markers on real school")
	var logic:=Motion.new()
	for i in 5:await physics_frame
	var speeds:={};var positions:={};var gates_in:={};var gates_out:={};var standing:={};var maxwalkers:=0;var max_step:=0.;var was_floor:=0
	var max_lift:=0.;var discontinuities:=0
	for phase:int in 2:
		var start:=414 if phase==0 else 719
		var watch_ids:={}
		for i in 22500:
			await physics_frame
			if i%2400==0:print("VILLAGE_PROGRESS ",phase," tick=",i," in=",logic.handoffs_in," out=",logic.handoffs_out," active=",logic.trips)
			if i%18==0:
				var minute:=start+mini(135,i/60)
				logic.tick(d,c,minute,true,.30)
				var sit_rows:=[]
				for id:String in logic.seated:sit_rows.append(c.presentation[id])
				c.room.draw_class(sit_rows,d.walkers,minute)
				maxwalkers=maxi(maxwalkers,d.walkers.size())
				for id:String in d.walkers:
					if c.room.seated.has(id):errors+=1;printerr("VILLAGE_ROUTE_FAIL duplicate: ",id);quit(1);return
			for id:String in d.walkers:
				var body:CharacterBody3D=d.walkers[id];var pos:=body.global_position
				if positions.has(id):
					var dif:Vector3=pos-positions[id]
					if Vector2(dif.x,dif.z).length()>.075:
						discontinuities+=1
						if discontinuities<20:print("VILLAGE_STEP ",phase," tick=",i," id=",id," stage=",logic.trips.get(id)," from=",positions[id]," at=",pos," next=",body.road[body.foot_index]," contacts=",body.get_slide_collision_count())
					max_step=maxf(max_step,Vector2(dif.x,dif.z).length());max_lift=maxf(max_lift,absf(dif.y))
				positions[id]=pos
				if pos.x> -12.57 and pos.x< -12.20 and absf(pos.z)<.72 and body.current_clip=="walk":
					if phase==0:gates_in[id]=true
					else:gates_out[id]=true
				if body.is_on_floor():was_floor+=1
				watch_ids[id]=true
			for id:String in positions.keys():
				if not d.walkers.has(id):positions.erase(id)
			if (phase==0 and logic.handoffs_in==21 and c.room.seated_count==21) or (phase==1 and logic.handoffs_out==21 and logic.crossed==21 and c.room.seated_count==0):break
		print("VILLAGE_PHASE ",phase," walking=",watch_ids.size()," arrived=",logic.handoffs_in," departed=",logic.handoffs_out," still seated=",c.room.seated_count," gates=",gates_in.size(),"/",gates_out.size()," remaining=",logic.trips," elapsed=",logic.pulse)
		for id:String in logic.trips:
			var a:CharacterBody3D=d.walkers[id]
			print("TRACE ",id," stage=",logic.trips[id]," at=",a.global_position," next=",a.road[a.foot_index]," blocked=",a.blocked_ticks)
		check(watch_ids.size()==21,"all 21 actual distinct bodies in phase "+str(phase))
		if phase==0:
			check(gates_in.size()==21 and c.room.seated_count==21,"all 21 walked past threshold and sat")
			# Seek to 11:59, then observe the entire dismissal continuously.
			logic.tick(d,c,719,true,.30);positions.clear()
		else:check(gates_out.size()==21 and logic.handoffs_out==21 and logic.crossed==21,"all 21 passed threshold outward before verge retirement")
	check(maxwalkers<=7 and max_step<.12 and max_lift<.44 and was_floor>1000,"bounded actors advance physically on ground")
	print("VILLAGE_PUPIL_PATHS ",checked-errors,"/",checked," maxwalkers=",maxwalkers," max_step=",max_step," vertical=",max_lift," floor_samples=",was_floor," crossed=",logic.crossed," unique=",gates_in.size(),"/",gates_out.size())
	d.queue_free();w.queue_free();pl.queue_free();await process_frame;quit(0 if errors==0 else 1)
