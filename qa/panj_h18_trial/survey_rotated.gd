extends SceneTree
const R=preload("res://game/rural_layout.gd")
const Sampler = preload("res://qa/sampler.gd")
var tree_grid:Dictionary={}
func trees(key:Vector2i)->Array:
	if not tree_grid.has(key):
		var origin:=Vector3((key.x+.5)*64.,0,(key.y+.5)*64.)
		var sampler=Sampler.new(key,origin);sampler.prepare(0)
		var raw: Array=[]
		for tr in sampler.trees:
			var world:Vector3=tr.origin+origin;raw.append(Vector2(world.x,world.z))
		tree_grid[key]=raw
	return tree_grid[key]
func avoid(center:Vector2,start:Vector2,gate:Vector2,right:Vector2,normal:Vector2)->bool:
	var bounds:=Rect2(start,Vector2.ZERO).expand(center).grow(29)
	for ix in range(floori(bounds.position.x/64.),floori(bounds.end.x/64.)+1):
		for iz in range(floori(bounds.position.y/64.),floori(bounds.end.y/64.)+1):
			for xy in trees(Vector2i(ix,iz)):
				var relative:Vector2=xy-center
				var lx:=relative.dot(right);var lz:=relative.dot(normal)
				# buffer native trees by 2m to protect more than the trunk
				if lx>=-12.69 and lx<=16.29 and lz>=-23.48 and lz<=11.48:return false
				if Geometry2D.get_closest_point_to_segment(xy,start,gate).distance_to(xy)<2:return false
	return true
func _initialize():
	var viable: Array[Dictionary]=[]
	var total:=0
	for road in R.BASE_ROADS:
		var pts:Array=road.points
		for j in pts.size()-1:
			var a:Vector3=pts[j]
			var b:Vector3=pts[j+1]
			var ab:=Vector2(b.x-a.x,b.z-a.z)
			var along:=ab.normalized()
			for i in range(10,int(ab.length())-10,8):
				var start:=Vector2(a.x,a.z)+along*i
				for side in [-1,1]:
					var inward:=Vector2(-along.y,along.x)*float(side)
					for yaw in [-60,-30,0,30,60]:
						var normal:=inward.rotated(deg_to_rad(float(yaw)))
						var right:=Vector2(normal.y,-normal.x)
						for gap in [3.0,8.0,14.0,24.0,36.0,48.0]:
							var gate:Vector2=start+inward*(float(road.width)+float(gap))
							var center:Vector2=gate+normal*21.35+right*.18
							if center.y<300 or center.y>1760:continue
							var protected:=false
							for v in R.VILLAGES:
								if v.region.grow(36).has_point(Vector2i(center)):protected=true
							for place in R.LANDMARKS:
								var pp:Vector3=place.position
								if center.distance_to(Vector2(pp.x,pp.z))<67:protected=true
							if protected:continue
							total+=1
							var low:=INF
							var high:=-INF
							var field_high:=-INF
							for sx in range(7):
								for sz in range(9):
									var p:Vector2=center + right*lerpf(-10.69,14.29,sx/6.0)+normal*lerpf(-21.48,9.48,sz/8.0)
									var y:=R.height(p.x,p.y)
									if R.stream_sample(p.x,p.y).x<9 or R.road_distance(p.x,p.y)<road.width+0.5:protected=true
									low=minf(low,y)
									high=maxf(high,y)
							if protected:continue
							if OS.get_cmdline_user_args().has("--screen"):
								if not avoid(center,start,gate,right,normal):continue
								var len:=start.distance_to(gate)
								var count:=ceili(len/.5)
								var last:=R.height(start.x,start.y)
								var maxgrade:=0.
								for s in range(1,count+1):
									var v:=start.lerp(gate,s/float(count));var hy:=R.height(v.x,v.y);maxgrade=maxf(maxgrade,absf(hy-last)/(len/count));last=hy
								if maxgrade>.080:continue
							var ground_at_gate:=R.height(gate.x,gate.y)
							var floor_h:=high+.075
							var step:=floor_h+.03-ground_at_gate
							var score:=high-low+maxf(0,step-.15)*3
							viable.append({"road":road.id,"center":[center.x,floor_h,center.y],"road_center":[start.x,R.height(start.x,start.y),start.y],"inward":[normal.x,normal.y],"gate_step":step,"range":high-low,"score":score,"gap":gap})
	viable.sort_custom(func(a,b):return a.score<b.score)
	print("SURVEY total ",total," feasible ",viable.size())
	var f:=FileAccess.open("res://results/survey.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(viable.slice(0,20),"  "))
	for c in viable.slice(0,3):print(JSON.stringify(c))
	quit(0 if viable.size() else 2)
