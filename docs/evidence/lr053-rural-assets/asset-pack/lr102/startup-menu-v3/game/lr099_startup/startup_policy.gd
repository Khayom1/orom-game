extends RefCounted
## Exact view/state/settings data shared with the non-Godot replay.
const SPEC_JSON := """
{
  "schema": "orom.lr099.startup-ui/1",
  "base": "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1",
  "label": {
    "app": "ОРОМ",
    "heading": "Соҳили ором",
    "home_description": "Ба ҷаҳони деҳот хуш омадед.",
    "eyebrow": "Бозӣ бе интернет",
    "solo": "Бозии яккаса",
    "new_game": "Бозии нав",
    "continue_game": "Идома додан",
    "multiplayer": "Бозии гурӯҳӣ",
    "settings": "Танзимот",
    "back": "Бозгашт",
    "cancel": "Бекор кардан",
    "confirm_new": "Оғоз дар ҷойи ҷудогона",
    "confirm_details": "Бозии нав танҳо дар ҷойи ҷудогона оғоз мешавад. Сабти пешина нигоҳ дошта мешавад.",
    "exit": "Баромадан",
    "exit_question": "Аз ОРОМ мебароед?",
    "confirm_exit": "Баромадан",
    "save": "Сабт кардани танзимот",
    "reset": "Баргардондан ба пешфарз",
    "ready": "Омодаам",
    "not_ready": "Ҳоло омода нестам",
    "host": "Сохтани ҳуҷра",
    "discover": "Ҷустуҷӯи ҳуҷра",
    "join": "Пайваст бо IP",
    "name": "Номи бозингар дар шабакаи маҳаллӣ",
    "address": "Суроғаи IP-и маҳаллӣ",
    "port": "Порти маҳаллӣ",
    "start": "Дархости оғози бозӣ",
    "leave": "Тарк кардани ҳуҷра",
    "reconnect": "Аз нав пайваст шудан",
    "lobby_players": "Бозингарон: %d / 4",
    "peer_ready": "омода",
    "peer_wait": "интизор",
    "guest": "Меҳмон",
    "description_lan": "2–4 бозингар дар як Wi‑Fi ё нуқтаи дастрасӣ. Интернет ва ҳисоб лозим нест.",
    "description_solo": "Сабти мавҷуда танҳо ҳангоми идома додан кушода мешавад.",
    "description_settings": "Тағйиротро пас аз санҷидан сабт кунед.",
    "language_note": "Ин версия интерфейси тоҷикиро дастгирӣ мекунад.",
    "fps_note": "30, 60 ё 120 танҳо ҳадди интихобшуда аст, на ченаки иҷро.",
    "default_settings": "Пешфарз барқарор шуд. Барои нигоҳ доштан сабт кунед.",
    "discard": "Партофтани тағйирот",
    "keep_editing": "Идомаи таҳрир",
    "discovered": "Ҳуҷраҳои ёфтшуда"
  },
  "status": {
    "idle": "",
    "waiting_save": "Ҳолати сабт ҳоло муайян нест.",
    "valid_save": "Сабти мувофиқ ёфт шуд.",
    "empty_save": "Сабти бозӣ ҳанӯз нест.",
    "protected_save": "Сабти пешина ҳифз мешавад. Идома ҳоло дастрас нест.",
    "continuing": "Сабт кушода мешавад…",
    "starting_game": "Бозӣ омода мешавад…",
    "launch_failed": "Бозӣ оғоз нашуд. Сабти мавҷуда тағйир наёфт.",
    "settings_saved": "Танзимот дар дастгоҳ нигоҳ дошта шуд.",
    "settings_failed": "Сабти танзимот муваффақ нашуд. Нусхаи пешина ҳифз аст.",
    "settings_invalid": "Ин қимат дастгирӣ намешавад.",
    "settings_recovered": "Танзимоти пешина аз нусхаи солим хонда шуд.",
    "settings_protected": "Файли танзимот ҳифз шуд. Ҳоло онро иваз намекунем.",
    "settings_default": "Танзимоти дуруст хонда нашуд; пешфарз истифода мешавад.",
    "unsaved": "Тағйирот ҳанӯз нигоҳ дошта нашудааст.",
    "lan_idle": "Ҳуҷра созед ё ба ҳуҷраи маҳаллӣ пайваст шавед.",
    "lan_unavailable": "Пайвасти маҳаллӣ ҳоло омода нест.",
    "lan_discovering": "Ҳуҷраҳо ҷустуҷӯ мешаванд…",
    "lan_joining": "Пайваст шуда истодааст…",
    "lan_hosting": "Ҳуҷра сохта мешавад…",
    "lan_lobby": "Ҳуҷра кушода аст. Ҳамаи бозингарон бояд омода бошанд.",
    "lan_wait": "Ҷавоби шабака дар интизор аст…",
    "lan_starting": "Дархости мизбон тасдиқи бозингаронро интизор аст…",
    "lan_started": "Бозии гурӯҳӣ аз мизбон қабул шуд.",
    "lan_disconnected": "Пайваст қатъ шуд. Аз нав пайваст шавед ё баргардед.",
    "lan_host_left": "Мизбон аз ҳуҷра баромад.",
    "lan_no_rooms": "Дар ин шабака ҳуҷра ёфт нашуд. IP-ро дастӣ ворид кунед.",
    "lan_full": "Ҳуҷра пур аст (4 бозингар).",
    "lan_invalid_address": "Суроғаи воқеии IP-и маҳаллӣ ва порти дурустро ворид кунед.",
    "lan_permission": "Дастрасӣ ба шабакаи маҳаллӣ рад шуд.",
    "lan_error": "Пайваст муваффақ нашуд. Шабакаи маҳаллиро санҷед.",
    "lan_malformed": "Маълумоти ҳуҷра тасдиқ нашуд.",
    "lan_outside": "Шумо аз ҳуҷра баромадед.",
    "lan_rooms": "Ҳуҷраро интихоб кунед ё IP-ро дастӣ ворид кунед.",
    "lan_start_requires_ready": "Барои оғоз аз 2 то 4 бозигар бояд омода бошанд.",
    "lan_start_unavailable": "Санҷиши оғози бозӣ ҳанӯз пайваст нест. Ҳуҷра боз мемонад.",
    "lan_start_deferred": "Ҳоло оғози бозӣ иҷозат дода нашуд. Ҳуҷра боз мемонад.",
    "lan_start_party_changed": "Ҳайати ҳуҷра тағйир ёфт. Омодагии бозигаронро аз нав санҷед.",
    "lan_held": "Ҳуҷра омода аст. Гузариш ба бозӣ ҳанӯз тасдиқ нашудааст."
  },
  "settings": [
    [
      "quality",
      "choice",
      1,
      "Графика",
      [
        "Сарфакор",
        "Мутавозин",
        "Баланд"
      ]
    ],
    [
      "fps",
      "choice",
      0,
      "Ҳадди кадрҳо",
      [
        "30 кадр/с",
        "60 кадр/с",
        "120 кадр/с"
      ]
    ],
    [
      "adaptive",
      "bool",
      true,
      "Сифати худкор"
    ],
    [
      "show_fps",
      "bool",
      false,
      "Нишон додани FPS"
    ],
    [
      "nature_volume",
      "range",
      0.8,
      "Садои табиат",
      0,
      1,
      0.05
    ],
    [
      "effects_volume",
      "range",
      0.75,
      "Садои таъсирҳо",
      0,
      1,
      0.05
    ],
    [
      "voice_volume",
      "range",
      0.8,
      "Овоз ва гуфтугӯ",
      0,
      1,
      0.05
    ],
    [
      "music_volume",
      "range",
      0.2,
      "Мусиқӣ",
      0,
      1,
      0.05
    ],
    [
      "subtitles",
      "bool",
      true,
      "Зернависҳо"
    ],
    [
      "sensitivity",
      "range",
      1,
      "Ҳассосияти нигоҳ",
      0.4,
      2,
      0.1
    ],
    [
      "touch_scale",
      "range",
      1,
      "Андозаи тугмаҳо",
      0.85,
      1.35,
      0.05
    ],
    [
      "left_handed",
      "bool",
      false,
      "Идоракунӣ барои дасти чап"
    ],
    [
      "invert_y",
      "bool",
      false,
      "Самти амудии баръакс"
    ],
    [
      "diagnostics",
      "bool",
      false,
      "Нишондиҳандаҳои иҷро"
    ],
    [
      "locale",
      "fixed",
      "tg-TJ",
      "Забони интерфейс",
      [
        "Тоҷикӣ"
      ]
    ]
  ],
  "layout": {
    "min_touch_height": 54,
    "compact_breakpoint": 640,
    "safe_padding": 20,
    "panel_max_width": 700,
    "lan_max_players": 4,
    "default_lan_port": 24565
  },
  "transitions": {
    "home": {
      "solo": "solo",
      "multiplayer": "lan",
      "settings": "settings",
      "exit": "exit_confirm"
    },
    "solo": {
      "back": "home",
      "new_game": "new_confirm"
    },
    "lan": {
      "back": "home"
    },
    "settings": {
      "back": "home"
    },
    "new_confirm": {
      "back": "solo"
    },
    "exit_confirm": {
      "back": "home"
    }
  },
  "save_status": [
    "checking",
    "valid",
    "empty",
    "protected"
  ],
  "lan_phases": [
    "offline",
    "joining",
    "discovering",
    "lobby",
    "error",
    "start_pending",
    "start_held"
  ]
}
"""
var spec: Dictionary = {}

