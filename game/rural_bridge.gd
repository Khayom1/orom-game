extends Node3D
## A real sloped deck over the cut stream bed. Only this small essential bridge
## keeps its few static shapes resident; visual detail still has a distance LOD.
const Rural=preload("res://game/rural_layout.gd")
const Model=preload("res://game/model.gd")
var definition:Dictionary=Rural.BRIDGES[0]

func configure(value:Dictionary) -> void:
	definition=value

func _ready() -> void:
	name="Bridge_"+str(definition.id)
	position=definition.center
	var length:float=definition.length
	var half:=length*.5
	var forward:Vector3=definition.direction.normalized()
	var right:=Vector3.UP.cross(forward).normalized()
	basis=Basis(right,forward.cross(right).normalized(),forward)
	var art:=Model.new()
	var body:=StaticBody3D.new();body.name="BridgeDeckAndRails";body.collision_layer=1;add_child(body)
	art.box(Vector3(0,-.22,0),Vector3(7.6,.44,length),Color("978f7d"),"stone")
	Model.collider(body,Vector3(0,-.22,0),Vector3(7.6,.44,length))
	# Shallow masonry arch fascia and discrete parapet blocks frame the river.
	for side in [-1,1]:
		for i in range(-int(half),int(half)):
			var z:=float(i)+.5
			var arch:=.65+1.35*(1.0-sqrt(maxf(0,1-pow(z/half,2))))
			art.soft_box(Vector3(side*3.69,-arch*.5-.38,z),Vector3(.42,arch,1.01),.035,Color("918b79"),"stone")
			art.soft_box(Vector3(side*3.65,.48,z),Vector3(.40,.96,.95),.045,Color("b2a995"),"stone")
		art.box(Vector3(side*3.65,1.01,0),Vector3(.52,.13,length),Color("c5baa2"),"stone")
		Model.collider(body,Vector3(side*3.65,.49,0),Vector3(.40,1.12,length))
		# End abutments stand on actual terrain; central water remains open.
		for end in [-1,1]:
			art.box(Vector3(side*2.8,-1.4,end*(half-1.1)),Vector3(2.0,2.5,2.2),Color("7f7e70"),"stone")
			Model.collider(body,Vector3(side*2.8,-1.4,end*(half-1.1)),Vector3(2.0,2.5,2.2))
	for z in [-half+.3,half-.3]:art.box(Vector3(0,.004,z),Vector3(6.8,.012,.07),Color("615e50"))
	art.finish(self,"StoneValleyBridge",360)
	Model.sign_text(self,Vector3(4.5,1.8,-half+1),str(definition.label),.27,Color("d9c8a0"))
