extends "res://qa/yozgand_world_physics_stress.gd"
## Independent review: cross-check sampled production paths vs authored road
## centerlines. Count unique road IDs (not repeated cars/loops) and occupied
## locations. This is a playable-map test, not a real-world traffic census.
const Q=preload("res://game/yozgand/panj-quarter.json")
const V=preload("res://game/yozgand/yozgand.json")
const W=preload("res://game/yozgand/west-neighborhood.json")
var segments:={"panj":[],"village":[]}
func point(v:Array)->Vector2:return Vector2(v[0],v[1])
func setup_source(zone:String, rows:Array)->void:
	for r:Dictionary in rows:
		# Passenger cars should use motor routes, not footpaths.
		if String(r.get("kind","")) in ["footway","path","steps","track-foot"]:continue
		for i in range(r.points.size()-1):
			var a:=point(r.points[i]);var b:=point(r.points[i+1])
			if a.distance_squared_to(b)<.001:continue
			segments[zone].append([a,b,float(r.get("width_m",4.))*0.5,String(r.id)])
func matching(zone:String,p:Vector3)->Array:
	var q:=Vector2(p.x,p.z);var best:=INF;var result:=[]
	for seg:Array in segments[zone]:
		var d:=q.distance_to(Geometry2D.get_closest_point_to_segment(q,seg[0],seg[1]))
		if d<best:best=d;result=[d,seg[2],seg[3]]
	return result
func run()->void:
	if not check(await mount_solo(),"stock title -> Solo"):quit(1);return
	var mgr:=world.find_child("LocalRoadTraffic",true,false)
	if not check(is_instance_valid(mgr),"local traffic mounted by normal stock Solo without a button"):quit(1);return
	for i in 1800:
		if mgr.registry.size()>=mgr.PATHS.data.tracks.size():break
		await physics_frame
	await ticks(120)
	var per_zone:={"panj":{},"village":{}}
	var tracks:Dictionary={}
	var seen:Dictionary={}
	var checked:=0;var off_road:=0;var road_hits:={"panj":{},"village":{}}
	var missed:=[]
	setup_source("panj",Q.data.roads+Q.data.game_access)
	setup_source("village",V.data.roads+W.data.roads)
	var manager=world.get_node("PanjMarketTaxi/RegionalRoadTraffic")
	for k:int in mgr.registry:
		var row:Dictionary=mgr.registry[k];var z:String=String(row.zone)
		if z not in per_zone:continue
		var t:RefCounted=row.track
		per_zone[z][k]=true
		if t.get_instance_id() in seen:continue
		seen[t.get_instance_id()]=true
		tracks[z]=int(tracks.get(z,0))+1
		var n:=maxi(2,ceili(float(t.limit_m)/5.0))
		for i in n+1:
			var xy:Vector2=t.flat(float(t.limit_m)*float(i)/float(n));var p:=Vector3(xy.x,0.,xy.y)
			var m:=matching(z,p);checked+=1
			if m.is_empty() or float(m[0])>float(m[1])+.45:
				off_road+=1
				if missed.size()<6:missed.append([z,roundi(p.x),roundi(p.z),m])
			else:
				road_hits[z][m[2]]=true
	var per_day:=[]
	var density:={"panj":0,"village":0};var valid_positions:=true
	for minute in [565.,780.,1025.]:
		manager.clock.elapsed=minute-manager.clock.START
		await ticks(38)
		var active:={"panj":0,"village":0};var tiled:={"panj":{},"village":{}}
		for k:int in mgr.registry:
			var row:Dictionary=mgr.registry[k];var z:=String(row.zone);var t:RefCounted=row.track
			var s:float=mgr.logical_station(k)
			if s<0.:continue
			valid_positions=valid_positions and is_finite(s) and s<=t.limit_m+.01
			active[z]+=1
			var q:Vector2=t.flat(s)
			var cell:=Vector2i(floori(q.x/55.),floori(q.y/55.))
			tiled[z][cell]=true
		for z:String in tiled:density[z]=maxi(density[z],tiled[z].size())
		per_day.append({"time":minute,"active":active,"separate_55m_cells":{"panj":tiled.panj.size(),"village":tiled.village.size()}})
	check(road_hits.panj.size()>=3 and road_hits.village.size()>=3 and checked>=150,"traffic routes actually visit several distinct mapped roads in both towns")
	# A review fails on any point that leaves a mapped traffic corridor by
	# more than half-width plus a small survey/bend tolerance.
	check(off_road==0,"every sampled lane center stays within authored motor-road bounds")
	check(valid_positions and density.panj>=2 and density.village>=2,"offscreen schedule spreads across distinct mapped neighbourhoods without physical actors")
	var own:Array=[]
	for n:Node in game.session.fleet.cars:own.append(n.get_instance_id())
	check(own.size()==4 and mgr.live.size()<=2,"player parking roster stays separate from bounded street population")
	print("WORLD_COVERAGE ",JSON.stringify({"routes":tracks,"logical_panj":per_zone.panj.size(),"logical_village":per_zone.village.size(),"audited_samples":checked,"sampled_road_ids":{"panj":road_hits.panj.keys(),"village":road_hits.village.keys()},"outside_road":off_road,"first_misses":missed,"daytime_snapshots":per_day}))
	game.return_to_menu();await ticks(10);quit(int(failures>0))
