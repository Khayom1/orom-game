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

# The native poplar/willow/fruit lower bark is a tapered seven-sided
# trunk from the authored base to the first fork. Keep only its conservative
# lower segment solid. Caps stop well before every fork/branchlet; radii
# are smaller than the narrowest inscribed bark radius at the upper cap.
const TREE_BASE := Vector3(.07,-.02,.08)
const TREE_FORK_Y := [3.232,2.176,1.44]
const TREE_CORE_TOP := [2.05,1.70,1.20]
const TREE_CORE_RADIUS := [.125,.205,.15]
const WEST_CORE_TOP := [1.55,1.25]
const WEST_CORE_RADIUS := [.15,.18]

func record_tree(pose:Transform3D,kind:int,radius_limit:float=INF)->void:
	if kind<0 or kind>=TREE_CORE_TOP.size():return
	var fork:=Vector3(.11,TREE_FORK_Y[kind],-.05)
	var top:float=TREE_CORE_TOP[kind]
	# The actual art trunk starts at y=0, and the extra 2cm root is below
	# ground only. Match its tapered centreline above ground, not a branch.
	var axis:=Vector3(.07,0.,.08).lerp(fork,top/fork.y)
	_record(pose,TREE_BASE,axis,minf(TREE_CORE_RADIUS[kind],radius_limit),true)

func record_west_tree(pose:Transform3D,kind:int)->void:
	if kind<0 or kind>=WEST_CORE_TOP.size():return
	var bottom:=Vector3(0.,-.19,0.)
	var fork:=Vector3(.11,2.16,.13)
	var top:float=WEST_CORE_TOP[kind]
	_record(pose,bottom,bottom.lerp(fork,(top-bottom.y)/(fork.y-bottom.y)),WEST_CORE_RADIUS[kind],true)

# Utility poles and non-tree timber retain their existing full collision.
func record(pose:Transform3D, bottom:Vector3, top:Vector3, core_radius:float)->void:
	_record(pose,bottom,top,core_radius,false)

func _record(pose:Transform3D,bottom:Vector3,top:Vector3,core_radius:float,lower_tree:bool)->void:
	var a:=pose*bottom
	var b:=pose*top
	var center:=(a+b)*.5
	var cell:=_cell(center)
	if not cells.has(cell):cells[cell]=[]
	# Quantize the primitive, NOT its world transform. Cylinder stays inside bark.
	var scale_x:=pose.basis.x.length()
	var radial_scale:=minf(scale_x,pose.basis.z.length()) if lower_tree else scale_x
	var length_tenths:=a.distance_to(b)*10.
	# Never round a tree cylinder past the audited lower-trunk cap.
	var key:=Vector2i(maxi(1,floori(core_radius*radial_scale*100.)),maxi(1,floori(length_tenths) if lower_tree else roundi(length_tenths)))
	var rotation:=Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	cells[cell].append([Transform3D(rotation,center),key])
	stem_count+=1

func setup(world:Node3D,include_solo_utilities:=true)->void:
	var groups:=["OrchardsCourtyardsAndTreeLines","WesternOrchardAndWindbreak","NeighborhoodShadeAndPlanting"]
	# Both peers get identical real tree stems, without importing unrelated
	# Solo-only utility/pole gameplay changes into a cooperative room.
	if include_solo_utilities:groups.insert(1,"UtilitiesVineyardsAndFarmLife")
	for group_name in groups:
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
