extends "res://qa/yozgand_sidearm_touch_test.gd"
## Named stock exterior route regression: one supported placement at the public approach per site,
## never place the actor into a target or return choke after that.
const Sites = preload("res://game/yozgand/civic.json")
const MARKS := {
	"power": ["Gate", "Approach", "ServiceStand"],
	"water": ["Gate","Approach","PublicPad","UsePoint"],
	"waste": ["Gate","Approach","LoadingStand","SortingPad"],
	"school":["Gate","FrontEntrance"],
	"clinic":["Gate","StepFreeEntry"],
	"mosque":["ParcelGate","AyvonEntrance"],
	"shop":["PlotGate","ShopEntrance"],
	"bus":["Gate","ShelterClear","BoardingPoint"],
}
var actor:CharacterBody3D
func ticks(n:int)->void:
	for i in n:await physics_frame
func point(u:Vector2)->Vector3:
	return Vector3(u.x,s.world.visit_floor_at(u.x,u.y)+.07,u.y)
func xz(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func marker(site:Node3D,id:String)->Vector3:
	var m:=site.find_child(id,true,false) as Marker3D
	return m.global_position if m!=null else Vector3.INF
func leg(destination:Vector3,tag:String)->bool:
	var beg:=actor.global_position
	var at:=beg
	var ticks_on_floor:=0;var solid:=[]
	var d:=xz(destination)-xz(at)
	var max_ticks:=clampi(ceili(d.length()*40.+100.),90,2600)
	var motion:=0.;var idle:=0
	for i in max_ticks:
		at=actor.global_position
		d=xz(destination)-xz(at)
		if d.length()<.39:
			print("YARD_LEG PASS ",tag," at=",at," target=",destination," travel=",motion," ground=",ticks_on_floor)
			c.move_vector=Vector2.ZERO;await ticks(6);return true
		actor.yaw=atan2(-d.x,-d.y)
		c.move_vector=Vector2.UP*.80
		await physics_frame
		ticks_on_floor+=int(actor.is_on_floor())
		var moved:=actor.global_position.distance_to(at)
		motion+=moved
		idle=idle+1 if moved<.008 else 0
		if idle==45 or idle==90:
			for j in actor.get_slide_collision_count():
				var ci:=actor.get_slide_collision(j)
				var against:=ci.get_collider() as CollisionObject3D
				if is_instance_valid(against):
					var owner:=ci.get_collider_shape() as Node
					var detail:=str(against.get_path())+(" "+owner.name if is_instance_valid(owner) else "")
					if detail not in solid:solid.append(detail)
		if idle>145:break
	c.move_vector=Vector2.ZERO;await ticks(6)
	print("YARD_LEG HOLD ",tag," begin=",beg," at=",actor.global_position," target=",destination," residual=",d.length()," traveled=",motion," blockers=",solid)
	return false
func run()->void:
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"actual stock Solo reaches Yozgand services"):await finish();return
	actor=s.visitor
	var start_count:=0;var joined_count:=0;var returning_count:=0
	for desc:Dictionary in Sites.data:
		var site:=s.world.get_node_or_null("CivicDestinations/"+str(desc.id)) as Node3D
		if site==null or not MARKS.has(str(desc.id)):continue
		var a:=Vector2(desc.join[0],desc.join[1])
		var prep:=point(a)
		actor.reset_motion();actor.global_position=prep;actor.last_safe_position=prep
		s.world.set_visit_focus(prep);await ticks(24)
		var t:Array[Vector3]=[prep]
		for n:String in MARKS[desc.id]:
			var p:=marker(site,n)
			if p.is_finite():t.append(p)
		start_count+=1;var depth:=0
		for i in range(1,t.size()):
			if not await leg(t[i],str(desc.id)+" in "+str(MARKS[desc.id][i-1])):break
			depth=i
		if depth>0 and depth==t.size()-1:joined_count+=1
		var returned:=depth>0
		for i in range(depth-1,-1,-1):
			if not await leg(t[i],str(desc.id)+" out "+str(i)):
				returned=false;break
		if returned:returning_count+=1
	print("YARD_MATRIX attempted=",start_count," complete_ingress=",joined_count," reverse_to_public=",returning_count)
	check(start_count==8 and joined_count==8 and returning_count==8,"all eight tested marked exterior routes admit native walking and native return")
	await finish()
