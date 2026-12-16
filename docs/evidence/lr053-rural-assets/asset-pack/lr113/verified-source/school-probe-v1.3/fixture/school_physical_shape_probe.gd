extends RefCounted
## Standalone, unhooked LR106 source. No scene, processing, cached result, injected
## query or mount. A future independently approved external fixture may call once
## from the existing New owner's physics tick. Nothing in the exact stage loads this.

const STOCK_HEAD := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const ENTRY_TREE := "0c9a617ddb9370a54f001a933ec18acb758b7b3f"
const ENTRY_MANIFEST := "ac49d4be5af92c5657bf055729b1b4654aa895a056d88ff9098156fb5d1b1b8f"
const ENTRY_SCENE := "res://game/lr103_desktop/desktop_entry.tscn"
const ENTRY_SRC := "res://game/lr103_desktop/desktop_entry.gd"
const LEASE_SRC := "res://game/lr103_desktop/desktop_lease.gd"
const BROKER_SRC := "res://game/lr103_desktop/desktop_solo_broker.gd"
const RECEIVER_SRC := "res://game/lr103_solo/solo_receiver.gd"
const MAIN_SCENE := "res://game/main.tscn"
const MAIN_SRC := "res://game/main.gd"
const SAVE_SRC := "res://game/world_save.gd"
const INPUT_SRC := "res://game/lr102_startup_input_gate.gd"
const PRODUCT_SRC := "res://game/product_world.gd"
const STREAM_SRC := "res://game/world_stream.gd"
const RURAL_SRC := "res://game/rural_world.gd"
const LAYOUT_SRC := "res://game/rural_layout.gd"
const PLAYER_SRC := "res://game/player.gd"
const LIFE_SRC := "res://game/living_world.gd"
const VILLAGE_SRC := "res://game/village_residents.gd"

const PINS := {
	"res://project.godot": "6f8f99ac1eefe74376b7a4028d3c80fa36153d45e609c417357b8970bed64549",
	ENTRY_SCENE: "679e3dfaf499d5179952e12e69047b2520fd6efdc6539871bed749dcdfd26488",
	ENTRY_SRC: "8e9aa2aa70adb96cf1afc995e1c52198aab76871166b6c18c709f062810b4612",
	LEASE_SRC: "9ac58000f51a76b8ba8529c7b37ac6d1e834d46a5ca0e70bf24e4de63c2907b2",
	BROKER_SRC: "18f0f0b0d29bbd676c70f666e341596d43dbedea15cda4687f2754d13d46a295",
	RECEIVER_SRC: "c647c1e239116b63c1727530a7b3317d2ac1276de6df5a6f15b5e24e51464f75",
	"res://game/lr103_solo/solo_receiver_policy.gd": "b5a035bf9c5f49faaf3925de3ff7b302c6b2d7308d842683b9a7154e606486a8",
	MAIN_SCENE: "13f463450f5408db93899835898418533a2cd17bf8df976a8098c4fce02fed21",
	MAIN_SRC: "399bf13566bbd64cc9dc328b1fe01783633c033fd8248a897f0034ba467f397f",
	SAVE_SRC: "fd7db59ce3d2b45c205f3bcca39273dfd7d4cabf3ce9c8a74a616dc9b457e7f4",
	INPUT_SRC: "2efeeb79b5b68b3c456d4a5571987a01ebfcde013eb7d7284d6e47f544a64e03",
	PRODUCT_SRC: "ea8566228126bfa9559824326aea9106705ae89cc72be4e481bd52dfa95b84c6",
	STREAM_SRC: "2a56e325dcd5108c51394f37bce8a72851a43f61dcdec29d5cfdc6d98c9b1351",
	RURAL_SRC: "658e9e269c67af5609816e1ea7d176612109f9740927d8b5dd035edf35d9b746",
	LAYOUT_SRC: "f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9",
	"res://game/shore.gd": "56ba88eaa2a106af18b1810e0207807dc58512fa4ebf579ca6c022f8f117b1bb",
	"res://game/village_layout.gd": "6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce",
	PLAYER_SRC: "096dfe55d867cbbefb54879f371ed8e13a445897679c29d84d5009f0262a80ed",
	LIFE_SRC: "f9925f028376852f9ea609cb16a8ce22c7e3cab71866c35a64b135b34f390895",
	VILLAGE_SRC: "101834a48c531c18b87f187f695059cbb1d9a1e758e7a0acb7298fed1f84a9f8",
}
const WEST := Vector2i(15,24)
const EAST := Vector2i(16,24)
const SCHOOL := Vector3(251.0,92.025,1530.0)
const MAX_OBSERVE_US := 60000
const GRID_STEP := 2.0
const MAP_SIDE := 33
const LOCAL_SHAPE_XFORM := Transform3D(Vector3(2,0,0),Vector3(0,2,0),Vector3(0,0,2),Vector3(0,0,0))
const STATIONS := [248.22,251.245,253.55,255.03,255.32,255.75,256.25,260.0,264.7,265.0,268.0]
const CROSS_STRIP := [1529.2,1530.0,1530.8]
const SAMPLE_COUNT := 33
const STOCK_LAYER := 1

