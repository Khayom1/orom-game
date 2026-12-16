extends RefCounted
## Private Main fixture adapter. No default load, production ownership, care
## simulation, network registration, persistence or real animal advice.
const Building = preload("res://game/lr060_family01_stall.gd")
const Rig = preload("res://game/fauna_art/cattle_rig.gd")
const Gait = preload("res://game/fauna_art/cattle_animation.gd")
const Mover = preload("res://game/lr060_cattle_mover.gd")
const Foley = preload("res://game/livestock_bovine_foley.gd")
const PLAN := "res://assets/livestock/lr060_inventory.v1.json"
const PLAN_HASH := "6c45c905d5a316d07ffca79238d1a94e5892510c03423bdff5e50ed4dd872921"
const MARKER := "lr060-family01-pair-private-v1"
const DIAGNOSTIC_MARKER := "lr060-family01-pair-diagnostic-v1"
const GROUP := &"lr060_qa_family01_pair"
const YARD := Rect2(-295.0,756.2,8.0,6.0)
const ROOM := Rect2(-293.0,753.2,4.0,3.0)
const SILLS := Rect2(-291.9,756.1,1.8,.2)
const ENTRY := Rect2(-291.9,750.8,1.8,5.4)
const ROOF_SILL_Z := 756.2
const STEPS := [14,18,22,26]
const SPECIES := [&"cow",&"calf"]
const MORPH := [&"adult",&"calf"]
const YARD_ADULT := 0
const YARD_CALF := 1
const IN_ADULT := 4
const IN_CALF := 5
const WAYPOINTS := [Vector2(-291,758.45),Vector2(-291,760.82),
	Vector2(-291,757.32),Vector2(-291,755.58),Vector2(-291.14,754.33),Vector2(-290.25,755.51)]

var world:Node3D
var stall:Node3D
var stage:Node3D
var animals:Array[CharacterBody3D]=[]
var rigs:Array[Node3D]=[]
var gait:Array[RefCounted]=[]
var foley:Node3D
var measure:Dictionary={}
var fault:=""
var obstruction_probe:Dictionary={}
var support_relative:Dictionary={}
var permit:=true
var floor_count:=0
var _poses:=[0,0]
var _masks:=[15,15]
var _sequence:=[0,0]
var _last:=PackedVector3Array()
var _clearance:=INF

static func requested()->bool:
	return DisplayServer.get_name()=="headless" and Engine.physics_ticks_per_second==60 and OS.get_cmdline_user_args()==PackedStringArray([MARKER])

static func diagnostic_requested()->bool:
	return DisplayServer.get_name()=="headless" and Engine.physics_ticks_per_second==60 and OS.get_cmdline_user_args()==PackedStringArray([DIAGNOSTIC_MARKER])

static func same_dimensions(value: Variant, width: float, depth: float)->bool:
	if not value is Array or value.size()!=2:return false
	for i in range(2):
		var number:Variant=value[i]
		if typeof(number) not in [TYPE_INT,TYPE_FLOAT]:return false
		var metres:=float(number)
		if not is_finite(metres) or metres!=floor(metres) or metres!=(width if i==0 else depth):return false
	return true

func _binding_refusal(reason:String)->Dictionary:
	fault="plan binding: "+reason
	return {}

