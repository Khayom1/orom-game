extends RefCounted
## Local solo continuation only. Never loads saved resources or Object variants.
const PATH := "user://orom-district-solo-v1.json"
const MAX_BYTES := 98304 # up to 16 bounded condition records, no unbounded reads
const MAX_CARS := 16 # bounded per-model ordered roster; old snapshots stay valid
const FORMAT := 1
const _ZERO := [0.0, 0.0, 0.0]

static func valid_save(path:String=PATH)->bool:
	return not read_save(path).is_empty()

static func read_save(path:String=PATH)->Dictionary:
	var raw:=_read_bytes(path)
	if raw.is_empty():return {}
	var envelope:Variant=JSON.parse_string(raw.get_string_from_utf8())
	if not envelope is Dictionary:return {}
	if envelope.get("version",0)!=FORMAT or not envelope.get("data") is String or not envelope.get("sha256") is String:return {}
	var data:String=envelope.data
	if data.sha256_text()!=envelope.sha256:return {}
	return validate(JSON.parse_string(data))

static func save(value:Dictionary,path:String=PATH)->Error:
	var state:=validate(value)
	if state.is_empty():return ERR_INVALID_DATA
	var payload:=JSON.stringify(state,"",true,true)
	var encoded:=JSON.stringify({"version":FORMAT,"data":payload,"sha256":payload.sha256_text()}).to_utf8_buffer()
	return _atomic_write(path,encoded)

static func preserve_previous(path:String=PATH)->Error:
	# Keep the current checkpoint intact throughout New Game and its loading.
	# An archive is written before loading (not overwriting an earlier archive).
	if not FileAccess.file_exists(path):return OK
	var data:=_read_bytes(path)
	if data.is_empty():return ERR_FILE_CANT_READ
	var folder:=path.get_base_dir().path_join("solo-archives")
	var mkdir:=DirAccess.make_dir_recursive_absolute(folder)
	if mkdir!=OK and mkdir!=ERR_ALREADY_EXISTS:return mkdir
	var base:=folder.path_join("solo-"+data.hex_encode().sha256_text()) # stable identity, even across seconds
	var archive:=base+".json"
	if FileAccess.file_exists(archive) and _read_bytes(archive)==data:return OK
	var suffix:=0
	while FileAccess.file_exists(archive):
		suffix+=1
		archive=base+"-%d.json"%suffix
	return _atomic_write(archive,data)

static func _read_bytes(path:String)->PackedByteArray:
	if not FileAccess.file_exists(path):return PackedByteArray()
	var input:=FileAccess.open(path,FileAccess.READ)
	if input==null or input.get_length()<=0 or input.get_length()>MAX_BYTES:return PackedByteArray()
	return input.get_buffer(input.get_length())

static func _atomic_write(path:String,data:PackedByteArray)->Error:
	if data.is_empty() or data.size()>MAX_BYTES:return ERR_INVALID_DATA
	var temp:=path+".new"
	var file:=FileAccess.open(temp,FileAccess.WRITE)
	if file==null:return FileAccess.get_open_error()
	file.store_buffer(data)
	file.flush()
	var result:=file.get_error()
	file.close()
	if result==OK and _read_bytes(temp)!=data:result=ERR_FILE_CANT_WRITE
	if result==OK:result=DirAccess.rename_absolute(temp,path)
	if result!=OK:DirAccess.remove_absolute(temp)
	return result

static func values(v:Vector3)->Array:
	return [v.x,v.y,v.z]

static func vector(raw:Variant)->Vector3:
	return Vector3(float(raw[0]),float(raw[1]),float(raw[2])) if raw is Array and raw.size()==3 else Vector3.INF

static func _num(raw:Variant,cap:float)->bool:
	return (raw is float or raw is int) and is_finite(float(raw)) and absf(float(raw))<=cap

static func _tuple(raw:Variant,cap:float)->bool:
	if not raw is Array or raw.size()!=3:return false
	return _num(raw[0],cap) and _num(raw[1],cap) and _num(raw[2],cap)

