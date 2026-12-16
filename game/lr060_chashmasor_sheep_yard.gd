extends Node3D
## Empty private QA prototype. No world hookup, animal, owner grant or save adapter.
const Rural=preload("res://game/rural_layout.gd")
const Model=preload("res://game/model.gd")
const SITE:="chashmasor"
const HOME:="cha_home_02"
const FAMILY:="cha_family_02"
const PLAN:="lr060_cha_family_02_sheep_shelter"
const PLAN_CAPACITY:=4
const DESIGN_GROUP_COUNT:=3
const CENTRE:=Vector3(309.80,92.00,1530.00)
const PAD:=Rect2(304.70,1526.15,9.00,7.70)
const GATE_APPROACH:=Rect2(297.05,1528.95,8.06,2.10)
const HOME_FLANK:=Rect2(297.05,1517.65,2.05,13.40)
const BENCH:=0.076
const BARNSZ:=Vector2(3.0,3.0)
const YARDSZ:=Vector2(7.0,5.0)
const CLAY:=Color("af8e70")
const ROCK:=Color("a79b89")
const RAIL:=Color("765235")
const OLDWOOD:=Color("5d4532")
const SHEET:=Color("665951")
const ROW_LABELS: Array[StringName]=[&"Ба новаи хӯрок гузоштан",&"Ба обхӯри ҳавлӣ об рехтан",&"Ба обхӯри паноҳгоҳ об рехтан"]
var layout:Node3D
var gate:Node3D
var feeds:Array[Node3D]=[]
var refusal:=""
var _authorized:WeakRef
var _supply:Array[int]=[4,6]
var _display:Array[int]=[0,0,0]
var _markers:Array[MeshInstance3D]=[]
const LIMIT:Array[int]=[2,3,3]

class SwingDoor extends Node3D:
	const WIDTH:=1.44
	const HEIGHT:=1.35
	var pivot:AnimatableBody3D
	var requested_open:=false
	var progress:=0.0
	var blocked_ticks:=0
	var holder:WeakRef

	func build(person:CharacterBody3D)->void:
		holder=weakref(person)
		pivot=AnimatableBody3D.new()
		pivot.collision_layer=16
		pivot.collision_mask=0
		pivot.sync_to_physics=false
		pivot.position=Vector3(-WIDTH*.5,0,0)
		add_child(pivot)
		Model.collider(pivot,Vector3(WIDTH*.5,HEIGHT*.5,0),Vector3(WIDTH,HEIGHT,.11))
		var art=Model.new()
		for y:float in [.23,.53,.91,1.31]:
			art.box(Vector3(WIDTH*.5,y,0),Vector3(WIDTH,.098,.103),Color("9d724a"),"cedar")
		for x:float in [.073,WIDTH-.073]:
			art.box(Vector3(x,HEIGHT*.5,0),Vector3(.113,HEIGHT,.11),Color("665039"),"cedar")
		art.beam(Vector3(.15,.22,.06),Vector3(WIDTH-.13,1.27,.06),.073,.04,Color("79563d"),"cedar")
		art.box(Vector3(WIDTH-.17,.89,-.073),Vector3(.13,.086,.045),Color("686664"),"metal")
		art.finish(pivot,"Дарвозаи яктабақаи оғил",85.0)
		add_to_group("orom_mechanism")
		set_physics_process(false)

	func interaction_point()->Vector3:
		return to_global(Vector3(.25,1.03,0))

	func action_for(actor:CharacterBody3D)->StringName:
		if holder==null or holder.get_ref()!=actor or not is_instance_valid(actor) or not actor.is_on_floor():return &""
		if (actor.global_position+Vector3.UP*1.04).distance_squared_to(interaction_point())>2.08*2.08:return &""
		return &"door_close" if requested_open else &"door_open"

	func sweep_occupied()->bool:
		var shape:=BoxShape3D.new()
		shape.size=Vector3(1.65,HEIGHT+.13,1.61)
		var q:=PhysicsShapeQueryParameters3D.new()
		q.shape=shape
		q.transform=global_transform*Transform3D(Basis.IDENTITY,Vector3(0,HEIGHT*.5,.72))
		q.collision_mask=2|4|8
		return not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()

	func use(actor:CharacterBody3D,what:StringName)->bool:
		if what==&"" or action_for(actor)!=what or sweep_occupied():return false
		requested_open=not requested_open
		set_physics_process(true)
		return true

	func _physics_process(delta:float)->void:
		# Freeze, rather than driving through a body entering the claimed sweep.
		if sweep_occupied():
			blocked_ticks+=1
			return
		progress=move_toward(progress,1.0 if requested_open else 0.0,delta*2.7)
		pivot.rotation.y=-progress*PI*.5
		if progress==(1.0 if requested_open else 0.0):set_physics_process(false)