func actual_binding(game:Node3D,site:Node3D)->Dictionary:
	if FileAccess.get_sha256(PLAN)!=PLAN_HASH:return _binding_refusal("exact inventory digest")
	var data:Variant=JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	if not data is Dictionary or data.get("intent")!="design_only_never_spawn":
		return _binding_refusal("inventory decode or design-only intent")
	var person:Dictionary=game.rural_life.records.get(Building.CARETAKER,{})
	if person.get("family")!=Building.FAMILY or person.get("home")!=Building.HOME:
		return _binding_refusal("stock caretaker roster home/family")
	var verified:=false
	for home:Dictionary in data.households:
		if home.household_id!=Building.FAMILY:continue
		if home.site_id!=Building.SITE or home.home_binding.home_id!=Building.HOME or home.caretaker_id!=Building.CARETAKER:
			return _binding_refusal("planned site/home/caretaker")
		for pair:Dictionary in home.groups:
			if pair.id!=Building.PLAN_GROUP:continue
			var shelter:Dictionary=pair.shelter
			var members:Array=pair.animals
			if pair.species_id!="cattle" or shelter.id!=Building.PLAN_SHELTER or shelter.state!="planned_unbuilt" or int(shelter.capacity)!=2 or not is_equal_approx(shelter.gate_width_m,1.8):
				return _binding_refusal("species, shelter identity, state, capacity or gate width")
			if not same_dimensions(shelter.inside_m,4.0,3.0) or not same_dimensions(shelter.outside_m,8.0,6.0):
				return _binding_refusal("exact 4x3m indoor and 8x6m outdoor dimensions")
			if members.size()!=2 or members[0].id!=Building.PLANNED_ONLY[0] or members[0].life_stage!="adult" or members[0].guardian_id!=null or members[1].id!=Building.PLANNED_ONLY[1] or members[1].life_stage!="calf" or members[1].guardian_id!=members[0].id:
				return _binding_refusal("exact adult/calf IDs, stages or guardian")
			verified=true
	if not verified:return _binding_refusal("expected household/pair not present")
	for home:Dictionary in site.homes:
		if home.id!=Building.HOME:continue
		var observed:=home.duplicate(true)
		observed["site"]=Building.SITE
		return observed if observed.get("household")==Building.FAMILY else _binding_refusal("stock parcel household")
	return _binding_refusal("stock parcel missing from loaded site")

func allowed()->bool:
	return permit and is_instance_valid(world) and world.inspection and world.products.lan.state=="offline"

func ray(a:Vector3,b:Vector3,mask:int,excluding:Array[RID]=[])->Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(a,b,mask)
	q.exclude=excluding
	return world.get_world_3d().direct_space_state.intersect_ray(q)

func _prepare_refusal(reason:String)->bool:
	fault="footprint preflight: "+reason
	return false

func prepare(game:Node3D,parcel:Dictionary,diagnostic_only:=false)->bool:
	world=game
	var marker_ok:=diagnostic_requested() if diagnostic_only else requested()
	if not marker_ok:return _prepare_refusal("incorrect private fixture marker or engine mode")
	if not allowed():return _prepare_refusal("inspection/offline authority absent")
	if parcel.is_empty() or is_instance_valid(stage):return _prepare_refusal("missing parcel or prior private stage")
	# Check loaded stock terrain/support and overhead against the exact parcel
	# before installing anything. These are real native cast results.
	for rect:Rect2 in [YARD,ROOM,ENTRY]:
		var span:=rect.grow(.14)
		if rect==ENTRY and not diagnostic_only:
			if not await _certify_entry(span):return false
			continue
		var center:=span.get_center()
		var q:=PhysicsShapeQueryParameters3D.new()
		var shape:=BoxShape3D.new()
		shape.size=Vector3(span.size.x,2.60,span.size.y)
		q.shape=shape
		q.transform=Transform3D(Basis.IDENTITY,Vector3(center.x,35.43,center.y))
		q.collision_mask=1|4|8|16
		if not world.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():
			fault="stock physical object inside footprint "+str(rect)
			obstruction_probe=_inspect_obstruction(span,center)
			return false
		for x in range(8):
			for z in range(9):
				var xy:=span.position+span.size*Vector2(float(x)/7.0,float(z)/8.0)
				var at:=Vector3(xy.x,34,xy.y)
				var floor_hit:=ray(at+Vector3.UP*1.6,at-Vector3.UP,1|16)
				if not world.world_stream.is_ground_ready(at) or is_finite(world.player.water_surface_at(xy.x,xy.y)) or floor_hit.is_empty() or absf(float(floor_hit.position.y)-34)>.24 or float(floor_hit.normal.y)<.90:
					fault="wet, unsupported or unloaded footprint "+str(at)
					return false
				floor_count+=1
	# A clear diagnosis still must not create a stage, shell, cattle or Foley.
	if diagnostic_only:return true
	stage=Node3D.new();stage.name="PrivateFamily01PairFixture"
	stage.add_to_group(GROUP);world.add_child(stage)
	stall=Building.new();stage.add_child(stall)
	var built:bool=stall.configure_fixture(parcel,world.player,allowed)
	if not built:fault="validated parcel could not build the reviewed shell"
	return built

