extends RefCounted
## LR-102 isolated native candidate. No scene changes, network, speech loading, or disk saves.
## Compare against contextual_dialogue.py and the frozen replay before activation.

const PIN := "5737db900adc88bec214693b7590dd2e32818c15c52a560fd2fc492219d869f1"
const SIDE := "orom.lr102.dialogue-sidecar/1"
const MAX_MS := 9000000000
const LIMIT := 96
const HOLD := 350
const PRIORITIES := {"warning":100,"help":55,"greet":40,"ask_weather":40,"ask_family":40,"ask_work":40,"farewell":38,"accept_shelter":42,"talk":35,"family_answer":18,"family_open":12}
const FAMILY := ["family_open", "family_answer"]
const NEXT := ["family_answer", "accept_shelter"]
const AUDIENCES := ["p0", "p1", "p2", "p3"]
const MOVE := ["ready","seated","walking","working","phone","driving","fleeing","sleeping","unavailable"]
const FREE := ["ready","seated","walking","working"]
const ABORT := ["range_lost","speaker_unloaded","listener_unloaded","paused","world_change","presenter_refused"]
const FACT_VALUES := {
	"site":["lake","village","bogiston","chashmasor"],
	"place":["home","porch","lane","shore","work","tea","garden"],
	"mood":["calm","friendly","tired","alarmed","wary"],
	"activity":["walk","rest","home_rest","view","shore","work","shop","garden","meal","family_time","shelter","conversation","tea","fish","unknown"],
	"hazard":["none","stone","vehicle","water","crowd","storm"]
}
const BOOL_KEYS := ["approaching","same_space","line_clear","observer_clear","shelter_open"]
const INT_RANGE := {"minute":1439,"rain":1000,"wind":1000,"fog":1000,"distance_mm":100000,
	"audience_mm":100000,"event_id":MAX_MS,"event_age_ms":300000,"turn":MAX_MS}
const FRAME_KEYS := ["intent","actor","to","audience","site","place","minute","rain","wind","fog","approaching","mood","activity",
	"actor_state","to_state","distance_mm","audience_mm","same_space","line_clear","observer_clear",
	"shelter_open","hazard","event_id","event_age_ms","turn"]

var _actors: Dictionary = {}
var _by_intent: Dictionary = {}
var _by_id: Dictionary = {}
var _clock := -1
var _serial := 0
var _ambient_at := -20000
var _history: Dictionary = {}
var _history_order: Array = []
var _events: Dictionary = {}
var _event_order: Array = []
var _warning_at: Dictionary = {}
var _offer: Dictionary = {}
var _active: Dictionary = {}
var _turn: Dictionary = {}

func configure(path: String) -> bool:
	if not FileAccess.file_exists(path) or FileAccess.get_sha256(path) != PIN:
		return false
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not doc is Dictionary or str(doc.get("schema","")) != "orom.lr102.dialogue-corpus/1":
		return false
	_actors = doc["actors"].duplicate(true)
	_by_intent.clear()
	_by_id.clear()
	for item: Dictionary in doc["rules"]:
		var intent: String = item["intent"]
		if not _by_intent.has(intent):
			_by_intent[intent] = []
		_by_intent[intent].append(item)
		_by_id[item["id"]] = item
	return _actors.size() == 24 and _by_id.size() == 58

func _silent(reason: String) -> Dictionary:
	return {"ok":false,"reason":reason,"action":"silence"}

func _one_value(x: Variant, choices: Variant) -> bool:
	return x is String and x in choices

func _bounded(x: Variant, hi: int) -> bool:
	return x is int and x >= 0 and x <= hi

func _tick(now: int) -> bool:
	if not _bounded(now,MAX_MS) or now < _clock:
		return false
	_clock = now
	if not _offer.is_empty() and now > int(_offer["deadline"]):
		_offer.clear()
	if not _active.is_empty() and now >= int(_active["end"]):
		_active.clear()
	if not _turn.is_empty() and now > int(_turn["expires"]):
		_turn.clear()
	while not _event_order.is_empty() and now - int(_events[_event_order[0]]) > 45000:
		_events.erase(_event_order.pop_front())
	return true

