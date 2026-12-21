extends Node3D
## Original p023 OROM geometry seed, recovered by exact blob
## 39d5387244ea1eea582305d71ae207cd79af45bb at 2633f814.
## Placement, signatures and legacy household activation are deliberately absent.
const Model=preload("res://game/model.gd")
const FLOOR:=.076
const FRONT:=-3.82
const BACK:=4.04
const HALF:=3.63
const LID:=2.60
const PORCH:=-7.48
var home:Node3D
var bed_centers:Array[Vector3]=[]

func _ready()->void:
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
	var door:=2.45
	home=Node3D.new()
	home.name="RecoveredP023Geometry"
	add_child(home)
	home.set_meta("household","household_p023")
	home.set_meta("home_id","H23")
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
		if x>0.:
			# A high lateral corridor window is part of the registered H23 layout.
			# Keep the old wall envelope and real single-plane glazing collision.
			_side_wall(shell,body,x,FRONT,-.66,FLOOR,LID,whitewash)
			_side_wall(shell,body,x,.42,BACK,FLOOR,LID,whitewash)
			_side_wall(shell,body,x,-.66,.42,FLOOR,1.78,whitewash)
			_side_wall(shell,body,x,-.66,.42,2.30,LID,whitewash)
			_solid(shell,body,Vector3(x,2.04,-.12),Vector3(.085,.52,1.08),Color(.38,.61,.58,.50),"glass")
			for z:float in [-.66,-.12,.42]:
				shell.box(Vector3(x+.12,2.04,z),Vector3(.14,.63,.071),walnut,"cedar")
			for y:float in [1.76,2.32]:
				shell.box(Vector3(x+.12,y,-.12),Vector3(.14,.075,1.23),walnut,"cedar")
		else:
			_side_wall(shell,body,x,FRONT,BACK,FLOOR,LID,whitewash)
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
	# Recover the original exterior and slope-free floor; use only the
	# documented H23 revision for actual enclosed separate private rooms.
	_private_rooms(shell,details,body,whitewash,walnut,sage,clay,cream)
	_bench(details,body,Vector3(1.05,FLOOR,-2.37),walnut,sage,cream)
	details.box(Vector3(-1.15,FLOOR+.010,-.91),Vector3(1.33,.012,1.05),sage)
	for x:float in [-1.53,-1.15,-.77]:
		details.box(Vector3(x,FLOOR+.020,-.91),Vector3(.28,.008,.28),cream,"matte",Basis(Vector3.BACK,PI*.25))
	_solid(details,body,Vector3(-3.24,.49,-.19),Vector3(.50,.82,1.54),walnut,"cedar")
	for z:float in [-.69,-.35,.08]:
		details.rod(Vector3(-3.24,.90,z),Vector3(-3.24,1.035,z),.09,clay,"matte",9,.053)
	Model.sign_text(home,Vector3(door,2.345,FRONT-.13),"147",.198,cream)
	shell.finish(home,"P023HouseShell",154.0)
	details.finish(home,"P023DomesticDetails",38.0)
	_add_markers()

func _bed(art:RefCounted,body:StaticBody3D,at:Vector3,color:Color,wood:Color,linen:Color)->void:
	bed_centers.append(at)
	_solid(art,body,at+Vector3.UP*.21,Vector3(1.26,.42,1.64),wood,"cedar")
	art.soft_box(at+Vector3.UP*.49,Vector3(1.24,.14,1.59),.044,linen)
	art.box(at+Vector3(0,.565,-.25),Vector3(1.19,.02,1.01),color)
	art.soft_box(at+Vector3(0,.57,.51),Vector3(.83,.11,.33),.043,linen)

func _bench(art:RefCounted,body:StaticBody3D,at:Vector3,wood:Color,cloth:Color,trim:Color)->void:
	_solid(art,body,at+Vector3.UP*.36,Vector3(1.72,.12,.52),wood,"cedar")
	_solid(art,body,at+Vector3(0,.64,-.21),Vector3(1.73,.49,.12),wood,"cedar")
	for x:float in [-.67,.67]:
		art.box(at+Vector3(x,.17,0),Vector3(.13,.34,.43),wood,"cedar")
	art.box(at+Vector3(0,.435,-.01),Vector3(1.61,.044,.46),cloth,"deck")
	for x:float in [-.52,.52]:
		art.box(at+Vector3(x,.463,-.02),Vector3(.18,.016,.22),trim)
	var seat:=Node3D.new()
	seat.name="bog_p023_living_seat"
	seat.position=at+Vector3(0,.023,.73)
	seat.set_meta("facing",home.global_rotation.y+PI)
	seat.add_to_group("orom_seat")
	home.add_child(seat)