static func _point(raw:Variant)->bool:
	return _tuple(raw,20000.) and absf(float(raw[1]))<=4000.

static func _id(raw:Variant)->bool:
	if not raw is String or raw.is_empty() or raw.length()>72:return false
	for i in raw.length():
		var c:int=raw.unicode_at(i)
		if not ((c>=97 and c<=122) or (c>=48 and c<=57) or c==95 or c==45):return false
	return true

static func _small_integer(raw:Variant,lo:int,hi:int)->bool:
	return _num(raw,float(hi+1)) and float(raw)==float(int(raw)) and int(raw)>=lo and int(raw)<=hi

static func validate(raw:Variant)->Dictionary:
	if not raw is Dictionary:return {}
	if raw.get("district","") not in ["panj","yozgand"] or not _point(raw.get("foot")):return {}
	if not _num(raw.get("yaw"),TAU) or not _num(raw.get("pitch"),2.0):return {}
	if not _tuple(raw.get("velocity",_ZERO),150.) or not raw.get("sitting",false) is bool or not raw.get("first_person",false) is bool:return {}
	if not _num(raw.get("clock",0.),31_536_000.) or float(raw.get("clock",0.))<0.:return {}
	if not raw.get("crouching",false) is bool:return {}
	var cars:Variant=raw.get("cars",[])
	if not cars is Array or cars.size()>MAX_CARS:return {}
	var clean_cars:Array[Dictionary]=[]
	var identities:Dictionary={}
	for car:Variant in cars:
		if not car is Dictionary:return {}
		var id:Variant=car.get("id")
		var basis:Variant=car.get("basis")
		if not _id(id) or identities.has(id) or not _point(car.get("at")) or not _point(car.get("origin")):return {}
		if not _num(car.get("yaw"),TAU) or not basis is Array or basis.size()!=3:return {}
		for axis:Variant in basis:
			if not _tuple(axis,1.001):return {}
		var b:=Basis(vector(basis[0]),vector(basis[1]),vector(basis[2]))
		if absf(b.determinant()-1.)>.035 or not b.is_equal_approx(b.orthonormalized()):return {}
		if (vector(car.at)-vector(car.origin)).length_squared()>16.:return {}
		if not _tuple(car.get("linear",_ZERO),125.) or not _tuple(car.get("angular",_ZERO),36.):return {}
		if not _small_integer(car.get("beam",0),0,2) or not car.get("interior",false) is bool:return {}
		if not _small_integer(car.get("gear",0),-1,2) or not car.get("engine",false) is bool:return {}
		var condition:Variant=car.get("condition","")
		if not condition is String or condition.length()>4096 or not (condition.length()%2==0):return {}
		if not condition.is_empty():
			for ch in condition:
				if ch not in "0123456789abcdef":return {}
		identities[id]=true
		clean_cars.append({"id":id,"at":car.at,"origin":car.origin,"basis":basis,"yaw":car.yaw,"linear":car.get("linear",_ZERO),"angular":car.get("angular",_ZERO),"beam":int(car.get("beam",0)),"condition":condition,"interior":car.get("interior",false),"engine":car.get("engine",false),"gear":int(car.get("gear",0))})
	var occupied:Variant=raw.get("occupied","")
	var seat:Variant=raw.get("seat",-1)
	if not occupied is String or not _small_integer(seat,-1,3):return {}
	if (occupied.is_empty() and int(seat)!=-1) or (not occupied.is_empty() and (not identities.has(occupied) or int(seat)<0)):return {}
	return {"district":raw.district,"foot":raw.foot,"yaw":float(raw.yaw),"pitch":float(raw.pitch),"velocity":raw.get("velocity",_ZERO),"sitting":raw.get("sitting",false),"first_person":raw.get("first_person",false),"cars":clean_cars,"occupied":occupied,"seat":int(seat),"clock":float(raw.get("clock",0.)),"crouching":raw.get("crouching",false)}
