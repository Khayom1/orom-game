extends RefCounted
## Gameplay households, NOT survey addresses. Small records are always present;
## a street body is paid for only where a current, purposeful trip is visible.
const Cars:=preload("res://game/people/private_car_owners.gd")
const Homes:=preload("res://game/people/facade_homes.json")
const Actor:=preload("res://game/people/district_actor.gd")
const MAX_ACTIVE:=3
const STREAM_IN:=70.
const STREAM_OUT:=91.
const CELL:=48.
const MEN:=["Рустам","Сино","Камол","Ҷамшед","Фарид","Суҳроб","Фирӯз","Азиз","Саид","Беҳрӯз","Карим","Бахтиёр"]
const WOMEN:=["Меҳрона","Зебо","Мадина","Нилуфар","Ситора","Дилором","Шаҳло","Фарзона","Сарвиноз","Гулчеҳра","Зарина","Манижа"]
var homes:={}
var calendar_cache:={}
var calendar_day:=-2147483647
const LINKS_PATH:="res://game/people/facade_street_links.json"
const SURNAMES:=["Раҳимзода","Каримзода","Саидзода","Олимзода","Ҳикматзода","Шарифзода","Файззода","Салимзода","Сафарзода","Аминзода","Шокирзода","Зафарзода"]
var address_no:={}
var by_resident:={}
var areas:={}
# Intersection checks for pedestrian strides and detours use narrower bins than
# household streaming. Every touched bin holds the same immutable segment.
const ROAD_CELL:=16.
const ROAD_BOUNDS_PAD:=.015625
var road_hash:={}
var detour_used:=false
var spawn_probes:=0
var safe_detours:=0
var close_homes:={}
var paths:={}
var legs:={}
var live:={}
var screens:={}
var recent:={}
var ground_probes:={}
var retry_after:={}
var blocked:={}
var loaded_at:=Vector2i(2147483647,2147483647)
var nearby:={}
var door_cells:Array[Vector2i]=[]
# Candidate ordinals refer to the original nearby dictionary order. Keeping
# them sorted preserves the previous rotating tie-break when distances match.
const BLOCK_MINUTES:=24
var _block_valid:=false
var _block_day:=0
var _block_minute:=0
var _block_ids:=PackedInt32Array()
var _block_records:Array[Dictionary]=[]
var _block_times:Array[Vector3i]=[]
var elapsed:=0.
var screen_mesh:=ArrayMesh.new()
var screen_shape:=BoxShape3D.new()
var panel:=StandardMaterial3D.new()
var capsule:=CapsuleShape3D.new()
var checkq:=PhysicsShapeQueryParameters3D.new()
var ready:=false
var groups:={}
var outdoor_spawns:=0
var hidden_entries:=0
var branches:=0
func _v(a:Array)->Vector3:return Vector3(a[0],0,a[1])
func _cell(a:Vector3)->Vector2i:return Vector2i(floori(a.x/CELL),floori(a.z/CELL))
func _insert(index:Dictionary,key:Vector2i,id:String)->void:
	if not index.has(key):index[key]={}
	index[key][id]=true
func _add_box(tool:SurfaceTool,mesh:BoxMesh,offset:Vector3,col:Color)->void:
	var surface:=mesh.get_mesh_arrays()
	for i:int in surface[Mesh.ARRAY_INDEX]:
		tool.set_normal(surface[Mesh.ARRAY_NORMAL][i]);tool.set_color(col);tool.add_vertex(surface[Mesh.ARRAY_VERTEX][i]+offset)