# Pinned Broker._live must still recognize this exact New reservation.
# Lease.alive alone does not reject a newly occupied slot or a .save.* sibling.
const EMPTY_NEW_STORAGE := {"classification":"empty","checkpoint_name":"","checkpoint_sha256":"","relationship":"none_proven",
	"artifact_sha256":"","retained_households":true,"native_checkpoint_validated":false,"read_only":true,"continuity_bound":false}

static func _hex(value: Variant, lo: int, hi: int) -> bool:
	if not value is String or value.length()<lo or value.length()>hi:
		return false
	for i: int in range(value.length()):
		if not "0123456789abcdef".contains(value[i]):
			return false
	return true

static func _same_fields(actual: Variant, expected: Dictionary, exact: bool) -> bool:
	if not actual is Dictionary or (exact and actual.size()!=expected.size()):
		return false
	for key: Variant in actual:
		if not key is String:
			return false
	for key: String in expected:
		if not actual.has(key) or typeof(actual[key])!=typeof(expected[key]) or actual[key]!=expected[key]:
			return false
	return true

static func _reservation_bound(broker: Object, receiver: Object, lease: Object, owner: RefCounted, pin: Dictionary) -> bool:
	return broker.get("_lease")==lease and broker.get("_owner")==owner \
		and receiver.get("_broker")==broker and receiver.get("_owner_capability")==owner \
		and _same_fields(broker.get("_pin"),pin,true) and _same_fields(receiver.get("_pin"),pin,true) \
		and _same_fields(broker.get("_storage"),EMPTY_NEW_STORAGE,true) and _same_fields(receiver.get("_storage"),EMPTY_NEW_STORAGE,true)

# One extra bounded snapshot of the already validated private fixture namespace:
# both name conditions are evaluated against the same dictionary. Do not use two
# scans as proof that both conditions held together, or claim a filesystem lock.
static func _current_fixture_names(lease: Object, pin: Dictionary) -> bool:
	if lease.call("_roots_valid")!=true:
		return false
	var names: Variant = lease.call("_names")
	if not names is Dictionary or not names.get("@scan") is bool or names.get("@scan")!=true:
		return false
	var base: String = pin["path"].trim_prefix("user://").to_lower()
	for name: Variant in names:
		if not name is String or name!=name.to_lower():
			return false
		if name=="orom.cfg" or name==base or name.begins_with(base+"."):
			return false
	return true