func _inspect_obstruction(span:Rect2,center:Vector2)->Dictionary:
	# Same frame, same x/z span and collision mask. The first admission query
	# already failed and will still refuse. These four queries are only a label.
	var bands:Dictionary={}
	for band:Dictionary in [
		{"name":"full_attempt","low":34.13,"high":36.73},
		{"name":"extra_lower_band","low":34.13,"high":34.275},
		{"name":"old_vertical_band","low":34.275,"high":36.425},
		{"name":"extra_upper_band","low":36.425,"high":36.73}]:
		var box:=BoxShape3D.new()
		box.size=Vector3(span.size.x,float(band.high)-float(band.low),span.size.y)
		var q:=PhysicsShapeQueryParameters3D.new()
		q.shape=box
		q.transform=Transform3D(Basis.IDENTITY,Vector3(center.x,(float(band.low)+float(band.high))*.5,center.y))
		q.collision_mask=1|4|8|16
		var entries:Array[Dictionary]=[]
		for hit:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(q,8):
			entries.append(_describe_blocker(hit))
		bands[band.name]={"y":[band.low,band.high],"hits":entries,"truncated_at_8":entries.size()==8}
	return {"definition":"same attempted horizontal margins; old height band only, not a repeated historical control",
		"span":span,"mask":1|4|8|16,"bands":bands}

static func _describe_blocker(hit:Dictionary)->Dictionary:
	var body:=hit.get("collider") as CollisionObject3D
	var index:int=hit.get("shape",-1)
	if not is_instance_valid(body):
		return {"class":"unresolved","shape_index":index}
	var parent:=body.get_parent()
	var result:Dictionary={"name":str(body.name),"parent":str(parent.name) if parent!=null else "",
		"class":body.get_class(),"layer":body.collision_layer,"shape_index":index}
	var owner_id:=body.shape_find_owner(index)
	for i in body.shape_owner_get_shape_count(owner_id):
		if body.shape_owner_get_shape_index(owner_id,i)!=index:continue
		var shape:=body.shape_owner_get_shape(owner_id,i)
		var tx:=body.global_transform*body.shape_owner_get_transform(owner_id)
		result["shape_class"]=shape.get_class()
		result["shape_origin"]=tx.origin
		var size:=Vector3.ZERO
		if shape is BoxShape3D:size=shape.size
		elif shape is CapsuleShape3D:size=Vector3(shape.radius*2.0,shape.height,shape.radius*2.0)
		elif shape is CylinderShape3D:size=Vector3(shape.radius*2.0,shape.height,shape.radius*2.0)
		elif shape is SphereShape3D:size=Vector3.ONE*shape.radius*2.0
		if size!=Vector3.ZERO:
			var world_box:=tx*AABB(-size*.5,size)
			result["transformed_primitive_aabb"]={"min":world_box.position,"max":world_box.end}
		return result
	return result

func _clearance_query(span:Rect2,low:float,high:float,excluded:Array[RID]=[])->Array[Dictionary]:
	var center:=span.get_center()
	var box:=BoxShape3D.new()
	box.size=Vector3(span.size.x,high-low,span.size.y)
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=box
	q.transform=Transform3D(Basis.IDENTITY,Vector3(center.x,(low+high)*.5,center.y))
	q.collision_mask=1|4|8|16
	q.exclude=excluded
	return world.get_world_3d().direct_space_state.intersect_shape(q,1)

