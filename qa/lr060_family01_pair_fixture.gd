extends SceneTree
## Explicitly marked ephemeral full-stack Main acceptance fixture; never
## invoked by the game's defaults, exports, save system or network code.
const Scene = preload("res://game/main.tscn")
const Pair = preload("res://qa/support/lr060_family01_pair_adapter.gd")
const Building = preload("res://game/lr060_family01_stall.gd")
const RESULT := "user://lr060-family01-pair.json"
const TICK_CAP := 3900

var game:Node3D
var pair:=Pair.new()
var witness:Array[Dictionary]=[]
var floor_ticks:=0
var ticks_used:=0
var completed_transfers:=0
var authorized_gap_rejection:=false
var sampling:=false

func _initialize()->void: run.call_deferred()

func record(label:String,ok:bool,actual:Variant="")->bool:
	witness.append({"label":label,"passed":ok,"actual":actual})
	print(("PASS " if ok else "FAIL ")+label+" "+str(actual).left(360))
	return ok

func ticks(n:int)->bool:
	for i in n:
		await physics_frame
		ticks_used+=1
		if ticks_used>TICK_CAP:
			pair.fault="fixture exceeded fixed physics tick ceiling"
			return false
		if sampling and not pair.sample():
			if pair.fault.is_empty():pair.fault="pair observation refused with active authority"
			return false
	return true

func tap(id:int,at:Vector2,down:bool)->void:
	var event:=InputEventScreenTouch.new()
	event.index=id;event.position=at;event.pressed=down
	Input.parse_input_event(event);Input.flush_buffered_events()

func walk(at:Vector3)->bool:
	var center:Vector2=game.controls.stick_rest()
	tap(0,center,true)
	var input:=InputEventScreenDrag.new()
	input.index=0
	input.position=center+Vector2.UP*game.controls.STICK_RADIUS*game.controls.control_scale()*.64
	input.relative=input.position-center
	Input.parse_input_event(input);Input.flush_buffered_events()
	var arrived:=false
	for i in 220:
		var d:Vector3=at-game.player.global_position
		d.y=0
		if d.length()<.18:
			arrived=true
			break
		game.player.yaw=atan2(-d.x,-d.z)
		if not await ticks(1):break
		if game.player.is_on_floor() and game.world_stream.is_ground_ready(game.player.global_position):floor_ticks+=1
	tap(0,center,false)
	return await ticks(6) and arrived and game.player.is_on_floor()

func aim(item:Node3D)->bool:
	for i in 2:
		var d:Vector3=item.interaction_point()-game.camera.global_position
		game.player.yaw=atan2(-d.x,-d.z)
		game.player.pitch=atan2(d.y,Vector2(d.x,d.z).length())
		if not await ticks(6):return false
	game.interaction.refresh_context()
	return true

func use(item:Node3D,action:StringName)->bool:
	if not await aim(item) or game.interaction.target!=item or game.interaction.action!=action:
		return false
	var at:Vector2=game.controls.action_centers()[&"context"]
	tap(1,at,true);tap(1,at,false)
	return await ticks(3)

func wing_clear(z:float,expected_closed:bool)->bool:
	for x in [-.89,-.45,0.0,.45,.89]:
		var a:=Building.ORIGIN+Vector3(x,1.07,z-.28)
		var b:=Building.ORIGIN+Vector3(x,1.07,z+.28)
		if pair.ray(a,b,16).is_empty()==expected_closed:return false
	return true