static func _new_reservation_current(broker: Object, receiver: Object, lease: Object, owner: RefCounted, pin: Dictionary) -> bool:
	# _context already binds epoch/ticket to this call and path to the held numbered checkpoint.
	if pin.size()!=11 or not pin.get("slot") is String or not _numbered(pin.get("path")) \
		or pin["path"]!="user://OROM-world-v2-slot-%s.save" % pin["slot"] \
		or not pin.get("intent") is String or pin["intent"]!="new" \
		or not pin.get("mode") is String or pin["mode"]!="create_distinct_new_slot" \
		or not pin.get("ui_ticket") is int or pin["ui_ticket"]<1 or not pin.get("epoch") is int or pin["epoch"]<1 \
		or not _hex(pin.get("ticket"),48,48) or not _hex(pin.get("slot_proof"),64,64):
		return false
	for field: String in ["profile_scope","root_id","lease_id"]:
		if not _hex(pin.get(field),32,64):
			return false
	if not _reservation_bound(broker,receiver,lease,owner,pin):
		return false
	# Recreate the exact pre-proof binding without changing any owner dictionary.
	var binding := {"intent":pin["intent"],"mode":pin["mode"],"slot":pin["slot"],"path":pin["path"],
		"ui_ticket":pin["ui_ticket"],"ticket":pin["ticket"],"epoch":pin["epoch"],"profile_scope":pin["profile_scope"],
		"root_id":pin["root_id"],"lease_id":pin["lease_id"]}
	if JSON.stringify({"binding":binding,"storage":EMPTY_NEW_STORAGE},"",true,true).sha256_text()!=pin["slot_proof"]:
		return false
	# Exact pinned Broker._live checks the lease and asks it for current selected-slot
	# storage. This is the passive inspection, not the Receiver's revoking guard.
	var live: Variant = broker.call("inspect_current_solo_reservation",pin.duplicate(true))
	var owner_fields := {"source_head":STOCK_HEAD,"role":"offline","exclusive":true,"untouched":true,"owner_capability":owner}
	return live is Dictionary and live.size()==pin.size()+EMPTY_NEW_STORAGE.size()+owner_fields.size() \
		and _same_fields(live,pin,false) and _same_fields(live,EMPTY_NEW_STORAGE,false) and _same_fields(live,owner_fields,false) \
		and _current_fixture_names(lease,pin) \
		and _reservation_bound(broker,receiver,lease,owner,pin)

static func _clean(required: Variant) -> bool:
	return required is Object and is_instance_valid(required)

static func _node(node: Node) -> bool:
	return _clean(node) and node.is_inside_tree() and not node.is_queued_for_deletion() and node.is_node_ready()

static func _script(object: Object, expected: String, verify_loaded: bool) -> Script:
	if not _clean(object):
		return null
	var script: Script = object.get_script() as Script
	if script==null or script.resource_path!=expected or script.get_base_script()!=null:
		return null
	if verify_loaded and (not script.has_source_code() or script.source_code.sha256_text()!=PINS[expected]):
		return null
	return script

static func _exact_files() -> bool:
	for path: String in PINS:
		if FileAccess.get_sha256(path)!=PINS[path]:
			return false
	return true

static func _numbered(path: Variant) -> bool:
	if not path is String:
		return false
	for n in range(1,9):
		if path=="user://OROM-world-v2-slot-%02d.save" % n:
			return true
	return false

# Exact Stage3 DesktopLease.number grammar. The JSON lease epoch stays a
# canonical decimal String; the broker and receiver intentionally use an int.
static func _lease_number(value: Variant, limit: int) -> bool:
	if not value is String or value.is_empty() or value.length()>12:
		return false
	for i: int in range(value.length()):
		if not "0123456789".contains(value[i]):
			return false
	return str(int(value))==value and int(value)>0 and int(value)<=limit

static func _same_sample(stamp: Dictionary, before: Dictionary, after: Dictionary) -> bool:
	# Replayable predicate over snapshots minted below. No supplied snapshot enters observe_now.
	return not stamp.is_empty() and not before.is_empty() and not after.is_empty() and stamp==before and before==after

static func _ray_geometry(hit_y: float, hit_xz: float, normal_y: float, normal_length: float) -> bool:
	return is_finite(hit_y) and is_finite(hit_xz) and is_finite(normal_y) and is_finite(normal_length) \
		and absf(hit_y-92.0)<=.025 and hit_xz>=0.0 and hit_xz<=.005 and normal_y>=.995 \
		and normal_length>=.999 and normal_length<=1.001

static func _body_flag_gate(wanted_physics: bool, recorded_physics: bool, regular: bool, wanted_lod: int, recorded_lod: int,
		ready_frame: int, tick: int, locally_enabled: bool, layer: int, mask: int, shape_count: int, shape_index: int) -> bool:
	return wanted_physics and recorded_physics and regular and wanted_lod==0 and recorded_lod==0 \
		and ready_frame>=0 and tick>ready_frame and locally_enabled and layer==STOCK_LAYER and mask==0 and shape_count==1 and shape_index==0

static func _hit_object_gate(expected_body: StaticBody3D, exact_rid: RID, registered_index: int, hit: Dictionary) -> bool:
	return not hit.is_empty() and _node(expected_body) and exact_rid.is_valid() \
		and hit.get("collider")==expected_body and hit.get("collider_id") is int \
		and hit.get("collider_id")==expected_body.get_instance_id() and hit.get("rid") is RID and hit.get("rid")==exact_rid \
		and hit.get("shape") is int and hit.get("shape")==registered_index

