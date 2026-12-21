extends Node3D
## One fictional OROM address, not a real parcel or an NPC spawning point.
## Existing six lots and their loader do not need to know about this lane.
const SITE:=preload("res://world/dehbaland_p023/site.json")
const HOME:=preload("res://assets/panj_housing/H23/house.tscn")
const ROSTER:=preload("res://game/people/roster.json")
const Model:=preload("res://game/model.gd")
const BUILD_M:=112.0
const LEAVE_M:=138.0
const WAKE_M:=66.0
const SLEEP_M:=82.0
const APRON_HALF_WIDTH:=.69
var active:Node3D
var terrain:Node3D
var apron_material:Material
var last_focus:=Vector2.INF
var canonical_members:=PackedStringArray()
var error:=""
var loads:=0
var drops:=0
var physics_awake:=false
var _shapes:Dictionary={}
var _intent_visible:=false
var _intent_solid:=false

static func pair(p:Array)->Vector2:
	return Vector2(float(p[0]),float(p[1]))

static func heading()->float:
	var gate:=pair(SITE.data.gate_xz)
	var inward:=pair(SITE.data.road_edge_xz).direction_to(gate)
	return atan2(inward.x,inward.y)

static func add_pad(pads:Array)->void:
	# Smaller than the 21×27 game yard; the feather is entirely inside it.
	pads.append({"center":SITE.data.centroid_xz,"size":[16.,21.],"yaw":heading(),"feather":1.35})

func setup(ground:Node3D,surface:Material)->void:
	terrain=ground;apron_material=surface
	set_process(false)
	for p:Dictionary in ROSTER.data:
		if int(p.address)==147 and p.village=="debland":
			canonical_members.append(str(p.id))
	canonical_members.sort()
	if canonical_members!=PackedStringArray(["p023_n01","p023_n02","p023_n03"]):
		error="canonical household differs"

func update_focus(at:Vector3)->void:
	var p:=Vector2(at.x,at.z)
	if not p.is_finite() or not error.is_empty() or last_focus.distance_squared_to(p)<1.:
		return
	last_focus=p
	var d:=p.distance_to(pair(SITE.data.centroid_xz))
	_intent_visible=d<(LEAVE_M if is_instance_valid(active) else BUILD_M)
	_intent_solid=d<(SLEEP_M if physics_awake else WAKE_M)
	set_process(true)

func _process(_dt:float)->void:
	set_process(false)
	if not _intent_visible:
		if is_instance_valid(active):
			_shapes.clear();remove_child(active);active.queue_free();active=null;drops+=1
		physics_awake=false
		return
	if not is_instance_valid(active):
		_mount()
	if is_instance_valid(active) and _intent_solid!=physics_awake:
		physics_awake=_intent_solid
		for obj:CollisionObject3D in _shapes:
			obj.process_mode=int(_shapes[obj]) if physics_awake else Node.PROCESS_MODE_DISABLED

func _mount()->void:
	var gate:=pair(SITE.data.gate_xz)
	var ax:=Basis(Vector3.UP,heading())
	var anchor:=pair(SITE.data.local_gate_xz)
	var offset:=ax*Vector3(anchor.x,0.,anchor.y)
	var center:=Vector2(gate.x-offset.x,gate.y-offset.z)
	var ymap:float=terrain.height_local(center.x,center.y)
	if not is_finite(ymap):
		error="nonfinite game ground";return
	active=Node3D.new()
	active.name="Address147";active.position=Vector3(center.x,ymap,center.y);active.rotation.y=heading()
	active.set_meta("fictional_game_address",147)
	active.set_meta("orom_household","household_p023")
	active.set_meta("orom_resident_ids",canonical_members.duplicate())
	active.set_meta("orom_residents",canonical_members.size())
	active.set_meta("orom_storeys",1)
	var art:=HOME.instantiate();art.name="NativeHome";active.add_child(art)
	add_child(active)
	var gate_floor:=Marker3D.new();gate_floor.name="Gate"
	gate_floor.position=Vector3(anchor.x,0.,anchor.y);active.add_child(gate_floor)
	_make_apron(active,active.to_global(Vector3(2.45,0.,-8.58)),pair(SITE.data.road_edge_xz))
	_make_gate(active,gate_floor.position)
	for obj:CollisionObject3D in active.find_children("*","CollisionObject3D",true,false):
		_shapes[obj]=obj.process_mode
	physics_awake=true
	loads+=1

