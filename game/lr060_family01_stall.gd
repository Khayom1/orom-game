extends Node3D
## Exact dry family-01 stall/yard prototype, empty and unowned in the game.
## No installation, file IO, active animals, population, timer or auto-refill.
const Model=preload("res://game/model.gd")
const Gate=preload("res://game/lr060_stall_gate.gd")
const Station=preload("res://game/livestock_shelter_station.gd")
const SITE:="bogiston"
const FAMILY:="bog_family_01"
const HOME:="bog_home_01"
const CARETAKER:="bog_mavluda"
const PLAN_GROUP:="lr060_bog_family_01_cattle"
const PLAN_SHELTER:="lr060_bog_family_01_cattle_shelter"
const PLANNED_ONLY:=["lr060_bog_family_01_cattle_01","lr060_bog_family_01_cattle_02"]
const ORIGIN:=Vector3(-291,34,753.2)
const STALL_SIZE:=Vector2(4,3)
const YARD_SIZE:=Vector2(8,6)
const PASSAGE:=1.8
const BIN:=[3,2,4,4]
const SUPPLY:=[8,5,6,6]
const ACTIONS:=[&"stall_adult_feed",&"stall_calf_feed",&"stall_water",&"yard_water"]
const TITLES:=["Хӯроки модагов","Хӯроки гӯсола","Оби сарой","Оби ҳавлӣ"]
const POS:=[Vector3(-1.43,.04,.93),Vector3(1.42,.04,1.55),Vector3(-1.41,.04,2.17),Vector3(2.66,0,5.53)]
const PLASTER:=Color("bcaa8e")
const DARK:=Color("70563c")
const WOOD:=Color("9a7652")
const STONE:=Color("928a79")
const HAY:=Color("b69a53")
const WATER:=Color("3e8498")
var gates:Array[Node3D]=[]
var stations:Array[Node3D]=[]
var _fills:Array[MeshInstance3D]=[]
var _bins:=[0,0,0,0]
var _supply:=SUPPLY.duplicate()
var _viewer:WeakRef
var _authority:Callable
var _built:=false

func configure_fixture(parcel:Dictionary,observer:CharacterBody3D,has_authority:Callable)->bool:
	if _built or not is_inside_tree() or not is_instance_valid(observer) or not has_authority.is_valid(): return false
	if parcel.get("site")!=SITE or parcel.get("id")!=HOME or parcel.get("household")!=FAMILY:return false
	_viewer=weakref(observer)
	_authority=has_authority
	_built=true
	global_position=ORIGIN
	_assemble()
	return true

func _local_actor(actor:CharacterBody3D)->bool:
	return _built and is_instance_valid(actor) and _viewer!=null and _viewer.get_ref()==actor and _authority.is_valid() and bool(_authority.call())

