extends Node3D
## Bounded, empty engineering pilot. No actors, autonomous refill, global
## registration, world-save wiring, or claim that livestock now live here.
const Model=preload("res://game/model.gd")
const Gate=preload("res://game/settlement_door.gd")
const Station=preload("res://game/livestock_shelter_station.gd")
const SITE_ID:="bogiston"
const HOUSEHOLD_ID:="bog_family_03"
const HOME_ID:="bog_home_03"
const PEN_ID:="bog_home_03_stock_pilot"
const SIZE:=Vector2(6.8,6.6)
const GATE_WIDTH:=1.84
const PILOT_SLOTS:=2
const FEED_BIN:=3
const WATER_BIN:=4
const FEED_STOCK:=6
const WATER_STOCK:=8
const LABELS:=[&"shelter_feed",&"shelter_water"]
const BARK:=Color("9a6d48")
const POST:=Color("664d36")
const MUD:=Color("a29074")
const WATER:=Color("3c7282")
const HAY:=Color("c8a762")

var gate:Node3D
var stations:Array[Node3D]=[]
var _floors:Array[MeshInstance3D]=[]
var _stores:=[FEED_STOCK,WATER_STOCK]
var _troughs:=[0,0]
var _viewer:WeakRef
var _is_authority:Callable
var _built:=false

func build(parcel:Dictionary,at:Vector3,viewer:CharacterBody3D,is_authority:Callable)->bool:
	if _built or not is_inside_tree() or not is_instance_valid(viewer) or not is_authority.is_valid() or not at.is_finite():return false
	if parcel.get("id")!=HOME_ID or parcel.get("household")!=HOUSEHOLD_ID or parcel.get("site")!=SITE_ID:return false
	_viewer=weakref(viewer)
	_is_authority=is_authority
	global_position=at
	_built=true
	var body:=StaticBody3D.new();body.name="ShelterCollision";body.collision_layer=1;body.collision_mask=0
	add_child(body)
	var art:=Model.new()
	# Low perimeter rails, no per-post physics or individual visual nodes.
	for side in [-1,1]:
		_rail(art,body,Vector3(float(side)*3.3,0,-3.18),Vector3(float(side)*3.3,0,3.22))
		_rail(art,body,Vector3(float(side)*GATE_WIDTH*.5,0,-3.18),Vector3(float(side)*3.3,0,-3.18))
	_rail(art,body,Vector3(-3.3,0,3.22),Vector3(3.3,0,3.22))
	# Open-front roof admits light/air. A packed dry apron is separate from the
	# uncovered yard; no hidden terrain flattening or modification is needed.
	_solid(art,body,Vector3(0,.025,1.88),Vector3(6.22,.11,2.55),MUD,"stone")
	_solid(art,body,Vector3(0,.46,3.07),Vector3(6.08,.88,.19),MUD,"plaster")
	for x in [-2.98,2.98]:
		for z in [.58,3.03]:
			_solid(art,body,Vector3(x,1.21,z),Vector3(.16,2.42,.16),POST,"cedar")
		art.beam(Vector3(x,2.25,.4),Vector3(x,2.50,3.24),.14,.14,POST,"cedar")
	var roof_pitch:=Basis(Vector3.RIGHT,-.09)
	_solid(art,body,Vector3(0,2.47,1.85),Vector3(6.57,.13,3.18),Color("73644f"),"slate",roof_pitch)
	for x in range(-3,4):
		art.beam(Vector3(float(x),2.42,.29),Vector3(float(x),2.66,3.40),.065,.07,BARK,"cedar")
	# Visible finite household supplies and physically distinct trough shells.
	for kind in 2:
		var x:float=-1.72 if kind==0 else 1.72
		_solid(art,body,Vector3(x,.24,1.28),Vector3(1.24,.43,.66),BARK if kind==0 else MUD,"cedar" if kind==0 else "stone")
		for side in [-1,1]:
			art.box(Vector3(x,.49,1.28+float(side)*.31),Vector3(1.30,.12,.085),POST,"cedar")
		for side in [-1,1]:
			art.box(Vector3(x+float(side)*.60,.49,1.28),Vector3(.075,.12,.62),POST,"cedar")
		_solid(art,body,Vector3(x,.44,2.57),Vector3(.79,.78,.76),BARK if kind==0 else Color("657b72"),"cedar" if kind==0 else "metal")
		var station:=Station.new()
		station.name="Хӯрок" if kind==0 else "Об"
		station.position=Vector3(x,.80,.91)
		add_child(station)
		station.setup(self,kind)
		stations.append(station)
		var fill:=Model.new()
		fill.box(Vector3(x,.466,1.28),Vector3(1.09,.035,.50),HAY if kind==0 else WATER)
		_floors.append(fill.finish(self,"Пуршавии нова %d"%kind,70,false))
		Model.sign_text(self,Vector3(x,1.35,1.31),"Хӯрок" if kind==0 else "Об",.18,Color("f2e2c0"),PI)
	art.finish(self,"Саройи хурди Боғистон",130)
	gate=Gate.new();gate.name="Дарвозаи сарой"
	gate.position=Vector3(0,0,-3.18)
	add_child(gate)
	gate.setup(GATE_WIDTH,1.0,BARK)
	Model.sign_text(self,Vector3(0,2.17,-3.42),"Саройи Азиз ва Мадина",.20,Color("e7d8b4"),PI)
	_show_stock()
	return true

