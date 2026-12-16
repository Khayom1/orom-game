extends RefCounted
## External owner/fixture lease gate for the explicit Linux desktop scene.
## The application never creates a lease, probes a real home, or grants itself the native seat.
const BASE_HEAD := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const ARBITER_HEAD := "275b2df76fc5875f0e5bba9d1c5024011918ff3a"
const PARENT_TREE := "dda628bacba165064d0129dd28c5d85759608018"
const ROOT_PREFIX := "/tmp/orom-lr103-desktop-"
const LEASE_KEYS := ["schema","source_head","arbiter","parent_tree","root_id","lease_id","profile_scope","nonce",
	"fixture_pid","expires_unix","fixture_only","exclusive","world_read_only","user_dir","epoch","continue_proof_sha256",
	"candidate_commit","candidate_tree","candidate_manifest_sha256","project_root"]
const CRITICAL := ["project.godot","game/main.tscn","game/main.gd","game/product_world.gd","game/world_save.gd",
	"game/lr102_startup_input_gate.gd","game/village_start_adapter.gd","game/village_start_policy.gd","game/lr103_legacy/legacy_relationships_bridge.gd",
	"game/lr099_startup/startup_menu.tscn","game/lr099_startup/startup_menu.gd","game/lr099_startup/startup_policy.gd","game/lr099_startup/startup_flow.gd",
	"game/lr099_startup/startup_settings.gd","game/lr103_solo/solo_receiver.gd","game/lr103_solo/solo_receiver_policy.gd",
	"game/lr103_desktop/desktop_entry.tscn","game/lr103_desktop/desktop_entry.gd","game/lr103_desktop/desktop_lease.gd","game/lr103_desktop/desktop_solo_broker.gd"]

var root: String = ""
var user_dir: String = ""
var record: Dictionary = {}
var _lease_sha: String = ""
var _critical_pins: Dictionary = {}
var _deadline_ticks: int = 0
var _assembly_receipt_sha: String = ""

static func hex_value(value: Variant, lo: int, hi: int) -> bool:
	if not value is String or value.length()<lo or value.length()>hi:
		return false
	for i: int in range(value.length()):
		if not "0123456789abcdef".contains(value[i]):
			return false
	return true

static func number(value: Variant, limit: int) -> bool:
	if not value is String or value.is_empty() or value.length()>12:
		return false
	for i: int in range(value.length()):
		if not "0123456789".contains(value[i]):
			return false
	return str(int(value))==value and int(value)>0 and int(value)<=limit

static func slot_path(slot: String) -> String:
	if slot=="default":
		return "user://OROM-world-v2.save"
	for i: int in range(1,9):
		if slot=="%02d" % i:
			return "user://OROM-world-v2-slot-%02d.save" % i
	return ""

static func keys_match(d: Dictionary, names: Array) -> bool:
	if d.size()!=names.size():
		return false
	for k: String in names:
		if not d.has(k):
			return false
	return true

func _anchored_directory(path: String) -> bool:
	if not path.begins_with(root+"/") or path.simplify_path()!=path:
		return false
	var location: String = root
	for component: String in path.trim_prefix(root+"/").split("/",false):
		var directory := DirAccess.open(location)
		if directory==null or component in [".",".."] or directory.is_link(component):
			return false
		location = location.path_join(component)
		if not DirAccess.dir_exists_absolute(location):
			return false
	return location==path

func _bounded_bytes(base: String, leaf: String, limit: int) -> PackedByteArray:
	if leaf.is_empty() or leaf.contains("/") or leaf.contains("\\") or leaf in [".",".."]:
		return PackedByteArray()
	var directory := DirAccess.open(base)
	if directory==null or directory.is_link(leaf) or directory.dir_exists(leaf):
		return PackedByteArray()
	var f := FileAccess.open(base.path_join(leaf),FileAccess.READ)
	if f==null or f.get_length()<=0 or f.get_length()>limit:
		return PackedByteArray()
	var result: PackedByteArray = f.get_buffer(f.get_length())
	if result.size()!=f.get_length():
		return PackedByteArray()
	return result

func _document(data: PackedByteArray) -> Dictionary:
	if data.is_empty():
		return {}
	var text: String = data.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or JSON.stringify(parsed,"",true,true)!=text:
		return {}
	return parsed

func _roots_valid() -> bool:
	var t := DirAccess.open("/tmp")
	if t==null or t.is_link(root.get_file()) or not DirAccess.dir_exists_absolute(root):
		return false
	for binding: Array in [["HOME","home"],["XDG_DATA_HOME","data"],["XDG_CONFIG_HOME","config"],["XDG_CACHE_HOME","cache"]]:
		var child: String = root.path_join(str(binding[1]))
		if OS.get_environment(str(binding[0]))!=child or not _anchored_directory(child):
			return false
	var current: String = ProjectSettings.globalize_path("user://").trim_suffix("/")
	var actual: String = OS.get_user_data_dir().trim_suffix("/")
	return actual==user_dir and current==actual and user_dir.begins_with(root.path_join("data")+"/") and _anchored_directory(user_dir)

