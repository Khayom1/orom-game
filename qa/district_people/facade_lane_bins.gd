extends SceneTree
## Exercise the production walking clearance predicate against the previous
## exact narrow phase and its 48m buckets at real verge and grid boundaries.
const S:=preload("res://game/people/facade_home_life.gd")
var svc:=S.new()
var old:={}
var samples:=PackedVector3Array()
func _old(p:Vector3)->bool:
	var x:=Vector2(p.x,p.z)
	for r:Array in old.get(svc._cell(p),[]):
		if x.distance_squared_to(Geometry2D.get_closest_point_to_segment(x,r[0],r[1]))<float(r[2])*float(r[2]):return false
	return true
func _bench(after:bool)->Array:
	var yes:=0;var begin:=Time.get_ticks_usec()
	if after:
		for p in samples:
			if svc._outside_lane(p):yes+=1
	else:
		for p in samples:
			if _old(p):yes+=1
	return [Time.get_ticks_usec()-begin,yes]
func _initialize()->void:
	svc.setup();var nseg:=0
	for source:JSON in [preload("res://game/yozgand/yozgand.json"),preload("res://game/yozgand/west-neighborhood.json"),preload("res://game/yozgand/panj-quarter.json")]:
		for line:Dictionary in source.data.roads+source.data.get("game_access",[]):
			var ar:Array=line.points
			for i in range(1,ar.size()):
				var u:=Vector2(ar[i-1][0],ar[i-1][1]);var v:=Vector2(ar[i][0],ar[i][1])
				var radius:=float(line.width_m)*.5+.32
				var lo:=u.min(v)-Vector2.ONE*radius;var hi:=u.max(v)+Vector2.ONE*radius
				for xx in range(floori(lo.x/S.CELL),floori(hi.x/S.CELL)+1):
					for zz in range(floori(lo.y/S.CELL),floori(hi.y/S.CELL)+1):
						var k:=Vector2i(xx,zz)
						if not old.has(k):old[k]=[]
						old[k].append([u,v,radius])
				nseg+=1
				var n:=(v-u).orthogonal().normalized()
				for k in 15:
					var at:=u.lerp(v,float(k)/14)
					for side:float in [-1.,1.]:
						for pad:float in [-1.,-.001,0.,.001,5.,18.,33.]:
							var q:=at+n*((radius+pad)*side);samples.append(Vector3(q.x,0,q.y))
	# Exact and adjacent points of all old/new occupied cell boundaries.
	for key:Vector2i in svc.road_hash:
		for delta:float in [-.001,0.,.001]:
			samples.append(Vector3(key.x*S.ROAD_CELL+delta,0,key.y*S.ROAD_CELL-delta))
	var mismatch:=0;var old_work:=0;var new_work:=0
	for p in samples:
		if _old(p)!=svc._outside_lane(p):mismatch+=1
		old_work+=old.get(svc._cell(p),[]).size()
		new_work+=svc.road_hash.get(Vector2i(floori(p.x/S.ROAD_CELL),floori(p.z/S.ROAD_CELL)),[]).size()
	var old_ms:Array[int]=[];var new_ms:Array[int]=[]
	for i in 7:
		if i%2==0:
			old_ms.append(_bench(false)[0]);new_ms.append(_bench(true)[0])
		else:
			new_ms.append(_bench(true)[0]);old_ms.append(_bench(false)[0])
	old_ms.sort();new_ms.sort()
	print("WALKING road-edge queries=",samples.size()," segments=",nseg," mismatches=",mismatch," broadphase records eligible=",old_work," -> ",new_work," median total us=",old_ms[3]," -> ",new_ms[3])
	quit(1 if mismatch>0 or nseg!=252 or new_work>=old_work else 0)