static func _context(entry: Control, owner: RefCounted, epoch: int, ticket: int, tick: int, deep: bool) -> Dictionary:
	if not Thread.is_main_thread() or not Engine.is_in_physics_frame() or Engine.get_physics_frames()!=tick \
		or epoch<1 or ticket<1 or not _clean(owner) or not _node(entry) or entry.scene_file_path!=ENTRY_SCENE:
		return {}
	var es := _script(entry,ENTRY_SRC,deep)
	if es==null:
		return {}
	var tree := entry.get_tree()
	if tree==null or tree!=Engine.get_main_loop() or tree.paused or tree.current_scene!=entry or entry.get_parent()!=tree.root \
		or tree.root.get_child_count(true)!=1 or tree.root.get_child(0,true)!=entry or not tree.root.has_focus():
		return {}
	if entry.get("_phase")!="admitted" or entry.get("_closing")!=false or entry.get("_forward")!=true \
		or entry.get("_inside_forward")!=false or entry.get("_window_focused")!=true \
		or entry.get("_application_focused")!=true or entry.get("_application_paused")!=false or entry.get("_active_ticket")!=ticket:
		return {}
	var boot: Variant = entry.get("_boot_generation")
	var menu: Variant = entry.get("_view_generation")
	if not boot is int or not menu is int or boot<1 or menu<1:
		return {}
	var viewport: SubViewport = entry.get("_underlying") as SubViewport
	var main: Node3D = entry.get("_world") as Node3D
	var cp: Node = entry.get("_checkpoint") as Node
	if not _node(viewport) or not _node(main) or not _node(cp) or viewport.get_parent()!=entry or viewport.get_script()!=null \
		or viewport.get_child_count(true)!=1 or viewport.get_child(0,true)!=main or main.get_parent()!=viewport \
		or not viewport.own_world_3d or not viewport.handle_input_locally or viewport.gui_disable_input or viewport.physics_object_picking \
		or main.scene_file_path!=MAIN_SCENE or main.get_viewport()!=viewport or not main.is_visible_in_tree():
		return {}
	var ms := _script(main,MAIN_SRC,deep)
	var cs := _script(cp,SAVE_SRC,true)
	if ms==null or cs==null or cp.get_parent()!=main or cp.get_tree()!=tree or main.get("world_save")!=cp \
		or cp.get("enabled")!=false or cp.call("managed_startup_status")!="held" or cp.call("holds_managed_solo_input")!=true:
		return {}
	var lease: Object = entry.get("_lease") as Object
	var broker: Object = entry.get("_broker") as Object
	var receiver: Object = entry.get("_receiver") as Object
	var ls := _script(lease,LEASE_SRC,true)
	var bs := _script(broker,BROKER_SRC,true)
	var rs := _script(receiver,RECEIVER_SRC,true)
	if ls==null or bs==null or rs==null or bs.get_script_constant_map().get(&"DesktopLease")!=ls or broker.get("_lease")!=lease or broker.get("_owner")!=owner \
		or receiver.get("_broker")!=broker or receiver.get("_owner_capability")!=owner or receiver.get("_boot_game")!=main \
		or receiver.get("_checkpoint")!=cp or receiver.get("_scene_lost")!=false or receiver.get("_busy")!=false \
		or receiver.get("_in_owner_call")!=false or receiver.get("_state")!="admitted" or receiver.get("_witness")!="place_once" \
		or receiver.get("_used_pair")!=true or broker.get("_pair_consumed")!=true or broker.get("_menu_consumed")!=true:
		return {}
	var lease_row: Variant = lease.get("record")
	var row: Variant = broker.get("_pin")
	if not lease_row is Dictionary or not row is Dictionary or row.is_empty() or receiver.get("_pin")!=row:
		return {}
	var lease_epoch_text: Variant = lease_row.get("epoch")
	if lease_row.get("source_head")!=STOCK_HEAD or lease_row.get("candidate_tree")!=ENTRY_TREE \
		or lease_row.get("candidate_manifest_sha256")!=ENTRY_MANIFEST or lease_row.get("world_read_only")!=true \
		or lease_row.get("fixture_only")!=true or lease_row.get("exclusive")!=true or lease_row.get("continue_proof_sha256")!="" \
		or not _lease_number(lease_epoch_text,2147483647) or int(lease_epoch_text)!=epoch \
		or not row.get("epoch") is int or row.get("epoch")!=epoch \
		or not row.get("ui_ticket") is int or row.get("ui_ticket")!=ticket or row.get("intent")!="new" \
		or row.get("mode")!="create_distinct_new_slot" or row.get("lease_id")!=lease_row.get("lease_id") \
		or row.get("root_id")!=lease_row.get("root_id") or row.get("profile_scope")!=lease_row.get("profile_scope"):
		return {}
	var slot: Variant = row.get("path")
	var release: Variant = broker.get("_release_id")
	if not _numbered(slot) or cp.get("path")!=slot or not release is String or release.is_empty() or receiver.get("_release_id")!=release:
		return {}
	var input: Object = main.get("_startup_input") as Object
	var ins := _script(input,INPUT_SRC,deep)
	if ins==null or input.get("phase")!="admitted" or input.get("intent")!="new" or input.get("slot")!=slot \
		or input.get("receipt_sha256")!=row.get("slot_proof") or input.get("capability")!=owner.get_instance_id() \
		or input.get("ticket")!=ticket or main.get("_application_paused")!=false or main.get("_application_focused")!=true \
		or main.get("initialized")!=true:
		return {}
	var product: Node = main.get("products") as Node
	var stream: Node3D = main.get("world_stream") as Node3D
	var rural: Node3D = main.get("rural_world") as Node3D
	var player: CharacterBody3D = main.get("player") as CharacterBody3D
	var life: Node = main.get("life") as Node
	var village: Node = main.get("village") as Node
	if not _node(product) or not _node(stream) or not _node(rural) or not _node(player) or not _node(life) or not _node(village) \
		or product.get_parent()!=main or stream.get_parent()!=main or rural.get_parent()!=main or player.get_parent()!=main \
		or life.get_parent()!=main or village.get_parent()!=main or life.get("save_enabled")!=false or village.get("save_enabled")!=false:
		return {}
	var ps := _script(product,PRODUCT_SRC,true)
	var sts := _script(stream,STREAM_SRC,deep)
	var rws := _script(rural,RURAL_SRC,deep)
	var pls := _script(player,PLAYER_SRC,deep)
	var lifs := _script(life,LIFE_SRC,deep)
	var vs := _script(village,VILLAGE_SRC,deep)
	if ps==null or sts==null or rws==null or pls==null or lifs==null or vs==null:
		return {}
	var layout: Script = sts.get_script_constant_map().get(&"Rural") as Script
	if layout==null or layout!=ms.get_script_constant_map().get(&"Rural") or layout!=rws.get_script_constant_map().get(&"Rural") \
		or layout.resource_path!=LAYOUT_SRC:
		return {}
	var shore: Script = layout.get_script_constant_map().get(&"Shore") as Script
	var stock_village: Script = ms.get_script_constant_map().get(&"VillageLayout") as Script
	if shore==null or stock_village==null or shore.resource_path!="res://game/shore.gd" \
		or stock_village.resource_path!="res://game/village_layout.gd" or stock_village!=shore.get_script_constant_map().get(&"Village"):
		return {}
	if deep and (not layout.has_source_code() or layout.source_code.sha256_text()!=PINS[LAYOUT_SRC] \
		or not shore.has_source_code() or shore.source_code.sha256_text()!=PINS["res://game/shore.gd"] \
		or not stock_village.has_source_code() or stock_village.source_code.sha256_text()!=PINS["res://game/village_layout.gd"]):
		return {}
	# Only the actual nested ManagedOfflineStatus from the pinned ProductWorld,
	# not the legacy LAN session or a public "offline" string supplied by a caller.
	var offline: Node = product.get("lan") as Node
	if not _node(offline) or offline.get_parent()!=product or offline.name!=&"ManagedOfflineStatus" or product.get("game")!=main \
		or product.call("startup_auxiliary_services_deferred")!=true or product.get("_last_state")!="offline" or product.get("phone")!=null \
		or product.get("_paused")!=false or product.get("_application_paused")!=false or product.get("_application_focused")!=true \
		or product.get("seat")!=-1 or product.get("transition")!=false or product.get("remote_guests")!={} or product.get("remote_states")!={} \
		or offline.get("state")!="offline" or offline.get("_enet")!=null or offline.get("peers")!={} or offline.get("player_states")!={}:
		return {}
	var api := main.multiplayer
	if api==null or not (api.multiplayer_peer is OfflineMultiplayerPeer) or player.multiplayer!=api or stream.multiplayer!=api \
		or rural.multiplayer!=api or offline.multiplayer!=api:
		return {}
	if rural.get("player")!=player or rural.get("stream")!=stream or rural.get("_replica")!=false \
		or stream.global_transform!=Transform3D.IDENTITY or rural.global_transform!=Transform3D.IDENTITY \
		or not stream.is_visible_in_tree() or not rural.is_visible_in_tree() or not player.is_visible_in_tree() \
		or stream.get("_configured")!=true or stream.get("_closing")!=false:
		return {}
	var world := main.get_world_3d()
	if world==null or viewport.find_world_3d()!=world or tree.root.find_world_3d()==world \
		or stream.get_world_3d()!=world or rural.get_world_3d()!=world or player.get_world_3d()!=world \
		or stream.get_viewport()!=viewport or rural.get_viewport()!=viewport or player.get_viewport()!=viewport:
		return {}
	var rid: RID = world.space
	var direct := world.direct_space_state
	if not rid.is_valid() or direct==null:
		return {}
	var pos := player.global_position
	var a: Variant = rural.get("observers")
	var b: Variant = stream.get("_observers")
	if not pos.is_finite() or absf(pos.y-SCHOOL.y)>2.0 or Vector2(pos.x-SCHOOL.x,pos.z-SCHOOL.z).length_squared()>38.0*38.0 \
		or not a is Array or not b is Array or a.is_empty() or b.is_empty() or not a[0] is Vector3 or not b[0] is Vector3 \
		or a[0]!=b[0] or not (a[0] as Vector3).is_finite() or pos.distance_squared_to(a[0])>4.0*4.0:
		return {}
	var pin: Dictionary = row.duplicate(true)
	var lease_stamp: Dictionary = lease_row.duplicate(true)
	if not _new_reservation_current(broker,receiver,lease,owner,pin) \
		or not _same_fields(lease.get("record"),lease_stamp,true) or Engine.get_physics_frames()!=tick:
		return {}
	return {"tick":tick,"epoch":epoch,"ticket":ticket,"boot":boot,"menu":menu,"root":tree.root,"tree":tree,
		"entry":entry,"owner":owner,"lease":lease,"broker":broker,"receiver":receiver,"main":main,"cp":cp,"input":input,
		"viewport":viewport,"world":world,"space":rid,"direct":direct,"stream":stream,"rural":rural,"player":player,
		"product":product,"offline":offline,"life":life,"village":village,"peer":api.multiplayer_peer,"api":api,
		"position":pos,"observer":a[0],"pin":pin,"lease_stamp":lease_stamp,"release":release,
		"scripts":[es,ms,cs,ls,bs,rs,ins,ps,sts,rws,pls,lifs,vs,layout,shore,stock_village]}

