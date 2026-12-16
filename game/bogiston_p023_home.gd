extends Node3D
## One original Bogiston dwelling, pending its real-roster link.
## No resident, inventory, animal, save or terrain changes are made here.
const Rural=preload("res://game/rural_layout.gd")
const Model=preload("res://game/model.gd")
const PLOTS := [
	{"id":"bog_infill_03","site":"bogiston","household":"household_p023","center":Vector2(-280,843.9),"level":34.0,"entry_side":2.45,"name":"Хонаи Заррина"}
]
const PAD:=Rect2(-285.5,839.95,14.25,8.05)
const REAR_YARD:=Rect2(-297.5,838.9,7.0,8.2)
const YARD_FOOTWAY:=Rect2(-294.5,837.9,24.85,1.35)
const YARD_LINK:=Rect2(-270.25,837.9,1.20,8.6)
const FLOOR:=.076
const FRONT:=-3.82
const BACK:=4.04
const HALF:=3.63
const LID:=2.60
const PORCH:=-7.48
var home:Node3D
var refused:=""
var bed_centers:Array[Vector3]=[]
var _terrain:Node3D
var _clock:=0.0

func configure(terrain:Node3D)->void:
	name="BogistonThirdHomestead"
	_terrain=terrain

static func house_frame()->Transform3D:
	var row:Dictionary=PLOTS[0]
	return Transform3D(Basis(Vector3.UP,-PI/2.0),Vector3(row.center.x,row.level,row.center.y))

static func dry_terrace(box:Rect2)->bool:
	for row in 7:
		for column in 7:
			var pt:=box.position+box.size*Vector2(float(column)/6.0,float(row)/6.0)
			var road:=Rural.road_sample(pt.x,pt.y)
			var h:=Rural.height(pt.x,pt.y)
			if not Rural.contains_position(Vector3(pt.x,h,pt.y)) or absf(h-34.0)>.040 or road.x<road.z+1.2 \
					or is_finite(Rural.water_height(pt.x,pt.y)):
				return false
	return true

func _process(delta:float)->void:
	_clock+=delta
	if _clock<.30:return
	_clock=0.0
	if not is_instance_valid(_terrain) or not _terrain.is_area_ready(house_frame().origin,20.0):return
	set_process(false)
	for area:Rect2 in [PAD,REAR_YARD,YARD_FOOTWAY,YARD_LINK]:
		if not dry_terrace(area):
			refused="unverified_native_terrace"
			return
	_build()

func under_roof(at:Vector3)->bool:
	if not is_instance_valid(home):return false
	return AABB(Vector3(-3.68,.02,-6.90),Vector3(7.36,2.65,10.93)).has_point(home.to_local(at))

func _solid(art:RefCounted,body:StaticBody3D,at:Vector3,sz:Vector3,color:Color,material:="matte",basis:=Basis.IDENTITY)->void:
	art.box(at,sz,color,material,basis)
	Model.collider(body,at,sz,basis)

func _wall(art:RefCounted,body:StaticBody3D,left:float,right:float,bottom:float,top:float,z:float,color:Color)->void:
	_solid(art,body,Vector3((left+right)*.5,(bottom+top)*.5,z),Vector3(right-left,top-bottom,.21),color,"plaster")

