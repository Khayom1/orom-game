extends Node3D
## Local cosmetic river detail. No physics, navigation, terrain edits or network state.
## Each short reach is deterministic; generation has a soft per-frame budget.
const Rural=preload("res://game/rural_layout.gd")
const REACH_LENGTH:=24.0
const LOAD_RADIUS:=78.0
const KEEP_RADIUS:=104.0
const MAX_REACHES:=8
const CANDIDATES:=128
const WORK_BUDGET_USEC:=1200
const MAX_STEPS:=6
const DRINKING_ACCESS:=Rect2(388,1357,12,12)
var _viewer:WeakRef
var _ground_ready:Callable
var _reaches:Array[Dictionary]=[]
var _active:Dictionary={}
var _wanted:Array[int]=[]
var _job:Dictionary={}
var _reed_mesh:ArrayMesh
var _stone_mesh:ArrayMesh
var _reed_material:ShaderMaterial
var _stone_material:StandardMaterial3D
var _clock:=0.0
var _last_observer:=Vector3.INF
var _wetness:=0.0
var _wind:=.2
var _metrics:={"created":0,"retired":0,"cancelled":0,"steps":0,"peak_reaches":0,"peak_instances":0,"frame_peak_usec":0,"step_peak_usec":0,"over_budget":0}

func setup(viewer:Node3D,ground_ready:Callable=Callable()) -> void:
	clear()
	add_to_group("orom_rural_banks")
	_viewer=weakref(viewer) if is_instance_valid(viewer) else null
	_ground_ready=ground_ready
	_reaches.clear()
	for segment in range(Rural.STREAM.size()-1):
		var a:Vector3=Rural.STREAM[segment];var b:Vector3=Rural.STREAM[segment+1]
		var length:=Vector2(b.x-a.x,b.z-a.z).length()
		var pieces:=maxi(1,ceili(length/REACH_LENGTH))
		for piece in pieces:
			var start:=a.lerp(b,float(piece)/pieces);var end:=a.lerp(b,float(piece+1)/pieces)
			_reaches.append({"a":start,"b":end,"center":(start+end)*.5})
	_clock=1.0;_last_observer=Vector3.INF
	set_process(true)

func update_climate(conditions:Dictionary) -> void:
	var wet:=float(conditions.get("wetness",0.0));var wind:=float(conditions.get("wind",.2))
	_wetness=clampf(wet,0,1) if is_finite(wet) else 0.0
	_wind=clampf(wind,0,1) if is_finite(wind) else .2
	if _reed_material!=null:
		_reed_material.set_shader_parameter("wetness",_wetness)
		_reed_material.set_shader_parameter("wind_strength",_wind)
	if _stone_material!=null:
		_stone_material.albedo_color=Color.WHITE.lerp(Color(.65,.69,.66),_wetness)
		_stone_material.roughness=lerpf(.88,.51,_wetness)

func _observer() -> Node3D:
	return _viewer.get_ref() as Node3D if _viewer!=null else null

func _process(delta:float) -> void:
	var viewer:=_observer()
	if viewer==null:clear();return
	var at:=viewer.global_position
	if not at.is_finite():return
	if _reed_material!=null:_reed_material.set_shader_parameter("viewer_position",at)
	_clock+=delta
	if _clock>=.25 or at.distance_squared_to(_last_observer)>36:
		_clock=0;_last_observer=at;_reconcile(at)
	_advance(at)

func _distance(index:int,at:Vector3) -> float:
	var center:Vector3=_reaches[index].center
	return Vector2(center.x-at.x,center.z-at.z).length()

func _reconcile(at:Vector3) -> void:
	var choices:Array[int]=[]
	for index in _reaches.size():
		var radius:=KEEP_RADIUS if _active.has(index) else LOAD_RADIUS
		if _distance(index,at)<=radius:choices.append(index)
	choices.sort_custom(func(a:int,b:int):return _distance(a,at)<_distance(b,at))
	_wanted.clear()
	for index in mini(choices.size(),MAX_REACHES):_wanted.append(choices[index])
	for index:int in _active.keys():
		if index not in _wanted:
			var node:Node3D=_active[index].node
			remove_child(node);node.queue_free();_active.erase(index);_metrics.retired+=1
	if not _job.is_empty() and int(_job.index) not in _wanted:_cancel_job()