func _candidate_root(path: Variant) -> String:
	if not path is String or path.simplify_path()!=path or not path.ends_with("/orom-managed-desktop-source/project"):
		return ""
	var project: String = ProjectSettings.globalize_path("res://").trim_suffix("/")
	if project!=path:
		return ""
	var active: String = project.get_base_dir()
	var scratch: String = active.get_base_dir()
	if scratch.get_base_dir()!="/tmp" or not scratch.get_file().begins_with("orom-lr103."):
		return ""
	var tag: String = scratch.get_file().trim_prefix("orom-lr103.")
	if tag.length()<8 or tag.length()>32:
		return ""
	for i: int in range(tag.length()):
		if not "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_".contains(tag[i]):
			return ""
	var t := DirAccess.open("/tmp")
	var s := DirAccess.open(scratch)
	var a := DirAccess.open(active)
	if t==null or s==null or a==null or t.is_link(scratch.get_file()) or s.is_link(active.get_file()) or a.is_link("project"):
		return ""
	return active

func _check_initial_candidate(h: Dictionary) -> bool:
	if not hex_value(h.candidate_commit,40,40) or not hex_value(h.candidate_tree,40,40) or not hex_value(h.candidate_manifest_sha256,64,64):
		return false
	var base: String = _candidate_root(h.project_root)
	if base.is_empty():
		return false
	var body: PackedByteArray = _bounded_bytes(base,"assembly-receipt.json",32768)
	var contents: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not contents is Dictionary or contents.get("schema")!="orom.lr103.exact-managed-desktop-source/1" \
			or contents.get("parent_tree")!=PARENT_TREE or contents.get("stage_tree")!=h.candidate_tree \
			or contents.get("project_manifest_sha256")!=h.candidate_manifest_sha256 or contents.get("default_entry_changed")!=false \
			or contents.get("managed_writer_admitted")!=false:
		return false
	var manifest: PackedByteArray = _bounded_bytes(base,"source-manifest.json",450000)
	if manifest.is_empty() or manifest.get_string_from_utf8().sha256_text()!=h.candidate_manifest_sha256:
		return false
	var parsed: Variant = JSON.parse_string(manifest.get_string_from_utf8())
	if not parsed is Dictionary or parsed.get("tree")!=h.candidate_tree or not parsed.get("files") is Dictionary:
		return false
	for path: String in CRITICAL:
		var expected: Variant = parsed["files"].get(path)
		if not expected is Dictionary or not hex_value(expected.get("sha256"),64,64):
			return false
		_critical_pins[path]=expected["sha256"]
	_assembly_receipt_sha=body.get_string_from_utf8().sha256_text()
	return _verify_critical_sources(str(h.project_root))

func _verify_critical_sources(project: String) -> bool:
	if _critical_pins.size()!=CRITICAL.size() or _candidate_root(project).is_empty():
		return false
	for path: String in CRITICAL:
		var current: String = project
		var components: PackedStringArray = path.split("/",false)
		for index: int in range(components.size()-1):
			var directory := DirAccess.open(current)
			if directory==null or directory.is_link(components[index]) or not directory.dir_exists(components[index]):
				return false
			current=current.path_join(components[index])
		var bytes: PackedByteArray = _bounded_bytes(current,components[-1],262144)
		var ctx := HashingContext.new()
		if bytes.is_empty() or ctx.start(HashingContext.HASH_SHA256)!=OK or ctx.update(bytes)!=OK \
				or ctx.finish().hex_encode()!=_critical_pins[path]:
			return false
	return true

func critical_sources_current() -> bool:
	return not record.is_empty() and _verify_critical_sources(str(record["project_root"]))

