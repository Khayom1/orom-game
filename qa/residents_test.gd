extends SceneTree
## Real six-body movement over the production mesh. Run with --fixed-fps 30.
var game
var life
var calls := 0
var warnings := 0
var checks: Array[Dictionary] = []
var ok := true

func _initialize() -> void: _run.call_deferred()
func wait_seconds(seconds: float) -> void:
	for i in roundi(seconds*Engine.physics_ticks_per_second): await physics_frame

func check(label: String, passed: bool, detail: Variant="") -> void:
	ok = ok and passed
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
	checks.append({"test":label,"passed":passed,"detail":str(detail)})

func _run() -> void:
	game=preload("res://game/main.tscn").instantiate()
	game.inspection=true
	root.add_child(game)
	game.set_process(false)
	life=game.life
	game.player.position=Vector3(19,2,5)
	life.bird_called.connect(func(_at,_variant): calls+=1)
	life.subtitle_requested.connect(func(t,_speaker,_length):
		if "ресмон" in t or "моҳӣ" in t: warnings+=1)
	await wait_seconds(1.5)
	var guests: Array=life.humans
	var angler=guests[1]
	var swimmer=guests[3]
	check("six distinct guest names and rigs", guests.size()==6 and guests.all(func(n): return n.avatar!=null and n.avatar.model_index==n.model_index and n.display_name.length()>3))
	check("angler and swimmer reserve different coves",angler.state=="fish" and swimmer.state=="swim" and angler.bay==0 and swimmer.bay==1)
	check("another swimmer cannot take a reserved cove",life.water_bay(guests[0],"swim")==-1)
	await wait_seconds(6.5)
	check("phone user stops by the water",guests[2].state=="phone" and guests[2].route.is_empty(),guests[2].position)
	await wait_seconds(13.0)
	var swimmer_head:Vector3=swimmer.avatar.head_position_world()
	var head_clearance:float=swimmer_head.y-swimmer.water_level
	check("swimmer enters deep water and floats",swimmer.swimming and swimmer.position.z < -5.8 and not swimmer.is_on_floor() and absf(swimmer.position.y-swimmer.swim_motion.float_target())<0.17 and head_clearance>.04 and head_clearance<.48,{"position":swimmer.position,"target":swimmer.swim_motion.float_target(),"head_above_water":head_clearance})
	check("angler actually reached dry shore", angler.route.is_empty() and angler.position.distance_to(angler.destination)<0.35,angler.position)
	check("morning bird calls audible within range",calls>0,calls)
	game.player.position=Vector3(life.WATER_BAYS[0],0.1,-0.43)
	await wait_seconds(0.8)
	check("approaching the line prompts one warning",warnings==1,warnings)
	game.player.position=Vector3(21,2,6)
	life.storm_approaching=true
	await wait_seconds(1.0)
	var count:=calls
	await wait_seconds(10.0)
	check("flock retreats before rain and stops calling",life.birds.all(func(b): return b.state=="perch" and b.global_position.distance_to(life.bird_perch_point(b.bird_id))<0.05) and calls==count,life.birds.map(func(b):return b.state))
	life.storm_approaching=false
	life.rain=0.76
	await wait_seconds(1.8)
	check("rain changes every route",guests.all(func(n):return n.state=="shelter" and n.has_seat),guests.map(func(n):return n.state))
	await wait_seconds(34.0)
	check("each guest reached their assigned room through a real moving door",guests.all(func(n):return n.seated and n.position.distance_to(game.lodges.rooms[n.model_index-1].global_position)<0.045),guests.map(func(n):return n.position))
	check("doors closed behind residents",game.lodges.doors.all(func(d):return d.fraction==0.0))
	life.rain=0.0
	life.hour=22.0
	await wait_seconds(3.0)
	check("clear night keeps guests indoors and birds quiet",guests.all(func(n):return n.seated) and calls==count)
	life.hour=8.3
	life.fog=0.82
	check("dense fog still calls for shelter",life.needs_shelter())
	life.fog=0.0
	life.wind=0.81
	check("strong wind still calls for shelter",life.needs_shelter())
	life.wind=0.25
	await wait_seconds(18.0)
	check("clear daylight releases everyone, including returning birds",guests.all(func(n):return n.state!="shelter") and guests.filter(func(n):return n.position.z<16.0).size()>=4 and life.birds.any(func(b):return b.state in ["drink","forage","rest"] and b.position.z<12),guests.map(func(n):return n.position))
	FileAccess.open("res://build/residents.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks},"  "))
	print("OROM_RESIDENTS_OK" if ok else "OROM_RESIDENTS_FAILED")
	quit(0 if ok else 1)