func _make_gate(lot:Node3D,gate:Vector3)->void:
	var body:=StaticBody3D.new();body.name="GatePosts";body.collision_layer=1;lot.add_child(body)
	var art:=Model.new();var clay:=Color("#ad9676");var timber:=Color("#5c4232")
	for side:float in [-1.,1.]:
		var p:=gate+Vector3(side*1.22,0.,.30)
		var global_floor:=lot.to_global(p)
		p.y=float(terrain.height_local(global_floor.x,global_floor.z))-lot.global_position.y
		art.box(p+Vector3.UP*.88,Vector3(.28,1.78,.30),clay,"plaster")
		art.box(p+Vector3.UP*1.80,Vector3(.34,.08,.36),timber,"cedar")
		Model.collider(body,p+Vector3.UP*.88,Vector3(.28,1.78,.30))
		if side>0.:
			# The number faces the street; no personal name or address claim.
			art.box(p+Vector3(0.,1.55,-.171),Vector3(.24,.16,.033),Color("#29342d"))
			Model.sign_text(lot,p+Vector3(0.,1.55,-.202),"147",.116,Color("#f5ead1"))
	art.finish(lot,"RuralStreetGate",96.)

func _make_apron(lot:Node3D,finish:Vector3,edge:Vector2)->void:
	# A single supported strip from the existing shoulder to the original ramp.
	# No road surface/assets are moved or replaced.
	var end:=Vector2(finish.x,finish.z)
	var travel:=edge.direction_to(end)
	var start:=edge-travel*.12
	var side:=travel.orthogonal()*APRON_HALF_WIDTH
	var resolution:=maxi(4,ceili(start.distance_to(end)/.41))
	var v:=PackedVector3Array();var uv:=PackedVector2Array();var k:=PackedVector2Array()
	var n:=PackedVector3Array();var tint:=PackedColorArray();var indices:=PackedInt32Array()
	for i in range(resolution+1):
		var s:=float(i)/resolution;var m:=start.lerp(end,s)
		var blend:=smoothstep(0.,1.,1.-minf(1.,m.distance_to(end)/1.38))
		for signum:float in [-1.,1.]:
			var p:=m+side*signum
			var y:=lerpf(float(terrain.height_local(p.x,p.y))+.018,finish.y+.010,blend)
			v.append(lot.to_local(Vector3(p.x,y,p.y)))
			uv.append(Vector2(signum*APRON_HALF_WIDTH,s*start.distance_to(end)))
			k.append(Vector2(.38,.58));n.append(Vector3.UP);tint.append(Color("#b2a18a"))
		if i>0:
			var j:=i*2
			indices.append_array(PackedInt32Array([j-2,j-1,j+1,j-2,j+1,j]))
	var data:=[];data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=v;data[Mesh.ARRAY_NORMAL]=n;data[Mesh.ARRAY_TEX_UV]=uv
	data[Mesh.ARRAY_TEX_UV2]=k;data[Mesh.ARRAY_COLOR]=tint;data[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
	var view:=MeshInstance3D.new();view.name="ConnectedApron";view.mesh=mesh;view.material_override=apron_material
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;lot.add_child(view)
	var shape:=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(mesh.get_faces())
	var body:=StaticBody3D.new();body.name="ConnectedApronSupport";body.collision_layer=1;body.collision_mask=0
	var support:=CollisionShape3D.new();support.shape=shape;body.add_child(support);lot.add_child(body)
