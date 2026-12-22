extends RefCounted
## App-private, bounded media and settings. No real account, location or cloud.
const MAX_MEDIA := 64
const MAX_STORAGE := 96 * 1024 * 1024
var root := "user://phone"
var location_title := "Соҳили Сарбанд"
const DEFAULT_SETTINGS := {"brightness":0.85, "volume":0.55, "vibrate":true, "dark":false, "display_name":"Меҳмон", "installed":["calculator", "notes", "flashlight"], "note":"", "reminder_minutes":0}
var settings:Dictionary=DEFAULT_SETTINGS.duplicate(true)
var media: Array[Dictionary] = []
var calls: Array[Dictionary] = []
var _serial := 0

func setup(directory := "user://phone") -> void:
	root = directory
	settings=DEFAULT_SETTINGS.duplicate(true);media.clear();calls.clear()
	DirAccess.make_dir_recursive_absolute(root+"/media")
	var file := FileAccess.open(root+"/state.json",FileAccess.READ)
	if file != null and file.get_length() < 1048576:
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			var saved: Dictionary = parsed.get("settings", {})
			for key in settings:
				if saved.has(key) and typeof(settings[key]) == typeof(saved[key]): settings[key] = saved[key]
			settings.brightness = clampf(float(settings.brightness),0.20,1.0)
			settings.volume = clampf(float(settings.volume),0.0,1.0)
			if parsed.get("calls",null) is Array:
				for item in parsed.calls.slice(-64):
					if item is Dictionary: calls.append(item)
			if parsed.get("media",null) is Array:
				for item in parsed.media:
					if item is Dictionary and _safe_media(item.get("file", "")) and FileAccess.file_exists(root+"/media/"+item.file):
						media.append(item)
	_recover_media()

func _safe_media(filename: String) -> bool:
	return filename == filename.get_file() and filename.begins_with("OROM-") and filename.get_extension() in ["jpg", "avi"]

func _recover_media() -> void:
	# A crash after media rename but before index rename must not lose a photo.
	var known := {}
	for item in media: known[item.file] = true
	for filename in DirAccess.get_files_at(root+"/media"):
		if _safe_media(filename) and not known.has(filename):
			media.append({"file":filename, "type":"video" if filename.ends_with(".avi") else "photo", "timestamp":FileAccess.get_modified_time(root+"/media/"+filename), "title":location_title})
	media.sort_custom(func(a: Dictionary,b: Dictionary): return float(a.get("timestamp",0)) > float(b.get("timestamp",0)))

func save() -> Error:
	var file := FileAccess.open(root+"/state.json.tmp",FileAccess.WRITE)
	if file == null: return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version":1,"settings":settings,"media":media,"calls":calls},"\t"))
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK: return result
	return DirAccess.rename_absolute(root+"/state.json.tmp",root+"/state.json")

func storage_bytes() -> int:
	var total := 0
	for item in media:
		var file := FileAccess.open(media_path(item),FileAccess.READ)
		if file != null: total += file.get_length()
	return total

func can_save(expected_bytes := 1048576) -> bool:
	return media.size() < MAX_MEDIA and storage_bytes()+expected_bytes <= MAX_STORAGE

func new_path(extension: String) -> String:
	_serial += 1
	return root+"/media/OROM-%d-%04d.%s" % [Time.get_unix_time_from_system(), Time.get_ticks_msec()%10000+_serial, extension]

func save_photo(image: Image, world_time: String, position: Vector3) -> Dictionary:
	if image == null or image.is_empty(): return {"error":ERR_INVALID_DATA}
	var data := image.save_jpg_to_buffer(0.91)
	if not can_save(data.size()): return {"error":ERR_OUT_OF_MEMORY}
	var path := new_path("jpg")
	var file := FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file == null: return {"error":FileAccess.get_open_error()}
	file.store_buffer(data); file.flush()
	var error := file.get_error()
	file.close()
	if error == OK: error = DirAccess.rename_absolute(path+".tmp",path)
	if error != OK: return {"error":error}
	return register_media(path,"photo",world_time,position,{"width":image.get_width(),"height":image.get_height()})

func register_media(path: String, type: String, world_time: String, at: Vector3, extra: Dictionary = {}) -> Dictionary:
	if not _safe_media(path.get_file()) or not FileAccess.file_exists(path): return {"error":ERR_FILE_NOT_FOUND}
	var item := {"file":path.get_file(),"type":type,"timestamp":Time.get_unix_time_from_system(),"title":location_title, "world_time":world_time, "world_position":[at.x,at.y,at.z]}
	item.merge(extra)
	media.push_front(item)
	var result := save()
	return {"error":result,"item":item}

func media_path(item: Dictionary) -> String:
	return root+"/media/"+str(item.get("file","")) if _safe_media(item.get("file","")) else ""

func delete_media(filename: String) -> Error:
	if not _safe_media(filename): return ERR_INVALID_PARAMETER
	var index := -1
	for i in media.size():
		if media[i].file == filename: index = i; break
	if index < 0: return ERR_FILE_NOT_FOUND
	var result := DirAccess.remove_absolute(media_path(media[index]))
	if result != OK: return result
	media.remove_at(index)
	return save()

func installed(id: String) -> bool:
	return id in settings.installed

func install(id: String, enabled: bool) -> Error:
	if id not in ["calculator","notes","flashlight","memory","breathing"]: return ERR_INVALID_PARAMETER
	if enabled and not installed(id): settings.installed.append(id)
	elif not enabled: settings.installed.erase(id)
	return save()

func log_call(name: String, state: String, peer_id: int) -> void:
	calls.push_front({"name":name,"state":state,"peer_id":peer_id,"timestamp":Time.get_unix_time_from_system()})
	while calls.size()>64: calls.pop_back()
	save()
