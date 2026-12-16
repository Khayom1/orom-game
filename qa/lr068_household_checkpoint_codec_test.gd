extends SceneTree
## Exact authored fictional IDs; test capability/observations are synthetic.
const Codec = preload("res://game/lr068_household_checkpoint_codec.gd")
const ROSTER_PATH := "res://assets/population/roster.v1.json"
const ROSTER_SHA := "5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"
const INVENTORY_SHA := "6c45c905d5a316d07ffca79238d1a94e5892510c03423bdff5e50ed4dd872921"
const SEED := 94731
const COLD_PATH := "user://lr068-codec-qa-only.dat"
# Read-only normalized projection from exact inventory #61. No coordinates,
# person names, plans, active ownership, code imports, or other source fields.
const INVENTORY := {
  "family_01": {
    "caretaker": "navruz",
    "groups": [
      {
        "id": "lr060_family_01_sheep",
        "animals": [
          "lr060_family_01_sheep_01",
          "lr060_family_01_sheep_02",
          "lr060_family_01_sheep_03"
        ]
      }
    ]
  },
  "family_02": {
    "caretaker": "shirin",
    "groups": [
      {
        "id": "lr060_family_02_chicken",
        "animals": [
          "lr060_family_02_chicken_01",
          "lr060_family_02_chicken_02",
          "lr060_family_02_chicken_03",
          "lr060_family_02_chicken_04",
          "lr060_family_02_chicken_05"
        ]
      }
    ]
  },
  "family_03": {
    "caretaker": "gulnora",
    "groups": [
      {
        "id": "lr060_family_03_goat",
        "animals": [
          "lr060_family_03_goat_01",
          "lr060_family_03_goat_02",
          "lr060_family_03_goat_03"
        ]
      }
    ]
  },
  "bog_family_01": {
    "caretaker": "bog_mavluda",
    "groups": [
      {
        "id": "lr060_bog_family_01_cattle",
        "animals": [
          "lr060_bog_family_01_cattle_01",
          "lr060_bog_family_01_cattle_02"
        ]
      },
      {
        "id": "lr060_bog_family_01_dog",
        "animals": [
          "lr060_bog_family_01_dog_01"
        ]
      }
    ]
  },
  "bog_family_02": {
    "caretaker": "bog_zebo",
    "groups": [
      {
        "id": "lr060_bog_family_02_chicken",
        "animals": [
          "lr060_bog_family_02_chicken_01",
          "lr060_bog_family_02_chicken_02",
          "lr060_bog_family_02_chicken_03",
          "lr060_bog_family_02_chicken_04",
          "lr060_bog_family_02_chicken_05"
        ]
      }
    ]
  },
  "bog_family_03": {
    "caretaker": "bog_aziz",
    "groups": [
      {
        "id": "lr060_bog_family_03_goat",
        "animals": [
          "lr060_bog_family_03_goat_01",
          "lr060_bog_family_03_goat_02",
          "lr060_bog_family_03_goat_03"
        ]
      },
      {
        "id": "lr060_bog_family_03_chicken",
        "animals": [
          "lr060_bog_family_03_chicken_01",
          "lr060_bog_family_03_chicken_02",
          "lr060_bog_family_03_chicken_03",
          "lr060_bog_family_03_chicken_04",
          "lr060_bog_family_03_chicken_05"
        ]
      }
    ]
  },
  "cha_family_01": {
    "caretaker": "cha_nigina",
    "groups": [
      {
        "id": "lr060_cha_family_01_cattle",
        "animals": [
          "lr060_cha_family_01_cattle_01",
          "lr060_cha_family_01_cattle_02"
        ]
      }
    ]
  },
  "cha_family_02": {
    "caretaker": "cha_yusuf",
    "groups": [
      {
        "id": "lr060_cha_family_02_sheep",
        "animals": [
          "lr060_cha_family_02_sheep_01",
          "lr060_cha_family_02_sheep_02",
          "lr060_cha_family_02_sheep_03"
        ]
      }
    ]
  },
  "cha_family_03": {
    "caretaker": "cha_firuza",
    "groups": [
      {
        "id": "lr060_cha_family_03_cattle",
        "animals": [
          "lr060_cha_family_03_cattle_01",
          "lr060_cha_family_03_cattle_02"
        ]
      }
    ]
  },
  "household_p021": {
    "caretaker": "p021_n01",
    "groups": [
      {
        "id": "lr060_household_p021_cattle",
        "animals": [
          "lr060_household_p021_cattle_01",
          "lr060_household_p021_cattle_02"
        ]
      },
      {
        "id": "lr060_household_p021_cat",
        "animals": [
          "lr060_household_p021_cat_01"
        ]
      }
    ]
  },
  "household_p022": {
    "caretaker": "p022_n02",
    "groups": [
      {
        "id": "lr060_household_p022_chicken",
        "animals": [
          "lr060_household_p022_chicken_01",
          "lr060_household_p022_chicken_02",
          "lr060_household_p022_chicken_03",
          "lr060_household_p022_chicken_04",
          "lr060_household_p022_chicken_05"
        ]
      },
      {
        "id": "lr060_household_p022_domestic_duck",
        "animals": [
          "lr060_household_p022_domestic_duck_01",
          "lr060_household_p022_domestic_duck_02",
          "lr060_household_p022_domestic_duck_03"
        ]
      }
    ]
  },
  "household_p023": {
    "caretaker": "p023_n01",
    "groups": [
      {
        "id": "lr060_household_p023_sheep",
        "animals": [
          "lr060_household_p023_sheep_01",
          "lr060_household_p023_sheep_02",
          "lr060_household_p023_sheep_03"
        ]
      }
    ]
  }
}