static func _center(key: Vector2i) -> Vector3:
	return Vector3(key.x*64.0-768.0+32.0,0.0,key.y*64.0-24.0+32.0)

static func _cell_now(context: Dictionary, key: Vector2i) -> Dictionary:
	if key!=WEST and key!=EAST:
		return {}
	var terrain: Node3D = context["stream"]
	var world: World3D = context["world"]
	var viewport: SubViewport = context["viewport"]
	var cells: Variant = terrain.get("_cells")
	var desired: Variant = terrain.get("_desired")
	if not cells is Dictionary or not desired is Dictionary or not cells.has(key) or not desired.has(key):
		return {}
	var record: Variant = cells.get(key)
	var want: Variant = desired.get(key)
	if not record is Dictionary or not want is Dictionary or want.get("cell")!=key \
		or not record.get("physics") is bool or not record.get("heightmap") is bool or not want.get("physics") is bool \
		or not record.get("lod") is int or not want.get("lod") is int or not record.get("ready_frame") is int:
		return {}
	var chunk: Node3D = record.get("node") as Node3D
	var body: StaticBody3D = record.get("body") as StaticBody3D
	if not _node(chunk) or not _node(body) or chunk.get_script()!=null or body.get_script()!=null \
		or chunk.get_class()!="Node3D" or body.get_class()!="StaticBody3D" or chunk.get_parent()!=terrain or body.get_parent()!=chunk \
		or chunk.name!=StringName("Terrain_%d_%d" % [key.x,key.y]) or chunk.get_child_count(true)!=2 \
		or chunk.global_transform!=Transform3D(Basis.IDENTITY,_center(key)) or body.transform!=Transform3D.IDENTITY \
		or body.global_transform!=chunk.global_transform or chunk.get_viewport()!=viewport or body.get_viewport()!=viewport \
		or chunk.get_world_3d()!=world or body.get_world_3d()!=world or body.get_child_count(true)!=1:
		return {}
	var shape_node: CollisionShape3D = body.get_child(0,true) as CollisionShape3D
	if not _node(shape_node) or shape_node.get_script()!=null or shape_node.get_parent()!=body or shape_node.get_viewport()!=viewport \
		or shape_node.get_world_3d()!=world or shape_node.transform!=LOCAL_SHAPE_XFORM \
		or shape_node.global_transform!=chunk.global_transform*LOCAL_SHAPE_XFORM:
		return {}
	var heightmap: HeightMapShape3D = shape_node.shape as HeightMapShape3D
	if heightmap==null or heightmap.get_script()!=null or heightmap.map_width!=MAP_SIDE or heightmap.map_depth!=MAP_SIDE:
		return {}
	var heights: PackedFloat32Array = heightmap.map_data
	if heights.size()!=MAP_SIDE*MAP_SIDE:
		return {}
	var owners := body.get_shape_owners()
	if owners.size()!=1:
		return {}
	var owner_id: int = owners[0]
	if body.shape_owner_get_owner(owner_id)!=shape_node or body.shape_owner_get_shape_count(owner_id)!=1 \
		or body.shape_owner_get_shape(owner_id,0)!=heightmap or body.shape_owner_get_transform(owner_id)!=LOCAL_SHAPE_XFORM:
		return {}
	var index: int = body.shape_owner_get_shape_index(owner_id,0)
	var body_rid := body.get_rid()
	var shape_rid := heightmap.get_rid()
	if not _body_flag_gate(want["physics"],record["physics"],record["heightmap"],want["lod"],record["lod"],record["ready_frame"],
			context["tick"],not shape_node.disabled and not body.is_shape_owner_disabled(owner_id),
			body.collision_layer,body.collision_mask,body.shape_owner_get_shape_count(owner_id),index):
		return {}
	if not body_rid.is_valid() or not shape_rid.is_valid() or PhysicsServer3D.body_get_space(body_rid)!=context["space"] \
		or PhysicsServer3D.body_get_mode(body_rid)!=PhysicsServer3D.BODY_MODE_STATIC or PhysicsServer3D.body_get_collision_layer(body_rid)!=STOCK_LAYER \
		or PhysicsServer3D.body_get_collision_mask(body_rid)!=0 or PhysicsServer3D.body_get_shape_count(body_rid)!=1 \
		or PhysicsServer3D.body_get_shape(body_rid,index)!=shape_rid or PhysicsServer3D.body_get_shape_transform(body_rid,index)!=LOCAL_SHAPE_XFORM \
		or PhysicsServer3D.body_get_state(body_rid,PhysicsServer3D.BODY_STATE_TRANSFORM)!=chunk.global_transform:
		return {}
	return {"cell":key,"chunk":chunk,"body":body,"node":shape_node,"owner_id":owner_id,"index":index,
		"resource":heightmap,"rid":body_rid,"shape_rid":shape_rid,"xform":chunk.global_transform,
		"ready":record["ready_frame"],"map":heights.duplicate()}

