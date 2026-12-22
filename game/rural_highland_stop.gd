extends RefCounted
## Original low stone-and-timber livestock resting shelter. The open
## approach faces the gravel footway; the trough is a solid empty prop.
const Model=preload("res://game/model.gd")

static func build(art:Model,node:Node3D,body:StaticBody3D) -> void:
	var stone:=Color("948470")
	var timber:=Color("7b6148")
	var boards:=Color("9b805f")
	# Palette and small offsets read as hand-laid local stone without per-rock
	# physics or a new texture. Three simple aggregate shapes support the walls.
	for course in 3:
		for column in 9:
			var shift:=.12 if course%2==1 and column>0 and column<8 else 0.0
			var at:=Vector3(-2.72+column*.68+shift,.14+course*.267,2.38)
			var tint:=stone.lerp(Color("c0ad91"),float((column*3+course*5)%7)*.055)
			art.box(at,Vector3(.66,.262,.51),tint)
		for side in [-1.0,1.0]:
			for block in 4:
				var at:=Vector3(side*2.68,.14+course*.267,-.41+block*.70)
				var tint:=stone.darkened(float((block+course)%5)*.047)
				art.box(at,Vector3(.52,.262,.68),tint)
	Model.collider(body,Vector3(0,.40,2.38),Vector3(6.1,.81,.51))
	for side in [-1.0,1.0]:
		Model.collider(body,Vector3(side*2.68,.40,.65),Vector3(.52,.81,2.8))
		for z in [-2.1,2.1]:
			var foot:=Vector3(side*2.65,.14,z)
			art.soft_box(foot,Vector3(.44,.28,.46),.032,stone.darkened(.10))
			Model.collider(body,foot,Vector3(.44,.28,.46))
			var post:=Vector3(side*2.65,1.35,z)
			art.box(post,Vector3(.21,2.7,.21),timber,"cedar")
			Model.collider(body,post,Vector3(.21,2.7,.21))
	# Sheep-path side stays open. Rafters and underside are visible from either
	# side, with the single sloped roof slab represented by a rotated box.
	var roof_angle:=atan2(.5,5.4)
	var roof_basis:=Basis(Vector3.RIGHT,roof_angle)
	var roof_size:=Vector3(6.24,.15,5.43)
	var top:=Vector3(0,2.97,0)
	art.box(top,roof_size,Color("756c61"),"slate",roof_basis)
	Model.collider(body,top,roof_size,roof_basis)
	for x in [-2.69,0.0,2.69]:
		art.box(Vector3(x,2.82,0),Vector3(.16,.16,5.36),boards,"cedar",roof_basis)
	# Two resting slots use the real sit/stand context, at the normal feet origin.
	var bench:=Vector3(0,0,1.48)
	for x in [-.96,.96]:
		art.box(bench+Vector3(x,.20,0),Vector3(.37,.40,.65),stone)
	art.soft_box(bench+Vector3(0,.46,0),Vector3(2.65,.12,.71),.037,boards,"cedar")
	Model.collider(body,bench+Vector3(0,.25,0),Vector3(2.65,.50,.71))
	for x in [-.63,.63]:
		var seat:=Node3D.new()
		seat.name="RestSeatLeft" if x<0.0 else "RestSeatRight"
		seat.position=bench+Vector3(x,.02,-.76)
		seat.set_meta("facing",0.0)
		seat.add_to_group("orom_seat")
		node.add_child(seat)
	# Empty fodder trough and a marked path-side upright sit off the journey.
	var trough:=Vector3(-4.36,.30,.44)
	art.box(trough,Vector3(2.16,.16,.73),timber,"cedar")
	for side in [-1.0,1.0]:
		art.box(trough+Vector3(0,.24,side*.32),Vector3(2.16,.40,.10),boards,"cedar")
		art.box(trough+Vector3(side*1.04,.24,0),Vector3(.10,.40,.73),boards,"cedar")
		art.box(trough+Vector3(side*.77,-.16,0),Vector3(.25,.29,.59),stone)
	Model.collider(body,trough+Vector3(0,.15,0),Vector3(2.16,.81,.73))
	var pole:=Vector3(3.69,.94,-3.45)
	art.box(pole,Vector3(.16,1.88,.17),timber,"cedar")
	Model.collider(body,pole,Vector3(.16,1.88,.17))
	art.box(pole+Vector3(0,.71,0),Vector3(1.87,.38,.09),boards,"cedar")
	Model.sign_text(node,pole+Vector3(0,.71,-.054),"ПАНОҲИ ЧӮПОН",.17,Color("3c2d1f"))