var checks: Array[Dictionary] = []
var authority_calls := 0

func _initialize() -> void:
	run.call_deferred()

func check(label: String, passed: bool, detail: Variant = "") -> bool:
	checks.append({"label":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ") + label + " " + str(detail))
	return passed

func asserted(row: Dictionary) -> bool:
	authority_calls += 1
	# A real caller must compare independently observed Main simulation.
	# This source-only fixture simulates that out-of-band assertion.
	return row.has("elapsed_min") and int(row.elapsed_min) > 0

func build_catalog() -> Dictionary:
	if FileAccess.get_sha256(ROSTER_PATH) != ROSTER_SHA:
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROSTER_PATH))
	if not parsed is Dictionary or parsed.households.size() != 40:
		return {}
	var families: Array = []
	var all_members := 0
	var all_animals := 0
	var all_groups := 0
	for roster: Dictionary in parsed.households:
		var source: Dictionary = INVENTORY.get(roster.id, {})
		var person_ids: Array = roster.members.map(func(member: Dictionary):return String(member.id))
		var groups: Array = source.get("groups",[]).duplicate(true)
		var caregiver: String = source.get("caretaker","")
		if not source.is_empty() and not person_ids.has(caregiver):
			return {}
		all_members += person_ids.size()
		all_groups += groups.size()
		for row: Dictionary in groups:
			all_animals += row.animals.size()
		families.append({"id":roster.id,"members":person_ids,"caretaker":caregiver,"groups":groups})
	if all_members != 159 or all_animals != 48 or all_groups != 16 or INVENTORY.size() != 12:
		return {}
	return {"roster_sha256":ROSTER_SHA,"inventory_sha256":INVENTORY_SHA,
		"seed":SEED,"families":families}

func care(household: String, group: Dictionary, actor: String, day: int, start: int, end: int,
		stage: String = "morning") -> Dictionary:
	return {"household_id":household,"kind":"care","task_id":"%d:%s:%s" % [day,group.id,stage],
		"actor_id":actor,"group_id":group.id,"animal_ids":group.animals.duplicate(),
		"day":day,"start_min":start,"end_min":end,"elapsed_min":end-start}

func schedule(household: String, actor: String, task: String, day: int, start: int, end: int) -> Dictionary:
	return {"household_id":household,"kind":"schedule","task_id":task,
		"actor_id":actor,"group_id":"","animal_ids":[],
		"day":day,"start_min":start,"end_min":end,"elapsed_min":end-start}

func refusal(result: Dictionary) -> bool:
	return not result.ok and result.status == "refused" and not result.has("state") and not result.has("bytes")

func modified(row: Dictionary, key: String, value: Variant) -> Dictionary:
	var out: Dictionary = row.duplicate(true)
	out[key] = value
	return out