func prepare_player(stall:Node3D)->bool:
	game.player.enabled=true
	game.player.first_person=true
	game.player.set_physics_process(true)
	if not await ticks(22):return false
	var enter:Node3D=stall.gates[0]
	var rear:Node3D=stall.gates[1]
	if not record("two real closed gates and actual player floor",
		game.player.is_on_floor() and wing_clear(0,true) and wing_clear(3,true)):return false
	var clicked:=await use(enter,&"door_open")
	if not await ticks(25):return false
	var crossed:bool=clicked and enter.fraction==1.0 and wing_clear(0,false) and await walk(Building.ORIGIN+Vector3(0,0,1.49))
	if not record("player uses normal context and walks into dry stall",crossed,game.player.global_position):return false
	var actions:=true
	for n in [0,0,0,1,2]:
		if not await use(stall.stations[n],Building.ACTIONS[n]):
			actions=false;break
	var indoor:Dictionary=stall.fixture_amounts()
	var stranger:=CharacterBody3D.new()
	var denied:bool=not stall.stations[1].use(stranger,Building.ACTIONS[1])
	stranger.free()
	denied=denied and not stall.stations[0].use(game.player,Building.ACTIONS[0]) and not stall.stations[1].use(game.player,Building.ACTIONS[2])
	if not record("independent adult/calf/indoor water transfer; wrong viewer/action and full bin denied",
		actions and denied and indoor.troughs==[3,1,1,0] and indoor.stock==[5,4,5,6] and completed_transfers==5,indoor):return false
	var back:=await use(rear,&"door_open")
	if not await ticks(25):return false
	back=back and rear.fraction==1.0 and wing_clear(3,false) and await walk(Building.ORIGIN+Vector3(0,0,4.56))
	if back:back=await walk(Building.ORIGIN+Vector3(1.58,0,4.58))
	var water:bool=back and await use(stall.stations[3],Building.ACTIONS[3])
	var measure:Dictionary=stall.fixture_amounts()
	if not record("separate outdoor protected trough stocked via touch after native approach",
		water and measure.troughs==[3,1,1,1] and measure.stock==[5,4,5,5] and completed_transfers==6 and floor_ticks>65 and game.player.jump_count==0,measure):return false
	var stand:=await walk(Building.ORIGIN+Vector3(1.20,0,4.33))
	var close:bool=stand and await use(rear,&"door_close")
	if not await ticks(25):return false
	return record("player stays to east and authentic reclosed rear gate keeps passage solid",
		close and not rear.is_open and rear.fraction==0.0 and wing_clear(3,true) and game.player.global_position.x>-290.10,game.player.global_position)

func response(stall_wanted:bool,max_ticks:int)->bool:
	var stable:=0
	for i in max_ticks:
		if not await ticks(1):return false
		var rear:Node3D=pair.stall.gates[1]
		if not authorized_gap_rejection and rear.is_open and rear.occupied() and rear.action_for(game.player)==&"door_close":
			authorized_gap_rejection=not rear.use(game.player,&"door_close")
			if not authorized_gap_rejection:
				pair.fault="occupied actual-body closure was accepted"
				return false
		var ready:=pair.settle_under_roof() if stall_wanted else pair.settle_in_yard()
		stable=stable+1 if ready else 0
		if stable>=16:return true
	if pair.fault.is_empty():pair.fault="required pair destination timed out"
	return false

func pair_states()->Array[Dictionary]:
	var data:Array[Dictionary]=[]
	for a in pair.animals:
		data.append({"id":a.animal_id,"position":a.global_position,"yaw":a.rotation.y,"actual":a.route_diagnostics()})
	return data