func _entry_height_model(span:Rect2)->Dictionary:
	var stream:Node3D=world.world_stream
	var key:Vector2i=stream.cell_for(Vector3(span.position.x,34,span.position.y))
	for corner:Vector2 in [span.position,Vector2(span.end.x,span.position.y),Vector2(span.position.x,span.end.y),span.end]:
		var p:=Vector3(corner.x,34,corner.y)
		if not stream.is_ground_ready(p) or stream.cell_for(p)!=key:return {}
	var cell:Dictionary=stream._cells.get(key,{})
	if not cell.get("physics",false) or not cell.get("heightmap",false):return {}
	var body:=cell.get("body") as StaticBody3D
	if not is_instance_valid(body) or body.get_parent()!=cell.get("node") or cell.node.get_parent()!=stream or body.collision_layer!=1:return {}
	var found:=body.find_children("*","CollisionShape3D",false,false)
	if found.size()!=1:return {}
	var collision:=found[0] as CollisionShape3D
	var shape:=collision.shape as HeightMapShape3D
	if not is_instance_valid(shape) or collision.disabled:return {}
	var tx:=collision.global_transform
	var step:=tx.basis.x.length()
	if not is_finite(step) or step!=2.0 or not tx.basis.is_equal_approx(Basis.from_scale(Vector3.ONE*step)) or not tx.origin.is_finite():return {}
	var weight:=Vector2(float(shape.map_width-1),float(shape.map_depth-1))*step
	var tile:=Rect2(Vector2(tx.origin.x,tx.origin.z)-weight*.5,weight)
	var stored:Rect2=stream._cell_rect(key)
	if not tile.is_equal_approx(stored) or not tile.encloses(span) or shape.map_width>65 or shape.map_depth>65:return {}
	var values:=shape.map_data
	if values.size()!=shape.map_width*shape.map_depth:return {}
	var model:Dictionary={"body":body,"tile":tile,"step":step,"width":shape.map_width,"depth":shape.map_depth,
		"p0_y":tx.origin.y,"values":values,"span":span,"patches":[],"minimum":INF,"maximum":-INF,"lowest_normal_y":1.0}
	var start:Vector2i=Vector2i(((span.position-tile.position)/step).floor())
	var end:Vector2i=Vector2i(((span.end-tile.position)/step).ceil())
	for iz in range(start.y,end.y):
		for ix in range(start.x,end.x):
			var data:=_quad_heights(model,ix,iz)
			if data.size()!=4:return {}
			var zero:=tile.position+Vector2(ix,iz)*step
			var covered:=span.intersection(Rect2(zero,Vector2.ONE*step))
			if not covered.has_area():continue
			var uv0:Vector2=(covered.position-zero)/step
			var uv1:Vector2=(covered.end-zero)/step
			var candidates:Array[Vector2]=[uv0,Vector2(uv1.x,uv0.y),Vector2(uv0.x,uv1.y),uv1]
			for u in [uv0.x,uv1.x]:
				var v:float=1.0-u
				if v>=uv0.y and v<=uv1.y:candidates.append(Vector2(u,v))
			for v in [uv0.y,uv1.y]:
				var u:float=1.0-v
				if u>=uv0.x and u<=uv1.x:candidates.append(Vector2(u,v))
			var low:=INF
			var high:=-INF
			for uv in candidates:
				var y:=_surface_on_quad(data,uv)
				low=minf(low,y);high=maxf(high,y)
			var norm:=1.0
			if uv0.x+uv0.y<=1.0:
				var d:=Vector2(data[1]-data[0],data[2]-data[0])/step
				norm=minf(norm,1.0/sqrt(1.0+d.length_squared()))
			if uv1.x+uv1.y>=1.0:
				var d:=Vector2(data[3]-data[2],data[3]-data[1])/step
				norm=minf(norm,1.0/sqrt(1.0+d.length_squared()))
			if not is_finite(low) or not is_finite(high) or low<33.76 or high>34.24 or norm<.90:return {}
			model.patches.append({"span":covered,"low":low,"high":high})
			model.minimum=minf(model.minimum,low)
			model.maximum=maxf(model.maximum,high)
			model.lowest_normal_y=minf(model.lowest_normal_y,norm)
	if model.patches.is_empty() or model.patches.size()>64:return {}
	return model

