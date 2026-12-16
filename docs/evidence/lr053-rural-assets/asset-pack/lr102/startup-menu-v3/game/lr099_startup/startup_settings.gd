extends RefCounted
## Separate boot settings ownership. Never opens or writes a world checkpoint.
const PolicyScript = preload("res://game/lr099_startup/startup_policy.gd")
const BASE := "user://orom-startup-settings-v1"
const LEGACY := "user://orom.cfg"
const FORMAT := "orom.startup.settings/1"
const MAX_TEXT := 4096
const MAX_GENERATION := 2147483646
var policy = PolicyScript.new()
var _base: String = BASE
var _read_legacy := true

func set_fixture_namespace(suffix: String) -> bool:
	# Native QA uses a suffix, never a path; production never invokes this.
	if suffix.is_empty() or suffix.length()>16:
		return false
	for i: int in range(suffix.length()):
		var c: int = suffix.unicode_at(i)
		if not ((c>=48 and c<=57) or (c>=97 and c<=122)):
			return false
	_base = BASE + "-qa-" + suffix
	_read_legacy = false
	return true

func _probe_file(path: String) -> Dictionary:
	var folder := DirAccess.open(path.get_base_dir())
	if folder==null or folder.is_link(path.get_file()) or DirAccess.dir_exists_absolute(path):
		return {"present":true,"readable":false,"raw":""}
	if not FileAccess.file_exists(path):
		return {"present":false,"readable":true,"raw":""}
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null or file.get_length()>MAX_TEXT:
		return {"present":true,"readable":false,"raw":""}
	var length: int = file.get_length()
	var bytes: PackedByteArray = file.get_buffer(length)
	if bytes.size()!=length:
		return {"present":true,"readable":false,"raw":""}
	var raw: String = bytes.get_string_from_utf8()
	if raw.to_utf8_buffer()!=bytes:
		return {"present":true,"readable":false,"raw":""}
	return {"present":true,"readable":true,"raw":raw}

func _read_small(path: String) -> String:
	return str(_probe_file(path)["raw"])

func _pack(generation: int, payload: String) -> String:
	return JSON.stringify({"schema":FORMAT,"generation":generation,"payload":payload,"sha256":payload.sha256_text()},"",true,true)


func read_record(raw: String) -> Dictionary:
	var value: Variant = JSON.parse_string(raw)
	if not value is Dictionary:
		return {}
	if str(value.get("schema","")) != FORMAT or value.size()!=4:
		return {}
	var rev: Variant = value.get("generation")
	if not (rev is int or rev is float):
		return {}
	if not is_finite(float(rev)) or float(rev)!=floorf(float(rev)) or float(rev)<1.0 or float(rev)>float(MAX_GENERATION):
		return {}
	var payload: Variant = value.get("payload")
	var expected: Variant = value.get("sha256")
	if not payload is String or not expected is String or str(payload).sha256_text()!=str(expected):
		return {}
	if raw!=_pack(int(rev),str(payload)):
		return {} # Duplicate/ambiguous envelope JSON is not our sealed generation.
	var profile: Variant = JSON.parse_string(str(payload))
	if not profile is Dictionary:
		return {}
	var settings: Dictionary = policy.normalise(profile,true)
	if settings.is_empty() or str(payload)!=JSON.stringify(settings,"",true,true):
		return {} # A checksum alone does not allow duplicate profile fields or alternate types.
	return {"generation":int(rev),"settings":settings,"digest":expected}

func _inspect() -> Dictionary:
	var first_path: String = _base+".a"
	var second_path: String = _base+".b"
	var slot_a: Dictionary = _probe_file(first_path)
	var slot_b: Dictionary = _probe_file(second_path)
	var one: String = slot_a["raw"]
	var two: String = slot_b["raw"]
	var a: Dictionary = read_record(one)
	var b: Dictionary = read_record(two)
	var has_a: bool = bool(slot_a["present"])
	var has_b: bool = bool(slot_b["present"])
	var wrong_a: bool = has_a and a.is_empty()
	var wrong_b: bool = has_b and b.is_empty()
	var protected_input: bool = not bool(slot_a["readable"]) or not bool(slot_b["readable"])
	# Unknown-schema, inaccessible or oversized inputs are not owned corrupt generations.
	for raw: String in [one,two]:
		var meta: Variant = JSON.parse_string(raw)
		if meta is Dictionary and meta.has("schema") and str(meta["schema"])!=FORMAT:
			protected_input = true
	var preimages: Array = [slot_a,slot_b]
	if a.is_empty() and b.is_empty():
		return {"writable":not protected_input and not (has_a or has_b),"preimages":preimages,
			"message":"settings_protected" if protected_input else ("settings_default" if has_a or has_b else "")}
	if not a.is_empty() and not b.is_empty() and a["generation"]==b["generation"] and a["digest"]!=b["digest"]:
		return {"writable":false,"preimages":preimages,"message":"settings_protected"}
	var use_a: bool = b.is_empty() or (not a.is_empty() and int(a["generation"])>=int(b["generation"]))
	var winner: Dictionary = a if use_a else b
	return {"writable":not protected_input,"message":"settings_protected" if protected_input else ("settings_recovered" if (wrong_a or wrong_b) else ""),
		"preimages":preimages,"winner":winner,"active":"a" if use_a else "b"}

func _legacy() -> Dictionary:
	var profile: Dictionary = policy.defaults()
	if not _read_legacy or not FileAccess.file_exists(LEGACY):
		return profile
	var config := ConfigFile.new()
	if _read_small(LEGACY).is_empty() or config.load(LEGACY)!=OK:
		return profile
	for key: String in profile.keys():
		if key != "locale" and config.has_section_key("settings",key):
			profile[key] = config.get_value("settings",key)
	return policy.normalise(profile)

func load_profile() -> Dictionary:
	var state: Dictionary = _inspect()
	if state.has("winner"):
		return {"profile":state["winner"]["settings"],"message":str(state["message"])}
	return {"profile":_legacy(),"message":str(state["message"])}

func save_profile(profile: Dictionary) -> bool:
	# The inactive generation is the only target; re-open staging before promotion.
	var checked: Dictionary = policy.normalise(profile,true)
	if checked.is_empty():
		return false
	var state: Dictionary = _inspect()
	if not bool(state["writable"]):
		return false
	var generation: int = int(state.get("winner",{}).get("generation",0))+1
	if generation>MAX_GENERATION:
		return false
	var destination: String = _base + (".b" if str(state.get("active",""))=="a" else ".a")
	var staged: String = _base+".staged-"+str(OS.get_process_id())+"-"+str(Time.get_ticks_usec())
	var payload: String = JSON.stringify(checked,"",true,true)
	var data: String = _pack(generation,payload)
	if data.to_utf8_buffer().size()>MAX_TEXT or bool(_probe_file(staged)["present"]):
		return false
	var file := FileAccess.open(staged,FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(data)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	var verified: Dictionary = read_record(_read_small(staged))
	if error!=OK or verified.get("settings",{})!=checked or int(verified.get("generation",0))!=generation or state!=_inspect():
		DirAccess.remove_absolute(staged)
		return false
	if DirAccess.rename_absolute(staged,destination)!=OK:
		DirAccess.remove_absolute(staged)
		return false
	return read_record(_read_small(destination)).get("settings",{})==checked
