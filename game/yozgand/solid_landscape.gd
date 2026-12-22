extends Node3D
## Solo scenery: compact compound colliders around the actor, sourced from
## native art positions. Trees are solid only along their woody lower stem.
## No canopy, foliage cards, wires, distant physics or per-frame scans.
const TILE := 32.
var cells := {}
var active := {}
var sizes := {}
var stem_count := 0
var last_cell := Vector2i(2147483647,2147483647)
var transitions := 0

func _cell(p:Vector3)->Vector2i:
	return Vector2i(floori(p.x/TILE),floori(p.z/TILE))

func record(pose:Transform3D, bottom:Vector3, top:Vector3, core_radius:float)->void:
	var a:=pose*bottom
	var b:=pose*top
	var center:=(a+b)*.5
	var cell:=_cell(center)
	if not cells.has(cell):cells[cell]=[]
	# Quantize the primitive, NOT its world transform. Cylinder stays inside bark.
	var key:=Vector2i(maxi(1,floori(core_radius*pose.basis.x.length()*100.)),maxi(1,roundi(a.distance_to(b)*10.)))
	var rotation:=Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	cells[cell].append([Transform3D(rotation,center),key])
	stem_count+=1

func setup(world:Node3D)->void:
	for group_name in ["OrchardsCourtyardsAndTreeLines","UtilitiesVineyardsAndFarmLife","WesternOrchardAndWindbreak","NeighborhoodShadeAndPlanting"]:
		var group:=world.get_node_or_null(NodePath(group_name))
		if group and group.has_method("collect_wood_contacts"):group.collect_wood_contacts(self)

func update_focus(at:Vector3)->void:
	if not at.is_finite():return
	var k:=_cell(at)
	if k==last_cell:return
	last_cell=k
	transitions+=1
	for old:Vector2i in active.keys():
		var delta:Vector2i=(old-k).abs()
		if maxi(delta.x,delta.y)>1:
			var body:StaticBody3D=active[old]
			remove_child(body)
			body.queue_free()
			active.erase(old)
	for x in range(k.x-1,k.x+2):
		for z in range(k.y-1,k.y+2):
			var tile:=Vector2i(x,z)
			if active.has(tile) or not cells.has(tile):continue
			var body:=StaticBody3D.new()
			body.name="Timber_%s_%s"%[x,z]
			body.collision_layer=1
			body.collision_mask=0
			body.set_meta("impact_material",&"wood")
			var origin:=Vector3(x*TILE,0,z*TILE)
			body.position=origin
			for item:Array in cells[tile]:
				var shape_key:Vector2i=item[1]
				if not sizes.has(shape_key):
					var cylinder:=CylinderShape3D.new()
					cylinder.radius=shape_key.x*.01
					cylinder.height=shape_key.y*.1
					sizes[shape_key]=cylinder
				var frame:Transform3D=item[0]
				frame.origin-=origin
				var owner_id:=body.create_shape_owner(body)
				body.shape_owner_set_transform(owner_id,frame)
				body.shape_owner_add_shape(owner_id,sizes[shape_key])
			add_child(body)
			active[tile]=body
