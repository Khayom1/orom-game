extends "res://qa/yozgand_lan_replica_capsule_peer.gd"
## Two unmodified game entry paths (Friends title -> local Host/Join), receipt
## files exclusively for QA. Start in different XDG profiles, same directory.
func pilot() -> void: await compare()
func observe_guest() -> void: await compare()
func compare() -> void:
	var mixed:bool="mixed" in OS.get_cmdline_user_args()
	var life:=map.get_node_or_null("RoomCivicLife")
	if mixed:
		await sleep_real(4.5)
		if is_instance_valid(life):check(game.lan.civilian_clock_seconds()<0. and life.workers.is_empty(),"new endpoint keeps the unsupported mixed room unchanged")
		check(game.lan.phone_ready() and game.lan.received_snapshots>12,"old LAN/12 and new client exchange stock player poses")
		mark(role+"-compared",true)
		await wait_for(func()->bool:return seen(("guest" if role=="host" else "host")+"-compared"),10.)
		return
	if not check(is_instance_valid(life) and await wait_for(func()->bool:return game.lan.civilian_clock_seconds()>0.,15.),"same host-owned civic minute available on this endpoint"):return
	check(life._rig_available,"dressed character resource shipped in the tested game pack")
	# Place in the already-authored school approach, at different, unoccupied feet.
	var q:Vector3=Vector3(-182.6 if role=="host" else -186.3,0.,352.)
	q.y=map.visit_floor_at(q.x,q.z)
	if not check(await stage_legal(q),"player on actual supported school approach"):return
	if not check(await wait_for(func()->bool:return life.workers.has(&"school_keeper"),7.),"existing school keeper materializes at the correct school"):return
	var keeper:CharacterBody3D=life.workers[&"school_keeper"]
	check(keeper.avatar.ready_for_animation and is_instance_valid(keeper.avatar.skeleton),"stock animation and rig active, not a test capsule")
	var samples: Array=[]
	var start:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-start<33500:
		if not is_instance_valid(keeper):
			check(false,"school keeper retained through shift: clock=%s, actor=%s, check=%s"%[game.lan.civilian_clock_seconds(),actor.global_position if is_instance_valid(actor) else Vector3.INF,game.lan._civic.received])
			return
		if samples.size()%20==0:print("COOP_CIVIC_STEP ",role," time=",game.lan.civilian_clock_seconds()," bytes replies=",game.lan._civic.received," pos=",actor.global_position," keep=",keeper.global_position," peers=",game.lan._civic.peers," tx=",game.lan._civic.sent)
		var at:=keeper.global_position
		samples.append([Time.get_unix_time_from_system(),game.lan.civilian_clock_seconds(),at.x,at.y,at.z])
		await sleep_real(.16)
	mark(role+"-samples",samples)
	var other:="guest" if role=="host" else "host"
	if not check(await wait_for(func()->bool:return seen(other+"-samples"),15.),"independent peer captured the same duty shift"):return
	var remote:Array=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(other+"-samples")))
	var limit:=0.;var clock_max:=0.;var travel:=0.;var matched:=0; var previous:=Vector3(samples[0][2],samples[0][3],samples[0][4])
	for x:Array in samples:
		var own:=Vector3(x[2],x[3],x[4])
		travel+=own.distance_to(previous);previous=own
		var dt:=.115;var best:Array=[]
		for y:Array in remote:
			if absf(y[0]-x[0])<dt:dt=absf(y[0]-x[0]);best=y
		if best.is_empty():continue
		matched+=1;clock_max=maxf(clock_max,absf(x[1]-best[1]))
		limit=maxf(limit,own.distance_to(Vector3(best[2],best[3],best[4])))
	print("COOP_CIVIC_MEASURE ",role," paired=",matched," max_m=",limit," max_clock_s=",clock_max," walked_m=",travel," people=",life.workers.size()," messages=",game.lan._civic.sent)
	check(matched>80 and travel>2.,"both endpoints observed an actual walk between duty posts")
	check(limit<.38 and clock_max<.30,"two time-aligned independently observed school-worker paths match")
	check(life.workers.size()<=4 and game.lan._civic.sent<65,"bounded skins and sparse room clock traffic")
	mark(role+"-compared",true)
	await wait_for(func()->bool:return seen(other+"-compared"),10.)
