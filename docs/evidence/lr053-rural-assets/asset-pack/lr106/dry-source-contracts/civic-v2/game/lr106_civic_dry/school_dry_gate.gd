extends RefCounted
## An inert diagnostic adapter for the exact public #90 scene. No Node is made
## or attached. Results cannot opt in a mount, renderer, service or map provider.
const ROUTE_SHA := "64b366cb4cc87c4dc0e7ced949a3826518ec19e34307f8c792381ef251705766"
const RAW_PATHS := {
	"res://game/main.gd": "214dbdb57b1ee9d20f75eaf98da8b532790ecbe9179381c11b075fcf7f7dac28",
	"res://game/product_world.gd": "bffc10df8d7a75fbb9783ae477474ee06bea4a3a835357f30ccdb841edfe5511",
	"res://game/lan_session.gd": "acdc80e81e65ab1c29f8165fd4f6d51b57650984b707b241a540a5c8b522a0d1",
	"res://game/rural_world.gd": "658e9e269c67af5609816e1ea7d176612109f9740927d8b5dd035edf35d9b746",
	"res://game/world_stream.gd": "2a56e325dcd5108c51394f37bce8a72851a43f61dcdec29d5cfdc6d98c9b1351",
	"res://game/player.gd": "096dfe55d867cbbefb54879f371ed8e13a445897679c29d84d5009f0262a80ed",
}
const POSITION := Vector3(251.0,92.025,1530.0)
const AREA := Vector3(257.0,92.0,1530.0)
const AREA_REACH := 12.0
const OBSERVER_M := 4.0
const RETAIN_M := 38.0
const CELL_A := Vector2i(15,24)
const CELL_B := Vector2i(16,24)
const PROBE_A := Vector3(250.0,92.0,1530.0)
const PROBE_B := Vector3(260.0,92.0,1530.0)
const LESSONS := [
	"Дарси хониш: «Об» ва «замин»-ро бо овози худ хонед. Як ҷумла дар бораи оби деҳа созед.",
	"Дарси ҳисоб: се сабад дутоӣ зардолу доранд. Ҳамагӣ чанд зардолу мешавад?",
	"Дарси табиат: аз тиреза ба дарахтон нигоҳ кунед. Бигӯед, ки ҳаво ва шамолро аз чӣ мешиносед.",
]
const CLOSED := "Дарсҳо: аз соати 08:00 то 15:30."

static func _known(node: Node, path: String) -> bool:
	if not is_instance_valid(node) or not node.is_inside_tree() or node.is_queued_for_deletion():
		return false
	var script: Script = node.get_script() as Script
	return script != null and script.resource_path == path and script.get_base_script() == null \
		and FileAccess.get_sha256(path) == RAW_PATHS[path]