func _init() -> void:
	var parsed: Variant = JSON.parse_string(SPEC_JSON)
	if parsed is Dictionary:
		spec = parsed

func label(key: String) -> String:
	return str(spec.get("label", {}).get(key, ""))

func text(key: String) -> String:
	return str(spec.get("status", {}).get(key, spec.get("status", {}).get("lan_error","")))

func transitions(page: String, action: String) -> String:
	return str(spec.get("transitions", {}).get(page, {}).get(action,""))

func defaults() -> Dictionary:
	var output: Dictionary = {}
	for row: Array in spec.get("settings",[]):
		output[str(row[0])] = row[2]
	return output

func setting_row(key: String) -> Array:
	for row: Array in spec.get("settings",[]):
		if str(row[0]) == key:
			return row
	return []

func setting_value(row: Array, value: Variant) -> Variant:
	if row.is_empty():
		return null
	match str(row[1]):
		"bool":
			if value is bool:
				return value
		"choice":
			if (value is int or value is float) and is_finite(float(value)) and float(value)==floorf(float(value)):
				if float(value)>=0.0 and float(value)<float(row[4].size()):
					return int(value)
		"range":
			if (value is int or value is float) and is_finite(float(value)):
				var z: float = float(value)
				var lo: float = float(row[4])
				var hi: float = float(row[5])
				if z>=lo and z<=hi:
					return clampf(snappedf(z,float(row[6])),lo,hi)
		"fixed":
			if value is String and str(value)==str(row[2]):
				return value
	return null

