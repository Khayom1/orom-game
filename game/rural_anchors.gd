extends RefCounted
## Pure metre anchors shared by unloaded household simulation and real buildings.
## The QA gate compares these against Settlement and sweeps every graph edge.
static func frame(site: Dictionary, center: Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3.UP,-PI/2 if center.x<site.center.x else PI/2),Vector3(center.x,site.level,center.y))

static func describe(site: Dictionary) -> Dictionary:
	var result: Dictionary={"id":str(site.id),"homes":{},"furniture":{},"goals":{},"nodes":{},"edges":{},"walk_points":[]}
	for definition: Dictionary in site.homes:
		var id:=str(definition.id)
		var transform:=frame(site,definition.center)
		var yaw:=transform.basis.get_euler().y
		var home: Dictionary={"id":id,"household":str(definition.household),"frame":transform,"entry":transform*Vector3(-3.6,.02,-6),"yard":transform*Vector3(-3.6,.02,-9),"seats":[],"beds":[],"indoor_bounds":transform*AABB(Vector3(-5.88,-.15,-5.08),Vector3(11.76,3,10.16))}
		var outdoor:=id+"_yard"
		_node(result,outdoor,home.yard)
		_node(result,id+"_gate",transform*Vector3(-3.6,.02,-12.7))
		_link(result,outdoor,id+"_gate")
		for part in [["entry",Vector3(-3.6,.02,-6)],["hall",Vector3(-3.6,.02,-3.7)],["left_room",Vector3(-3,.02,-.8)],["right_hall",Vector3(3,.02,-3.7)],["right_room",Vector3(3,.02,-.8)],["sofa_hall",Vector3(-1,.02,-1.03)]]:
			_node(result,id+"_"+str(part[0]),transform*part[1])
		for edge in [["yard","entry"],["entry","hall"],["hall","left_room"],["hall","right_hall"],["right_hall","right_room"],["hall","sofa_hall"]]: _link(result,id+"_"+edge[0],id+"_"+edge[1])
		for index in 2:
			var bed_id:=id+"_bed_"+str(index+1)
			var feet:=transform*Vector3(-3 if index==0 else 3,.02,2.05)
			var bed: Dictionary={"id":bed_id,"approach":feet,"yaw":yaw,"pose":transform*Transform3D(Basis.IDENTITY,Vector3(-3 if index==0 else 3,.59,3.55))}
			home.beds.append(bed)
			_goal(result,bed_id,feet,true,yaw,id,"bed",true)
			_link(result,bed_id,id+("_left_room" if index==0 else "_right_room"))
		for data in [["sofa_a",Vector3(.38,.02,-1.03),true,"sofa_hall"],["sofa_b",Vector3(1.62,.02,-1.03),true,"sofa_hall"],["porch_a",Vector3(1.82,.02,-6.43),false,"entry"],["porch_b",Vector3(3.08,.02,-6.43),false,"entry"]]:
			var seat_id:=id+"_"+str(data[0])
			var feet: Vector3=transform*data[1]
			home.seats.append({"id":seat_id,"feet":feet,"yaw":yaw,"inside":data[2]})
			_goal(result,seat_id,feet,true,yaw,id,"seat",data[2])
			_link(result,seat_id,id+"_"+data[3])
		_goal(result,outdoor,home.yard,false,yaw,id,"yard",false)
		# A real reachable garden path; work happens beside the raised planting bed.
		var garden:=transform*Vector3(-5.5,.02,-9)
		_goal(result,id+"_garden",garden,false,yaw-PI/2,id,"garden",false)
		_link(result,id+"_garden",outdoor)
		_goal(result,id+"_garden_b",transform*Vector3(-5.5,.02,-7.5),false,yaw-PI/2,id,"garden",false)
		_link(result,id+"_garden_b",outdoor)
		result.homes[id]=home
		result.walk_points.append(home.yard)
	var transform:=frame(site,site.community)
	var yaw:=transform.basis.get_euler().y
	var prefix:=str(site.id)+"_"
	for part in [["gate",Vector3(-3.6,.02,-12.7)],["yard",Vector3(-3.6,.02,-8.9)],["entry",Vector3(-3.6,.02,-6)],["hall",Vector3(-3.6,.02,-3.7)],["gate_turn",Vector3(-4.4,.02,-11.3)],["yard_turn",Vector3(-4.4,.02,-9)],["porch_corridor",Vector3(-3.6,.02,-6.65)],["aisle_front",Vector3(-1,.02,-3.7)],["aisle_back",Vector3(-1,.02,4.55)],["staff",Vector3(-4,.02,4.55)],["assistant",Vector3(-2.4,.02,2.8)],["counter",Vector3(-3.8,.02,2.8)]]:
		_node(result,prefix+str(part[0]),transform*part[1])
	for edge in [["gate","gate_turn"],["gate_turn","yard_turn"],["yard_turn","yard"],["yard","entry"],["entry","porch_corridor"],["entry","hall"],["hall","aisle_front"],["aisle_front","aisle_back"],["aisle_back","staff"],["aisle_back","assistant"],["assistant","counter"]]: _link(result,prefix+edge[0],prefix+edge[1])
	for part in ["staff","assistant","counter"]:
		_goal(result,prefix+part,result.nodes[prefix+part],false,yaw,"community",part,true)
	for table in 3:
		var z:=-3.1+table*3.0+.78
		var aisle:=prefix+"aisle_"+str(table)
		_node(result,aisle,transform*Vector3(-1,.02,z))
		_link(result,aisle,prefix+"aisle_front")
		for seat in 2:
			var id:=prefix+"tea_%d_%d"%[table,seat]
			_goal(result,id,transform*Vector3(1.68+seat*1.24,.02,z),true,yaw,"community","seat",true)
			_link(result,id,aisle)
	for index in 3:
		var id:=prefix+"tea_porch_%d"%index
		_goal(result,id,transform*Vector3(.85+index*1.25,.02,-6.48),true,yaw,"community","seat",false)
		_link(result,id,prefix+"porch_corridor")
	for index in 2:
		for seat in 2:
			var id:=prefix+"tea_yard_%d_%d"%[index,seat]
			_goal(result,id,transform*Vector3(-2+index*4.2-.62+seat*1.24,.02,-9.38),true,yaw+PI,"community","seat",false)
			_link(result,id,prefix+"yard")
	# Every plot exits through its real wide front gate before entering the lane.
	# All roads lie between the opposed plots; no diagonal cuts a house/fence.
	for definition: Dictionary in site.homes:
		var id:=str(definition.id)+"_gate"
		var at: Vector3=result.nodes[id]
		var lane:=str(definition.id)+"_lane"
		_node(result,lane,Vector3(site.center.x,site.level+.02,at.z))
		_link(result,id,lane)
	var at: Vector3=result.nodes[prefix+"gate"]
	_node(result,prefix+"lane",Vector3(site.center.x,site.level+.02,at.z))
	_link(result,prefix+"gate",prefix+"lane")
	var lanes: Array=[]
	for key: String in result.nodes:
		if key.ends_with("_lane"): lanes.append(key)
	lanes.sort_custom(func(a,b): return result.nodes[a].z<result.nodes[b].z)
	for index in range(1,lanes.size()): _link(result,lanes[index-1],lanes[index])
	return result