func setup()->void:
	if ready:return
	ready=true
	panel.vertex_color_use_as_albedo=true;panel.roughness=.96
	var tool:=SurfaceTool.new();tool.begin(Mesh.PRIMITIVE_TRIANGLES);tool.set_material(panel)
	# A single opaque assembly of wooden slats, with dark edges and a cap.
	var box:=BoxMesh.new();box.size=Vector3(1.94,2.08,.11)
	_add_box(tool,box,Vector3.ZERO,Color("#78614c"))
	for i in 7:
		box=BoxMesh.new();box.size=Vector3(.261,2.04,.13)
		var tone:Color=Color("#947b5f").darkened(float((i*7)%5)*.026)
		_add_box(tool,box,Vector3((float(i)-3.)*.273,0.,0.),tone)
	box=BoxMesh.new();box.size=Vector3(1.95,.065,.16)
	_add_box(tool,box,Vector3.UP*1.0275,Color("#615246"))
	tool.commit(screen_mesh)
	screen_shape.size=Vector3(1.95,2.12,.16)
	capsule.height=1.63;capsule.radius=.285
	checkq.shape=capsule;checkq.collision_mask=1
	for source:JSON in [preload("res://game/yozgand/yozgand.json"),preload("res://game/yozgand/west-neighborhood.json"),preload("res://game/yozgand/panj-quarter.json")]:
		for line:Dictionary in source.data.roads+source.data.get("game_access",[]):
			var arr:Array=line.points
			for i in range(1,arr.size()):
				var u:=Vector2(arr[i-1][0],arr[i-1][1]);var v:=Vector2(arr[i][0],arr[i][1])
				var radius:=float(line.width_m)*.5+.32
				var margin:=Vector2.ONE*(radius+ROAD_BOUNDS_PAD)
				var lo:Vector2=u.min(v)-margin;var hi:Vector2=u.max(v)+margin
				var segment: Array=[u,v,radius*radius]
				for xx in range(floori(lo.x/ROAD_CELL),floori(hi.x/ROAD_CELL)+1):
					for zz in range(floori(lo.y/ROAD_CELL),floori(hi.y/ROAD_CELL)+1):
						var k:=Vector2i(xx,zz);if not road_hash.has(k):road_hash[k]=[]
						road_hash[k].append(segment)
	for h:Dictionary in Homes.data:
		address_no[h.id]=1001+homes.size();homes[h.id]=h;by_resident[h.resident_id]=h;_insert(close_homes,_cell(_v(h.screen)),h.id)
	# Re-use the mapped entrance paths and the separately vetted road-verge
	# connections; don't turn a missing override into a shortcut through lots.
	if ResourceLoader.exists(LINKS_PATH):
		var links:=load(LINKS_PATH) as JSON
		if links and links.data is Dictionary:
			for key:String in links.data:
				var alt:Dictionary=links.data[key]
				if not homes.has(key) or not homes.has(alt.get("neighbor","")) or not (alt.get("street") is Array):continue
				var old:Dictionary=homes[key];var target:Dictionary=homes[alt.neighbor]
				if old.zone!=target.zone or int(old.visit_day)==int(target.visit_day) or old.id==target.id:continue
				var record:=old.duplicate();record.neighbor=target.id;record.street=alt.street
				# A longer street may not fit an owner's or a host's fixed
				# car trip. Keep the original short visit if even a brief
				# social call cannot fit an uninterrupted common window.
				var probe:=PackedVector3Array()
				for a:Array in record.path+record.street:probe.append(_v(a))
				var b:Array=target.path.duplicate();b.reverse()
				for a:Array in b:probe.append(_v(a))
				var length:=0.
				for i in range(1,probe.size()):length+=probe[i-1].distance_to(probe[i])
				if _windows(record,target,_duration(record,length),15).is_empty():continue
				homes[key]=record;by_resident[record.resident_id]=record
	for h:Dictionary in homes.values():
		var nbr:Dictionary=homes[h.neighbor]
		var pts:=PackedVector3Array()
		for a:Array in h.path:pts.append(_v(a))
		for a:Array in h.get("street",[]):pts.append(_v(a))
		var back:Array=nbr.path.duplicate();back.reverse()
		for a:Array in back:
			var q:=_v(a)
			if pts[-1].distance_squared_to(q)>.0004:pts.append(q)
		paths[h.id]=pts
		var total:=0.
		for i in range(1,pts.size()):
			var l:=pts[i-1].distance_to(pts[i]);total+=l
			var count:=maxi(1,ceili(l/20.))
			for j in range(count+1):_insert(areas,_cell(pts[i-1].lerp(pts[i],float(j)/count)),h.id)
		legs[h.id]=total
func all_sites()->Array:return homes.values()
func person(h:Dictionary)->Dictionary:
	var s:=posmod(String(h.id).hash(),100000);var f:=s%2==0;var names:Array=WOMEN if f else MEN
	var elder:=f and s%7==0
	return {"id":h.resident_id,"name":String(names[(s/2)%names.size()])+" "+String(SURNAMES[(s/29)%SURNAMES.size()]),"art":"F02M03" if elder else ("F01M02" if f else "F01M01"),"own_art":false,"category":"elder" if elder else "adult","rank":s%9,"role":"household","age":64+s%12 if elder else 24+s%31,"address":address_no[h.id],"home_id":h.id,"village":h.zone,"school":"","seat":-1,"shift":"","template":"household"}