func _build()->void:
	var row:Dictionary=PLOTS[0]
	var door:float=row.entry_side
	home=Node3D.new()
	home.name=row.id
	add_child(home)
	home.global_transform=house_frame()
	home.set_meta("household",row.household)
	home.set_meta("home_id",row.id)
	var body:=StaticBody3D.new()
	body.collision_layer=1
	home.add_child(body)
	var shell:=Model.new()
	var details:=Model.new()
	var limestone:=Color("b8a891")
	var whitewash:=Color("d8c6aa")
	var clay:=Color("b38b62")
	var walnut:=Color("523d2d")
	var sage:=Color("4c675d")
	var cream:=Color("eee0c8")
	_solid(shell,body,Vector3(0,FLOOR-.12,(PORCH+BACK)*.5),Vector3(7.57,.24,BACK-PORCH+.045),limestone,"stone")
	var ramp_angle:=-atan(FLOOR/1.20)
	var ramp_basis:=Basis(Vector3.RIGHT,ramp_angle)
	_solid(shell,body,Vector3(door,FLOOR*.5-.075*cos(ramp_angle),PORCH-.60),Vector3(2.15,.15,1.202),
		limestone,"stone",ramp_basis)
	shell.box(Vector3(0,FLOOR+.008,.09),Vector3(7.06,.016,7.56),Color("c2ae91"),"deck")
	for x:float in [-HALF,HALF]:
		_solid(shell,body,Vector3(x,(LID+FLOOR)*.5,(FRONT+BACK)*.5),Vector3(.21,LID-FLOOR,BACK-FRONT),whitewash,"plaster")
		shell.box(Vector3(x+signf(x)*.115,.31,(FRONT+BACK)*.5),Vector3(.06,.45,BACK-FRONT+.02),limestone,"stone")
	_wall(shell,body,-HALF,HALF,FLOOR,LID,BACK,whitewash)
	# Split front into a real unobstructed 1.76 m doorway and a glazed
	# timber opening; the upper lintel is not a full hidden wall.
	_wall(shell,body,-HALF,-2.46,FLOOR,LID,FRONT,whitewash)
	_wall(shell,body,-.86,door-.88,FLOOR,LID,FRONT,whitewash)
	_wall(shell,body,door+.88,HALF,FLOOR,LID,FRONT,whitewash)
	_wall(shell,body,-2.46,-.86,FLOOR,1.13,FRONT,whitewash)
	_wall(shell,body,-2.46,-.86,2.03,LID,FRONT,whitewash)
	_wall(shell,body,door-.88,door+.88,2.13,LID,FRONT,whitewash)
	_solid(shell,body,Vector3(-1.66,1.58,FRONT),Vector3(1.60,.90,.085),Color(.38,.61,.58,.50),"glass")
	for x:float in [-2.46,-1.66,-.86]:
		shell.box(Vector3(x,1.58,FRONT-.145),Vector3(.074,1.014,.15),walnut,"cedar")
	for h:float in [1.11,1.58,2.06]:
		shell.box(Vector3(-1.66,h,FRONT-.137),Vector3(1.78,.076,.19),walnut,"cedar")
	_solid(shell,body,Vector3(0,LID+.034,.10),Vector3(7.09,.14,7.97),cream,"cedar")
	# Two pitched visible roof surfaces shelter a tiled original skin;
	# the flat underside is the only support/collision lid.
	for side:float in [-1.0,1.0]:
		var lean:=Basis(Vector3.BACK,-side*.245)
		shell.box(Vector3(side*1.965,3.105,.08),Vector3(4.00,.18,8.56),Color("795e55"),"slate",lean)
		shell.box(Vector3(side*1.955,3.042,FRONT-.36),Vector3(4.02,.18,.20),walnut,"cedar",lean)
	shell.triangle(Vector3(-3.60,2.62,FRONT),Vector3(3.60,2.62,FRONT),Vector3(0,3.545,FRONT),clay,"plaster")
	shell.triangle(Vector3(3.60,2.62,BACK),Vector3(-3.60,2.62,BACK),Vector3(0,3.545,BACK),clay,"plaster")
	# A short, open ayvan, and a stone apron that ends before the old
	# spine. Through route stays away from the posts and existing bays.
	_solid(shell,body,Vector3(0,2.67,-5.33),Vector3(7.57,.17,3.15),walnut,"cedar")
	for x:float in [-3.49,3.49]:
		_solid(shell,body,Vector3(x,1.35,-6.63),Vector3(.23,2.63,.24),walnut,"cedar")
		shell.beam(Vector3(x,2.05,-6.63),Vector3(x-signf(x)*.48,2.58,-6.63),.10,.11,clay,"cedar")
	for n in 13:
		var x:=-3.25+float(n)*.54
		shell.box(Vector3(x,2.68,-6.93),Vector3(.155,.097,.025),sage,"matte",Basis(Vector3.BACK,PI/4.0))
	for x:float in [-.58,.58]:
		shell.box(Vector3(door+x,.013,-8.56),Vector3(.49,.022,.37),limestone,"stone")
	# Real privacy divider between grandma's nook and the two smaller
	# sleeping places; floor remains a continuous clear common hall.
	_solid(shell,body,Vector3(0,1.24,2.69),Vector3(.15,2.33,2.62),whitewash,"plaster")
	for x:float in [-2.64,-1.09,2.20]:
		_bed(details,body,Vector3(x,FLOOR,2.96),sage if x>0 else clay,walnut,cream)
	_bench(details,body,Vector3(2.06,FLOOR,.77),walnut,sage,cream)
	details.box(Vector3(-2.02,FLOOR+.010,-1.48),Vector3(2.38,.012,1.20),sage)
	for x:float in [-2.74,-2.02,-1.30]:
		details.box(Vector3(x,FLOOR+.020,-1.48),Vector3(.28,.008,.28),cream,"matte",Basis(Vector3.BACK,PI*.25))
	_solid(details,body,Vector3(-2.67,.38,-.68),Vector3(1.35,.62,.44),walnut,"cedar")
	for x:float in [-3.02,-2.55,-2.32]:
		details.rod(Vector3(x,.71,-.67),Vector3(x,.845,-.67),.09,clay,"matte",9,.053)
	Model.sign_text(home,Vector3(door,2.345,FRONT-.13),str(row.name),.198,cream)
	shell.finish(home,"P023HouseShell",154.0)
	details.finish(home,"P023DomesticDetails",34.0)

func _bed(art:RefCounted,body:StaticBody3D,at:Vector3,color:Color,wood:Color,linen:Color)->void:
	bed_centers.append(at)
	_solid(art,body,at+Vector3.UP*.21,Vector3(1.26,.42,1.64),wood,"cedar")
	art.soft_box(at+Vector3.UP*.49,Vector3(1.24,.14,1.59),.044,linen)
	art.box(at+Vector3(0,.565,-.25),Vector3(1.19,.02,1.01),color)
	art.soft_box(at+Vector3(0,.57,.51),Vector3(.83,.11,.33),.043,linen)

func _bench(art:RefCounted,body:StaticBody3D,at:Vector3,wood:Color,cloth:Color,trim:Color)->void:
	_solid(art,body,at+Vector3.UP*.36,Vector3(1.72,.12,.52),wood,"cedar")
	_solid(art,body,at+Vector3(0,.64,.21),Vector3(1.73,.49,.12),wood,"cedar")
	for x:float in [-.67,.67]:
		art.box(at+Vector3(x,.17,0),Vector3(.13,.34,.43),wood,"cedar")
	art.box(at+Vector3(0,.435,-.01),Vector3(1.61,.044,.46),cloth,"deck")
	for x:float in [-.52,.52]:
		art.box(at+Vector3(x,.463,-.02),Vector3(.18,.016,.22),trim)
	var seat:=Node3D.new()
	seat.name="bog_p023_living_seat"
	seat.position=at+Vector3(0,.023,-.72)
	seat.set_meta("facing",home.global_rotation.y)
	seat.add_to_group("orom_seat")
	home.add_child(seat)