func _start_job(index:int) -> void:
	var rng:=RandomNumberGenerator.new();rng.seed=17539+index*9719
	_job={"index":index,"rng":rng,"cursor":0,"reeds":[],"pebbles":[],"stage":0,"node":null}

func _reach_ready(index:int) -> bool:
	if not _ground_ready.is_valid():return true
	var reach:Dictionary=_reaches[index]
	var forward:Vector3=(reach.b-reach.a).normalized()
	var across:=Vector3(forward.z,0,-forward.x).normalized()*4.8
	for center:Vector3 in [reach.a,reach.center,reach.b]:
		for at:Vector3 in [center+across,center-across]:
			if not bool(_ground_ready.call(at)):return false
	return true

func _advance(at:Vector3) -> void:
	var started:=Time.get_ticks_usec();var steps:=0
	# The production readiness callback only reads the streamed collision
	# inventory. No terrain frame can run between these synchronous steps.
	# Re-read on every call and after the finalizer can emit scene signals.
	var ready_index:=-1
	while steps<MAX_STEPS and Time.get_ticks_usec()-started<WORK_BUDGET_USEC:
		if _job.is_empty():
			var next:=-1
			for index:int in _wanted:
				if not _active.has(index) and _reach_ready(index):next=index;break
			if next<0:break
			_start_job(next)
			ready_index=next
		var index:=int(_job.index)
		if _distance(index,at)>KEEP_RADIUS:_cancel_job();break
		if ready_index!=index:
			if not _reach_ready(index):_cancel_job();break
			ready_index=index
		var begin:=Time.get_ticks_usec()
		if _reed_mesh==null:_reed_mesh=_make_reeds()
		elif _stone_mesh==null:_stone_mesh=_make_pebbles()
		elif _reed_material==null:_make_materials()
		elif int(_job.cursor)<CANDIDATES:
			_candidate(_job);_job.cursor+=1
		else:
			_finish_step()
			ready_index=-1
		_metrics.step_peak_usec=maxi(_metrics.step_peak_usec,Time.get_ticks_usec()-begin)
		steps+=1;_metrics.steps+=1
	var elapsed:=Time.get_ticks_usec()-started
	_metrics.frame_peak_usec=maxi(_metrics.frame_peak_usec,elapsed)
	if elapsed>WORK_BUDGET_USEC:_metrics.over_budget+=1

func _candidate(job:Dictionary) -> void:
	var rng:RandomNumberGenerator=job.rng
	var index:=int(job.cursor);var type:=index%2
	var side:=-1.0 if (index/2)%2==0 else 1.0
	var t:=(float(index/4)+rng.randf())/32.0
	var reach:Dictionary=_reaches[int(job.index)]
	var center:Vector3=reach.a.lerp(reach.b,t)
	var forward:Vector3=(reach.b-reach.a).normalized()
	var across:=Vector3(forward.z,0,-forward.x).normalized()
	var distance:=rng.randf_range(1.38,2.42) if type==0 else rng.randf_range(1.90,4.4)
	var point:=center+across*distance*side
	var density:=rng.randf();var yaw:=rng.randf_range(-PI,PI)
	var scale:=rng.randf_range(.76,1.20)
	var variation:=rng.randf();var height_scale:=rng.randf_range(1.05,1.62)
	# Broad empty gaps and clustered cover, independent of streaming order.
	var patch:=sin(center.z*.28+center.x*.19+side*1.8)*.5+.5
	if density>(.15+patch*patch*.76 if type==0 else .20+patch*patch*.60):return
	if not placement_allowed(point,type):return
	point.y=Rural.height(point.x,point.z)-(.026 if type==0 else .009)
	if _ground_ready.is_valid() and not bool(_ground_ready.call(point)):return
	var normal:=Rural.normal(point.x,point.z)
	if normal.y<.83:return
	var basis:=Basis(Vector3.UP,yaw)
	if type==1:
		basis=Basis(Quaternion(Vector3.UP,normal))*basis
		basis=basis.scaled(Vector3(scale,scale,scale))
	else:basis=basis.scaled(Vector3(scale,height_scale,scale))
	var color:=Color(.24,.27,.23).lerp(Color(.56,.49,.36),variation)
	if distance<2.3:color=color.darkened(.12)
	var row:={"transform":Transform3D(basis,point),"color":color,"custom":Color(variation,0,0,rng.randf()),"kind":type}
	if type==0:job.reeds.append(row)
	else:job.pebbles.append(row)