# 1 simulated minute per real second. One visit to a specific nearby home, in
# a staggered morning or afternoon window and a distinct, same-day return.
func timing(h:Dictionary,stamp:int)->Vector3i:
	var day:=floori(float(stamp)/1440.)
	if calendar_day!=day:calendar_cache.clear();calendar_day=day
	if calendar_cache.has(h.id):return calendar_cache[h.id]
	var s:=posmod(String(h.id).hash(),99991)
	var duration:=_duration(h,float(legs[h.id]))
	var pause:=30+posmod(s,49)
	var host:Dictionary=homes[h.neighbor]
	var windows:=_windows(h,host,duration,pause)
	if windows.is_empty() and pause>15:
		pause=15;windows=_windows(h,host,duration,pause)
	var count:=0
	for w:Vector2i in windows:count+=maxi(0,w.y-w.x+1)
	var chosen:=Vector3i(-1,0,-1)
	if count>0:
		var offset:=posmod(s*3+day*11,count)
		for w:Vector2i in windows:
			var n:=maxi(0,w.y-w.x+1)
			if offset<n:
				var depart:=w.x+offset;chosen=Vector3i(depart,duration,depart+duration+pause);break
			offset-=n
	calendar_cache[h.id]=chosen;return chosen
func _duration(h:Dictionary,length:float)->int:
	return maxi(8,ceili(length/(.81 if person(h).category=="elder" else 1.11))+2)
func _windows(h:Dictionary,host:Dictionary,travel:int,stay:int)->Array:
	var last:=1145-2*travel-stay
	if last<420:return []
	var windows:Array=[Vector2i(420,last)]
	var v:Dictionary=Cars.FACADE.data.get(h.resident_id,{})
	var w:Dictionary=Cars.FACADE.data.get(host.resident_id,{})
	# A visitor needs the whole round trip free; the host need only be home
	# during the visit. Keep a margin around fractional traffic clock times.
	if not v.is_empty():windows=_cut_window(windows,floori(v.start)-2*travel-stay-2,ceili(v.finish)+2)
	if not w.is_empty():windows=_cut_window(windows,floori(w.start)-travel-stay-2,ceili(w.finish)-travel+2)
	return windows
func _cut_window(windows:Array,low:int,high:int)->Array:
	var out:Array=[]
	for w:Vector2i in windows:
		if w.y<w.x:continue
		if high<w.x or low>w.y:out.append(w);continue
		if low>w.x:out.append(Vector2i(w.x,low-1))
		if high<w.y:out.append(Vector2i(high+1,w.y))
	return out
func _update_zone(pos:Vector3)->void:
	var cell:=_cell(pos)
	if cell==loaded_at:return
	loaded_at=cell;nearby.clear();door_cells.clear();_block_valid=false
	for i in range(-2,3):
		for j in range(-2,3):
			var key:=cell+Vector2i(i,j)
			if areas.has(key):nearby.merge(areas[key])
			if close_homes.has(key):door_cells.append(key)
func _screens(d:Node3D,pos:Vector3)->void:
	for cell:Vector2i in groups.keys():
		var g:Dictionary=groups[cell]
		var ctr:=Vector2(float(cell.x)*CELL+CELL*.5,float(cell.y)*CELL+CELL*.5)
		if ctr.distance_squared_to(Vector2(pos.x,pos.z))>153.*153.:
			g.body.queue_free();groups.erase(cell)
			for hid:String in g.ids:screens.erase(hid)
	# A mounted block already represents every door in it. Do not visit its
	# individual houses again. Retain cell/door order and the one-block budget.
	for cell:Vector2i in door_cells:
		if groups.has(cell):continue
		for id:String in close_homes[cell]:
			var h:Dictionary=homes[id];var pt:=_v(h.screen)
			if Vector2(pt.x-pos.x,pt.z-pos.z).length_squared()>102.*102.:continue
			if h.zone=="panj" and (not is_instance_valid(d.land.panj_quarter) or not is_instance_valid(d.land.panj_quarter.cells)):continue
			# One draw for every screen in this small street block, no individual
			# near-camera panel meshes and no collision nodes for remote homes.
			var body:=StaticBody3D.new();body.name="PrivacyScreens_%d_%d"%[cell.x,cell.y];body.collision_layer=1;body.collision_mask=0
			var transforms:Array[Transform3D]=[];var ids:Array[String]=[]
			var origin:=Vector3(cell.x*CELL,0,cell.y*CELL)
			for hid:String in close_homes[cell]:
				var row:Dictionary=homes[hid];var f:Vector3=d.foot(_v(row.screen));if not f.is_finite():continue
				var yaw:=atan2(-float(row.axis[1]),float(row.axis[0]))
				var frame:=Transform3D(Basis(Vector3.UP,yaw),f+Vector3.UP*1.055-origin)
				var shape:=CollisionShape3D.new();shape.shape=screen_shape;shape.transform=frame;body.add_child(shape)
				transforms.append(frame);ids.append(hid)
			if transforms.is_empty():body.free();continue
			var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.mesh=screen_mesh;mm.instance_count=transforms.size()
			for i in transforms.size():mm.set_instance_transform(i,transforms[i])
			var vis:=MultiMeshInstance3D.new();vis.multimesh=mm;vis.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(vis);body.position=d.to_local(origin);d.add_child(body)
			groups[cell]={"body":body,"ids":ids}
			for hid:String in ids:screens[hid]=body
			return
