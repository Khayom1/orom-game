extends Node3D
## Two compact, physically inhabitable Bogiston infill plots on the existing
## terrace. No changes to road positions, current families, services or doors.
const Model=preload("res://game/model.gd")
const Rural=preload("res://game/rural_layout.gd")
const PLOTS := [
	{"id":"bog_infill_01","site":"bogiston","household":"household_p021","center":Vector2(-279,800),"level":34.0,"entry_x":-1.45,"style":"clay","name":"Хонаи Умеда ва Акрам"},
	{"id":"bog_infill_02","site":"bogiston","household":"household_p022","center":Vector2(-221,800),"level":34.0,"entry_x":1.45,"style":"stone","name":"Хонаи Абдулазиз"}
]
const FLOOR:=.066
const ROOM_HEIGHT:=2.66
const ROOM_WIDTH:=8.8
const HALF_WIDTH:=ROOM_WIDTH*.5
const FRONT:=-4.02
const BACK:=4.03
const PAVING_DEPTH:=-7.26
const CEIL:=Color("d3c4a2")
const SHADE:=Color("584739")
var _stream:Node3D
var _third:Node3D
var _cursor:=0
var _clock:=0.0
var houses:Dictionary={}
var rejected:Dictionary={}

func configure(terrain:Node3D)->void:
	name="BogistonInfill"
	_stream=terrain
	_third=preload("res://game/bogiston_p023_home.gd").new()
	_third.configure(terrain)
	add_child(_third)

static func frame(plot:Dictionary)->Transform3D:
	var yaw:float=-PI/2.0 if plot.center.x< -250.0 else PI/2.0
	return Transform3D(Basis(Vector3.UP,yaw),Vector3(plot.center.x,plot.level,plot.center.y))

static func dry_terrace(plot:Dictionary)->bool:
	var transform:=frame(plot)
	# Guard the real project grade before making any collision or visible mesh.
	# No replacing terrain, blocking a road or spanning an engineered cliff.
	for x:float in [-4.65,0.0,4.65]:
		for z:float in [PAVING_DEPTH,FRONT,0.0,BACK]:
			var at:=transform*Vector3(x,0,z)
			var road:=Rural.road_sample(at.x,at.z)
			if not Rural.contains_position(at) or is_finite(Rural.water_height(at.x,at.z)) \
				or road.x<road.z+1.2 or absf(Rural.height(at.x,at.z)-at.y)>.045:
				return false
	return true

func _process(delta:float)->void:
	_clock+=delta
	if _clock<.24:return
	_clock=0.0
	if _cursor>=PLOTS.size():
		set_process(false);return
	var plot:Dictionary=PLOTS[_cursor]
	if not is_instance_valid(_stream) or not _stream.is_area_ready(frame(plot).origin,12.0):return
	_cursor+=1
	if dry_terrace(plot):
		_build(plot)
	else:
		rejected[plot.id]="unverified_terrain_or_road_clearance"

func under_roof(at:Vector3)->bool:
	for home:Node3D in houses.values():
		if (home.get_meta("roof_bounds") as AABB).has_point(home.to_local(at)):return true
	return is_instance_valid(_third) and _third.under_roof(at)

func _box(art:RefCounted,body:StaticBody3D,center:Vector3,size:Vector3,color:Color,material:="matte",
		orientation:=Basis.IDENTITY)->void:
	art.box(center,size,color,material,orientation)
	Model.collider(body,center,size,orientation)

func _panel(art:RefCounted,body:StaticBody3D,x0:float,x1:float,y0:float,y1:float,z:float,tint:Color,kind:="plaster")->void:
	_box(art,body,Vector3((x0+x1)*.5,(y0+y1)*.5,z),Vector3(x1-x0,y1-y0,.22),tint,kind)