func shuffled_catalog(source: Dictionary) -> Dictionary:
	var out: Dictionary = source.duplicate(true)
	out.families.reverse()
	for row: Dictionary in out.families:
		row.members.reverse()
		row.groups.reverse()
		for group: Dictionary in row.groups:
			group.animals.reverse()
	return out

func repack(body: String, header: String = Codec.MAGIC) -> PackedByteArray:
	var bytes := header.to_ascii_buffer()
	bytes.append_array(body.sha256_buffer())
	bytes.append_array(body.to_utf8_buffer())
	return bytes

func seed_expected(catalog: Dictionary) -> Dictionary:
	var start := Codec.begin_new(catalog,210,950)
	if not start.ok:
		return start
	var known: Dictionary = INVENTORY["bog_family_01"].groups[0]
	var a := care("bog_family_01",known,"bog_mavluda",210,350,359)
	var b := schedule("bog_family_01","bog_mavluda","work_210_1",210,500,530)
	var s1 := Codec.append_observed(start.state,catalog,a,asserted)
	if not s1.ok:
		return s1
	return Codec.append_observed(s1.state,catalog,b,asserted)

func run() -> void:
	var catalog := build_catalog()
	if not check("Exact validated roster plus projected inventory: 40 families, 159 members, 12 inventory households, 16 groups, 48 animal IDs",not catalog.is_empty()):
		finish()
		return
	var start := Codec.begin_new(catalog,210,950)
	var completed := seed_expected(catalog)
	if not check("Explicit new-game creation and two independently acknowledged fixture observations succeed",
		start.ok and start.state.receipts.is_empty() and completed.ok and completed.state.receipts.size() == 2):
		finish()
		return
	var known: Dictionary = INVENTORY["bog_family_01"].groups[0]
	var a := care("bog_family_01",known,"bog_mavluda",210,350,359)
	var b := schedule("bog_family_01","bog_mavluda","work_210_1",210,500,530)
	var bytes := Codec.encode(completed.state,catalog)
	if not check("Canonical packet created within capacity and source catalog remains unchanged",
		bytes.ok and bytes.bytes.size() < Codec.MAX_BYTES and catalog == build_catalog()):
		finish()
		return
	var raw: PackedByteArray = bytes.bytes
	var baseline: PackedByteArray = raw.duplicate()
	var read := Codec.decode(raw,catalog)
	var copy: Dictionary = completed.state.duplicate(true)
	copy.receipts.reverse()
	copy.receipts[1].animal_ids.reverse()
	var reordered := Codec.encode(copy,shuffled_catalog(catalog))
	check("Canonical byte identity under input roster/group/receipt reordering and exact load→save replay",
		read.ok and read.state == completed.state and reordered.ok and reordered.bytes == raw
			and Codec.encode(read.state,catalog).bytes == raw, raw.size())
	var fresh_reads := authority_calls
	var dupe := Codec.append_observed(read.state,catalog,a,Callable())
	check("Exact same-day event identity is idempotent without invoking authorization twice",
		dupe.ok and dupe.status == "duplicate_unchanged" and authority_calls == fresh_reads
			and Codec.encode(dupe.state,catalog).bytes == raw)
	var changed := modified(a,"elapsed_min",10)
	changed["end_min"] = 360
	check("Same receipt identity with differing elapsed time refuses rather than overwriting",
		refusal(Codec.append_observed(read.state,catalog,changed,asserted)))
	check("A planned row or caller without an actual-observation verifier cannot become an executed receipt",
		refusal(Codec.append_observed(start.state,catalog,a,Callable()))
		and refusal(Codec.append_observed(start.state,catalog,a,func(_r: Dictionary)->bool:return false))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"status","planned"),asserted))
		and refusal(Codec.append_observed(start.state,catalog,a,func(_r: Dictionary)->String:return "true")))
	check("A callback may not mutate the original receipt, checkpoint or canonical payload through its copy",
		Codec.append_observed(start.state,catalog,a,func(r: Dictionary)->bool:
			r.actor_id = "forged_npc"
			r.animal_ids.clear()
			return true).state.receipts[0] == a and start.state.receipts.is_empty() and a.animal_ids.size() == 2)
	check("Alternate household and non-caretaker actor, unknown group, and misplaced schedule ownership all refuse",
		refusal(Codec.append_observed(start.state,catalog,modified(a,"household_id","bog_family_02"),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"actor_id","bog_rustam"),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"group_id","unknown_group"),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(b,"group_id",known.id),asserted)))
	check("Partial/foreign/duplicate/excess animal sets refuse and exact frozen group count survives",
		refusal(Codec.append_observed(start.state,catalog,modified(a,"animal_ids",[known.animals[0]]),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"animal_ids",[known.animals[0],"alien_animal"]),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"animal_ids",[known.animals[0],known.animals[0]]),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"animal_ids",Array(range(17))),asserted)))
	var before_bad_tokens := authority_calls
	check("Care tokens bind the exact observed day/group and supported phase before invoking authority",
		refusal(Codec.append_observed(start.state,catalog,modified(a,"task_id","209:%s:morning" % known.id),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"task_id","210:lr060_bog_family_01_dog:morning"),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"task_id","0210:%s:morning" % known.id),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"task_id","210:%s:planned" % known.id),asserted))
		and authority_calls == before_bad_tokens)
	var old := modified(a,"day",209)
	var future := modified(a,"day",211)
	check("Retroactive, future, unfinished, non-integral and impossible elapsed receipts refuse",
		refusal(Codec.append_observed(start.state,catalog,old,asserted))
		and refusal(Codec.append_observed(start.state,catalog,future,asserted))
		and refusal(Codec.append_observed(start.state,catalog,schedule("bog_family_01","bog_mavluda","late",210,940,960),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"start_min",350.5),asserted))
		and refusal(Codec.append_observed(start.state,catalog,modified(a,"elapsed_min",0),asserted)))
	check("One actor cannot complete overlapping schedules; rejected input cannot mutate either prior receipt",
		refusal(Codec.append_observed(read.state,catalog,schedule("bog_family_01","bog_mavluda","overlap",210,525,540),asserted))
		and Codec.encode(read.state,catalog).bytes == raw)
	var end_of_day := Codec.advance(read.state,catalog,210,1440)
	var tomorrow := Codec.advance(end_of_day.state,catalog,211,0)
	var retire := Codec.advance(tomorrow.state,catalog,212,0,true)
	check("Monotonic midnight replay retains previous day; later pruning needs explicit approval and returns the original rows",
		end_of_day.ok and tomorrow.ok and tomorrow.stamp > end_of_day.stamp and tomorrow.state.receipts.size() == 2
		and refusal(Codec.advance(tomorrow.state,catalog,212,0))
		and retire.ok and retire.state.receipts.is_empty() and retire.retired == read.state.receipts
		and refusal(Codec.advance(read.state,catalog,209,1440))
		and refusal(Codec.advance(read.state,catalog,213,0)))
	check("Caller floor rejects stale bytes; current exact bytes accepted and no input touched",
		refusal(Codec.decode(raw,catalog,Codec.checkpoint_stamp(210,951)))
		and Codec.decode(raw,catalog,Codec.checkpoint_stamp(210,950)).ok and raw == baseline)
	var invalid_roster: Dictionary = catalog.duplicate(true)
	invalid_roster.families.append(invalid_roster.families[0])
	var changed_hash := modified(catalog,"roster_sha256","b".repeat(64))
	var changed_scope: Dictionary = catalog.duplicate(true)
	changed_scope.families[0].members.append("unknown_npc")
	check("Registry overflow, changed immutable dataset hash and changed approved roster scope all refuse",
		refusal(Codec.begin_new(invalid_roster,210,950)) and refusal(Codec.decode(raw,changed_hash))
		and refusal(Codec.decode(raw,changed_scope)))
	var mutated: PackedByteArray = raw.duplicate()
	mutated[-1] = mutated[-1] ^ 1
	var huge := PackedByteArray()
	huge.resize(Codec.MAX_BYTES + 1)
	var body := JSON.stringify(completed.state,"",true,true)
	var altered_schema := JSON.stringify(modified(completed.state,"schema",2),"",true,true)
	var malformed := repack(body.substr(0,body.length()-1))
	var depth := repack("[".repeat(10) + "0" + "]".repeat(10))
	check("Truncation, corruption, oversize, unknown envelope/version, malformed and excessive JSON all refuse without replacement",
		refusal(Codec.decode(raw.slice(0,raw.size()-2),catalog)) and refusal(Codec.decode(mutated,catalog))
		and refusal(Codec.decode(huge,catalog)) and refusal(Codec.decode(repack(body,"OROMHH9"),catalog))
		and refusal(Codec.decode(repack(altered_schema),catalog)) and refusal(Codec.decode(malformed,catalog))
		and refusal(Codec.decode(depth,catalog)) and raw == baseline)
	var duplicate_key := repack(body.substr(0,body.length()-1) + ',"minute":950}')
	check("Recomputed checksum cannot hide duplicated keys, trailing commas or alternate canonical spacing",
		refusal(Codec.decode(duplicate_key,catalog))
		and refusal(Codec.decode(repack(body.substr(0,body.length()-1) + ",}"),catalog))
		and refusal(Codec.decode(repack(" " + body),catalog)))
	var legacy1 := Codec.open_extension(1,false,null,catalog)
	var legacy2 := Codec.open_extension(2,false,null,catalog)
	check("Absent legacy v1/v2 are preserved, and unexpected present v1, v3 or corrupt v2 never yield default state",
		legacy1.status == "legacy_unchanged" and not legacy1.has("state")
		and legacy2.status == "legacy_unchanged" and not legacy2.has("state")
		and refusal(Codec.open_extension(1,true,raw,catalog)) and refusal(Codec.open_extension(3,false,null,catalog))
		and refusal(Codec.open_extension(2,true,mutated,catalog)) and Codec.open_extension(2,true,raw,catalog).state == read.state
		and raw == baseline)
	var over := Codec.begin_new(catalog,210,950)
	for i in 24:
		over = Codec.append_observed(over.state,catalog,schedule("bog_family_01","bog_mavluda","slot_%d" % i,210,i,i+1),asserted)
		if not over.ok:
			break
	check("The 24-per-family/day bound is enforced before any 25th completion is admitted",
		over.ok and over.state.receipts.size() == 24
		and refusal(Codec.append_observed(over.state,catalog,schedule("bog_family_01","bog_mavluda","slot_extra",210,25,26),asserted)))
	var oversized_state: Dictionary = read.state.duplicate(true)
	oversized_state.receipts.resize(Codec.MAX_RECEIPTS + 1)
	check("Global receipt-array ceiling refuses before traversing oversized slots",refusal(Codec.encode(oversized_state,catalog)))
	var count := Codec.begin_new(catalog,210,950)
	for household: Dictionary in catalog.families:
		count = Codec.append_observed(count.state,catalog,schedule(household.id,household.members[0],"gameday_visit",210,50,61),asserted)
		if not count.ok:
			break
		for i in household.groups.size():
			count = Codec.append_observed(count.state,catalog,care(household.id,household.groups[i],household.caretaker,210,100+i*20,110+i*20),asserted)
			if not count.ok:
				break
		if not count.ok:
			break
	var combined := Codec.encode(count.get("state"),catalog)
	check("Bounded whole-roster envelope cycles 40 schedule + 16 exact group receipts without activating any actor",
		combined.ok and combined.state.receipts.size() == 56 and Codec.decode(combined.bytes,catalog).ok,
		combined.bytes.size() if combined.ok else combined.reason)
	var args := OS.get_cmdline_user_args()
	if "--write-fixture" in args:
		if check("Cold writer refuses to overwrite a prior isolated QA packet",not FileAccess.file_exists(COLD_PATH)):
			var target := FileAccess.open(COLD_PATH,FileAccess.WRITE)
			if check("Cold writer opens only the dedicated QA file",target != null):
				target.store_buffer(raw)
				target.close()
				check("Cold fixture exact bytes persisted for independent replay",FileAccess.get_file_as_bytes(COLD_PATH) == raw)
	elif "--read-fixture" in args:
		var cold := FileAccess.get_file_as_bytes(COLD_PATH)
		var came := Codec.decode(cold,catalog)
		check("Independent cold process loads exact unchanged packet and reconstructs deterministic fictional receipt state",
			came.ok and cold == raw and came.state == read.state and FileAccess.get_file_as_bytes(COLD_PATH) == cold)
	finish()

func finish() -> void:
	var failures := checks.filter(func(row: Dictionary): return not row.passed).size()
	print("OROM_LR068_HOUSEHOLD_CODEC " + JSON.stringify({"checks":checks.size(),"failed":failures,
		"engine":Engine.get_version_info().string,"actual_verification_callbacks":authority_calls}, "", true))
	quit(0 if failures == 0 else 1)