func _seen(d:Node3D,feet:Vector3)->bool:
	var cam:=d.get_viewport().get_camera_3d() as Camera3D
	if not cam:return false
	var eye:=cam.global_position;var right:=cam.global_transform.basis.x*.32
	# Include both shoulders/feet as well as the head; do not hide a visible
	# silhouette just because a narrow post happened to cover its center.
	for offset:Vector3 in [Vector3.UP*1.14,Vector3.UP*1.90,Vector3.UP*.14,Vector3.UP*.94+right,Vector3.UP*.94-right,Vector3.UP*1.76+right*.68,Vector3.UP*1.76-right*.68,Vector3.UP*.20+right*.58,Vector3.UP*.20-right*.58]:
		var q:=feet+offset
		if not cam.is_position_in_frustum(q):continue
		var ray:=PhysicsRayQueryParameters3D.create(eye,q,1)
		if d.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():return true
	return false
func _sweep(d:Node3D,q:Vector3)->Vector3:
	var k:=Vector2i(roundi(q.x*80.),roundi(q.z*80.))
	if ground_probes.has(k):return ground_probes[k]
	var f:Vector3=d.foot(q,false) # transient support uses only this bounded cache
	if not f.is_finite():return Vector3.INF
	checkq.transform=Transform3D(Basis.IDENTITY,f+Vector3.UP*.96)
	if not d.get_world_3d().direct_space_state.intersect_shape(checkq,1).is_empty():return Vector3.INF
	if ground_probes.size()>4200:ground_probes.clear()
	ground_probes[k]=f;return f
func _sample(raw:PackedVector3Array,dist:float)->Array:
	for n in range(1,raw.size()):
		var length:=raw[n].distance_to(raw[n-1])
		if length>0. and dist<=length:return [raw[n-1].lerp(raw[n],dist/length),n]
		dist-=length
	return [raw[-1],raw.size()-1]
func _outside_lane(f:Vector3)->bool:
	var x:=Vector2(f.x,f.z)
	var cell:=Vector2i(floori(f.x/ROAD_CELL),floori(f.z/ROAD_CELL))
	for r:Array in road_hash.get(cell,[]):
		if x.distance_squared_to(Geometry2D.get_closest_point_to_segment(x,r[0],r[1]))<float(r[2]):return false
	return true
func _bypass(d:Node3D,a:CharacterBody3D,s:Dictionary)->bool:
	if detour_used:return false
	detour_used=true
	var idx:int=clampi(a.foot_index,0,a.road.size()-1);var here:=a.global_position
	var trial:int=s.checks;s.checks+=1
	if s.checks>12:return false
	var end:Vector3=a.road[idx]
	if trial>=6 and idx+1<a.road.size():idx+=1;end=a.road[idx]
	var raw:Vector3=(end-here).slide(Vector3.UP);if raw.length()<.22:return false
	var front:=raw.normalized()
	var side:=front.cross(Vector3.UP)*(1. if trial%2==0 else -1.)
	var width:float=[.85,1.4,2.1][(trial%6)/2]
	var lateral:=here+side*width
	var forward:=here+front*minf(raw.length(),1.8+width*.5)
	var second:=forward+side*width
	var next:=[lateral,second,forward];var path:=PackedVector3Array();var prev:=here
	for dest:Vector3 in next:
		var span:=prev.slide(Vector3.UP).distance_to(dest.slide(Vector3.UP));var n:=maxi(1,ceili(span/.42))
		var start:=prev
		for j in range(1,n+1):
			var f:=_sweep(d,start.lerp(dest,float(j)/n))
			if not f.is_finite() or absf(f.y-prev.y)>.32 or not _outside_lane(f):return false
			prev=f
		path.append(prev)
	for i in range(idx,a.road.size()):path.append(a.road[i])
	a.follow_once(path);a.blocked_ticks=0;s.checks=0;s.paused=false;safe_detours+=1
	return true