class Dispenser extends Node3D:
	var _yard:WeakRef
	var _row:int

	func attach(yard:Node3D,row:int)->void:
		_yard=weakref(yard)
		_row=row
		add_to_group("orom_mechanism")

	func interaction_point()->Vector3:
		return global_position

	func action_for(actor:CharacterBody3D)->StringName:
		var y:Node3D=_yard.get_ref()
		return y.offer(_row,actor) if is_instance_valid(y) else &""

	func use(actor:CharacterBody3D,what:StringName)->bool:
		var y:Node3D=_yard.get_ref()
		return y.move_unit(_row,actor,what) if is_instance_valid(y) else false

static func flat_source(bounds:Rect2,road_margin:=1.65)->bool:
	for i in 7:
		for j in 7:
			var pt:=bounds.position+bounds.size*Vector2(float(i)/6.0,float(j)/6.0)
			var road:=Rural.road_sample(pt.x,pt.y)
			var height:=Rural.height(pt.x,pt.y)
			if absf(height-CENTRE.y)>.038 or not Rural.contains_position(Vector3(pt.x,height,pt.y)) \
					or road.x-road.z<road_margin or is_finite(Rural.water_height(pt.x,pt.y)):
				return false
	return true

func envelope_clear(bounds:Rect2)->bool:
	# Test the entire above-floor envelope, not only rendered meshes,
	# authored anchors or corner rays. Missing physics fails closed.
	if not is_inside_tree() or get_world_3d()==null:return false
	var centre:=bounds.get_center()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(bounds.size.x,2.70,bounds.size.y)
	var query:=PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.transform=Transform3D(Basis.IDENTITY,Vector3(centre.x,93.43,centre.y))
	query.collision_mask=1|2|4|8|16
	query.collide_with_bodies=true
	query.collide_with_areas=false
	var space:=get_world_3d().direct_space_state
	if not space.intersect_shape(query,1).is_empty():return false
	for i in 5:
		for j in 5:
			var pt:=bounds.position+bounds.size*Vector2(float(i)/4.0,float(j)/4.0)
			var ray:=PhysicsRayQueryParameters3D.create(Vector3(pt.x,92.59,pt.y),Vector3(pt.x,91.30,pt.y),1)
			var found:=space.intersect_ray(ray)
			if found.is_empty() or absf(found.position.y-CENTRE.y)>.035 or found.normal.y<.95:return false
	return true

func place_once(world:Node3D,actor:CharacterBody3D)->bool:
	if is_instance_valid(layout) or not is_instance_valid(world) or not is_instance_valid(actor):
		refusal="invalid_fixture";return false
	var site:Node3D=world.sites.get(SITE)
	if not is_instance_valid(site) or not world.is_ground_ready(CENTRE):
		refusal="site_or_collision_unloaded";return false
	var matching:=false
	for row:Dictionary in site.homes:
		if row.id==HOME and row.household==FAMILY:matching=true
	if not matching:
		refusal="required_existing_home_unverified";return false
	for bounds:Rect2 in [PAD,GATE_APPROACH,HOME_FLANK]:
		if not flat_source(bounds):
			refusal="terrain_or_road";return false
		if not envelope_clear(bounds):
			refusal="native_envelope_occupied_or_floor_missing";return false
	refusal=""
	_authorized=weakref(actor)
	_build(actor)
	return true

