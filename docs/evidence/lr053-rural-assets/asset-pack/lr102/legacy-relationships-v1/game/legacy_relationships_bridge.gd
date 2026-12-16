extends RefCounted
## LR-102 isolated scene edge. Accept only a verified, committed private
## continuation from the external owner. No file calls, parsing of ConfigFile,
## world-save writes, scene mounting or menu/LAN ownership in this script.
const FORMAT := "orom-living-relationships-v1"
const SOURCE_COMMIT := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const PEOPLE := ["farzona", "daler", "manizha", "kamol", "nilufar", "firuz"]
var _used := false
var _applied_scope := {}
var _applied_targets := {}
var _applied_game: WeakRef

static func _primary_name(slot: String) -> String:
	if slot == "default":
		return "OROM-world-v2.save"
	for number in range(1, 9):
		if slot == "%02d" % number:
			return "OROM-world-v2-slot-%02d.save" % number
	return ""

static func _is_lower_hex(value: String, smallest: int, largest: int) -> bool:
	if value.length() < smallest or value.length() > largest:
		return false
	for i in value.length():
		if not value.substr(i, 1) in "0123456789abcdef":
			return false
	return true

static func _current_offline_continue(game: Node3D, scope: Dictionary) -> bool:
	if not is_instance_valid(game) or not game.is_inside_tree():
		return false
	if scope.get("intent") != "continue" or scope.get("role") != "offline" or scope.get("source_commit") != SOURCE_COMMIT:
		return false
	if not scope.get("authority_matched") is bool or not scope.get("exclusive_lease") is bool or not scope.get("checkpoint_restored") is bool:
		return false
	if scope.get("authority_matched") != true or scope.get("exclusive_lease") != true or scope.get("checkpoint_restored") != true:
		return false
	var selected: Variant = scope.get("slot")
	var expected_sha: Variant = scope.get("checkpoint_sha256")
	var accepted_sha: Variant = scope.get("artifact_sha256")
	if not selected is String or not expected_sha is String or not accepted_sha is String:
		return false
	if not _is_lower_hex(expected_sha, 64, 64) or not _is_lower_hex(accepted_sha, 64, 64):
		return false
	for pair in [["active_ticket", "artifact_ticket"], ["profile_scope", "artifact_profile_scope"],
			["root_id", "artifact_root_id"], ["lease_id", "artifact_lease_id"]]:
		var active: Variant = scope.get(pair[0])
		var stamped: Variant = scope.get(pair[1])
		if not active is String or not stamped is String or not _is_lower_hex(active, 32, 64) or active != stamped:
			return false
	if not scope.get("epoch") is int or not scope.get("artifact_epoch") is int or int(scope.get("epoch")) <= 0 or scope.get("artifact_epoch") != scope.get("epoch"):
		return false
	var base := _primary_name(selected)
	var selected_file: Variant = scope.get("checkpoint_name")
	if base.is_empty() or not selected_file is String or selected_file not in [base, base + ".bak"]:
		return false
	var products: Node = game.get("products")
	var checkpoint: Node = game.get("world_save")
	if not is_instance_valid(products) or not is_instance_valid(checkpoint):
		return false
	var lan: Node = products.get("lan")
	if not is_instance_valid(lan) or lan.get("state") != "offline" or checkpoint.get("path") != "user://" + base:
		return false
	# Native owner must supply the exact actually restored digest above.
	# Stock #90 itself does not expose that requirement as a receipt API.
	if not checkpoint.get("restores") is int or int(checkpoint.get("restores")) <= 0:
		return false
	var pending: Variant = checkpoint.get("_pending")
	return pending is Dictionary and pending.is_empty() and checkpoint.get("_remote") == false and checkpoint.get("_restore_blocked") == false

static func _targets(game: Node3D) -> Dictionary:
	var life: Node3D = game.get("life")
	if not is_instance_valid(life) or life.get("save_enabled") != false:
		return {}
	var households: Node3D = game.get("village")
	if not is_instance_valid(households) or households.get("save_enabled") != false:
		return {}
	var script: Script = life.get_script()
	if script == null or script.resource_path != "res://game/living_world.gd":
		return {}
	var actors: Variant = life.get("humans")
	if not actors is Array or actors.size() != PEOPLE.size():
		return {}
	var result := {}
	for actor in actors:
		if not is_instance_valid(actor) or not actor is CharacterBody3D:
			return {}
		var label: Variant = actor.get("actor_id")
		if not label is String or label not in PEOPLE or result.has(label) or not actor.get("relationship") is float:
			return {}
		result[label] = actor
	return result

