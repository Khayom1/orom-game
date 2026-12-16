extends RefCounted
## Prebuilt, art-only resources; no collision, actor, network or save state.
## One bounded ResourceLoader queue, even if a Main scene is replaced.
const DIRECTORY:="res://assets/rural_vehicle/parking_art/"
const TEMPLATE_VERSION:=1
const PROCEDURAL:=["sedan","hatchback","minibus","light_truck"]
const REQUEST_LIMIT:=2
const KEEP_LIMIT:=6
const KEY_META:="parking_art_recipe"
const SCENE_META:="parking_art_scene"
static var _pending:Dictionary={}
static var _ready:Dictionary={}
static var _missing:Dictionary={}
static var _age:Dictionary={}
var pending_peak:=0
var resident_peak:=0
var asks:=0
var misses:=0
var loads:=0
var wait_peak_ms:=0
var pump_peak_usec:=0

static func key(kind:String,swatch:String)->String:
	return kind+"_"+swatch if kind in PROCEDURAL else ""

static func resource_path(recipe:String)->String:
	return DIRECTORY+recipe+".scn"

static func valid_template_header(container:Node3D,recipe:String,kind:String)->bool:
	return container.get_meta("template_schema",0)==TEMPLATE_VERSION \
		and container.get_meta("recipe","")==recipe and container.get_meta("vehicle_kind","")==kind

static func _detach_template_ownership(node:Node)->void:
	# PackedScene owns only the serialized art. A newly attached live car
	# must not carry references to the temporary owner it is replacing.
	node.owner=null
	for child in node.get_children():_detach_template_ownership(child)

static func adopted_shell(host:Node3D,kind:String,shell_name:String,hub_names:Array)->Node3D:
	if not is_instance_valid(host) or not host.has_meta(SCENE_META):return null
	var template:=host.get_meta(SCENE_META) as PackedScene
	if template==null:return null
	var instance:=template.instantiate()
	if not instance is Node3D:
		if is_instance_valid(instance):instance.free()
		return null
	var holder:=instance as Node3D
	var recipe:=str(host.get_meta(KEY_META,""))
	if not valid_template_header(holder,recipe,kind):
		holder.free();return null
	var shell:=holder.get_node_or_null(shell_name) as Node3D
	if shell==null or holder.get_child_count()!=hub_names.size()+1:
		holder.free();return null
	var hubs:Array[Node3D]=[]
	for name in hub_names:
		var hub:=holder.get_node_or_null(str(name)) as Node3D
		if hub==null:
			holder.free();return null
		hubs.append(hub)
	_detach_template_ownership(shell)
	holder.remove_child(shell);host.add_child(shell)
	for hub in hubs:
		_detach_template_ownership(hub)
		holder.remove_child(hub);host.add_child(hub);host.wheels.append(hub)
	holder.free()
	host.set_meta("parking_art_template_used",true)
	return shell

static func adopted_compact(host:Node3D,target:Node3D,kind:String)->bool:
	if not is_instance_valid(host) or not host.has_meta(SCENE_META):return false
	var template:=host.get_meta(SCENE_META) as PackedScene
	if template==null:return false
	var instance:=template.instantiate()
	if not instance is Node3D:
		if is_instance_valid(instance):instance.free()
		return false
	var holder:=instance as Node3D
	var recipe:=str(host.get_meta(KEY_META,""))
	var shell:=holder.get_node_or_null("CompactArt") as Node3D
	if not valid_template_header(holder,recipe,kind) or shell==null or holder.get_child_count()!=1:
		holder.free();return false
	for name in ["Body","DoorFL","DoorFR","DoorRL","DoorRR","Hood","Tailgate",
			"WheelFL","WheelFR","WheelRL","WheelRR","Steering","WiperL","WiperR"]:
		if shell.get_node_or_null(name)==null:
			holder.free();return false
	for piece in shell.get_children():
		_detach_template_ownership(piece)
		shell.remove_child(piece);target.add_child(piece)
	holder.free()
	host.set_meta("parking_art_template_used",true)
	return true

func state(recipe:String)->String:
	if recipe.is_empty() or _missing.has(recipe):return "original"
	if _ready.has(recipe):return "cached"
	return "waiting"

func get_scene(recipe:String)->PackedScene:
	if not _ready.has(recipe):return null
	_age[recipe]=Time.get_ticks_msec()
	return _ready[recipe]

func pump(recipes:Array[String])->void:
	var start:=Time.get_ticks_usec()
	var now:=Time.get_ticks_msec()
	for recipe:String in _pending.keys():
		var path:=resource_path(recipe)
		var state_:int=ResourceLoader.load_threaded_get_status(path)
		if state_==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
		wait_peak_ms=maxi(wait_peak_ms,now-int(_pending[recipe]))
		_pending.erase(recipe)
		if state_==ResourceLoader.THREAD_LOAD_LOADED:
			# Only retrieve a finished job. This API would block if still pending.
			var packed:=ResourceLoader.load_threaded_get(path) as PackedScene
			if packed!=null:
				_ready[recipe]=packed;_age[recipe]=now;loads+=1
				continue
		_missing[recipe]=true;misses+=1
	for recipe in recipes:
		if _ready.has(recipe):_age[recipe]=now;continue
		if recipe.is_empty() or _pending.has(recipe) or _missing.has(recipe):continue
		if _pending.size()>=REQUEST_LIMIT:break
		var path:=resource_path(recipe)
		if not ResourceLoader.exists(path,"PackedScene"):
			_missing[recipe]=true;misses+=1
			continue
		var outcome:=ResourceLoader.load_threaded_request(path,"PackedScene",false)
		if outcome==OK:
			_pending[recipe]=now;asks+=1
		else:
			_missing[recipe]=true;misses+=1
	while _ready.size()>KEEP_LIMIT:
		var oldest:=""
		for recipe:String in _ready:
			if oldest.is_empty() or int(_age[recipe])<int(_age[oldest]):
				oldest=recipe
		_ready.erase(oldest);_age.erase(oldest)
	pending_peak=maxi(pending_peak,_pending.size())
	resident_peak=maxi(resident_peak,_ready.size())
	pump_peak_usec=maxi(pump_peak_usec,Time.get_ticks_usec()-start)

func diagnostic()->Dictionary:
	return {"requests":asks,"finished":loads,"fallbacks":misses,"loaded_now":_ready.size(),
		"request_peak":pending_peak,"resident_peak":resident_peak,
		"loader_wait_peak_ms":wait_peak_ms,"pump_main_peak_usec":pump_peak_usec}
