extends SceneTree
## Town plan data is cartography only, but four selectable support anchors
## are validated against the real Chashmasor structures, not empty map icons.
const Rural=preload("res://game/rural_layout.gd")
const World=preload("res://game/rural_world.gd")
const Climate=preload("res://game/climate.gd")
var count:=0
var fail:=0

func _initialize()->void:_run.call_deferred()
func _check(label:String,ok:bool,value:Variant="")->void:
	count+=1
	if not ok:fail+=1
	print(("PASS " if ok else "FAIL ")+label+" "+str(value))

func _run()->void:
	var stage:=Node3D.new();root.add_child(stage)
	var player:=CharacterBody3D.new();player.position=Vector3(280,92.02,1530);stage.add_child(player)
	var world:=World.new();stage.add_child(world);world.setup(player,Climate.new(),null)
	var end:=Time.get_ticks_msec()+20000
	while not world.sites.has("chashmasor") and Time.get_ticks_msec()<end:await process_frame
	if not world.sites.has("chashmasor"):quit(2);return
	for i in 6:await physics_frame
	var live:=Rural.points()
	var known:={}
	for p in live:known[p.id]=true
	var region:=Rect2(Rural.VILLAGES[1].region)
	var zone_ids:={}
	for p in Rural.CHASHMASOR_ZONES:
		_check("unique planning zone "+p.id,not zone_ids.has(p.id) and region.encloses(p.bounds))
		zone_ids[p.id]=true
	var space:=stage.get_world_3d().direct_space_state
	var support_ids:={}
	for p in Rural.CHASHMASOR_SUPPORT:
		var ok:bool=not support_ids.has(p.id) and not known.has(p.id) and p.walk.size()>=2 and p.walk.back()==p.entrance
		support_ids[p.id]=true
		var contacts:=[]
		for i in range(1,p.walk.size()):
			var start:Vector3=p.walk[i-1]
			var target:Vector3=p.walk[i]
			var query:=_capsule(start)
			query.motion=target-start
			var result:=space.cast_motion(query)
			contacts.append(Array(result))
			ok=ok and result.size()==2 and result[0]>.998 and space.intersect_shape(query,1).is_empty()
			for j in 25:
				var at:=start.lerp(target,float(j)/24.0)
				ok=ok and absf(Rural.height(at.x,at.z)-at.y)<.072
			ok=ok and space.intersect_shape(_capsule(target),1).is_empty()
		_check("accessible stand point "+p.id,ok,contacts)
	var plot_ids:={}
	for reserve in Rural.CHASHMASOR_RESERVES:
		var bounds:Rect2=reserve.bounds
		var p:Vector3=reserve.position
		var ready:bool=region.encloses(bounds) and bounds.has_point(Vector2(p.x,p.z)) and reserve.status=="reserved"
		ready=ready and not known.has(reserve.id) and not plot_ids.has(reserve.id) and not support_ids.has(reserve.id)
		for zone in Rural.CHASHMASOR_ZONES:ready=ready and not bounds.intersects(zone.bounds)
		plot_ids[reserve.id]=true
		var low:=INF
		var high:=-INF
		for z in 9:
			for x in 9:
				var q:=bounds.position+bounds.size*Vector2(x,z)/8.
				var y:=Rural.height(q.x,q.y)
				low=minf(low,y);high=maxf(high,y)
				var road:=Rural.street_sample(q.x,q.y)
				ready=ready and road.x>road.z+.4 and space.intersect_shape(_capsule(Vector3(q.x,y,q.y)),1).is_empty()
		_check("unbuilt off-road reserved plot "+reserve.id,ready and absf(p.y-Rural.height(p.x,p.z))<.5 and high-low<1.65,{"min":low,"max":high})
	print("OROM_CHASHMASOR_PLAN %d/%d"%[count-fail,count])
	quit(0 if fail==0 else 1)

func _capsule(at:Vector3)->PhysicsShapeQueryParameters3D:
	var q:=PhysicsShapeQueryParameters3D.new()
	var shape:=CapsuleShape3D.new();shape.height=1.70;shape.radius=.28
	q.shape=shape
	q.transform=Transform3D(Basis.IDENTITY,at+Vector3.UP*.89)
	q.collision_mask=1
	return q