static func _both(context: Dictionary) -> Dictionary:
	if context.is_empty():
		return {}
	var left := _cell_now(context,WEST)
	var right := _cell_now(context,EAST)
	if left.is_empty() or right.is_empty() or left["body"]==right["body"] or left["rid"]==right["rid"] \
		or left["resource"]==right["resource"] or left["shape_rid"]==right["shape_rid"]:
		return {}
	return {"scope":context,"west":left,"east":right}

static func _local_flat(cell: Dictionary, x: float, z: float) -> bool:
	var ctr := _center(cell["cell"])
	var i := floori((x-ctr.x+32.0)/GRID_STEP)
	var j := floori((z-ctr.z+32.0)/GRID_STEP)
	if i<0 or j<0 or i>=MAP_SIDE-1 or j>=MAP_SIDE-1:
		return false
	var heights: PackedFloat32Array = cell["map"]
	for ix: int in [i,i+1]:
		for iz: int in [j,j+1]:
			var data: float = heights[iz*MAP_SIDE+ix]
			# WorldStream divides stored Y by its exact uniform shape scale.
			if not is_finite(data) or absf(data*GRID_STEP-92.0)>.001:
				return false
	return true

static func _decision(qualified: bool, count: int, current_frame: int, original_frame: int) -> bool:
	return qualified and count==SAMPLE_COUNT and current_frame==original_frame and original_frame>=0