static func _quad_heights(model:Dictionary,ix:int,iz:int)->PackedFloat64Array:
	var w:int=model.width
	var d:int=model.depth
	if ix<0 or iz<0 or ix>=w-1 or iz>=d-1:return PackedFloat64Array()
	var at:=iz*w+ix
	var heights:=PackedFloat64Array()
	for index in [at,at+1,at+w,at+w+1]:
		var y:float=model.p0_y+model.values[index]*model.step
		if not is_finite(y):return PackedFloat64Array()
		heights.append(y)
	return heights

static func _surface_on_quad(y:PackedFloat64Array,uv:Vector2)->float:
	if uv.x+uv.y<=1.0:return y[0]+(y[1]-y[0])*uv.x+(y[2]-y[0])*uv.y
	return y[3]+(y[2]-y[3])*(1.0-uv.x)+(y[1]-y[3])*(1.0-uv.y)

static func _surface_at(model:Dictionary,xy:Vector2)->float:
	var grid:Vector2=(xy-model.tile.position)/model.step
	var ix:=floori(grid.x)
	var iz:=floori(grid.y)
	var y:=_quad_heights(model,ix,iz)
	return INF if y.size()!=4 else _surface_on_quad(y,grid-Vector2(ix,iz))

func _entry_rays(model:Dictionary)->Dictionary:
	var span:Rect2=model.span
	var max_delta:=0.0
	var rays:=0
	for ix in range(8):
		for iz in range(9):
			var xy:=span.position+span.size*Vector2(float(ix)/7.0,float(iz)/8.0)
			var p:=Vector3(xy.x,34,xy.y)
			var hit:=ray(p+Vector3.UP*1.6,p-Vector3.UP,1|16)
			if not world.world_stream.is_ground_ready(p) or is_finite(world.player.water_surface_at(xy.x,xy.y)) or hit.is_empty():
				return {"ok":false,"reason":"missing/wet/unloaded support","at":xy}
			if hit.collider!=model.body or int(hit.shape)!=0:
				return {"ok":false,"reason":"occluded or unknown native support","at":xy,"collider_instance":hit.collider_id}
			var predicted:=_surface_at(model,xy)
			var error:=absf(float(hit.position.y)-predicted)
			if not is_finite(predicted) or error>.015 or absf(float(hit.position.y)-34)>.24 or float(hit.normal.y)<.90:
				return {"ok":false,"reason":"height/slope differs from qualified native floor","at":xy,"ray_y":hit.position.y,"grid_y":predicted}
			rays+=1
			max_delta=maxf(max_delta,error)
	return {"ok":true,"rays":rays,"worst_native_grid_delta_m":max_delta}

func _entry_obstacles(model:Dictionary)->Dictionary:
	var support:StaticBody3D=model.body
	for patch:Dictionary in model.patches:
		var bottom:float=patch.high+.02
		# The lifted query keeps the full required 2.60m and whole clipped x/z.
		# It still queries the authorized terrain and all other masked bodies.
		var high:=_clearance_query(patch.span,bottom,bottom+2.60)
		if not high.is_empty():return {"ok":false,"type":"full_2.60m_overhead","hit":_describe_blocker(high[0])}
		# Fill the gap below that conservative top-of-floor estimate. Only
		# here, exclude this one already verified continuous floor body, never
		# the terrain layer, other heightmaps, other tiles or any prop.
		var low:=_clearance_query(patch.span,float(patch.low)-.02,bottom,[support.get_rid()])
		if not low.is_empty():return {"ok":false,"type":"near_floor_foreign_obstacle","hit":_describe_blocker(low[0])}
	return {"ok":true}

func _entry_control_body(label:String,at:Vector3,size:Vector3)->StaticBody3D:
	var prop:=StaticBody3D.new()
	prop.name=label;prop.collision_layer=1;prop.collision_mask=0
	prop.position=world.to_local(at)
	var collider:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=size;collider.shape=box;prop.add_child(collider);world.add_child(prop)
	return prop

func _entry_control_tick(n:int)->void:
	for i in range(n):await world.get_tree().physics_frame

