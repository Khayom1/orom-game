extends RefCounted
## A 2D drawing of the real town and its surveyed empty reserves.
## Reserve shapes are never added to the route graph or scene world.
const Rural = preload("res://game/rural_layout.gd")
const Anchors = preload("res://game/rural_anchors.gd")
const INK := Color("1c3b43")
const MUTED := Color("4c6668")
const ACCENT := Color("196967")
const PLAN_PAPER := Color("f5f6ee")
const RESERVED := Color("8b6032")
const ZONE_INK := {"services":Color("bbd6cd"),"market":Color("e4cda8"),
	"civic":Color("d3d5eb"),"green":Color("c7d9b4"),"housing":Color("e9d8bd")}
const VILLAGE_ID := "chashmasor"
var village: Dictionary
var landmarks: Array[Dictionary] = []
var _town_anchors: Dictionary = {}

func _init() -> void:
	for candidate in Rural.VILLAGES:
		if candidate.id == VILLAGE_ID:
			village = candidate
			break
	_town_anchors = Anchors.describe(village)
	landmarks = [Rural.CHASHMASOR_BAZAAR,Rural.CHASHMASOR_SCHOOL,
		Rural.CHASHMASOR_PUBLIC_RECEPTION,Rural.CHASHMASOR_HOSPITAL,
		Rural.CHASHMASOR_PHARMACY,Rural.CHASHMASOR_SHOP]

func parcels() -> Array:
	# Published layout owns the survey; the renderer never chooses coords.
	return Rural.CHASHMASOR_RESERVES

func supports() -> Array:
	return Rural.CHASHMASOR_SUPPORT

func zones() -> Array:
	return Rural.CHASHMASOR_ZONES

func bounds() -> Rect2:
	var extent := Rect2(village.region)
	for lot in parcels():
		extent = extent.merge(lot.bounds)
	return extent

func plot_id(id: String) -> String:
	if id == VILLAGE_ID+"_service":
		return VILLAGE_ID
	return id if _town_anchors.homes.has(id) else ""

func plot_node(id: String, suffix: String) -> Vector3:
	return _town_anchors.nodes[id+"_"+suffix]

func plot_contains(id: String, from: Vector3) -> bool:
	var center: Vector2 = village.community if id == VILLAGE_ID else Vector2(
		_town_anchors.homes[id].frame.origin.x,_town_anchors.homes[id].frame.origin.z)
	var at := Anchors.frame(village,center).affine_inverse()*from
	return absf(at.x)<=8.35 and at.z>=-12.8 and at.z<=11.2 and absf(at.y)<2.0

func containing_plot(from: Vector3) -> String:
	for home in village.homes:
		if plot_contains(home.id,from): return home.id
	return VILLAGE_ID if plot_contains(VILLAGE_ID,from) else ""

func plot_route(from: Vector3, goal: String, suffix: String) -> Array[Vector3]:
	return Anchors.route(_town_anchors,from,goal+"_"+suffix)

func _screen_rect(canvas: Control, world: Rect2) -> Rect2:
	var a: Vector2 = canvas.world_to_map(world.position)
	var b: Vector2 = canvas.world_to_map(world.end)
	return Rect2(a,b-a).abs()

func _box(canvas: Control, at: Vector2, footprint: Vector2) -> Rect2:
	return _screen_rect(canvas,Rect2(at-footprint*0.5,footprint))

func _line(canvas: Control, points: Array, color: Color, width: float) -> void:
	var result:=PackedVector2Array()
	for p in points:
		var at := Vector2(p.x,p.z) if p is Vector3 else Vector2(p)
		result.append(canvas.world_to_map(at))
	if result.size()>1:
		canvas.draw_polyline(result,color,width,true)

func _dash_box(canvas: Control, rect: Rect2, ink: Color) -> void:
	var corners := PackedVector2Array([rect.position,
		Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y),rect.position])
	for i in range(4):
		canvas.draw_dashed_line(corners[i],corners[i+1],ink,2.0,5.0,true,true)