func _solid(art:RefCounted,body:StaticBody3D,at:Vector3,dimensions:Vector3,tone:Color,kind:String,rotation:=Basis.IDENTITY)->void:
	art.box(at,dimensions,tone,kind,rotation)
	Model.collider(body,at,dimensions,rotation)

func _rail(art:RefCounted,body:StaticBody3D,a:Vector3,b:Vector3)->void:
	var along:=(b-a).normalized()
	var width:=a.distance_to(b)
	var axis:=Basis(Vector3.UP,atan2(-along.z,along.x))
	for y in [.27,.67,1.03]:
		art.beam(a+Vector3.UP*y,b+Vector3.UP*y,.10,.085,BARK,"cedar")
	var n:=ceili(width/1.04)
	for i in n+1:
		var p:=a.lerp(b,float(i)/n)
		art.box(p+Vector3.UP*.54,Vector3(.13,1.12,.14),POST,"cedar")
	Model.collider(body,(a+b)*.5+Vector3.UP*.552,Vector3(width,1.13,.15),axis)

func _authorized(actor:CharacterBody3D)->bool:
	return _built and is_instance_valid(actor) and _viewer!=null and _viewer.get_ref()==actor and _is_authority.is_valid() and bool(_is_authority.call())

func _cap(kind:int)->int:
	return FEED_BIN if kind==0 else WATER_BIN

func station_action(kind:int,actor:CharacterBody3D)->StringName:
	if not _authorized(actor) or kind<0 or kind>=stations.size() or not actor.is_on_floor():return &""
	var reach:=actor.global_position+Vector3.UP*1.12
	if reach.distance_squared_to(stations[kind].global_position)>2.18*2.18:return &""
	return LABELS[kind] if _stores[kind]>0 and _troughs[kind]<_cap(kind) else &""

func transfer(kind:int,actor:CharacterBody3D,action:StringName)->bool:
	if action==&"" or action!=station_action(kind,actor):return false
	_stores[kind]-=1
	_troughs[kind]+=1
	_show_stock()
	return true

func _show_stock()->void:
	for kind in _floors.size():
		_floors[kind].visible=_troughs[kind]>0
		_floors[kind].position.y=.019*float(_troughs[kind])

func capture_state()->Dictionary:
	return {"version":1,"site":SITE_ID,"home":HOME_ID,"household":HOUSEHOLD_ID,"pen":PEN_ID,
		"feed_stock":_stores[0],"water_stock":_stores[1],"feed_trough":_troughs[0],"water_trough":_troughs[1]}

func read_pilot_state(value:Dictionary)->bool:
	# Serialization contract for a future owner-reviewed adapter, not writing
	# or reading the actual world's user save. Validate everything atomically.
	if not _built or not _is_authority.is_valid() or not bool(_is_authority.call()):return false
	var baseline:=capture_state()
	if value.size()!=baseline.size():return false
	for key in ["version","site","home","household","pen"]:
		if not value.has(key) or typeof(value[key])!=typeof(baseline[key]) or value[key]!=baseline[key]:return false
	for key in ["feed_stock","water_stock","feed_trough","water_trough"]:
		if not value.get(key) is int or value[key]<0:return false
	if value.feed_stock>FEED_STOCK or value.water_stock>WATER_STOCK or value.feed_trough>FEED_BIN or value.water_trough>WATER_BIN:return false
	if value.feed_stock+value.feed_trough!=FEED_STOCK or value.water_stock+value.water_trough!=WATER_STOCK:return false
	_stores.assign([value.feed_stock,value.water_stock])
	_troughs.assign([value.feed_trough,value.water_trough])
	_show_stock()
	return true