func _entry_negative_controls(model:Dictionary)->bool:
	var patch:Dictionary=model.patches[0]
	var widest:=0.0
	for candidate:Dictionary in model.patches:
		var rect:Rect2=candidate.span
		var width:=minf(rect.size.x,rect.size.y)
		if width>widest:
			patch=candidate;widest=width
	if widest<.10:return false
	var box:Rect2=patch.span
	var c:=box.get_center()
	var props:Array[Vector3]=[Vector3(c.x,_surface_at(model,c)+.008,c.y),Vector3(c.x,float(patch.high)+2.57,c.y)]
	var sizes:Array[Vector3]=[Vector3(.08,.008,.08),Vector3(.12,.16,.12)]
	var labels:Array[String]=["PrivateEntryLowProp","PrivateEntryOverheadProp"]
	var types:Array[String]=["near_floor_foreign_obstacle","full_2.60m_overhead"]
	for i in range(2):
		var dummy:=_entry_control_body(labels[i],props[i],sizes[i])
		await _entry_control_tick(2)
		var finding:=_entry_obstacles(model)
		dummy.queue_free()
		await _entry_control_tick(3)
		if finding.get("ok",true) or finding.get("type")!=types[i] or finding.get("hit",{}).get("name")!=labels[i]:
			support_relative["negative_control_failure"]=finding
			return false
		support_relative[labels[i]]=finding
	var span:Rect2=model.span
	var xy:=span.position+span.size*Vector2(3.0/7.0,4.0/8.0)
	var mask:=_entry_control_body("PrivateEntryOccludedFloor",Vector3(xy.x,_surface_at(model,xy)+.24,xy.y),Vector3(.10,.05,.10))
	var blocker_id:=mask.get_instance_id()
	await _entry_control_tick(2)
	var hidden:=_entry_rays(model)
	mask.queue_free()
	await _entry_control_tick(3)
	support_relative["PrivateEntryOccludedFloor"]=hidden
	return not hidden.get("ok",true) and hidden.get("reason")=="occluded or unknown native support" and hidden.get("collider_instance")==blocker_id

func _certify_entry(span:Rect2)->bool:
	var model:=_entry_height_model(span)
	if model.is_empty():return _prepare_refusal("unknown or invalid authoritative entry heightfield")
	support_relative={"span":span,"headroom_m":2.60,"patches":model.patches.size(),"floor_min_y":model.minimum,
		"floor_max_y":model.maximum,"lowest_normal_y":model.lowest_normal_y}
	var rays:=_entry_rays(model)
	if not rays.get("ok",false):
		support_relative["native_ground"]=rays
		return _prepare_refusal("entry native rays refuse qualified support")
	var obstruction:=_entry_obstacles(model)
	if not obstruction.get("ok",false):
		support_relative["actual_obstruction"]=obstruction
		return _prepare_refusal("entry full support-relative body clearance")
	if not await _entry_negative_controls(model):return _prepare_refusal("entry guard negative control failed")
	var after:=_entry_rays(model)
	if not after.get("ok",false) or not _entry_obstacles(model).get("ok",false):
		return _prepare_refusal("entry did not return to its clear native state")
	floor_count+=int(rays.rays)
	support_relative["native_ground"]=rays
	support_relative["post_negative_ground"]=after
	return true

func foley_sources()->Dictionary:
	var checked:Dictionary={}
	for key in ["cow_hoof_firm","cow_hoof_soil","cow_forage","calf_hoof_firm","calf_hoof_soil","calf_forage"]:
		var path:String=Foley.DIRECTORY+key+".wav"
		if not ResourceLoader.exists(path,"AudioStreamWAV"):continue
		var wave:=ResourceLoader.load(path,"AudioStreamWAV") as AudioStreamWAV
		if wave!=null and not wave.stereo and wave.mix_rate==22050 and wave.format==AudioStreamWAV.FORMAT_16_BITS and wave.loop_mode==AudioStreamWAV.LOOP_DISABLED:
			checked[key]={"pcm_bytes":wave.data.size(),"seconds":wave.get_length()}
	return checked