func _private_rooms(shell:RefCounted,details:RefCounted,body:StaticBody3D,lime:Color,wood:Color,sage:Color,clay:Color,linen:Color)->void:
	const DOORS:=[Vector2(-2.22,-1.22),Vector2(.06,1.02),Vector2(2.51,3.50)]
	# Each doorway is a real gap extending from the shared corridor, not
	# a marker inside a divider or a passage through somebody else's room.
	for x:Vector4 in [Vector4(-3.525,-2.22,.78,.90),Vector4(-1.22,.06,.78,.90),Vector4(1.02,2.51,.78,.90),Vector4(3.50,3.525,.78,.90),Vector4(-1.18,-1.06,.90,3.935),Vector4(1.08,1.20,.90,3.935),Vector4(-3.525,-1.41,-1.24,-1.12),Vector4(-1.47,-1.35,-3.715,-2.91),Vector4(-1.47,-1.35,-1.83,-1.12)]:
		_partition(shell,body,x,lime)
	for span:Vector2 in DOORS:
		# Timber jambs lie outside the verified clear passable aperture.
		var top:=Vector3((span.x+span.y)*.5,2.24,.835)
		_solid(shell,body,top,Vector3(span.y-span.x+.14,.18,.14),wood,"cedar")
		for x:float in [span.x-.028,span.y+.028]:
			shell.box(Vector3(x,1.11,.825),Vector3(.046,2.08,.148),wood,"cedar")
	for x:float in [-2.89,-.38,1.87]:
		_bed(details,body,Vector3(x,FLOOR,3.05),sage if x<0.0 else clay,wood,linen)
	_study_desk(details,body,Vector4(-1.05,.05,1.28,1.81),.73,wood,Color("#5c798b"))
	_study_desk(details,body,Vector4(1.36,2.26,1.26,1.75),.55,wood,Color("#987451"))
	_solid(details,body,Vector3(-3.155,.33,-3.245),Vector3(.57,.51,.55),linen,"plaster")
	_solid(details,body,Vector3(-3.13,.68,-1.82),Vector3(.56,.66,.50),linen,"plaster")
	for span:Vector2 in [Vector2(-2.89,-2.49),Vector2(-.50,-.10),Vector2(1.72,2.12)]:
		# Shallow interior wall details distinguish the bedrooms without new textures.
		details.box(Vector3((span.x+span.y)*.5,1.64,3.923),Vector3(span.y-span.x,.25,.033),Color("#a88f70"),"cedar")

func _side_wall(art:RefCounted,body:StaticBody3D,x:float,a:float,b:float,y:float,t:float,lime:Color)->void:
	_solid(art,body,Vector3(x,(y+t)*.5,(a+b)*.5),Vector3(.21,t-y,b-a),lime,"plaster")

func _partition(art:RefCounted,body:StaticBody3D,b:Vector4,lime:Color)->void:
	_solid(art,body,Vector3((b.x+b.y)*.5,(FLOOR+LID)*.5,(b.z+b.w)*.5),Vector3(b.y-b.x,LID-FLOOR,b.w-b.z),lime,"plaster")

func _study_desk(art:RefCounted,body:StaticBody3D,b:Vector4,y:float,wood:Color,trim:Color)->void:
	var p:=Vector2((b.x+b.y)*.5,(b.z+b.w)*.5)
	_solid(art,body,Vector3(p.x,FLOOR+y-.16,p.y),Vector3(b.y-b.x,.30,b.w-b.z),wood,"cedar")
	for x:float in [b.x+.045,b.y-.045]:
		art.box(Vector3(x,FLOOR+y*.49,p.y),Vector3(.068,y*.95,b.w-b.z-.06),wood,"cedar")
	art.box(Vector3(p.x-.12,FLOOR+y+.017,p.y),Vector3(.231,.024,.148),trim)
	art.box(Vector3(p.x+.11,FLOOR+y+.016,p.y-.02),Vector3(.135,.022,.102),Color("#dbc9a9"))

func _add_markers()->void:
	var anchors:=Node3D.new();anchors.name="Anchors";home.add_child(anchors)
	var marks:Dictionary={
		"Ramp":Vector3(2.45,0,-8.12),"FrontDoor":Vector3(2.45,FLOOR,-3.82),
		"ElderRoom":Vector3(-1.69,FLOOR,2.52),"OlderPupilRoom":Vector3(.67,FLOOR,2.52),
		"YoungerPupilRoom":Vector3(3.02,FLOOR,2.52),"Bath":Vector3(-2.31,FLOOR,-2.39),
		"Kitchen":Vector3(-2.48,FLOOR,-.19),"LivingSeat":Vector3(1.05,FLOOR,-1.65)
	}
	for id:String in marks:
		var point:=Marker3D.new();point.name=id;point.position=marks[id];anchors.add_child(point)