func _stage(d:Node3D,h:Dictionary,ret:bool,age:float,stamp:int,here:Vector3)->bool:
	var id:String=h.resident_id
	var origin:String=h.neighbor if ret else h.id
	var goal:String=h.id if ret else h.neighbor
	var path:PackedVector3Array=paths[h.id].duplicate()
	if ret:path.reverse()
	var dur:=timing(h,stamp).y
	var at:=_sample(path,clampf(age/float(dur),0.,1.)*float(legs[h.id]))
	var raw:Vector3=at[0]
	if Vector2(here.x-raw.x,here.z-raw.z).length_squared()>STREAM_IN*STREAM_IN:return false
	# Do not invent pedestrians on a missing or unstreamed terrain or force
	# someone through occupied door steps.
	if spawn_probes>=3:return false
	spawn_probes+=1
	var birth:Vector3=_sweep(d,raw)
	if not birth.is_finite() or _seen(d,birth) or not d.free_at(birth):return false
	if age<2. and not screens.has(origin):return false
	var row:=person(h)
	if not d.pool.get_scene(row.art,false):return false
	var route:=PackedVector3Array([birth]);var prev:=birth
	for i in range(at[1],path.size()):
		var xz:=path[i]
		if Vector2(xz.x-prev.x,xz.z-prev.z).length_squared()<.01:continue
		# Real collision and support verified at the actual walker incrementally.
		xz.y=d.land.visit_floor_at(xz.x,xz.z)
		route.append(xz);prev=xz
	if route.size()<2:return false
	var activity:="home_return" if ret else "neighbor_visit"
	var a:=Actor.new();a.setup(row,"facade_"+goal,activity,route,d.pool)
	a.position=d.to_local(birth+Vector3.UP*.027);d.add_child(a)
	if not a.update_art(false):a.queue_free();return false
	d.rows[id]=row;d.walkers[id]=a;d.bodies_mounted+=1
	a.follow_once(route);a.rest_look=_v(homes[goal].screen)
	live[id]={"goal":goal,"ret":ret,"day":floori(float(stamp)/1440.),"last":birth,"door_wait":0.,"checks":0,"paused":false,"aborted":false,"trail":PackedVector3Array([birth])}
	a.set_meta(&"home_id",h.id);a.set_meta(&"resident_goal",goal);outdoor_spawns+=1
	return true
func _proxy_done(id:String,day:int,ret:bool)->void:
	recent[id]=day*2+int(ret)
func forget(d:Node3D,id:String)->void:
	live.erase(id);d.rows.erase(id);d.duties.erase(id)