func _snapshot(x: Dictionary) -> bool:
	if x.size() != FRAME_KEYS.size():
		return false
	for key: String in FRAME_KEYS:
		if not x.has(key):
			return false
	if not _one_value(x["intent"],PRIORITIES) or not _one_value(x["actor"],_actors) or not _one_value(x["audience"],AUDIENCES):
		return false
	if not x["to"] is String or (x["to"] != "player" and not _actors.has(x["to"])) or x["actor"] == x["to"]:
		return false
	for key: String in FACT_VALUES:
		if not _one_value(x[key], FACT_VALUES[key]):
			return false
	if not _one_value(x["actor_state"],MOVE) or not _one_value(x["to_state"],MOVE):
		return false
	for key: String in BOOL_KEYS:
		if not x[key] is bool:
			return false
	for key: String in INT_RANGE:
		if not _bounded(x[key],int(INT_RANGE[key])):
			return false
	if (x["intent"] in FAMILY) != (x["to"] != "player"):
		return false
	if (x["intent"] in NEXT) != (int(x["turn"]) > 0):
		return false
	if x["intent"] == "warning":
		return int(x["event_id"]) > 0 and x["hazard"] != "none"
	return int(x["event_id"]) == 0 and int(x["event_age_ms"]) == 0 and x["hazard"] == "none"

func _pair(x: Dictionary) -> Array:
	if x["intent"] in FAMILY:
		var q: Array = [x["actor"], x["to"]]
		q.sort()
		return q
	return [x["actor"],"player"]

func _key(audience: String, a: String, b: String) -> String:
	return audience + "/" + a + "/" + b

func _remember(x: Dictionary, now: int, line: Dictionary) -> void:
	var pair: Array = _pair(x)
	var key: String = _key(x["audience"],pair[0],pair[1])
	var prev: Dictionary = _history.get(key,{"encounters":0,"recent":[]})
	var recent: Array = prev["recent"]
	recent.append([line["group"],line["id"],now])
	while recent.size() > 8:
		recent.pop_front()
	var encounters := int(prev["encounters"]) + (0 if x["intent"] == "warning" else 1)
	_history[key] = {"encounters":mini(99999,encounters),"at":now,"recent":recent}
	_history_order.erase(key)
	_history_order.append(key)
	while _history_order.size() > LIMIT:
		_history.erase(_history_order.pop_front())

func _weather(x: Dictionary) -> String:
	if x["rain"] >= 400: return "rain"
	if x["fog"] >= 550: return "fog"
	if x["wind"] >= 730: return "wind"
	if x["approaching"]: return "approaching"
	if x["rain"] > 0: return "light_rain"
	return "dry"

func _band(t: int) -> String:
	if 300 <= t and t < 660: return "morning"
	if 660 <= t and t < 1020: return "day"
	if 1020 <= t and t < 1260: return "evening"
	return "night"