static func _receipt(outcome: bool, reason: String) -> Dictionary:
	return {"scope":"lr106_debland_sampled_stock_terrain_only","status":"observed" if outcome else "held",
		"reason":reason,"ray_samples":SAMPLE_COUNT if outcome else 0,"native_admission":false,"mount":false,
		"navigation":false,"map":false,"interact":false,"save_write":false,"future_frame_reuse":false}

static func observe_now(entry: Control, exact_owner: RefCounted, lease_epoch: int, ui_ticket: int) -> Dictionary:
	if not Thread.is_main_thread() or not Engine.is_in_physics_frame():
		return _receipt(false,"not_owned_physics_tick")
	var started := Time.get_ticks_usec()
	var version: Dictionary = Engine.get_version_info()
	if version.get("major")!=4 or version.get("minor")!=6 or version.get("patch")!=3 or version.get("status")!="stable" \
		or not _exact_files() or ProjectSettings.get_setting("physics/3d/physics_engine")!="GodotPhysics3D":
		return _receipt(false,"unmatched_source_or_engine_scope")
	var tick := Engine.get_physics_frames()
	var initial := _both(_context(entry,exact_owner,lease_epoch,ui_ticket,tick,true))
	if initial.is_empty():
		return _receipt(false,"held_new_role_or_live_cell_missing")
	var count := 0
	for x: float in STATIONS:
		for z: float in CROSS_STRIP:
			if Time.get_ticks_usec()-started>MAX_OBSERVE_US:
				return _receipt(false,"bounded_observation_expired")
			var pre := _both(_context(entry,exact_owner,lease_epoch,ui_ticket,tick,false))
			if pre.is_empty() or pre!=initial:
				return _receipt(false,"context_or_cell_replaced_before_ray")
			var cell: Dictionary = pre["west"] if x<256.0 else pre["east"]
			if not _local_flat(cell,x,z):
				return _receipt(false,"registered_heightmap_samples_changed")
			var query := PhysicsRayQueryParameters3D.create(Vector3(x,92.55,z),Vector3(x,91.55,z),STOCK_LAYER)
			query.collide_with_bodies=true
			query.collide_with_areas=false
			query.hit_from_inside=false
			query.hit_back_faces=false
			var direct: PhysicsDirectSpaceState3D = pre["scope"]["direct"]
			var hit: Dictionary = direct.intersect_ray(query)
			var post := _both(_context(entry,exact_owner,lease_epoch,ui_ticket,tick,false))
			if not _same_sample(initial,pre,post) or not _hit_object_gate(cell["body"],cell["rid"],cell["index"],hit):
				return _receipt(false,"unmatched_shape_or_scope_lost_during_ray")
			var at: Variant = hit.get("position")
			var normal: Variant = hit.get("normal")
			if not at is Vector3 or not normal is Vector3 or not at.is_finite() or not normal.is_finite() \
				or not _ray_geometry(at.y,Vector2(at.x-x,at.z-z).length(),normal.y,normal.length()):
				return _receipt(false,"no_expected_local_surface_hit")
			count+=1
	if not _exact_files():
		return _receipt(false,"lost_end_of_probe_authority")
	var final := _both(_context(entry,exact_owner,lease_epoch,ui_ticket,tick,true))
	if not _same_sample(initial,final,final) or Time.get_ticks_usec()-started>MAX_OBSERVE_US \
		or not _decision(true,count,Engine.get_physics_frames(),tick):
		return _receipt(false,"lost_end_of_probe_authority")
	return _receipt(true,"bounded_current_stock_probes_only")