func _piece(art:RefCounted,body:StaticBody3D,position_:Vector3,size:Vector3,tone:Color,kind:="cedar",basis:=Basis.IDENTITY)->void:
	art.box(position_,size,tone,kind,basis)
	Model.collider(body,position_,size,basis)

func _fence(art:RefCounted,body:StaticBody3D,a:Vector3,b:Vector3)->void:
	var centre:Vector3=(a+b)*.5
	var along:=b-a
	var length:=along.length()
	var pose:=Basis(Vector3.UP,atan2(-along.z,along.x))
	Model.collider(body,centre+Vector3.UP*.64,Vector3(length,1.28,.09),pose)
	for height:float in [.24,.61,.99,1.21]:
		art.box(centre+Vector3.UP*height,Vector3(length,.086,.085),RAIL,"cedar",pose)
	for p:Vector3 in [a,centre,b]:
		art.box(p+Vector3.UP*.61,Vector3(.125,1.22,.125),OLDWOOD,"cedar")

func _build(actor:CharacterBody3D)->void:
	layout=Node3D.new();layout.name="ChashmasorSheepYardTest"
	add_child(layout)
	layout.global_transform=Transform3D(Basis(Vector3.UP,PI/2.0),CENTRE)
	layout.set_meta("planned_household",FAMILY)
	layout.set_meta("plan_source_id",PLAN)
	layout.set_meta("planned_capacity",PLAN_CAPACITY)
	var body:=StaticBody3D.new();body.collision_layer=1;layout.add_child(body)
	var wood:=Model.new()
	var trim:=Model.new()
	var zfront:=-4.70
	var zback:=.30
	for x:float in [-3.50,3.50]:
		_fence(wood,body,Vector3(x,0,zfront),Vector3(x,0,zback))
	_fence(wood,body,Vector3(-3.50,0,zfront),Vector3(-.72,0,zfront))
	_fence(wood,body,Vector3(.72,0,zfront),Vector3(3.50,0,zfront))
	_fence(wood,body,Vector3(-3.50,0,zback),Vector3(-1.55,0,zback))
	_fence(wood,body,Vector3(1.55,0,zback),Vector3(3.50,0,zback))
	for x:float in [-.79,.79]:
		_piece(wood,body,Vector3(x,.68,zfront),Vector3(.14,1.36,.18),OLDWOOD)
	gate=SwingDoor.new();gate.name="ChashmasorYardHinge";gate.position.z=zfront
	layout.add_child(gate);gate.build(actor)
	# One physically raised dry deck, connected by a wide shallow apron.
	_piece(wood,body,Vector3(0,BENCH-.10,1.80),Vector3(3.11,.20,3.0),ROCK,"stone")
	var slope:=-atan(BENCH/1.22)
	_piece(wood,body,Vector3(0,BENCH*.5-.056*cos(slope),-.31),Vector3(2.48,.112,1.224),ROCK,"stone",Basis(Vector3.RIGHT,slope))
	for x:float in [-1.60,1.60]:
		_piece(wood,body,Vector3(x,.81,1.80),Vector3(.18,1.48,3.0),CLAY,"plaster")
		wood.box(Vector3(x+signf(x)*.105,.26,1.80),Vector3(.042,.39,3.11),ROCK,"stone")
		# Air slots above the low clay wall: real daylight between posts.
		for z:float in [.40,1.78,3.19]:
			_piece(wood,body,Vector3(x,1.67,z),Vector3(.16,1.25,.15),OLDWOOD)
		wood.box(Vector3(x,2.085,1.79),Vector3(.095,.14,3.20),RAIL,"cedar")
	_piece(wood,body,Vector3(0,.857,3.30),Vector3(3.19,1.57,.18),CLAY,"plaster")
	_piece(wood,body,Vector3(0,2.20,1.80),Vector3(3.50,.14,3.35),OLDWOOD)
	for sign_:float in [-1.0,1.0]:
		var turn:=Basis(Vector3.BACK,-sign_*.29)
		wood.box(Vector3(sign_*.96,2.53,1.78),Vector3(1.91,.128,3.76),SHEET,"slate",turn)
		wood.box(Vector3(sign_*.95,2.52,-.10),Vector3(1.90,.15,.16),OLDWOOD,"cedar",turn)
	wood.box(Vector3(0,2.81,1.78),Vector3(.15,.13,3.84),RAIL,"cedar")
	wood.triangle(Vector3(-1.60,2.27,.22),Vector3(1.60,2.27,.22),Vector3(0,2.79,.22),CLAY,"plaster")
	for i in range(8):
		trim.box(Vector3(-.74+float(i)*.21,2.295,.195),Vector3(.11,.061,.024),Color("b48a60"))
	# A feed demonstrator in the dry area and independently visible water
	# in both spaces; units below are software tokens, not animal rations.
	_pan(trim,body,0,Vector3(-.94,BENCH,2.36),Vector3(.75,.26,.56),RAIL,Color("ccb276"))
	_pan(trim,body,1,Vector3(2.46,0,-1.67),Vector3(.70,.25,.70),ROCK,Color("518d99"))
	_pan(trim,body,2,Vector3(.91,BENCH,2.37),Vector3(.64,.25,.55),ROCK,Color("518d99"))
	wood.finish(layout,"Сохтори сангу чӯб",136.0)
	trim.finish(layout,"Охур ва ҷузъиёти Чашмасор",55.0)
	Model.sign_text(layout,Vector3(0,2.21,-.02),"ПАНОҲИ ГӮСФАНД",.20,Color("e3d4af"))
	_update_stock()