func _assess(x: Dictionary, now: int) -> Dictionary:
	var kind: String = x["intent"]
	var actor: Dictionary = _actors[x["actor"]]
	if not x["same_space"] or not x["line_clear"] or x["actor_state"] not in FREE or x["to_state"] not in FREE or x["distance_mm"] > 2600 or x["audience_mm"] > 4800:
		return _silent("not_near_clear_and_available")
	if kind in FAMILY:
		if not x["observer_clear"]: return _silent("ambient_outside_listener_space")
		var partner: Dictionary = _actors[x["to"]]
		if actor["relative"] != x["to"] or partner["relative"] != x["actor"] or actor["site"] != x["site"] or x["activity"] not in ["family_time","conversation","home_rest","shelter","rest"]:
			return _silent("household_or_activity_mismatch")
		if kind == "family_open" and (x["mood"] not in ["calm","friendly"] or now - _ambient_at < 20000):
			return _silent("ambient_quiet")
	var prior := ""
	if kind in NEXT:
		if _turn.is_empty() or x["turn"] != _turn["token"] or kind != _turn["expected"] or now < int(_turn["earliest"]):
			return _silent("no_live_turn")
		if [x["actor"],x["to"],x["audience"],x["site"]] != _turn["reply_identity"]:
			return _silent("wrong_turn_partner")
		if x["mood"] not in ["calm","friendly"]: return _silent("reply_inappropriate_now")
		prior = _turn["tag"]
	var incident := ""
	var incident_scope := ""
	if kind == "warning":
		incident_scope = str(x["site"]) + "/" + str(x["hazard"])
		incident = incident_scope + "/" + str(x["event_id"])
		if x["event_age_ms"] > 2500 or x["event_id"] <= 0: return _silent("stale_incident")
		if _events.has(incident): return _silent("incident_already_spoken")
		if now - int(_warning_at.get(incident_scope,-20000)) < 6500: return _silent("incident_channel_cooldown")
	var pair: Array = _pair(x)
	var key: String = _key(x["audience"],pair[0],pair[1])
	var row: Dictionary = _history.get(key,{"encounters":0,"at":-20000,"recent":[]})
	if kind not in NEXT and kind not in ["family_open","warning"] and now - int(row["at"]) < 1750:
		return _silent("pair_cooldown")
	if kind not in ["warning","help","farewell"] and x["mood"] == "alarmed":
		return _silent("alarm_requires_event_or_help")
	if not _active.is_empty() and (_active["audience"] != x["audience"] or kind != "warning" or _active["priority"] >= PRIORITIES[kind]):
		return _silent("speech_busy")
	var encounters := int(row["encounters"])
	var facts := {"site":x["site"],"place":x["place"],"time":_band(int(x["minute"])),"weather":_weather(x),
		"mood":x["mood"],"activity":x["activity"],"job":actor["job"],"relative":"known" if actor["relative"] != "" else "unknown",
		"hazard":x["hazard"],"known":"returning" if encounters >= 2 else ("seen" if encounters > 0 else "new"),
		"shelter":"open" if x["shelter_open"] else "not_confirmed","prior":prior}
	var hot: Dictionary = {}
	for old: Array in row["recent"]:
		if now - int(old[2]) < 35000:
			hot[old[0]] = true
	var had_matching := false
	var rank := -1
	var choices: Array = []
	for line: Dictionary in _by_intent.get(kind,[]):
		var matched := true
		for predicate: String in line["when"]:
			if facts[predicate] not in line["when"][predicate]:
				matched = false
				break
		if not matched:
			continue
		had_matching = true
		if kind != "warning" and hot.has(line["group"]):
			continue
		var score := int(line["rank"]) + int(line["when"].size())
		if score > rank:
			rank = score
			choices.clear()
		if score == rank:
			choices.append(line)
	if choices.is_empty():
		return _silent("repeat_suppressed" if had_matching else "no_relevant_rule")
	choices.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	return {"ok":true,"rule":choices[encounters % choices.size()],"incident":incident,
		"incident_scope":incident_scope,"priority":PRIORITIES[kind]}

func propose(x: Dictionary, now: int, authority: bool = false) -> Dictionary:
	if not authority: return _silent("host_authority")
	if not _snapshot(x) or not _tick(now): return _silent("invalid_context")
	if not _offer.is_empty(): return _silent("offer_reserved")
	var found: Dictionary = _assess(x,now)
	if not found["ok"]: return found
	if _serial >= MAX_MS - 1: return _silent("session_exhausted")
	_serial += 1
	_offer = {"token":_serial,"deadline":now+HOLD,"frame":x.duplicate(true),"id":found["rule"]["id"]}
	return {"ok":true,"action":"offer","token":_serial,"audience":x["audience"],"deadline_ms":now+HOLD}