func done()->void:
	sampling=false
	pair.deauthorize()
	if not Pair.diagnostic_requested() and witness.all(func(row):return row.passed) and witness.size()!=16:
		record("all sixteen acceptance checks executed",false,pair.fault)
	var fails:=witness.filter(func(row):return not row.passed).size()
	var audit:={"failed":fails,"display":DisplayServer.get_name(),"capture_saved":false,"checks":witness,
		"metrics":pair.measure,"floor_samples_before_shell":pair.floor_count,"player_floor_ticks":floor_ticks,
		"stocked_transfers":completed_transfers,"ticks":ticks_used,"end":pair_states(),"scope":
		"Private animated Main fixture, one planned household pair; no real husbandry/ownership/consumption/save/device or audio playback evidence.",
		"foley":pair.foley.diagnostics() if is_instance_valid(pair.foley) else {},
		"diagnostic_only":Pair.diagnostic_requested()}
	var out:=FileAccess.open(RESULT,FileAccess.WRITE)
	if out==null:
		push_error("Private fixture receipt not writable")
		fails+=1
	else:
		out.store_string(JSON.stringify(audit,"\t"));out.close()
	if is_instance_valid(game):
		game.soundscape.shutdown()
		var retire:=Time.get_ticks_msec()+1700
		while not game.soundscape.playbacks_retired() and Time.get_ticks_msec()<retire:await process_frame
		game.queue_free();await ticks(12)
	var status_tag:="DIAGNOSTIC_CLEAR" if fails==0 else "DIAGNOSTIC_REFUSED"
	if not Pair.diagnostic_requested():status_tag="OK" if fails==0 else "FAIL"
	print("OROM_FAMILY01_PAIR_"+status_tag+" checks="+str(witness.size())+" failed="+str(fails))
	quit(0 if fails==0 else 1)