static func _node(data: Dictionary,id: String,at: Vector3) -> void:
	data.nodes[id]=at
	if not data.edges.has(id): data.edges[id]=[]

static func _link(data: Dictionary,a: String,b: String) -> void:
	if b not in data.edges[a]: data.edges[a].append(b)
	if a not in data.edges[b]: data.edges[b].append(a)

static func _goal(data: Dictionary,id: String,at: Vector3,seat: bool,yaw: float,home: String,kind: String,inside: bool) -> void:
	_node(data,id,at)
	var goal: Dictionary={"id":id,"at":at,"seat":seat,"yaw":yaw,"home":home,"kind":kind,"inside":inside}
	data.goals[id]=goal
	if seat: data.furniture[id]={"id":id,"feet":at,"kind":kind,"home":home,"inside":inside,"yaw":yaw}

static func route(data: Dictionary,from: Vector3,goal_id: String) -> Array[Vector3]:
	var result: Array[Vector3]=[]
	if not from.is_finite() or not data.nodes.has(goal_id): return result
	# Insert the current position into the nearest graph segment. A far walker
	# resumes its measured segment instead of being moved to a scheduled place.
	var first:=""
	var second:=""
	var projection:=from
	var best:=INF
	for a: String in data.nodes:
		for b: String in data.edges[a]:
			if a>b: continue
			var start: Vector3=data.nodes[a]
			var span: Vector3=data.nodes[b]-start
			var point:=start+span*clampf((from-start).dot(span)/maxf(.001,span.length_squared()),0,1)
			var distance:=from.distance_squared_to(point)
			if distance<best: best=distance;first=a;second=b;projection=point
	if first.is_empty(): return result
	var costs: Dictionary={first:projection.distance_to(data.nodes[first]),second:projection.distance_to(data.nodes[second])}
	var previous: Dictionary={}
	var pending: Array=[first,second]
	while not pending.is_empty():
		pending.sort_custom(func(a,b): return costs[a]<costs[b])
		var current: String=pending.pop_front()
		if current==goal_id: break
		for next: String in data.edges[current]:
			var cost: float=costs[current]+data.nodes[current].distance_to(data.nodes[next])
			if not costs.has(next) or cost<float(costs[next]):
				costs[next]=cost;previous[next]=current
				if next not in pending:pending.append(next)
	if not costs.has(goal_id):return result
	var cursor:=goal_id
	result.append(data.nodes[cursor])
	while previous.has(cursor):
		cursor=previous[cursor]
		result.push_front(data.nodes[cursor])
	if from.distance_to(projection)>.025: result.push_front(projection)
	while not result.is_empty() and result[0].distance_to(from)<.025: result.pop_front()
	return result
