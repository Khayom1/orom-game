extends SceneTree
## A translated/rotated Solo waste yard. Its clay samples start at their normal
## heights, but the test ramp is deliberately lower than the old tween's floor.
const Props:=preload("res://game/yozgand/props/curated_breakables.gd")
var failures:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func need(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("CERAMIC_FAIL ",label)
func solid(parent:Node3D,label:String,at:Vector3,size:Vector3,layer:int)->StaticBody3D:
	var body:=StaticBody3D.new();body.name=label;body.position=at
	body.collision_layer=layer;body.collision_mask=0
	var box:=BoxShape3D.new();box.size=size
	var shape:=CollisionShape3D.new();shape.shape=box
	body.add_child(shape);parent.add_child(body)
	return body
func run()->void:
	var district:=Node3D.new();root.add_child(district)
	var civics:=Node3D.new();civics.name="CivicDestinations";district.add_child(civics)
	var yard:=Node3D.new();yard.name="waste";yard.position=Vector3(30,4.2,-90)
	yard.rotation.y=.49;civics.add_child(yard)
	var origin:=Vector3(-4.05,.003,3.90)
	var ramp:=solid(yard,"Ramp",origin+Vector3(0,-.36,0),Vector3(10,.16,10),1)
	ramp.rotation.z=.12
	var barrier:=solid(yard,"Barrier",origin+Vector3(.29,.2,0),Vector3(.04,1,.29),1)
	# A body on the actor layer crosses the same path. Chips should not stand on it.
	solid(yard,"NotScenery",origin+Vector3(0,-.07,0),Vector3(6,.04,6),2)
	for i in 3:await physics_frame
	var props:=Props.new();district.add_child(props)
	for i in 3:await physics_frame
	var articles:=get_nodes_in_group(Props.GROUP)
	need(articles.size()==3,"three actual articles")
	for article:StaticBody3D in articles:
		need(article.call("try_break_prop") and not article.call("try_break_prop"),"single state transition")
		need(not article.visible and article.collision_layer==0,"intact hull disabled immediately")
	var batches:Array=[]
	for child in props.get_children():
		if child is MultiMeshInstance3D:batches.append(child)
	need(batches.size()==3,"three instanced batches")
	if batches.size()!=3:quit(1);return
	var chips:int=0
	for batch:MultiMeshInstance3D in batches:
		chips+=batch.multimesh.instance_count
		need(batch.get_child_count()==0 and batch.multimesh.mesh==batches[0].multimesh.mesh,"shared mesh, no debris bodies")
	need(chips==18,"worst-case chip budget")
	var group=batches[0]
	need(group.get("speeds") is PackedVector3Array,"native chip motion replaces fixed tween")
	if not group.get("speeds") is PackedVector3Array:quit(1);return
	var previous_velocity:Vector3=group.speeds[1]
	var previous_side:Vector3=group.speeds[0]
	var saw_bounce:=false
	var saw_wall:=false
	var settled_count:=0
	var frame_till_rest:=-1
	var static_samples:=PackedVector3Array()
	for frame in 66:
		await physics_frame
		if not is_instance_valid(group):break
		var current:Vector3=group.speeds[1]
		if previous_velocity.y<-.55 and current.y>.15:saw_bounce=true
		previous_velocity=current
		var current_side:Vector3=group.speeds[0]
		var wall_normal:=barrier.global_basis.x.normalized()
		if previous_side.dot(wall_normal)>.18 and current_side.dot(wall_normal)<-.05:saw_wall=true
		previous_side=current_side
		settled_count=0
		for batch in batches:
			if not is_instance_valid(batch):continue
			for j in Props.CHIPS:settled_count+=int(batch.settled[j])
		if settled_count==chips and frame_till_rest<0:
			frame_till_rest=frame
			static_samples=group.centers.duplicate()
	need(saw_wall,"first chip deflected by yard-space vertical barrier")
	need(saw_bounce,"chip rebounds after falling onto actual ramp")
	need(settled_count==chips and frame_till_rest>=0 and frame_till_rest<65,"all chips settled before expiry")
	for batch in batches:
		if not is_instance_valid(batch):continue
		var max_gap:=0.
		var lowest_clearance:=100.
		for j in Props.CHIPS:
			var local:=ramp.to_local(batch.centers[j])
			max_gap=maxf(max_gap,absf(local.y-.08-.009))
			lowest_clearance=minf(lowest_clearance,-yard.to_local(batch.centers[j]).y)
		need(max_gap<.006,"all resting centers follow sloped support not hardcoded floor; error="+str(max_gap))
		need(lowest_clearance>.10,"actor layer ignored")
	if static_samples.size()==Props.CHIPS:
		need(group.centers==static_samples,"stopped centers remain still")
	for i in 20:await physics_frame
	need(props.get_child_count()==0,"every temporary visual retired")
	need(is_instance_valid(barrier) and is_instance_valid(ramp),"original solids unchanged")
	print("CERAMIC_CONTACT ",checks-failures,"/",checks," max_chips=",chips," rest_frame=",frame_till_rest," wall=",saw_wall," bounce=",saw_bounce)
	district.queue_free();await process_frame
	quit(0 if not failures else 1)