func spawn()->bool:
	if not requested() or not allowed() or not is_instance_valid(stall) or not animals.is_empty():return false
	var nodes:=PackedVector3Array()
	for xy:Vector2 in WAYPOINTS:
		var p:=Vector3(xy.x,34,xy.y)
		var hit:=ray(p+Vector3.UP*.45,p-Vector3.UP*.4,1)
		if hit.is_empty() or float(hit.normal.y)<.9:return false
		p.y=hit.position.y
		nodes.append(p)
	# Shared topology permits verified dam binding; each animal has distinct
	# shelter and yard anchors. Only the qualified family pair may be created.
	var edges:Array[Vector2i]=[Vector2i(1,0),Vector2i(0,2),Vector2i(2,3),Vector2i(3,4),Vector2i(3,5)]
	for i in 2:
		var actor:=Mover.new()
		var rig:=Rig.new()
		var anim:=Gait.new()
		var start:=YARD_ADULT if i==0 else YARD_CALF
		var bedding:=IN_ADULT if i==0 else IN_CALF
		if not rig.configure(MORPH[i],0,true) or not actor.configure_profile(Building.PLANNED_ONLY[i],Building.FAMILY,str(MORPH[i]),"" if i==0 else Building.PLANNED_ONLY[0],nodes,edges,PackedInt32Array([start,start,start,bedding]),start):
			actor.free();rig.free()
			return false
		actor.name="QADam" if i==0 else "QACalf"
		actor.position=stage.to_local(nodes[start]+Vector3.UP*.06)
		actor.add_child(rig)
		stage.add_child(actor)
		animals.append(actor);rigs.append(rig);gait.append(anim)
		if actor.reached_node!=start or not anim.configure(rig,.19+float(i)*.31):return false
		_last.append(actor.global_position)
		_poses[i]=anim.pose_publications()
	measure={"supported_ticks":[0,0],"walk_m":[0.0,0.0],"walk_pose_updates":[0,0],
		"stayed_pose_updates":[0,0],"ground_contact_onsets":[0,0],"foley_played":[0,0],
		"seam_crossings":[0,0],"layer16_contacts":[0,0],"max_step_m":0.0,"min_envelope_gap_m":null}
	foley=Foley.new();stage.add_child(foley)
	return animals[1].bind_dam(animals[0]) and situation(12.5,false)

func situation(hour:float,rain:bool)->bool:
	if not allowed() or animals.size()!=2:return false
	for actor in animals:
		if not actor.set_clock_context(hour,rain):return false
		actor.set_local_authority(true)
	return true

func deauthorize()->void:
	permit=false
	for actor in animals:actor.set_local_authority(false)
	if is_instance_valid(foley):foley.set_enabled(false)

func settle_under_roof()->bool:
	if animals.size()!=2:return false
	for i in range(2):
		var actor:CharacterBody3D=animals[i]
		var box:=bounds(i)
		if actor.state!=&"sheltered" or not actor.complete or not ROOM.encloses(xz(box)) or not actor.is_on_floor():return false
		for at in [box.position,Vector3(box.end.x,box.position.y,box.position.z),Vector3(box.position.x,box.position.y,box.end.z),box.end]:
			var above:=Vector3(at.x,38,at.z)
			var hit:=ray(above,Vector3(at.x,box.end.y+.08,at.z),1)
			if hit.is_empty() or not stall.is_ancestor_of(hit.collider):return false
	return true

func settle_in_yard()->bool:
	if animals.size()!=2:return false
	for i in range(2):
		var actor:CharacterBody3D=animals[i]
		if actor.state!=&"resting" or not actor.complete or not YARD.encloses(xz(bounds(i))) or not actor.is_on_floor():return false
	return true

func bounds(i:int)->AABB:
	var rest:AABB=rigs[i].visual_envelope().rest_bounds
	var radius:=.43 if i==0 else .29
	var half_len:=.775 if i==0 else .52
	# Union of actual rest vertices and the configured horizontal capsule.
	var hull:=AABB(Vector3(-radius,0,-half_len),Vector3(radius*2.0,radius*2.0,half_len*2.0))
	return rigs[i].global_transform*rest.merge(hull)

static func xz(b:AABB)->Rect2:
	return Rect2(b.position.x,b.position.z,b.size.x,b.size.z)