func open_from_desktop() -> bool:
	if not record.is_empty() or OS.get_name()!="Linux" or DisplayServer.get_name()=="headless":
		return false
	for opt: String in OS.get_cmdline_args():
		if opt in ["--editor","--headless","--smoke-test","--visual-test","--android-test","--inspect","--inspection"]:
			return false
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if user_args.size()!=2 or user_args[0]!="--orom-managed-desktop" or not hex_value(user_args[1],32,64):
		return false
	root=OS.get_environment("OROM_LR103_DESKTOP_ROOT")
	if not root.begins_with(ROOT_PREFIX) or not hex_value(root.trim_prefix(ROOT_PREFIX),16,32):
		return false
	user_dir=OS.get_user_data_dir().trim_suffix("/")
	if not _roots_valid():
		return false
	var data: PackedByteArray = _bounded_bytes(root,"entry-lease.json",8192)
	var h: Dictionary = _document(data)
	if not keys_match(h,LEASE_KEYS) or h.schema!="orom.lr103.desktop-lease/1":
		return false
	if h.source_head!=BASE_HEAD or h.arbiter!=ARBITER_HEAD or h.parent_tree!=PARENT_TREE or h.user_dir!=user_dir \
			or h.nonce!=user_args[1] or h.fixture_pid!=str(OS.get_process_id()) or not number(h.epoch,2147483647):
		return false
	for k: String in ["fixture_only","exclusive","world_read_only"]:
		if not h[k] is bool or not h[k]:
			return false
	for k: String in ["root_id","lease_id","profile_scope"]:
		if not hex_value(h[k],32,64):
			return false
	if not h.continue_proof_sha256 is String or not h.continue_proof_sha256.is_empty():
		return false # Terminal Continue hold: no independently bound native fixture in this shell.
	var now: int = int(Time.get_unix_time_from_system())
	if not number(h.expires_unix,999999999999) or int(h.expires_unix)<=now or int(h.expires_unix)-now>900:
		return false
	var current_dir: Dictionary = _names()
	if current_dir.is_empty() or current_dir.has("orom.cfg") or not _check_initial_candidate(h):
		return false # Never let the otherwise stock ConfigFile load a prior owner profile.
	record=h
	_deadline_ticks=Time.get_ticks_msec()+(int(h.expires_unix)-now)*1000
	_lease_sha=data.get_string_from_utf8().sha256_text()

	return true

func alive() -> bool:
	if record.is_empty() or not _roots_valid() or Time.get_ticks_msec()>=_deadline_ticks or int(Time.get_unix_time_from_system())>=int(record.expires_unix):
		return false
	var data: PackedByteArray = _bounded_bytes(root,"entry-lease.json",8192)
	if data.is_empty() or data.get_string_from_utf8().sha256_text()!=_lease_sha:
		return false
	var candidate: String = _candidate_root(record.project_root)
	if candidate.is_empty() or _bounded_bytes(candidate,"assembly-receipt.json",32768).get_string_from_utf8().sha256_text()!=_assembly_receipt_sha:
		return false

	var names: Dictionary = _names()
	return not names.is_empty() and not names.has("orom.cfg")

func _names() -> Dictionary:
	if user_dir.is_empty():
		return {}
	var directory := DirAccess.open(user_dir)
	if directory==null:
		return {}
	directory.include_hidden=true
	if directory.list_dir_begin()!=OK:
		return {}
	var names: Dictionary = {"@scan":true}
	var count := 0
	while true:
		var filename: String = directory.get_next()
		if filename.is_empty():
			break
		count+=1
		if count>128:
			directory.list_dir_end()
			return {}
		if filename in [".",".."]:
			continue
		var key: String = filename.to_lower()
		if names.has(key) or directory.is_link(filename):
			directory.list_dir_end()
			return {}
		names[key]={"name":filename,"directory":directory.current_is_dir()}
	directory.list_dir_end()
	return names

func _optional_resident_data(names: Dictionary) -> bool:
	for k: String in names.keys():
		if k.begins_with("orom-life.cfg") or k.begins_with("orom-village.json"):
			return true
	return false

func _selected_names(names: Dictionary, basename: String) -> bool:
	var base: String = basename.to_lower()
	for n: String in names.keys():
		if n==base or n.begins_with(base+"."):
			return true
	return false

func storage(intent: String, selected: String) -> Dictionary:
	if not alive() or slot_path(selected).is_empty():
		return {}
	var names: Dictionary = _names()
	if names.is_empty():
		return {}
	var basename: String = slot_path(selected).trim_prefix("user://")
	if intent=="new":
		if selected=="default" or _selected_names(names,basename):
			return {}
		return {"classification":"empty","checkpoint_name":"","checkpoint_sha256":"","relationship":"none_proven",
			"artifact_sha256":"","retained_households":true,"native_checkpoint_validated":false,"read_only":true,"continuity_bound":false}
	return {} # Continue broker cannot construct a stock validation assertion.

func empty_fixture_status() -> bool:
	if not alive():
		return false
	var observed: Dictionary = _names()
	if observed.is_empty() or _optional_resident_data(observed):
		return false
	for name: String in observed.keys():
		if name.begins_with("orom-world-v2"):
			return false
	return true

func first_empty_numbered() -> String:
	for i: int in range(1,9):
		var candidate: String = "%02d" % i
		if not storage("new",candidate).is_empty():
			return candidate
	return ""

