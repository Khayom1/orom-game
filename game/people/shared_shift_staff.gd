extends Node3D
## Same named shifts and authored stations as Solo. Only the room clock
## decides who's on duty and where they stand/walk. Local distance selects
## rendering, not authority: no guest NPC AI, physics body, save or RPC.
const Calendar:=preload("res://game/people/district_schedule.gd")
const Civic:=preload("res://game/yozgand/civic.json")
const Paths:=preload("res://game/people/work_station_paths.gd")
const View:=preload("res://game/people/shared_resident_view.gd")
const RANGE:=42.
var land:Node3D
var village_school:Node3D
var classroom:Node3D
var landmarks:={}
var register:={}
var routes:={}
var on_shift:={}
var minute:=-1
var view:Node3D
var indexed_town:=false

func setup(s:CanvasLayer,village:Node3D)->void:
	land=s.world;village_school=village
	for entry:Dictionary in Calendar.PEOPLE.data:
		if Calendar.POSTS.has(entry.id):register[entry.id]=entry
	register[Calendar.RECEPTION.id]=Calendar.RECEPTION
	for entry:Dictionary in Civic.data:
		var p:Array=entry.gate;var q:Array=entry.join
		landmarks["y_"+String(entry.id)]=[Vector3(p[0],0,p[1]),Vector3(q[0],0,q[1])]
	view=View.new();view.name="OnDutyResidents";add_child(view);view.setup(s)
func _index_panj()->void:
	if indexed_town:return
	var town:Node3D=land.get("panj")
	if not is_instance_valid(town) or not town.built or not ("gates" in town):return
	for site:String in ["school","shop","public_reception","hospital","bazaar","pharmacy"]:
		var building:Node3D=town.art.get(site)
		if not is_instance_valid(building) or not town.gates.has(site):continue
		var gate:Vector3=town.gates[site];var facing:=gate-building.global_position;facing.y=0.
		landmarks["panj_reception" if site=="public_reception" else "panj_"+site]=[gate,gate+facing.normalized()*5.4]
	indexed_town=true
func foot(raw:Vector3)->Vector3:
	var y:float=land.visit_floor_at(raw.x,raw.z)
	var target:=Vector3(raw.x,y,raw.z)
	if not land.valid_visit_position(target):return Vector3.INF
	var ray:=PhysicsRayQueryParameters3D.create(target+Vector3.UP*.70,target-Vector3.UP*.75,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.normal.y<.79 or absf(float(hit.position.y)-y)>.45:return Vector3.INF
	return hit.position

func reset()->void:
	on_shift.clear();minute=-1
	if is_instance_valid(view) and not view.people.is_empty():view.apply_shared_residents([])

# Time is in district minutes (one minute per simulation second). Traverse the
# authored points forwards and backwards with a short dwell at each end.
static func pose(path:PackedVector3Array,clock_time:float,seed:int,look:Vector3)->Array:
	var n:=path.size()
	if n==0:return []
	var length:=0.
	for i in range(1,n):length+=path[i].distance_to(path[i-1])
	var dwell:=5.+float(posmod(seed,7))
	var speed:=.89+float(posmod(seed,4))*.05
	var travel:=length/speed
	var cycle:=fposmod(clock_time+float(posmod(seed,43)),2.*(dwell+travel))
	var reverse:=cycle>=dwell+travel
	var local:=cycle-(dwell+travel if reverse else 0.)
	var rest:=local<dwell or length<.01
	var d:=clampf((local-dwell)*speed,0.,length)
	var point:=path[n-1] if reverse else path[0]
	var face:=Vector3.FORWARD
	for i in range(1,n):
		var target:=path[n-1-i] if reverse else path[i]
		var delta:=target-point;var extent:=delta.length()
		if extent<.001:continue
		face=delta/extent
		if d<=extent:
			point+=face*d;break
		point=target;d-=extent
	if rest and look.is_finite() and Vector2(look.x-point.x,look.z-point.z).length_squared()>.0001:face=look-point
	return [point,atan2(-face.x,-face.z),not rest]

func present(time:float,eye:Vector3,seats:Node3D,leased:Dictionary={})->void:
	if not is_finite(time) or time<0.:reset();return
	_index_panj();classroom=seats
	var now:=floori(time)
	if now!=minute:
		minute=now;on_shift.clear()
		for id:String in register:
			var duty:=Calendar.at(register[id],now)
			if duty.has("profession"):on_shift[id]=duty
	var candidates:=[]
	for id:String in on_shift:
		if leased.has(id):continue
		var duty:Dictionary=on_shift[id];var site:String=duty.site
		if not landmarks.has(site):continue
		if site=="panj_school" and not is_instance_valid(seats):continue
		if site=="y_school" and not village_school.bound:continue
		var gate:Vector3=landmarks[site][0]
		var horizontal:=Vector2(eye.x-gate.x,eye.z-gate.z)
		if horizontal.length_squared()>(RANGE+25.)*(RANGE+25.):continue
		var key:=id+":"+site+":"+String(duty.activity)
		if not routes.has(key):
			var path:=Paths.route(self,register[id],duty)
			if path.is_empty():continue # Fail closed if a floor is not streamed yet.
			routes[key]=[path,Paths.focus(self,register[id],duty)]
		var saved:Array=routes[key]
		var frame:=pose(saved[0],time,id.hash(),saved[1]);var where:Vector3=frame[0]
		var distance:=eye.distance_squared_to(where)
		if distance<=RANGE*RANGE:candidates.append([distance,id,where,frame[1],frame[2],duty.activity])
	candidates.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0] if a[0]!=b[0] else a[1]<b[1])
	var rows:=[]
	for i in mini(View.MAX_PEOPLE,candidates.size()):rows.append(candidates[i].slice(1))
	view.apply_shared_residents(rows)