func commit(token: int, x: Dictionary, now: int, ready: bool, authority: bool = false) -> Dictionary:
	if not authority: return _silent("host_authority")
	if not _bounded(token,MAX_MS) or token == 0 or not _snapshot(x) or not _tick(now):
		return _silent("invalid_context")
	if _offer.is_empty() or token != _offer["token"]: return _silent("stale_offer")
	var first: Dictionary = _offer
	if first["frame"]["audience"] != x["audience"]: return _silent("wrong_audience")
	_offer = {}
	if not ready: return _silent("presenter_declined")
	for k: String in ["intent","actor","to","audience","site","place","turn","event_id","hazard"]:
		if first["frame"][k] != x[k]:
			return _silent("context_changed")
	var found: Dictionary = _assess(x,now)
	if not found["ok"] or found["rule"]["id"] != first["id"]: return _silent("context_changed")
	var line: Dictionary = found["rule"]
	var who: Dictionary = _actors[x["actor"]]
	var relative := str(_actors[who["relative"]]["name"]) if who["relative"] != "" else ""
	var text: String = str(line["text"]).replace("{job}",str(who["job_tg"])).replace("{relative}",relative)
	var duration_ms := clampi(1150+text.length()*56,2450,7700)
	var replaced := int(_active.get("token",0))
	var previous_audience := str(_active.get("audience",""))
	_turn.clear()
	if x["intent"] == "family_open": _ambient_at = now
	_remember(x,now,line)
	if found["incident"] != "":
		var incident: String = found["incident"]
		_events[incident] = now
		_event_order.append(incident)
		_warning_at[found["incident_scope"]] = now
		while _event_order.size() > 32:
			_events.erase(_event_order.pop_front())
	var finish := now + duration_ms
	_active = {"token":token,"end":finish,"priority":found["priority"],"audience":x["audience"]}
	if line.has("next"):
		var next: String = line["next"]
		var a: String = x["to"] if next == "family_answer" else x["actor"]
		var b: String = x["actor"] if next == "family_answer" else x["to"]
		_turn = {"token":token,"audience":x["audience"],"expected":next,"earliest":finish+250,"expires":finish+9000,
			"reply_identity":[a,b,x["audience"],x["site"]],"tag":line.get("turn_tag","shelter")}
	return {"ok":true,"action":"subtitle","token":token,"audience":x["audience"],
		"replace_token":replaced,"replace_audience":previous_audience,
		"expires_ms":finish,"next_intent":line.get("next",""),"id":line["id"],"text":text,
		"speaker":who["name"],"speaker_id":x["actor"],"duration_ms":duration_ms,
		"voice_available":false,"voice_path":"","voice_seconds":0.0,"pitch":1.0,
		"legacy_id":line.get("legacy","")}

func cancel(token: int, why: String, now: int, audience: String, authority: bool = false) -> Dictionary:
	if not authority: return _silent("host_authority")
	if not _bounded(token,MAX_MS) or token == 0 or why not in ABORT or audience not in AUDIENCES or not _tick(now):
		return _silent("invalid_context")
	var canceled := false
	if int(_offer.get("token",0)) == token and _offer["frame"]["audience"] == audience:
		_offer.clear()
		canceled = true
	if int(_active.get("token",0)) == token and _active["audience"] == audience:
		_active.clear()
		canceled = true
	if int(_turn.get("token",0)) == token and _turn["audience"] == audience:
		_turn.clear()
		canceled = true
	if not canceled: return _silent("stale_cancellation")
	return {"ok":true,"action":"cancel","token":token,"audience":audience,"reason":why}

func export_state() -> Dictionary:
	var records: Array = []
	for key: String in _history_order:
		var parts := key.split("/")
		var row: Dictionary = _history[key]
		var ids: Array = []
		for previous: Array in row["recent"]: ids.append(previous[1])
		records.append({"audience":parts[0],"pair":[parts[1],parts[2]],"encounters":row["encounters"],"recent":ids})
	return {"schema":SIDE,"records":records}

func _save_counter(x: Variant) -> bool:
	if x is int: return x >= 0 and x <= 99999
	if x is float: return is_finite(x) and x >= 0.0 and x <= 99999.0 and floorf(x)==x
	return false