static func placement_allowed(at:Vector3,kind:int) -> bool:
	if not at.is_finite() or not Rural.BOUNDS.has_point(Vector2(at.x,at.z)):return false
	# Preserve all original coast visuals and the lake-owned part of the mouth.
	if Rural.LEGACY_BOUNDS.grow(1).has_point(Vector2(at.x,at.z)) or at.z<=5.6:return false
	if DRINKING_ACCESS.has_point(Vector2(at.x,at.z)):return false
	var road:=Rural.road_sample(at.x,at.z)
	if road.x<road.z+1.25:return false
	for bridge:Dictionary in Rural.BRIDGES:
		var local:=Rural.bridge_coordinates(at.x,at.z,bridge)
		if absf(local.x)<5.4 and absf(local.y)<float(bridge.length)*.5+3.0:return false
	for site:Dictionary in Rural.VILLAGES:
		if Rect2(site.region).grow(3).has_point(Vector2(at.x,at.z)):return false
	var stream:=Rural.stream_sample(at.x,at.z)
	if kind==0:
		if stream.x<1.25 or stream.x>2.6:return false
		var bed:=Rural.height(at.x,at.z)
		return bed>=stream.y-.48 and bed<=stream.y+.22
	if kind!=1 or stream.x<1.8 or stream.x>4.6:return false
	# Pebbles are on exposed ground; no convincing-looking floating boulders.
	return not is_finite(Rural.water_height(at.x,at.z))

func _finish_step() -> void:
	var stage:=int(_job.stage)
	if stage==0:
		var node:=Node3D.new();node.name="BankReach_%d"%int(_job.index);_job.node=node
		node.position=_reaches[int(_job.index)].center
		_attach_batch(node,"Rushes",_job.reeds,_reed_mesh,_reed_material,85)
		_job.stage=1;return
	if stage==1:
		_attach_batch(_job.node,"Pebbles",_job.pebbles,_stone_mesh,_stone_material,72)
		_job.stage=2;return
	var node:Node3D=_job.node
	add_child(node)
	_active[int(_job.index)]={"node":node,"reeds":_job.reeds,"pebbles":_job.pebbles}
	_metrics.created+=1;_metrics.peak_reaches=maxi(_metrics.peak_reaches,_active.size())
	_metrics.peak_instances=maxi(_metrics.peak_instances,_instance_count())
	_job.clear()

func _attach_batch(parent:Node3D,label:String,rows:Array,mesh:ArrayMesh,material:Material,range_end:float) -> void:
	if rows.is_empty():return
	var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true;batch.use_custom_data=true;batch.mesh=mesh;batch.instance_count=rows.size()
	for i in rows.size():
		var placement:Transform3D=rows[i].transform;placement.origin-=parent.position
		batch.set_instance_transform(i,placement)
		batch.set_instance_color(i,rows[i].color)
		batch.set_instance_custom_data(i,rows[i].custom)
	var node:=MultiMeshInstance3D.new();node.name=label;node.multimesh=batch;node.material_override=material
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=range_end;node.visibility_range_end_margin=8
	parent.add_child(node)

func _make_materials() -> void:
	_reed_material=ShaderMaterial.new();_reed_material.shader=preload("res://shaders/rural_rushes.gdshader")
	_stone_material=StandardMaterial3D.new();_stone_material.vertex_color_use_as_albedo=true
	_stone_material.cull_mode=BaseMaterial3D.CULL_DISABLED;_stone_material.roughness=.88
	_stone_material.specular_mode=BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_stone_material.albedo_texture=preload("res://assets/surfaces/dry_river_pebbles.jpg")
	_stone_material.uv1_triplanar=true;_stone_material.uv1_world_triplanar=true;_stone_material.uv1_scale=Vector3(2.3,2.3,2.3)
	update_climate({"wetness":_wetness,"wind":_wind})

static func _triangle(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,color:Color,uv_a:=Vector2.ZERO,uv_b:=Vector2.ZERO,uv_c:=Vector2.ZERO) -> void:
	var normal:Vector3=(c-a).cross(b-a).normalized()
	for pair in [[a,uv_a],[b,uv_b],[c,uv_c]]:
		st.set_normal(normal);st.set_color(color);st.set_uv(pair[1]);st.add_vertex(pair[0])