func _assemble()->void:
	var art:=Model.new()
	var phys:=StaticBody3D.new()
	phys.name="Original cattle envelope collision"
	phys.collision_layer=1;phys.collision_mask=0
	add_child(phys)
	# Net dims between inner faces. Roof/corner thicknesses stay within the
	# .15 m margins already inspected by the exact footprint fixture.
	_solid(art,phys,Vector3(0,0,1.50),Vector3(4.04,.085,3.02),STONE,"stone")
	for sign_x in [-1,1]:
		var x:=float(sign_x)
		_solid(art,phys,Vector3(x*2.059,1.03,1.50),Vector3(.118,2.06,3.17),PLASTER,"plaster")
		for z in [-.061,3.061]:
			_solid(art,phys,Vector3(x*1.462,1.03,z),Vector3(1.124,2.06,.122),PLASTER,"plaster")
			art.box(Vector3(x*.966,1.18,z),Vector3(.12,2.34,.135),DARK,"cedar")
		for z in [.26,1.5,2.74]:
			art.beam(Vector3(x*2.04,2.12,z),Vector3(0,2.49,z),.10,.10,DARK,"cedar")
	# Closed roof surface and ventilated gable gap, no fake interior lights.
	for side in [-1,1]:
		var x:=float(side)
		var pitch:=Basis(Vector3.BACK,-x*.16)
		_solid(art,phys,Vector3(x*1.072,2.49,1.50),Vector3(2.14,.12,3.23),Color("776756"),"slate",pitch)
		for v in range(8):
			var z:float=.02+float(v)*.42
			art.beam(Vector3(x*.06,2.708,z),Vector3(x*2.10,2.384,z),.038,.041,DARK,"cedar")
	for side in [-1,1]:
		var x:=float(side)
		_rail(art,phys,Vector3(x*4.062,0,3.063),Vector3(x*4.062,0,9.063))
		_rail(art,phys,Vector3(x*2.12,0,3.063),Vector3(x*4.062,0,3.063))
	_rail(art,phys,Vector3(-4.062,0,9.063),Vector3(4.062,0,9.063))
	for idx in POS.size():
		var p:Vector3=POS[idx]
		var width:=.68
		var depth:=.66 if idx<3 else .86
		var c:=STONE if idx>=2 else WOOD
		_solid(art,phys,p+Vector3.UP*.21,Vector3(width,.42,depth),c,"stone" if idx>=2 else "cedar")
		for side in [-1,1]:
			art.box(p+Vector3(float(side)*.31,.48,0),Vector3(.073,.19,depth),DARK,"cedar")
			art.box(p+Vector3(0,.48,float(side)*(depth*.5-.026)),Vector3(width,.19,.06),DARK,"cedar")
		var fill:=Model.new()
		fill.box(p+Vector3.UP*.455,Vector3(.58,.035,depth-.13),HAY if idx<2 else WATER)
		_fills.append(fill.finish(self,"Нова %d"%idx,78,false))
		var st:=Station.new()
		st.name=TITLES[idx]
		st.position=p+Vector3(0,.82,-depth*.5-.045)
		add_child(st);st.setup(self,idx);stations.append(st)
		Model.sign_text(self,st.position+Vector3(0,.24,.16),TITLES[idx],.115,Color("fae9d0"),PI)
	art.finish(self,"Сарой ва ҳавлӣ · Хонаи Рустам ва Мавлуда",120)
	for z in [0.0,3.0]:
		var p:=Gate.new()
		p.position=Vector3(0,.045,float(z))
		add_child(p)
		p.configure(_local_actor)
		gates.append(p)
	_show_amounts()

func _solid(art:RefCounted,body:StaticBody3D,at:Vector3,size:Vector3,tone:Color,kind:String,basis:=Basis.IDENTITY)->void:
	art.box(at,size,tone,kind,basis)
	Model.collider(body,at,size,basis)

func _rail(art:RefCounted,body:StaticBody3D,a:Vector3,b:Vector3)->void:
	var toward:=(b-a).normalized()
	var length:=a.distance_to(b)
	for y in [.27,.70,1.13,1.52]:
		art.beam(a+Vector3.UP*y,b+Vector3.UP*y,.10,.093,WOOD,"cedar")
	var n:=ceili(length/1.08)
	for i in n+1:
		var p:=a.lerp(b,float(i)/n)
		art.box(p+Vector3.UP*.76,Vector3(.124,1.58,.124),DARK,"cedar")
	Model.collider(body,(a+b)*.5+Vector3.UP*.774,Vector3(length,1.58,.124),
		Basis(Vector3.UP,atan2(-toward.z,toward.x)))

func station_action(kind:int,actor:CharacterBody3D)->StringName:
	if not _local_actor(actor) or not actor.is_on_floor() or kind<0 or kind>=stations.size():return &""
	var hand:=actor.global_position+Vector3.UP*1.12
	if hand.distance_squared_to(stations[kind].global_position)>2.18*2.18:return &""
	return ACTIONS[kind] if _supply[kind]>0 and _bins[kind]<BIN[kind] else &""

func transfer(kind:int,actor:CharacterBody3D,action:StringName)->bool:
	if action==&"" or station_action(kind,actor)!=action:return false
	_supply[kind]-=1;_bins[kind]+=1
	_show_amounts()
	return true

func _show_amounts()->void:
	for i in _fills.size():
		_fills[i].visible=_bins[i]>0
		_fills[i].position.y=.021*float(_bins[i])

func fixture_amounts()->Dictionary:
	## Returned copies, not an externally writable balance or a save record.
	return {"planned_only":PLANNED_ONLY.duplicate(),"active_animals":[],"active_owner":false,
		"stock":_supply.duplicate(),"troughs":_bins.duplicate()}
