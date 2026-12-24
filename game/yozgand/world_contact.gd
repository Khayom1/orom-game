extends RefCounted
## District support profile resolver. One per mounted map; no audio state,
## extra raycasts, timers or simulation. Callers own actual contact queries.
const META := &"orom_world_contact"

static func for_world(land:Node3D)->Context:
	if not is_instance_valid(land):return null
	if land.has_meta(META):
		var prior:Variant=land.get_meta(META)
		if prior is Context:return prior
	var result:=Context.new(land)
	land.set_meta(META,result)
	return result

class Context extends RefCounted:
	const VILLAGE := preload("res://game/yozgand/yozgand.json")
	const CIVIC := preload("res://game/yozgand/civic.json")
	const RURAL := preload("res://game/rural_layout.gd")
	const PANJ := preload("res://game/yozgand/panj_civic_arrival.gd")
	var _land:Node3D
	var _hydrology:Node3D
	# Fixed authored bounds: the district has long roads, but only local segments
	# participate in a footprint query. Preserve authored order for nearest ties.
	const ROAD_BIN_M := 32.0
	var _road_bins:Dictionary={}
	var _empty_road_bin:Array=[]
	const PLAZA_BIN_M := 8.0
	var _plaza_bins:Dictionary={}
	var _fields:Array=[]
	var _homes:Array=[]
	var _village_civic:Array=[]

	func _init(land:Node3D)->void:
		_land=land
		_hydrology=land.get_node_or_null("DocumentedWaterPoints")
		_compile_geometry()

	func tire_surface_at(at:Vector3)->StringName:
		if not at.is_finite() or not is_instance_valid(_land):return &"dry_asphalt"
		match outdoor_material_at(at):
			&"earth":return &"packed_dirt"
			&"damp_earth":return &"damp_packed_dirt"
			&"gravel":return &"gravel"
			&"grass":return &"grass"
		return &"dry_asphalt"

	func _vec(p:Array)->Vector2:return Vector2(p[0],p[1])

	func _add_plaza_segment(a:Vector2,b:Vector2,radius:float)->void:
		# Conservative cell assignment. The actual segment/threshold test
		# below is unchanged; no quantized material or wheel-contact result.
		var seg:=[a,b,radius]
		var pad:=Vector2.ONE*(radius+.03)
		var lo:=Vector2i(((a.min(b)-pad)/PLAZA_BIN_M).floor())
		var hi:=Vector2i(((a.max(b)+pad)/PLAZA_BIN_M).floor())
		for z in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var cell:=Vector2i(x,z)
				if not _plaza_bins.has(cell):_plaza_bins[cell]=[]
				_plaza_bins[cell].append(seg)

	func _legacy_plaza_paved(place:Vector2)->bool:
		for seg:Array in _plaza_bins.get(Vector2i((place/PLAZA_BIN_M).floor()),_empty_road_bin):
			if Geometry2D.get_closest_point_to_segment(place,seg[0],seg[1]).distance_to(place)<float(seg[2]):return true
		return false

	func _compile_geometry()->void:
		for lane in RURAL.CHASHMASOR_STREETS:
			for i in range(lane.points.size()-1):
				var a:Vector3=lane.points[i];var b:Vector3=lane.points[i+1]
				_add_plaza_segment(Vector2(a.x,a.z),Vector2(b.x,b.z),float(lane.width)+.1)
		for path in RURAL.CHASHMASOR_WALKS:_add_plaza_segment(path[0],path[1],1.15)
		for r in preload("res://game/yozgand/west_neighborhood.gd").combined_roads(VILLAGE.data.roads)+preload("res://game/yozgand/panj-quarter.json").data.roads+preload("res://game/yozgand/panj-quarter.json").data.game_access:
			var major:bool=str(r.kind) in ["primary","secondary","trunk"] or bool(r.get("game_paved",false))
			var track:bool=str(r.kind) in ["track","path","service","footway"]
			for i in range(r.points.size()-1):
				var a:=_vec(r.points[i])
				var b:=_vec(r.points[i+1])
				var half:=float(r.width_m)*.5
				var seg:=[a,b,half,&"paving" if major else (&"earth" if track else &"gravel")]
				var padding:=Vector2.ONE*(half+.45)
				var lo:=Vector2i(((a.min(b)-padding)/ROAD_BIN_M).floor())
				var hi:=Vector2i(((a.max(b)+padding)/ROAD_BIN_M).floor())
				for z in range(lo.y,hi.y+1):
					for x in range(lo.x,hi.x+1):
						var cell:=Vector2i(x,z)
						if not _road_bins.has(cell):_road_bins[cell]=[]
						_road_bins[cell].append(seg)
		for f in VILLAGE.data.fields:
			var polygon:=PackedVector2Array()
			for a in f.polygon:polygon.append(_vec(a))
			_fields.append([Rect2(polygon[0],Vector2.ZERO),polygon])
			for p in polygon:_fields[-1][0]=_fields[-1][0].expand(p)
		var homes:=_land.get_node_or_null("TwentyEnterableFamilyHomes")
		if homes:
			for home:Node3D in homes.get("houses").values():
				var solid:=home.get_node_or_null("Static")
				var slabs:Array=[]
				if solid:
					for c in solid.get_children():
						if not c is CollisionShape3D or not c.shape is BoxShape3D:continue
						var size:Vector3=c.shape.size; var loc:Vector3=c.position
						# Actual authored horizontal room slabs incl. offset/L-shaped wings.
						# Exclude the much larger lot, veranda steps and outbuildings.
						if size.y<=.56 and size.x>=2.35 and size.z>=2.35 and size.x<16 and size.z<16 and absf(loc.x)<5.4 and absf(loc.z)<5.4:
							slabs.append(Rect2(Vector2(loc.x-size.x*.5,loc.z-size.z*.5),Vector2(size.x,size.z)))
				var wet_rooms:Array=[]
				for room in ["Kitchen","Bathroom"]:
					var anchor:=home.get_node_or_null("Anchors/"+room) as Node3D
					if anchor:wet_rooms.append(Vector2(anchor.position.x,anchor.position.z))
				_homes.append([home,slabs,wet_rooms])
		for site in CIVIC.data:
			var node:=_land.get_node_or_null("CivicDestinations/"+str(site.id)) as Node3D
			if not node:continue
			var floor_node:Node3D
			match str(site.id):
				"school","clinic": floor_node=node.get_node_or_null("Static/Hull1")
				"shop": floor_node=node.get_node_or_null("Collision/Shop_floor_4")
				"mosque": floor_node=node.get_node_or_null("PrayerHall")
			if floor_node:_village_civic.append([str(site.id),floor_node])

	func shelter_material_at(at:Vector3)->StringName:
		if not at.is_finite() or not is_instance_valid(_land):return &""
		for group in _homes:
			var home:Node3D=group[0]
			if home.global_position.distance_squared_to(at)>260.:continue
			var loc:=home.to_local(at); var q:=Vector2(loc.x,loc.z)
			# Avoid classifying a jumper above the roof as sheltered.
			if loc.y<-.45 or loc.y>float(home.get_meta("orom_floors",1))*3.5:continue
			for r:Rect2 in group[1]:
				if not r.has_point(q):continue
				for wet:Vector2 in group[2]:
					if loc.y<2.6 and wet.distance_squared_to(q)<2.:return &"paving"
				return &"boards"
		for row in _village_civic:
			var area:Node3D=row[1]; var q:=area.to_local(at)
			if q.y<-.55 or q.y>4.:continue
			if area is CollisionShape3D:
				var sz:Vector3=area.shape.size
				if absf(q.x)<sz.x*.5 and absf(q.z)<sz.z*.5:return &"paving"
			elif str(row[0])=="mosque" and absf(q.x)<4.0 and absf(q.z)<3.8:return &"rug"
		var panj:=_land.get_node_or_null("PanjCivicArrival")
		if panj and panj.contains_position(at):
			for building in panj.art.values():
				if building.under_roof(at) and absf(float(building.floor_height_at(at))-at.y)<1.4:return &"paving"
		return &""

	# Shared by grounded feet and tire contacts. No extra ray, no global rain.
	func damp_ground_weight(at:Vector3)->float:
		return _hydrology.damp_ground_weight(at) if at.is_finite() and is_instance_valid(_hydrology) else 0.

	# Render-only track ribbons in streets.gd sit .098 m above the native dirt
	# collider; the damp bank's center strip sits ~.024 m above it. Only used on
	# a confirmed earth step, never by traction, walking physics or audio.
	func earth_art_lift_at(at:Vector3,damp:float)->float:
		var p:=Vector2(at.x,at.z)
		for seg in _road_bins.get(Vector2i((p/ROAD_BIN_M).floor()),_empty_road_bin):
			if seg[3]==&"earth" and Geometry2D.get_closest_point_to_segment(p,seg[0],seg[1]).distance_squared_to(p)<=float(seg[2])*float(seg[2]):
				return .098
		return .035 if damp>.08 else 0.

	func material_at(at:Vector3)->StringName:
		var inside:=shelter_material_at(at)
		if not inside.is_empty():return inside
		return outdoor_material_at(at)

	func outdoor_material_at(at:Vector3)->StringName:
		if not at.is_finite() or not is_instance_valid(_land):return &"earth"
		# Tire contacts use the same outdoor map as footsteps. No audio state,
		# shelter-room traversal or physics query is involved.
		var p:=Vector2(at.x,at.z)
		var panj:=_land.get_node_or_null("PanjCivicArrival")
		# The mapped/game-adapted street bins are cheap; no hundreds-of-triangles
		# deck intersection in every tire/foot contact at the town plaza.
		if panj and panj.contains_position(at):
			for seg in _road_bins.get(Vector2i((p/ROAD_BIN_M).floor()),_empty_road_bin):
				if seg[3]==&"paving" and Geometry2D.get_closest_point_to_segment(p,seg[0],seg[1]).distance_squared_to(p)<=float(seg[2])*float(seg[2]):return &"paving"
			if panj.solo_arrival_contact_enabled and panj.arrival_asphalt_at(at):return &"paving"
			var local:Vector3=panj.to_local(at)+PANJ.LEGACY_ARRIVAL
			var place:=Vector2(local.x,local.z)
			if _legacy_plaza_paved(place):return &"paving"
			if Vector2(local.x-280.,local.z-1572.).length()<4.15:return &"paving"
			return &"grass" if place.y>1540. and absf(place.x-280.)<28. else &"earth"
		var best:=INF; var result:StringName=&""
		for seg in _road_bins.get(Vector2i((p/ROAD_BIN_M).floor()),_empty_road_bin):
			var d:=Geometry2D.get_closest_point_to_segment(p,seg[0],seg[1]).distance_to(p)
			var half:float=seg[2]
			var nd:=d/half
			if d<=half+.45 and nd<best:
				best=nd
				result=seg[3] if d<=half else &"gravel"
		if not result.is_empty():return result
		var corridor:=_land.get_node_or_null("YozgandToPanjRealRoad")
		if corridor and not corridor.widths.is_empty():
			var c:Vector3=corridor.nearest(p)
			if c.is_finite():
				var i:=clampi(corridor.station.bsearch(c.x)-1,0,corridor.widths.size()-1)
				if c.z<=float(corridor.widths[i]):return &"paving"
				if c.z<=float(corridor.widths[i])+1.2:return &"gravel"
		if damp_ground_weight(at)>.3:return &"damp_earth"
		for f in _fields:
			if f[0].has_point(p) and Geometry2D.is_point_in_polygon(p,f[1]):return &"grass"
		return &"earth"