static func _binary64_be(value: float) -> String:
	var data := PackedByteArray()
	data.resize(8)
	data.encode_double(0, value)
	var little := data.hex_encode()
	var result := ""
	for index in range(14, -1, -2):
		result += little.substr(index, 2)
	return result

static func _scope_identity(scope: Dictionary) -> Dictionary:
	return {"slot":scope.get("slot"), "ticket":scope.get("active_ticket"), "epoch":scope.get("epoch"),
		"checkpoint":scope.get("checkpoint_sha256"), "artifact":scope.get("artifact_sha256"),
		"profile":scope.get("profile_scope"), "root":scope.get("root_id"), "lease":scope.get("lease_id")}

static func _input_locked(game: Node3D) -> bool:
	var player: Node = game.get("player")
	var controls: Node = game.get("controls")
	return is_instance_valid(player) and is_instance_valid(controls) and player.get("enabled") == false and controls.get("enabled") == false

func apply_committed_continue(game: Node3D, scope: Dictionary, artifact: PackedByteArray) -> String:
	if _used or not _current_offline_continue(game, scope) or not _input_locked(game):
		return "hold_relationship_authority"
	# Only the canonical validated package supplied by the owning continuation
	# is accepted. This is not a general untrusted JSON-import entry point.
	if artifact.is_empty() or artifact.size() > 140000:
		return "hold_relationship_artifact"
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(artifact)
	if hash.finish().hex_encode() != scope.get("artifact_sha256"):
		return "hold_relationship_artifact"
	var value: Variant = JSON.parse_string(artifact.get_string_from_utf8())
	if not value is Dictionary or value.get("format") != FORMAT or value.get("source_commit") != SOURCE_COMMIT:
		return "hold_relationship_artifact"
	if value.get("slot") != scope.get("slot") or value.get("checkpoint_sha256") != scope.get("checkpoint_sha256"):
		return "hold_relationship_slot"
	var rows: Variant = value.get("residents")
	if not rows is Array or rows.size() != PEOPLE.size():
		return "hold_relationship_ids"
	var targets := _targets(game)
	if targets.size() != PEOPLE.size():
		return "hold_relationship_ids"
	var staged := {}
	for index in PEOPLE.size():
		var row: Variant = rows[index]
		if not row is Dictionary or row.size() != 3 or row.get("actor") != PEOPLE[index]:
			return "hold_relationship_ids"
		var decimal: Variant = row.get("decimal")
		var bits: Variant = row.get("binary64_be")
		if not decimal is String or decimal.length() > 96 or not decimal.is_valid_float() or not bits is String:
			return "hold_relationship_value"
		var relation: float = decimal.to_float()
		if not is_finite(relation) or relation < -1.0 or relation > 1.0 or _binary64_be(relation) != bits:
			return "hold_relationship_value"
		staged[PEOPLE[index]] = relation
	if not _current_offline_continue(game, scope) or not _input_locked(game) or _targets(game) != targets:
		return "hold_relationship_authority"
	_used = true
	_applied_scope = _scope_identity(scope)
	_applied_targets = targets.duplicate()
	_applied_game = weakref(game)
	for actor in PEOPLE:
		targets[actor].set("relationship", staged[actor])
	# Unknown records and dialogue remain in the owner-validated artifact; they
	# are never executed, merged into dialogue, or written to the old sidecar.
	return "relations_applied_once"

func capture_same_slot_continue(game: Node3D, scope: Dictionary) -> Dictionary:
	if not _used or not _current_offline_continue(game, scope) or _scope_identity(scope) != _applied_scope:
		return {}
	if _applied_game == null or _applied_game.get_ref() != game:
		return {}
	var actors := _targets(game)
	if actors.size() != PEOPLE.size() or actors != _applied_targets:
		return {}
	var captured := {}
	for id in PEOPLE:
		var value: float = actors[id].get("relationship")
		if not is_finite(value) or value < -1.0 or value > 1.0:
			return {}
		captured[id] = value
	return captured
