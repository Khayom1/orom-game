extends RefCounted
## Finite authored Tajik dialogue with contextual filtering and bounded local memory.
const SOURCE := "res://assets/dialogue/tg.json"
var data: Dictionary = {}
var memory: Dictionary = {}
var rng := RandomNumberGenerator.new()

func _init() -> void:
	rng.seed = 938177
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SOURCE))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("Could not load authored Tajik dialogue: " + SOURCE)

func actor_name(actor: String) -> String:
	return str(data.get("actors", {}).get(actor, {}).get("name", ""))

func encounters(actor: String) -> int:
	return int(memory.get(actor, {}).get("encounters", 0))

func choose(actor: String, topic: String, context: Dictionary = {}) -> Dictionary:
	var pools: Dictionary = data.get("topics", {})
	var lines: Array = pools.get(topic, pools.get("quiet", []))
	var actor_memory: Dictionary = memory.get(actor, {"encounters": 0, "recent": []})
	var recent: Array = actor_memory.get("recent", [])
	var eligible: Array[Dictionary] = []
	for value: Variant in lines:
		if not value is Dictionary:
			continue
		var line: Dictionary = value
		if str(line.get("actor", actor)) != actor:
			continue
		if _condition(str(line.get("when", "")), actor, context):
			eligible.append(line)
	if eligible.is_empty():
		return {}
	var unused: Array[Dictionary] = []
	for line: Dictionary in eligible:
		if not str(line.id) in recent:
			unused.append(line)
	if unused.is_empty():
		var last: String = str(recent.back()) if not recent.is_empty() else ""
		for line: Dictionary in eligible:
			if str(line.id) != last or eligible.size() == 1:
				unused.append(line)
	var chosen: Dictionary = unused[rng.randi_range(0, unused.size() - 1)]
	recent.append(str(chosen.id))
	while recent.size() > 8:
		recent.pop_front()
	actor_memory["recent"] = recent
	actor_memory["encounters"] = int(actor_memory.get("encounters", 0)) + 1
	memory[actor] = actor_memory
	var profile: String = str(data.get("actors", {}).get(actor, {}).get("profile", actor))
	var voice_path: String = str(data.get("voice_directory", "")) + profile + "/" + str(chosen.id) + ".ogg"
	var voice_ready := ResourceLoader.exists(voice_path)
	return {"id": str(chosen.id), "text": str(chosen.text), "speaker": actor_name(actor),
		"voice_profile": profile, "voice_path": voice_path if voice_ready else "", "voice_available": voice_ready,
		"duration": clampf(2.8 + float(str(chosen.text).length()) * 0.045, 3.3, 8.0)}

func _condition(condition: String, actor: String, context: Dictionary) -> bool:
	var hour := float(context.get("hour", 9.0))
	var wind := float(context.get("wind", 0.25))
	match condition:
		"morning": return hour >= 5.0 and hour < 11.0
		"evening": return hour >= 17.0 or hour < 5.0
		"known": return encounters(actor) > 1
		"windy": return wind > 0.62
		"rainy": return float(context.get("rain", 0.0)) > 0.4
		"calm": return wind < 0.4
		_: return true

func snapshot() -> Dictionary:
	return memory.duplicate(true)

func restore(saved: Dictionary) -> void:
	memory.clear()
	for actor: String in data.get("actors", {}).keys():
		var entry: Variant = saved.get(actor)
		if entry is Dictionary:
			var recent: Array = []
			for id: Variant in entry.get("recent", []):
				if id is String and id.length() < 64:
					recent.append(id)
			while recent.size() > 8:
				recent.pop_front()
			memory[actor] = {"encounters": clampi(int(entry.get("encounters", 0)), 0, 99999), "recent": recent}