static func _make_reeds() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for leaf in 9:
		var angle:=leaf*2.399963;var direction:=Vector3(cos(angle),0,sin(angle))
		var side:=Vector3(-direction.z,0,direction.x)
		var height:=.63+.035*(leaf%5)
		var root:=direction*(.025+.009*(leaf%3))
		for part in 3:
			var t0:=float(part)/3;var t1:=float(part+1)/3
			var a:=root+direction*(t0*t0*.25)+Vector3.UP*(height*(t0-.15*t0*t0))
			var b:=root+direction*(t1*t1*.25)+Vector3.UP*(height*(t1-.15*t1*t1))
			var w0:=.022*(1.0-t0)+.006*sin(t0*PI);var w1:=.022*(1.0-t1)+.006*sin(t1*PI)
			var color:=Color(t1*t1,.08,.8,1)
			_triangle(st,a-side*w0,b-side*w1,b+side*w1,color,Vector2(0,t0),Vector2(0,t1),Vector2(1,t1))
			_triangle(st,a-side*w0,b+side*w1,a+side*w0,color,Vector2(0,t0),Vector2(1,t1),Vector2(1,t0))
	for stem in 2:
		var p:=Vector3(cos(stem*2.5)*.055,0,sin(stem*2.5)*.055)
		var top:=p+Vector3(.045,.78+stem*.045,.025)
		for axis in [Vector3.RIGHT,Vector3.BACK]:
			_triangle(st,p-axis*.008,top-axis*.006,top+axis*.006,Color(.9,.18,.9,1))
			_triangle(st,p-axis*.008,top+axis*.006,p+axis*.008,Color(.9,.18,.9,1))
		for side in 5:
			var a:=TAU*side/5;var b:=TAU*(side+1)/5
			var u:=Vector3(cos(a),0,sin(a))*.018;var v:=Vector3(cos(b),0,sin(b))*.018
			_triangle(st,top+u,top+Vector3.UP*.095,top+v,Color(1,1,1,1))
			_triangle(st,top+u,top+v,top-Vector3.UP*.025,Color(1,1,1,1))
	return st.commit()

static func _make_pebbles() -> ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for pebble in 3:
		var center:Vector3=[Vector3(-.10,.026,.055),Vector3(.07,.019,-.09),Vector3(.18,.033,.13)][pebble]
		var scale:Vector3=[Vector3(.13,.061,.097),Vector3(.069,.045,.057),Vector3(.11,.075,.078)][pebble]
		for lat in 3:
			var phi0:=PI*lat/3;var phi1:=PI*(lat+1)/3
			for side in 8:
				var a:=TAU*side/8;var b:=TAU*(side+1)/8
				var p:=center+Vector3(cos(a)*sin(phi0),cos(phi0),sin(a)*sin(phi0))*scale
				var q:=center+Vector3(cos(b)*sin(phi0),cos(phi0),sin(b)*sin(phi0))*scale
				var r:=center+Vector3(cos(a)*sin(phi1),cos(phi1),sin(a)*sin(phi1))*scale
				var s:=center+Vector3(cos(b)*sin(phi1),cos(phi1),sin(b)*sin(phi1))*scale
				var tone:=Color.WHITE.darkened(.035*pebble)
				if lat>0:_triangle(st,p,r,q,tone)
				if lat<2:_triangle(st,q,r,s,tone)
	return st.commit()

func _instance_count() -> int:
	var result:=0
	for row:Dictionary in _active.values():result+=row.reeds.size()+row.pebbles.size()
	return result

func diagnostics() -> Dictionary:
	var result:Dictionary=_metrics.duplicate()
	result.merge({"active_reaches":_active.size(),"instances":_instance_count(),"queued_reaches":_wanted.size(),"building":not _job.is_empty(),"maximum_instances":MAX_REACHES*CANDIDATES,"colliders":0,"soft_budget_usec":WORK_BUDGET_USEC,"max_steps_per_frame":MAX_STEPS})
	return result

func _cancel_job() -> void:
	if _job.is_empty():return
	var node:Node3D=_job.get("node")
	_job.clear()
	if is_instance_valid(node):node.free()
	_metrics.cancelled+=1

func clear() -> void:
	_cancel_job()
	for row:Dictionary in _active.values():
		var node:Node3D=row.node
		if is_instance_valid(node):
			if node.get_parent()==self:remove_child(node)
			node.queue_free()
	_active.clear();_wanted.clear();_clock=1.0

func _exit_tree() -> void:
	_cancel_job();_active.clear();_wanted.clear();_ground_ready=Callable();_viewer=null