func _advance(d:Node3D,id:String,dt:float,here:Vector3)->void:
	if not d.walkers.has(id):forget(d,id);return
	var a:CharacterBody3D=d.walkers[id];var s:Dictionary=live[id]
	var f:=a.global_position
	if f.distance_squared_to(here)>STREAM_OUT*STREAM_OUT and not _seen(d,f):
		d._remove(id);return
	var trail:PackedVector3Array=s.trail
	if not bool(s.aborted) and trail[-1].distance_squared_to(f)>1.35*1.35:
		trail.append(f);s.trail=trail
	if a.guided_arrived:
		if bool(s.aborted):
			if not _seen(d,f):_proxy_done(id,s.day,s.ret);d._remove(id)
			return
		s.door_wait+=dt
		if s.door_wait<1. or not screens.has(s.goal) or _seen(d,f):return
		_proxy_done(id,s.day,s.ret);hidden_entries+=1;d._remove(id);return
	var raw:Vector3=a.road[clampi(a.foot_index,0,a.road.size()-1)]
	var delta:=(raw-f).slide(Vector3.UP)
	if delta.length()>.20:
		var ahead:=f+delta.normalized()*minf(delta.length(),.66)
		var g:Vector3=_sweep(d,ahead)
		if not g.is_finite() or absf(g.y-f.y)>.43:
			# Refuse an obstructed/sliding step. Never phase through a fence or
			# drop down a cliff. An unseen trip can resume in virtual mode.
			a.standing=maxf(a.standing,dt+.16);s.paused=true
			if s.checks<12:
				_bypass(d,a,s);return
			if not bool(s.aborted) and trail.size()>1:
				trail.reverse();s.aborted=true;s.checks=0;blocked[id]=true;a.follow_once(trail);return
			if not _seen(d,f):_proxy_done(id,s.day,s.ret);blocked[id]=true;d._remove(id)
			return
		s.paused=false
	if a.blocked_ticks>1 and s.checks<12 and not bool(s.aborted):
		if _bypass(d,a,s):return
	if a.blocked_ticks>4 and s.checks>=12 and not _seen(d,f):
		_proxy_done(id,s.day,s.ret);blocked[id]=true;d._remove(id);return
	if a.is_near!=(f.distance_squared_to(here)<(13.*13. if a.is_near else 9.*9.)) and d._swaps==0:
		if a.update_art(not a.is_near):d._swaps=1
func _prepare_departure_block(stamp:int,day:int,minute:int)->void:
	var start:=minute-minute%BLOCK_MINUTES
	if _block_valid and day==_block_day and start==_block_minute:return
	_block_valid=true;_block_day=day;_block_minute=start
	_block_ids.clear();_block_records.clear();_block_times.clear()
	var end:=start+BLOCK_MINUTES
	var ordinal:=-1
	for hid:String in nearby:
		ordinal+=1
		var h:Dictionary=homes[hid]
		if int(h.visit_day)!=posmod(day,2):continue
		var t:=timing(h,stamp)
		if t.y<=1:continue
		# Half-open intervals. A return starts exactly at t.z; the last
		# minute of each leg is intentionally excluded by the existing rules.
		if not ((t.x<end and t.x+t.y-1>start) or (t.z<end and t.z+t.y-1>start)):continue
		_block_ids.append(ordinal);_block_records.append(h);_block_times.append(t)
func _departure_choices(d:Node3D,stamp:int,pos:Vector3)->Array:
	var day:=floori(float(stamp)/1440.)
	var minute:=posmod(stamp,1440)
	_prepare_departure_block(stamp,day,minute)
	var choices:Array=[]
	if _block_ids.is_empty():return choices
	var first:=_block_ids.bsearch(posmod(branches,nearby.size()))
	for step in _block_ids.size():
		var n:=(first+step)%_block_ids.size()
		var t:=_block_times[n];var ret:=minute>=t.z;var age:=minute-(t.z if ret else t.x)
		if age<0 or age>=t.y-1:continue
		var h:=_block_records[n];var id:String=h.resident_id
		# All mutable gameplay checks still run for every actual prospect.
		if d.walkers.has(id) or live.has(id) or d.taxi_claims.has(id) or elapsed<float(retry_after.get(id,0.)) or not Cars.scheduled_duty(id,stamp).is_empty():continue
		if int(recent.get(id,-2))>=day*2+int(ret):continue
		var fraction:=float(age)/t.y
		var probe:Vector3=_sample(paths[h.id],float(legs[h.id])*(1.-fraction if ret else fraction))[0]
		var dist:=Vector2(pos.x-probe.x,pos.z-probe.z).length_squared()
		if dist<=STREAM_IN*STREAM_IN:choices.append([dist,h,ret,age])
	choices.sort_custom(func(a:Array,b:Array)->bool:return float(a[0])<float(b[0]))
	return choices
func tick(d:Node3D,stamp:int,dt:float)->void:
	detour_used=false;spawn_probes=0;elapsed+=dt;var pos:Vector3=d.player.global_position
	_update_zone(pos);_screens(d,pos)
	for id:String in live.keys():_advance(d,id,dt,pos)
	if live.size()>=MAX_ACTIVE or d.walkers.size()>=d.WALKERS:return
	var choices:=_departure_choices(d,stamp,pos)
	for c:Array in choices:
		var h:Dictionary=c[1]
		if _stage(d,h,c[2],c[3],stamp,pos):break
		retry_after[h.resident_id]=elapsed+1.15
		if spawn_probes>=3:break
	branches+=1
