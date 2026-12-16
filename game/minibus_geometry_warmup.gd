extends RefCounted
## Main-thread-only staged renderer work; ordinary parking never waits for this.
## The file, per-surface typed decoding, and RID setup are separately measured.
const Data=preload("res://game/minibus_geometry_data.gd")
const Model=preload("res://game/model.gd")
const META:="orom_rohbalad_white_geometry"
const LOOKAHEAD:=126.0
const STEP_TARGET_USEC:=2000
var mode:="idle"
var _pack:Dictionary={}
var _meshes:Dictionary={}
var _part:=0
var _surface:=0
var _last_frame:=-1
var _decoded:Dictionary={}
var _stage_usec:={ "read":0, "decode":0, "commit":0 }
var _peak:=0
var _count:=0
var _over_budget:=0

func finished()->Dictionary:
	return _meshes if mode=="ready" else {}

func diagnostic()->Dictionary:
	return {"state":mode,"ready_parts":_meshes.size(),"scheduler_step_peak_usec":_peak,
		"steps":_count,"over_target":_over_budget,"elapsed_by_stage_usec":_stage_usec.duplicate()}

func step(frame:int)->void:
	if not Thread.is_main_thread() or frame==_last_frame or mode in ["ready","original"]:return
	_last_frame=frame
	var t:=Time.get_ticks_usec()
	var stage:="read" if mode=="idle" else ("decode" if _decoded.is_empty() else "commit")
	match stage:
		"read":
			var size:=FileAccess.get_size(Data.FILE)
			if size<=0 or size>Data.MAX_FILE:
				mode="original"
			else:
				var resource:=ResourceLoader.load(Data.FILE,"Resource",ResourceLoader.CACHE_MODE_IGNORE_DEEP)
				if resource==null:
					mode="original"
				else:
					var list:=Data.packet_index(resource)
					if list.is_empty():mode="original"
					else:_pack=list;mode="build"
		"decode":
			var chunks:Array=_pack[Data.PARTS[_part]]
			_decoded=Data.decode(chunks[_surface])
			if _decoded.is_empty():_abort()
		"commit":
			var name:String=Data.PARTS[_part]
			var mesh:=_meshes.get(name) as ArrayMesh
			if mesh==null:
				mesh=ArrayMesh.new()
				_meshes[name]=mesh
			var kind:String=_decoded.kind
			if mesh.surface_find_by_name(kind)>=0:
				_abort()
			else:
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,_decoded.arrays)
				if mesh.get_surface_count()!=_surface+1:
					_abort()
				else:
					var m:=Model.new().material(kind)
					if kind=="reflector":m.resource_name="Clear lamp reflector"
					if kind=="stop":m.resource_name="Red lamp"
					mesh.surface_set_material(_surface,m)
					mesh.surface_set_name(_surface,kind)
					_decoded.clear();_surface+=1
					var chunks:Array=_pack[name]
					if _surface==chunks.size():_part+=1;_surface=0
					if _part==Data.PARTS.size():
						mode="ready";_pack.clear()
	var elapsed:=Time.get_ticks_usec()-t
	_stage_usec[stage]+=elapsed
	_peak=maxi(_peak,elapsed);_count+=1
	if elapsed>STEP_TARGET_USEC:_over_budget+=1

func _abort()->void:
	mode="original"
	_pack.clear()
	_decoded.clear()
	_meshes.clear()