func _pan(art:RefCounted,body:StaticBody3D,index:int,at:Vector3,size:Vector3,basin:Color,filled:Color)->void:
	_piece(art,body,at+Vector3.UP*(size.y*.46),Vector3(size.x,size.y,size.z),basin,"stone" if index else "cedar")
	for x:float in [-1.0,1.0]:
		art.box(at+Vector3(x*(size.x*.5-.04),size.y+.023,0),Vector3(.078,.07,size.z),basin,"stone")
	for z:float in [-1.0,1.0]:
		art.box(at+Vector3(0,size.y+.025,z*(size.z*.5-.042)),Vector3(size.x-.15,.068,.085),basin,"stone")
	var marker:=MeshInstance3D.new()
	var mesh:=BoxMesh.new();mesh.size=Vector3(size.x-.17,.018,size.z-.16);marker.mesh=mesh
	var material:=StandardMaterial3D.new();material.albedo_color=filled;material.roughness=.55;marker.material_override=material
	marker.position=at+Vector3.UP*(size.y+.009);marker.set_meta("base_y",marker.position.y)
	layout.add_child(marker);_markers.append(marker)
	var station:=Dispenser.new();station.position=at+Vector3.UP*.81
	layout.add_child(station);station.attach(self,index);feeds.append(station)

func _authorised(actor:CharacterBody3D)->bool:
	return is_instance_valid(layout) and is_instance_valid(actor) and _authorized!=null and _authorized.get_ref()==actor and actor.is_on_floor()

func offer(index:int,actor:CharacterBody3D)->StringName:
	if index<0 or index>=feeds.size() or not _authorised(actor):return &""
	if (actor.global_position+Vector3.UP*.99).distance_squared_to(feeds[index].global_position)>1.80*1.80:return &""
	var source:=0 if index==0 else 1
	return ROW_LABELS[index] if _supply[source]>0 and _display[index]<LIMIT[index] else &""

func move_unit(index:int,actor:CharacterBody3D,action:StringName)->bool:
	if action==&"" or offer(index,actor)!=action:return false
	var source:=0 if index==0 else 1
	_supply[source]-=1
	_display[index]+=1
	_update_stock()
	return true

func _update_stock()->void:
	for i in _markers.size():
		var m:=_markers[i]
		m.visible=_display[i]>0
		m.position.y=float(m.get_meta("base_y"))+float(_display[i])*.009

func stock_snapshot()->Dictionary:
	return {"feed":_supply[0],"water":_supply[1],"demonstrator":_display.duplicate()}

func shade_at(world_position:Vector3)->bool:
	if not is_instance_valid(layout):return false
	return AABB(Vector3(-1.74,.05,.02),Vector3(3.48,2.24,3.44)).has_point(layout.to_local(world_position))