func _solid_name(canvas: Control,font: Font, p: Vector2, title: String, chosen: bool, occupied: Array[Rect2]) -> void:
	var width := font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x
	for d in [Vector2(-width*0.5,-12),Vector2(-width*0.5,21),Vector2(11,4),Vector2(-width-11,4)]:
		var at: Vector2 = p+d
		var rect := Rect2(at-Vector2(3,13),Vector2(width+6,18))
		var hit := not Rect2(Vector2(10,75),Vector2(canvas.size.x-20,canvas.size.y-213)).encloses(rect)
		for prior in occupied:
			if rect.intersects(prior): hit=true;break
		if hit: continue
		canvas.draw_rect(rect,Color("eff7ea") if not chosen else Color("d5edcf"))
		canvas.draw_string(font,at,title,HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
		occupied.append(rect)
		return

func _plot_shapes(canvas: Control, center: Vector2, id: String) -> void:
	var pos := Anchors.frame(village,center)
	var a: Vector3 = pos*Vector3(-8.35,0,-12.7)
	var b: Vector3 = pos*Vector3(8.35,0,11.2)
	var boundary:=Rect2(Vector2(a.x,a.z),Vector2(b.x-a.x,b.z-a.z)).abs()
	var plot := _screen_rect(canvas,boundary)
	canvas.draw_rect(plot,Color("dfd8cc"))
	canvas.draw_rect(plot,Color("967f68"),false,1.5)
	canvas.draw_rect(_box(canvas,center,Vector2(10.4,12.0)),Color("9c795e"))
	var gate := plot_node(id,"gate")
	var p: Vector2=canvas.world_to_map(Vector2(gate.x,gate.z))
	canvas.draw_circle(p,4.5,Color.WHITE,true)
	canvas.draw_circle(p,3.1,ACCENT,true)

func _point_weight(p: Vector2, at: Vector2, limit: float) -> float:
	var distance := p.distance_to(at)
	return distance if distance <= limit else INF

func hit(canvas: Control, at: Vector2) -> Dictionary:
	if not Rect2(Vector2(5,75),Vector2(canvas.size.x-10,canvas.size.y-213)).has_point(at):
		return {}
	var where: Vector2=canvas.map_to_world(at)
	for lot in parcels():
		if lot.bounds.has_point(where):
			return {"id":lot.id,"name":lot.name,"status":"reserved"}
	var result: Dictionary={}
	var best := INF
	var rows: Array=landmarks.duplicate()
	rows.append_array(supports())
	for definition: Dictionary in village.homes:
		rows.append({"id":definition.id,"name":definition.name,"position":Vector3(definition.center.x,village.level,definition.center.y)})
	rows.append({"id":VILLAGE_ID+"_service","name":village.service_name,"position":Vector3(village.community.x,village.level,village.community.y)})
	for place in rows:
		var position:Vector3=place.position
		var p:Vector2=canvas.world_to_map(Vector2(position.x,position.z))
		var rank:=_point_weight(p,at,15)
		if rank<best:
			best=rank
			result={"id":place.id,"name":place.name,"status":"existing"}
	return result

func draw(canvas: Control, font: Font, selection: Dictionary) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO,canvas.size),PLAN_PAPER)
	var town := _screen_rect(canvas,bounds())
	canvas.draw_rect(town,Color("e7eadd"))
	canvas.draw_rect(town,Color("b7c3b7"),false,1.3)
	for zone in zones():
		var rect := _screen_rect(canvas,zone.bounds)
		var tint: Color = ZONE_INK.get(zone.zone,Color("d6d5bd"))
		canvas.draw_rect(rect,Color(tint,.60))
		canvas.draw_rect(rect,Color(tint.darkened(.12),.8),false,1.0)
	# Include the two actual external road-piece stubs; never transplant the
	# distant water/terrain graph into this detailed town view.
	for road in Rural.BASE_ROADS:
		var visible: Array=[]
		for p:Vector3 in road.points:
			if bounds().grow(50).has_point(Vector2(p.x,p.z)):
				# The pedestrian market spine must not read as a through road.
				if road.id != "valley":
					visible.append(p)
				elif p.z <= Rural.CHASHMASOR_STREETS[0].points[0].z:
					visible.append(p)
		if road.id=="valley":
			visible.append(Rural.CHASHMASOR_STREETS[0].points[0])
			_line(canvas,[Rural.CHASHMASOR_STREETS[0].points[-1],Vector3(280,92,1596)],Color("909590"),maxf(2.5,canvas.zoom*1.45))
		_line(canvas,visible,Color("909590"),maxf(2.5,canvas.zoom*1.45))
	for road in Rural.CHASHMASOR_STREETS:
		_line(canvas,road.points,Color("909590"),maxf(2.6,canvas.zoom*1.55))
		_line(canvas,road.points,Color("f9f0d8"),maxf(1.1,canvas.zoom*.78))
	for path in Rural.CHASHMASOR_WALKS:
		_line(canvas,path,Color("317d75"),maxf(1.6,canvas.zoom*.55))
	# Existing homes, fence parcels and surveyed gate dots are separate.
	for home in village.homes: _plot_shapes(canvas,home.center,home.id)
	_plot_shapes(canvas,village.community,VILLAGE_ID)
	var occupied: Array[Rect2]=[]
	for i in range(village.homes.size()):
		var home: Dictionary = village.homes[i]
		_solid_name(canvas,font,canvas.world_to_map(home.center),"Хона %d"%[i+1],selection.get("id","")==home.id,occupied)
	_solid_name(canvas,font,canvas.world_to_map(village.community),"Чойхона",selection.get("id","")==VILLAGE_ID+"_service",occupied)
	for lot in parcels():
		var rect:=_screen_rect(canvas,lot.bounds)
		canvas.draw_rect(rect,Color("f3e7cd"))
		_dash_box(canvas,rect,RESERVED if selection.get("id","")!=lot.id else Color("4b4b24"))
		canvas.draw_string(font,rect.get_center()+Vector2(-5,4),"З",HORIZONTAL_ALIGNMENT_LEFT,-1,13,RESERVED)
		occupied.append(rect)
	for place in landmarks:
		var loc:Vector3=place.position
		var p := Vector2(loc.x,loc.z)
		var footprint: Vector2=place.get("footprint",Vector2(6.2,8.64) if place.kind=="public_reception" else Vector2(8,14))
		var ink:=Color("267774") if place.kind in ["hospital","school","public_reception"] else Color("a26432")
		canvas.draw_rect(_box(canvas,p,footprint),Color(ink,.54))
		var at:Vector2=canvas.world_to_map(p)
		var selected: bool=selection.get("id","")==place.id
		canvas.draw_circle(at,7.5 if selected else 5.0,Color.WHITE,true)
		canvas.draw_circle(at,5.5 if selected else 3.5,ink,true)
		_solid_name(canvas,font,at,place.name,selected,occupied)
	for place in supports():
		var loc: Vector3=place.position
		var at:Vector2=canvas.world_to_map(Vector2(loc.x,loc.z))
		canvas.draw_circle(at,4.5,Color.WHITE,true)
		canvas.draw_circle(at,3.1,Color("547e3c"),true)
		_solid_name(canvas,font,at,place.name,selection.get("id","")==place.id,occupied)
	var person:Vector3=canvas.player_position
	if bounds().has_point(Vector2(person.x,person.z)):
		var at: Vector2=canvas.world_to_map(Vector2(person.x,person.z))
		canvas.draw_circle(at,6.0,Color.WHITE,true)
		canvas.draw_circle(at,4.0,Color("247bd5"),true)
	canvas.draw_rect(Rect2(Vector2.ZERO,Vector2(canvas.size.x,75)),PLAN_PAPER)
	canvas.draw_string(font,Vector2(20,30),"Нақшаи Чашмасор",HORIZONTAL_ALIGNMENT_LEFT,-1,22,INK)
	canvas.draw_string(font,Vector2(20,55),"Маконҳои мавҷуд ва замини захиравӣ",HORIZONTAL_ALIGNMENT_LEFT,-1,14,MUTED)
	var compass := Vector2(canvas.size.x-29,172)
	canvas.draw_colored_polygon(PackedVector2Array([compass+Vector2(0,-8),compass+Vector2(-5,5),compass+Vector2(5,5)]),INK)
	canvas.draw_string(font,compass+Vector2(-16,22),"Шимол",HORIZONTAL_ALIGNMENT_LEFT,-1,10,INK)
	var foot := canvas.size.y-138
	canvas.draw_rect(Rect2(Vector2(0,foot),Vector2(canvas.size.x,75)),PLAN_PAPER)
	canvas.draw_line(Vector2(20,foot+17),Vector2(37,foot+17),Color("909590"),4)
	canvas.draw_string(font,Vector2(43,foot+22),"Роҳи мошин",HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	canvas.draw_line(Vector2(148,foot+17),Vector2(165,foot+17),Color("317d75"),4)
	canvas.draw_string(font,Vector2(171,foot+22),"Пиёдагард",HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	canvas.draw_dashed_line(Vector2(264,foot+17),Vector2(284,foot+17),RESERVED,2,4)
	canvas.draw_string(font,Vector2(290,foot+22),"Захира · бино нест",HORIZONTAL_ALIGNMENT_LEFT,-1,13,INK)
	var unit:float=minf(20*canvas.zoom,110)
	var metres:int=roundi(unit/canvas.zoom)
	canvas.draw_line(Vector2(20,foot+43),Vector2(20+metres*canvas.zoom,foot+43),INK,2)
	canvas.draw_string(font,Vector2(24+metres*canvas.zoom,foot+48),"%d м"%metres,HORIZONTAL_ALIGNMENT_LEFT,-1,12,INK)