func normalise(candidate: Dictionary, strict: bool=false) -> Dictionary:
	var result := defaults()
	if result.is_empty():
		return {}
	if strict and result.size()!=candidate.size():
		return {}
	for key in result:
		if not candidate.has(key):
			if strict:
				return {}
			continue
		var converted: Variant = setting_value(setting_row(str(key)),candidate[key])
		if converted == null:
			if strict:
				return {}
		else:
			result[key] = converted
	return result

func legacy_settings(profile: Dictionary) -> Dictionary:
	var merged := normalise(profile)
	merged.erase("locale") # Main's existing config contract supports Tajik; no invented setting.
	return merged

func local_endpoint(address: String, port: int) -> bool:
	var ip: String = address.strip_edges().to_lower()
	if port<1024 or port>65535 or ip.is_empty() or ip.length()>45 or not ip.is_valid_ip_address():
		return false
	# UI guard only. Actual subnet/interface authority belongs to the LAN adapter.
	if ip.contains(":"):
		return ip.begins_with("fe80:") or ip.begins_with("fc") or ip.begins_with("fd")
	var parts := ip.split(".")
	if parts.size()!=4:
		return false
	var a: int = int(parts[0])
	var b: int = int(parts[1])
	return a==10 or (a==192 and b==168) or (a==172 and b>=16 and b<=31)

func bounded_room_name(value: String) -> String:
	var name: String = value.strip_edges().left(24)
	var out := ""
	for i: int in range(name.length()):
		var code: int = name.unicode_at(i)
		if code>=32 and code!=127 and not (code>=0x202A and code<=0x202E) and not (code>=0x2066 and code<=0x2069):
			out += String.chr(code)
	if out.strip_edges().is_empty():
		return label("guest")
	return out