func _build(plot:Dictionary)->void:
	var home:=Node3D.new()
	home.name=plot.id
	add_child(home)
	home.global_transform=frame(plot)
	home.set_meta("household",str(plot.household))
	home.set_meta("roof_bounds",AABB(Vector3(-4.52,-.04,-7.22),Vector3(9.04,2.82,11.31)))
	houses[plot.id]=home
	var body:=StaticBody3D.new()
	body.collision_layer=1
	home.add_child(body)
	var art:=Model.new()
	var furniture:=Model.new()
	var clay:bool=plot.style=="clay"
	var skin:=Color("ceb488") if clay else Color("d5c8af")
	var base:=Color("ad9777") if clay else Color("959185")
	var accent:=Color("346353") if clay else Color("506581")
	var door_x:float=plot.entry_x
	_box(art,body,Vector3(0,FLOOR-.12,(PAVING_DEPTH+BACK)*.5),Vector3(9.14,.24,BACK-PAVING_DEPTH+.05),base,"stone")
	# A physical 3.15-degree apron meets the existing ground flush and
	# joins the raised floor without needing automatic step climbing.
	var apron_angle:=-atan(FLOOR/1.20)
	var apron_basis:=Basis(Vector3.RIGHT,apron_angle)
	_box(art,body,Vector3(0,FLOOR*.5-.07*cos(apron_angle),PAVING_DEPTH-.60),Vector3(9.1,.14,1.202),
		base,"stone",apron_basis)
	art.box(Vector3(0,FLOOR+.008,.12),Vector3(8.58,.016,7.94),Color("beac85"),"deck")
	# Split real front geometry leaves a 1.82 m entry clearance. The opposite
	# bay is a small glazed window with sill, lintel and simple timber reveals.
	var window_x:=1.9 if clay else -1.9
	var outer:float=-HALF_WIDTH if clay else HALF_WIDTH
	_panel(art,body,minf(outer,door_x-.91 if clay else door_x+.91),maxf(outer,door_x-.91 if clay else door_x+.91),FLOOR,ROOM_HEIGHT,FRONT,skin)
	var mid_lo:=door_x+.91 if clay else window_x+.95
	var mid_hi:=window_x-.95 if clay else door_x-.91
	_panel(art,body,mid_lo,mid_hi,FLOOR,ROOM_HEIGHT,FRONT,skin)
	var far_lo:=window_x+.95 if clay else -HALF_WIDTH
	var far_hi:=HALF_WIDTH if clay else window_x-.95
	_panel(art,body,far_lo,far_hi,FLOOR,ROOM_HEIGHT,FRONT,skin)
	_panel(art,body,window_x-.95,window_x+.95,FLOOR,1.11,FRONT,skin)
	_panel(art,body,window_x-.95,window_x+.95,2.10,ROOM_HEIGHT,FRONT,skin)
	_panel(art,body,door_x-.91,door_x+.91,2.19,ROOM_HEIGHT,FRONT,skin)
	_box(art,body,Vector3(window_x,1.60,FRONT),Vector3(1.9,.98,.09),Color(.29,.46,.53,.47),"glass")
	for s:float in [-.97,0.0,.97]:art.box(Vector3(window_x+s,1.60,FRONT-.14),Vector3(.075,1.04,.12),accent,"cedar")
	for h:float in [1.09,1.60,2.11]:art.box(Vector3(window_x,h,FRONT-.16),Vector3(2.07,.079,.19),SHADE,"cedar")
	for s:float in [-1.0,1.0]:
		_box(art,body,Vector3(s*HALF_WIDTH,1.37,0),Vector3(.22,ROOM_HEIGHT-FLOOR,7.96),skin,"plaster")
		art.box(Vector3(s*(HALF_WIDTH+.105),.31,0),Vector3(.07,.48,7.96),base,"stone")
	_panel(art,body,-HALF_WIDTH,HALF_WIDTH,FLOOR,ROOM_HEIGHT,BACK,skin)
	for s:float in [-1.0,1.0]:
		var r:=Basis(Vector3.BACK,-s*(.23 if clay else .31))
		art.box(Vector3(s*2.24,3.14 if clay else 3.28,-.02),Vector3(4.67,.17,8.66),
			Color("7c654e") if clay else Color("777e7a"),"slate",r)
		art.box(Vector3(s*2.24,3.08 if clay else 3.22,FRONT-.39),Vector3(4.67,.19,.23),SHADE,"cedar",r)
	# Collision lid under the visible pitched roof; no walkable false ceiling.
	_box(art,body,Vector3(0,ROOM_HEIGHT+.05,.02),Vector3(8.64,.13,7.98),CEIL,"cedar")
	art.triangle(Vector3(4.39,2.66,FRONT),Vector3(0,3.70 if clay else 3.99,FRONT),Vector3(-4.39,2.66,FRONT),skin,"plaster")
	art.triangle(Vector3(-4.39,2.66,BACK),Vector3(0,3.70 if clay else 3.99,BACK),Vector3(4.39,2.66,BACK),skin,"plaster")
	# Mark the ayvan as a domestic outdoor room with one unobstructed axis.
	_box(art,body,Vector3(0,2.72,-5.66),Vector3(9.04,.19,3.14),SHADE,"cedar")
	for x:float in [-4.24,4.24]:
		_box(art,body,Vector3(x,1.37,-6.82),Vector3(.22,2.63,.22),SHADE,"cedar")
		art.beam(Vector3(x,2.10,-6.82),Vector3(x-signf(x)*.52,2.65,-6.82),.11,.12,base,"cedar")
	for i in 18:
		var x:=-3.82+float(i)*.45
		art.box(Vector3(x,2.73,-7.24),Vector3(.16,.10,.026),accent,"matte",Basis(Vector3.BACK,PI/4.0))
	for i in 3:
		art.box(Vector3(door_x,.013,-8.61-float(i)*.36),Vector3(1.60,.026,.31),base.lightened(.12),"stone")
	# Furniture stays off the doorway axis. Both the actual under-roof sitting
	# interior and visible front porch have useful, physically accessible seats.
	var bench_x:=window_x
	_bench(home,furniture,body,plot.id+"_indoors",Vector3(bench_x,FLOOR,2.77),accent)
	_bench(home,furniture,body,plot.id+"_porch",Vector3(bench_x,FLOOR,-4.88),accent)
	furniture.box(Vector3(bench_x,FLOOR+.019,1.2),Vector3(2.7,.012,1.8),accent)
	for x:float in [-.65,0.0,.65]:
		furniture.box(Vector3(bench_x+x,FLOOR+.028,1.2),Vector3(.24,.006,.24),CEIL,"matte",Basis(Vector3.UP,PI/4.0))
	# The sleeping alcove is reachable from the entrance hall, separated
	# by an actual privacy wall, and does not imply an unimplemented bed action.
	_box(art,body,Vector3(0,1.23,2.35),Vector3(.14,2.32,3.12),skin,"plaster")
	var bed:=Vector3(-bench_x,FLOOR,2.94)
	_box(furniture,body,bed+Vector3.UP*.24,Vector3(1.55,.48,1.83),SHADE,"cedar")
	furniture.soft_box(bed+Vector3.UP*.51,Vector3(1.52,.14,1.79),.046,CEIL)
	furniture.box(bed+Vector3(0,.583,-.28),Vector3(1.48,.022,1.17),accent)
	furniture.soft_box(bed+Vector3(0,.59,.49),Vector3(.99,.12,.39),.034,CEIL)
	_box(furniture,body,Vector3(-bench_x,.44,-1.64),Vector3(1.65,.75,.58),SHADE,"cedar")
	furniture.box(Vector3(-bench_x,.84,-1.64),Vector3(1.71,.055,.63),base,"stone")
	for dx:float in [-.34,.29]:
		furniture.rod(Vector3(-bench_x+dx,.87,-1.60),Vector3(-bench_x+dx,.98,-1.60),.092,CEIL,"matte",9,.055)
	Model.sign_text(home,Vector3(door_x,2.35,-4.16),str(plot.name),.20,Color("73563a"))
	art.finish(home,"InfillShell",148.0)
	furniture.finish(home,"InfillDomesticProps",34.0)

func _bench(home:Node3D,art:RefCounted,body:StaticBody3D,id:String,at:Vector3,accent:Color)->void:
	_box(art,body,at+Vector3.UP*.40,Vector3(1.82,.12,.54),Color("91745b"),"cedar")
	for side:float in [-.72,.72]:
		art.box(at+Vector3(side,.19,0),Vector3(.14,.38,.43),SHADE,"cedar")
	_box(art,body,at+Vector3(0,.72,.22),Vector3(1.82,.52,.12),accent,"cedar")
	art.box(at+Vector3(0,.478,-.011),Vector3(1.66,.042,.47),CEIL)
	var seat:=Node3D.new()
	seat.name=id
	seat.position=at+Vector3(0,.02,-.74)
	seat.set_meta("facing",home.global_rotation.y)
	seat.add_to_group("orom_seat")
	home.add_child(seat)