func sample()->bool:
	if not allowed() or animals.size()!=2:return false
	var a:=xz(bounds(0))
	var b:=xz(bounds(1))
	var gap:=Vector2(maxf(0.0,maxf(a.position.x-b.end.x,b.position.x-a.end.x)),
		maxf(0.0,maxf(a.position.y-b.end.y,b.position.y-a.end.y))).length()
	_clearance=minf(_clearance,gap)
	measure.min_envelope_gap_m=_clearance
	if a.intersects(b):
		fault="animal hull/rest bounds overlap: "+str([a,b])
		return false
	for i in 2:
		var actor:CharacterBody3D=animals[i]
		var p:=actor.global_position
		var old:=_last[i]
		var box:=a if i==0 else b
		var d:=Vector2(p.x-old.x,p.z-old.z).length()
		if not p.is_finite() or d>.069 or box.position.y<ROOM.position.y or box.end.y>YARD.end.y or not ROOM.merge(YARD).encloses(box):
			fault="unbounded locomotion or enclosure excursion "+str([i,p,d,box])
			return false
		if box.position.y<ROOF_SILL_Z and (box.position.x<ROOM.position.x or box.end.x>ROOM.end.x):
			fault="full animal hull/rest bounds outside indoor bay "+str([i,box])
			return false
		if box.position.y<ROOF_SILL_Z and box.end.y>ROOF_SILL_Z and (box.position.x<SILLS.position.x or box.end.x>SILLS.end.x):
			fault="full hull/rest bounds failed 1.8m active gate "+str([i,box])
			return false
		if absf(old.z-ROOF_SILL_Z)>.001 and (old.z-ROOF_SILL_Z)*(p.z-ROOF_SILL_Z)<0:
			measure.seam_crossings[i]+=1
		var grounded:=actor.is_on_floor()
		if grounded:measure.supported_ticks[i]+=1
		if d>.0005:measure.walk_m[i]+=d
		measure.max_step_m=maxf(measure.max_step_m,d)
		for j in actor.get_slide_collision_count():
			var hit:=actor.get_slide_collision(j)
			var collider:=hit.get_collider()
			if collider is AnimatableBody3D and collider.collision_layer==16:
				measure.layer16_contacts[i]+=1
			elif collider is CharacterBody3D and (collider==world.player or collider in animals):
				fault="physical collision with player/dam/calf "+str(i)
				return false
		_last[i]=p
		var posture:=Gait.IDLE
		var speed:=d*60.0
		if grounded and speed>.025:posture=Gait.WALK
		elif grounded and actor.complete and actor.state==&"resting":posture=Gait.REST
		if not gait[i].advance(1.0/60.0,posture,speed):return false
		var count:int=gait[i].pose_publications()
		if count!=_poses[i]:
			measure.walk_pose_updates[i]+=1 if posture==Gait.WALK else 0
			measure.stayed_pose_updates[i]+=1 if posture==Gait.REST else 0
			var mask:int=gait[i].support_hint_mask()
			if posture==Gait.WALK and speed>.12:
				for leg in 4:
					if (mask&~int(_masks[i]))&(1<<leg):_onset(i,leg)
			_poses[i]=count
			_masks[i]=mask
	return true

func _onset(i:int,leg:int)->void:
	# A support hint alone isn't contact. Confirm an actual near-floor ray from
	# the posed hoof before spatial Foley admission; not a ground force claim.
	var skeleton:Skeleton3D=rigs[i].skeleton
	var toe:=skeleton.to_global(skeleton.get_bone_global_pose(STEPS[leg]).origin)
	var hit:=ray(toe+Vector3.UP*.04,toe-Vector3.UP*.10,1)
	if hit.is_empty() or absf(toe.y-float(hit.position.y))>.080:return
	measure.ground_contact_onsets[i]+=1
	_sequence[i]+=1
	var ground:=&"firm" if stall.is_ancestor_of(hit.collider) else &"soil"
	if foley.emit_contact(animals[i].animal_id,SPECIES[i],&"hoof",ground,hit.position,world.camera.global_position,_sequence[i],.65)=="played":
		measure.foley_played[i]+=1