func load_state(saved: Dictionary, now: int, authority: bool = false) -> bool:
	if not authority or not _bounded(now,MAX_MS) or saved.size()!=2 or saved.get("schema","")!=SIDE or not saved.get("records") is Array:
		return false
	if now < _clock or (not _active.is_empty() and now < int(_active["end"])) \
		or (not _offer.is_empty() and now <= int(_offer["deadline"])):
		return false
	var rows: Array = saved["records"]
	if rows.size()>LIMIT: return false
	var new_data: Dictionary = {}
	var new_order: Array = []
	for v: Variant in rows:
		if not v is Dictionary or v.size()!=4 or not _one_value(v.get("audience"),AUDIENCES) or not _save_counter(v.get("encounters")) or not v.get("pair") is Array or not v.get("recent") is Array:
			return false
		var pair: Array = v["pair"]
		if pair.size()!=2 or not _one_value(pair[0],_actors) or not pair[1] is String:
			return false
		if pair[1]!="player" and (not _actors.has(pair[1]) or str(pair[0]) >= str(pair[1]) or _actors[pair[0]]["relative"] != pair[1]):
			return false
		var key: String = _key(v["audience"],pair[0],pair[1])
		if new_data.has(key) or v["recent"].size()>8: return false
		var recent: Array = []
		for id: Variant in v["recent"]:
			if not _one_value(id,_by_id): return false
			recent.append([_by_id[id]["group"],id,now-30000])
		new_data[key]={"encounters":int(v["encounters"]),"at":now-1750,"recent":recent}
		new_order.append(key)
	# Restore durable state, never discard live repeat/incident/ambient gates.
	for key: String in _history_order:
		var live: Dictionary = _history[key]
		var recent_hot: Array = []
		for recent: Array in live["recent"]:
			if now - int(recent[2]) < 35000:
				recent_hot.append(recent)
		if recent_hot.is_empty() and now - int(live["at"]) >= 1750:
			continue
		var row: Dictionary = new_data.get(key,{"encounters":0,"at":now-1750,"recent":[]})
		var merged: Dictionary = {}
		var order: Array = []
		for item: Array in row["recent"] + recent_hot:
			if not merged.has(item[0]): order.append(item[0])
			if not merged.has(item[0]) or int(item[2]) >= int(merged[item[0]][2]):
				merged[item[0]] = item
		var stable: Array = []
		for i: int in order.size(): stable.append([merged[order[i]],i])
		stable.sort_custom(func(a: Array,b: Array) -> bool:
			return int(a[0][2]) < int(b[0][2]) or (a[0][2] == b[0][2] and a[1] < b[1]))
		row["recent"] = []
		for i: int in range(maxi(0,stable.size()-8),stable.size()):
			row["recent"].append(stable[i][0])
		row["at"] = maxi(int(row["at"]),int(live["at"]))
		new_data[key] = row
		new_order.erase(key)
		new_order.append(key)
	while new_order.size() > LIMIT:
		new_data.erase(new_order.pop_front())
	_tick(now)
	_history = new_data
	_history_order = new_order
	_active.clear()
	_offer.clear()
	_turn.clear()
	return true

func import_legacy(old: Dictionary, now: int, audience: String, authority: bool = false) -> int:
	if not authority or audience not in AUDIENCES or not _tick(now):
		return 0
	var alias: Dictionary = {}
	for id: String in _by_id:
		var line: Dictionary = _by_id[id]
		if line.has("legacy"): alias[line["legacy"]]=id
	var count := 0
	for actor: String in _actors:
		var value: Variant = old.get(actor)
		if not value is Dictionary or not _save_counter(value.get("encounters")):
			continue
		var key := _key(audience,actor,"player")
		if _history.has(key): continue
		var recent: Array = []
		if value.get("recent") is Array:
			var previous: Array = value["recent"]
			var first := maxi(0,previous.size()-8)
			for i in range(first,previous.size()):
				var id: Variant = previous[i]
				if _one_value(id,alias):
					var mapped: String = alias[id]
					recent.append([_by_id[mapped]["group"],mapped,now-30000])
		_history[key]={"encounters":int(value["encounters"]),"at":now-1750,"recent":recent}
		_history_order.append(key)
		count += 1
		while _history_order.size()>LIMIT:
			_history.erase(_history_order.pop_front())
	return count
