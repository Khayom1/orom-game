extends SceneTree
## Verify the actual mathematical comparisons used by tire/foot contacts in Panj.
const W=preload("res://game/yozgand/world_contact.gd")
const R=preload("res://game/rural_layout.gd")
var ctx:W.Context
var points:=PackedVector2Array()
var base_segments:=0
var indexed_segments:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func baseline(q:Vector2,counts:=false)->bool:
	for lane in R.CHASHMASOR_STREETS:
		for i in range(lane.points.size()-1):
			if counts:base_segments+=1
			var a:Vector3=lane.points[i];var b:Vector3=lane.points[i+1]
			if Geometry2D.get_closest_point_to_segment(q,Vector2(a.x,a.z),Vector2(b.x,b.z)).distance_to(q)<float(lane.width)+.1:return true
	for path in R.CHASHMASOR_WALKS:
		if counts:base_segments+=1
		if Geometry2D.get_closest_point_to_segment(q,path[0],path[1]).distance_to(q)<1.15:return true
	return false
func count_indexed(q:Vector2)->bool:
	for seg:Array in ctx._plaza_bins.get(Vector2i((q/W.Context.PLAZA_BIN_M).floor()),ctx._empty_road_bin):
		indexed_segments+=1
		if Geometry2D.get_closest_point_to_segment(q,seg[0],seg[1]).distance_to(q)<float(seg[2]):return true
	return false
func add_edges(a:Vector2,b:Vector2,r:float)->void:
	var n:=(b-a).normalized().orthogonal()
	for j in range(21):
		var q:=a.lerp(b,j*.05)
		for d in [-.031,-.003,0.,.003,.031]:
			points.append(q+n*(r+d))
			points.append(q-n*(r+d))
	for j in range(32):
		var n2:=Vector2.from_angle(TAU*j/32.)
		for d in [-.003,0.,.003]:
			points.append(a+n2*(r+d))
			points.append(b+n2*(r+d))
func timed(indexed:bool)->Dictionary:
	var start:=Time.get_ticks_usec()
	var tally:=0
	for q:Vector2 in points:
		var present:=ctx._legacy_plaza_paved(q) if indexed else baseline(q)
		if present:tally+=1
	return {"ms":float(Time.get_ticks_usec()-start)*.001,"tally":tally}
func run()->void:
	var land:=Node3D.new();ctx=W.Context.new(land)
	for x in range(244*4,334*4+1):
		for z in range(1472*4,1584*4+1):
			points.append(Vector2(x*.25,z*.25))
	for lane in R.CHASHMASOR_STREETS:
		for i in range(lane.points.size()-1):
			var a:Vector3=lane.points[i];var b:Vector3=lane.points[i+1]
			add_edges(Vector2(a.x,a.z),Vector2(b.x,b.z),float(lane.width)+.1)
	for path in R.CHASHMASOR_WALKS:add_edges(path[0],path[1],1.15)
	for q:Vector2 in points:
		var ref:=baseline(q,true)
		if ctx._legacy_plaza_paved(q)!=ref or count_indexed(q)!=ref:failures+=1
	var old:=[];var new:=[];var same:=true
	for k in 3:
		var a:=timed(false);var b:=timed(true)
		same=same and a.tally==b.tally
		old.append(a.ms);new.append(b.ms)
	old.sort();new.sort()
	print("CODE37_PLAZA_CONTACT_QA ",JSON.stringify({"queries":points.size(),"failures":failures,"same_hits":same,"base_segment_tests":base_segments,"indexed_segment_tests":indexed_segments,"bins":ctx._plaza_bins.size(),"median_base_ms":old[1],"median_indexed_ms":new[1]}))
	land.free()
	quit(0 if failures==0 and same and indexed_segments<base_segments else 1)