func run()->void:
	var diagnostic_only:=Pair.diagnostic_requested()
	if not Pair.requested() and not diagnostic_only:
		printerr("OROM_FAMILY01_PAIR_REFUSED private marker, headless and fixed 60 Hz required")
		quit(2);return
	root.size=Vector2i(1280,720)
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	Engine.max_fps=0
	game.player.enabled=false;game.player.set_physics_process(false)
	game.frame_sampling_active=false
	# Only disclosed bootstrap placement. No actor/player transform injection
	# after this; later translations come from real Main input and actor solver.
	game.player.global_position=Building.ORIGIN+Vector3(0,.20,-1.55)
	game.player.reset_motion();game._update_rural_observers()
	var scene_site:Node3D
	var ready:=false
	for i in 750:
		if not await ticks(1):break
		scene_site=game.rural_world.sites.get(Building.SITE)
		ready=scene_site!=null and game.world_stream.is_area_ready(Building.ORIGIN,25) and game.rural_world._decor.has(Vector2i(-5,11)) and game.rural_world._decor.has(Vector2i(-5,12))
		if ready:break
	var dimension_controls:bool=Pair.same_dimensions([4,3],4.0,3.0) and Pair.same_dimensions(JSON.parse_string("[8,6]"),8.0,6.0) and \
		not Pair.same_dimensions(["4",3],4.0,3.0) and not Pair.same_dimensions([4,3.125],4.0,3.0) and \
		not Pair.same_dimensions([4,4],4.0,3.0) and not Pair.same_dimensions([4,3,0],4.0,3.0) and \
		not Pair.same_dimensions([true,3],4.0,3.0) and not Pair.same_dimensions([INF,3],4.0,3.0)
	var parcel:=pair.actual_binding(game,scene_site) if ready else {}
	var original_bovine_count:=get_nodes_in_group(Pair.GROUP).size()
	if not ready:pair.fault="stock site, terrain and two decor cells missed the original readiness deadline"
	elif not dimension_controls:pair.fault="fixture dimension controls did not preserve exact numeric semantics"
	elif original_bovine_count!=0:pair.fault="a private preview group was already present"
	var actual:bool=dimension_controls and not parcel.is_empty() and original_bovine_count==0 and await pair.prepare(game,parcel,diagnostic_only)
	record("offline exact plan, real home and caregiver plus full original support inventory before preview",
		actual,{"reason":pair.fault,"stock_ready":ready,"dimension_controls":dimension_controls,"floor_probes":pair.floor_count,"stock_obstruction":pair.obstruction_probe,"entry_support_relative":pair.support_relative})
	if diagnostic_only:
		record("diagnostic-only marker leaves stock Main without pair stage, shell, actor, or Foley",
			pair.stage==null and pair.stall==null and pair.animals.is_empty() and pair.foley==null and get_nodes_in_group(Pair.GROUP).is_empty())
		await done();return
	if not actual:
		await done();return
	game.interaction.performed.connect(func(kind:StringName,target:Node3D):
		if target in pair.stall.stations and kind in Building.ACTIONS:completed_transfers+=1)
	var samples:=pair.foley_sources()
	if not record("all six approved authentic mono 22.05kHz PCM assets resolve through their normal import",samples.size()==6,samples):
		await done();return
	if not await prepare_player(pair.stall):
		await done();return
	var before:Dictionary=pair.stall.fixture_amounts()
	var spawned:=pair.spawn()
	if not record("only the two exact plan IDs bound to one offline QA marker, with independent rigs and gait",
		spawned and pair.animals.size()==2 and pair.rigs.size()==2 and not before.active_owner and before.active_animals.is_empty()):
		await done();return
	sampling=true
	if not record("native yard readiness: both purpose-built bodies at floor",await ticks(40) and pair.settle_in_yard(),pair.fault):
		await done();return
	var closed_response:bool=pair.situation(9.0,true) and await ticks(180)
	if not record("rain fixture does not bypass the real closed gate; actual body met layer 16 and stayed in yard",
		closed_response and int(pair.measure.layer16_contacts[0])>0 and pair.measure.seam_crossings==[0,0] and pair.animals[0].global_position.z>Pair.ROOF_SILL_Z,
		{"fault":pair.fault,"pair":pair_states(),"metrics":pair.measure}):
		await done();return
	var rear:Node3D=pair.stall.gates[1]
	var opened:=await use(rear,&"door_open")
	if not record("context opened rear gate and both bodies reached dry indoor slots under real roof",
		opened and await response(true,830) and rear.fraction==1.0 and wing_clear(3,false),
		{"fault":pair.fault,"pair":pair_states(),"metrics":pair.measure}):
		await done();return
	if not record("live cattle, not an injected obstruction, made close refuse during occupied sweep",
		authorized_gap_rejection):
		await done();return
	if not record("midday returns both by the same safe gate and settles at separate yard spots",
		pair.situation(12.55,false) and await response(false,850),
		{"fault":pair.fault,"pair":pair_states(),"metrics":pair.measure}):
		await done();return
	if not record("repeated later shelter cycle: both physically return without jumps or persistent ownership",
		pair.situation(19.5,false) and await response(true,850) and int(pair.measure.seam_crossings[0])>=3 and int(pair.measure.seam_crossings[1])>=3,
		{"fault":pair.fault,"pair":pair_states(),"metrics":pair.measure}):
		await done();return
	var diag:Dictionary=pair.foley.diagnostics()
	record("authored moving and resting poses plus real near-floor hoof onsets reach bounded Foley",
		int(pair.measure.walk_pose_updates[0])>12 and int(pair.measure.walk_pose_updates[1])>12 and
		int(pair.measure.stayed_pose_updates[0])>3 and int(pair.measure.stayed_pose_updates[1])>3 and
		int(pair.measure.ground_contact_onsets[0])>2 and int(pair.measure.ground_contact_onsets[1])>2 and
		int(pair.measure.foley_played[0])>0 and int(pair.measure.foley_played[1])>0 and int(diag.peak)<=4 and int(diag.drops.get("missing_sample",0))==0,
		{"performance_not_measured":true,"gate_contacts":pair.measure.layer16_contacts,"foley":diag})
	var local_before:Dictionary=pair.stall.fixture_amounts()
	var hold:=[pair.animals[0].global_position,pair.animals[1].global_position]
	sampling=false;pair.deauthorize()
	await ticks(20)
	record("authority cutoff stops both actors and retires voices; station contents remain unchanged",
		not pair.situation(9.0,true) and pair.animals[0].global_position==hold[0] and pair.animals[1].global_position==hold[1] and
		pair.animals[0].state==&"dormant" and pair.animals[1].state==&"dormant" and pair.foley.diagnostics().active==0 and before==local_before and pair.stall.fixture_amounts()==local_before,
		{"not_consumption":true,"bins":local_before.troughs,"stock":local_before.stock})
	await done()