static func _clear_scope(world: Node3D, player: CharacterBody3D, stream: Node3D) -> Dictionary:
	if not _known(world,"res://game/rural_world.gd") or not _known(player,"res://game/player.gd") \
		or not _known(stream,"res://game/world_stream.gd"):
		return {}
	var tree := world.get_tree()
	if tree == null or tree.paused:
		return {}
	var main := tree.current_scene as Node3D
	if not _known(main,"res://game/main.gd") or main.get_parent() != tree.root or main.scene_file_path != "res://game/main.tscn" \
		or not main.is_visible_in_tree() or world.get_parent() != main or player.get_parent() != main or stream.get_parent() != main:
		return {}
	if main.get("rural_world") != world or main.get("world_stream") != stream or main.get("player") != player \
		or world.get("stream") != stream or world.get("player") != player or world.get("_replica") != false:
		return {}
	if world.global_transform != Transform3D.IDENTITY or stream.global_transform != Transform3D.IDENTITY \
		or not world.is_visible_in_tree() or not stream.is_visible_in_tree() or not player.is_visible_in_tree():
		return {}
	var port := main.get_viewport()
	var space := main.get_world_3d()
	if port != tree.root or space == null or player.get_viewport() != port or world.get_viewport() != port \
		or stream.get_viewport() != port or player.get_world_3d() != space or world.get_world_3d() != space or stream.get_world_3d() != space:
		return {}
	var product: Node = main.get("products") as Node
	if not _known(product,"res://game/product_world.gd") or product.get_parent() != main or product.get("game") != main \
		or product.get("_last_state") != "offline" or product.get("_paused") != false \
		or product.get("_application_paused") != false or product.get("_application_focused") != true \
		or product.get("transition") != false or product.get("seat") != -1 \
		or product.get("remote_guests") != {} or product.get("remote_states") != {}:
		return {}
	var lan: Node = product.get("lan") as Node
	if not _known(lan,"res://game/lan_session.gd") or lan.get_parent() != product or lan.get("state") != "offline" \
		or lan.get("_enet") != null or lan.get("peers") != {} or lan.get("player_states") != {}:
		return {}
	var api := main.multiplayer
	if api == null or world.multiplayer != api or player.multiplayer != api or stream.multiplayer != api \
		or product.multiplayer != api or lan.multiplayer != api or not (api.multiplayer_peer is OfflineMultiplayerPeer):
		return {}
	var pos := player.global_position
	if not pos.is_finite() or absf(pos.y-92.025) > 2.0 \
		or Vector2(pos.x-POSITION.x,pos.z-POSITION.z).length_squared() > RETAIN_M*RETAIN_M:
		return {}
	var observer: Variant = world.get("observers")
	var stream_observer: Variant = stream.get("_observers")
	if not observer is Array or not stream_observer is Array or observer.is_empty() or stream_observer.is_empty() \
		or not observer[0] is Vector3 or not stream_observer[0] is Vector3 or observer[0] != stream_observer[0]:
		return {}
	var primary: Vector3 = observer[0]
	if not primary.is_finite() or pos.distance_squared_to(primary) > OBSERVER_M*OBSERVER_M:
		return {}
	return {"tree":tree,"main":main,"world":world,"player":player,"stream":stream,"product":product,"lan":lan,
		"api":api,"peer":api.multiplayer_peer,"port":port,"space":space,"current_pos":pos,"primary_observer":primary}

# Only this small predicate deals in primitive test data, separate from the node,
# stock-source, and fresh-stream reads. No caller claims are accepted by observe().
static func _ready_scalar(scope_before: bool, scope_after: bool, same_context: bool,
		same_frame: bool, cell_a: bool, cell_b: bool, area_complete: bool) -> bool:
	return scope_before and scope_after and same_context and same_frame and cell_a and cell_b and area_complete

static func observe(world: Node3D, player: CharacterBody3D, stream: Node3D) -> Dictionary:
	const STAGE_DATA := "res://game/lr106_civic_dry/school_source_route.json"
	if FileAccess.get_sha256(STAGE_DATA) != ROUTE_SHA:
		return _receipt(false)
	var before := _clear_scope(world,player,stream)
	if before.is_empty():
		return _receipt(false)
	var frame := Engine.get_physics_frames()
	if stream.call("cell_for",PROBE_A) != CELL_A or stream.call("cell_for",PROBE_B) != CELL_B:
		return _receipt(false)
	var a: Variant = stream.call("is_ground_ready",PROBE_A)
	var b: Variant = stream.call("is_ground_ready",PROBE_B)
	var area: Variant = stream.call("is_area_ready",AREA,AREA_REACH)
	var after := _clear_scope(world,player,stream)
	# This instantaneous diagnostic expires on return: never cache, mount or advertise from it.
	return _receipt(_ready_scalar(not before.is_empty(),not after.is_empty(),before == after,
		Engine.get_physics_frames() == frame,a is bool and a,b is bool and b,area is bool and area))

static func _receipt(ready: bool) -> Dictionary:
	return {"scope":"exact_stock_source_diagnostic_only","current_stock_ground_observation":ready,
		"physical_mount":false,"renderable":false,"map_provider":false,"ordinary_interaction":false,
		"npc_route":false,"native_admission":false,"save_write":false}

# A real Tajik lesson/timetable function over explicit dry inputs. It is not an
# interaction hook: returns text only, holds no ticket/counter/profile or state.
static func lesson_sample(day: Variant, minute: Variant, valid_center_reach: Variant,
		eye_clear: Variant, chest_clear: Variant, look_at_board: Variant) -> String:
	if not day is int or not minute is int or day < 0 or day >= 100000 or minute < 0 or minute >= 1440:
		return ""
	if not valid_center_reach is bool or not valid_center_reach or not eye_clear is bool or not eye_clear \
		or not chest_clear is bool or not chest_clear or not look_at_board is bool or not look_at_board:
		return ""
	if minute < 480 or minute >= 930:
		return CLOSED
	return LESSONS[day % LESSONS.size()]
