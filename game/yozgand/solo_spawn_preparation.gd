extends RefCounted
## Local Solo startup fence. Existing distance-based streamers keep ownership
## of their queues: wait for current requests, never request the whole map.
const REGIONAL:=NodePath("PanjMarketTaxi/RegionalRoadTraffic")
const PEOPLE:=NodePath("DistrictMarketLife/DistrictResidents")
const TIMEOUT_MS:=180000
const PROBE_PRESENTS:=8 # six reflection faces, then the initial view
const VIEW_PRESENTS:=3 # no stationary probe in this quality profile
const QUIET:=3
const SUPPORT_SAMPLES:=3
var presented:=0
var error:=""
var report:Dictionary={}
var taxi_ready_checks:=0
const TAXI_READY_CHECK_LIMIT:=30
var _support_tick:=-1
var _support_streak:=0

func _reset_support()->void:
	_support_tick=-1
	_support_streak=0

func _observe_support(grounded:bool,at:Vector3,tick:int)->int:
	if not grounded or not at.is_finite():
		_support_tick=tick
		_support_streak=0
	elif tick!=_support_tick:
		_support_tick=tick
		_support_streak=mini(_support_streak+1,SUPPORT_SAMPLES)
	return _support_streak
func _post_draw()->void:presented+=1
func _valid(shell,scene,ticket:int)->bool:
	return is_instance_valid(shell) and shell.is_inside_tree() and ticket==shell._mount_sequence and shell._loading and is_instance_valid(scene) and not scene.is_queued_for_deletion() and shell.session==scene
func _pages_left(n:Node)->int:
	if not is_instance_valid(n):return 0
	if not n.failed.is_empty():error="facade resource"
	return n.required_pending_count() if n.has_method("required_pending_count") else n.queued.size()+int(n.read_index>=0)
func _queues(s:CanvasLayer)->Dictionary:
	var land:Node3D=s.world
	var town:Node=land.panj_quarter
	var pages:=_pages_left(land.west_neighborhood)
	if town.failed:error="Panj street resource"
	if s.fleet._panj_start and not land.panj.built:pages+=1
	if town.pending:pages+=1
	if is_instance_valid(town.cells):pages+=_pages_left(town.cells)
	elif s.fleet._panj_start:pages+=1
	var hill:Node=land.dehbaland_homes
	if not hill.errors.is_empty():error="home resource"
	pages+=hill.requested.size()+int(not hill.pending.is_empty())
	var green:Node=land.settlement_plants
	var plants:int=green.pending.size()+green.additional_streets.queue.size()
	var parking:int=int(not s.fleet.parking_ready)+int(s.fleet._panj_start and not is_instance_valid(s.fleet.panj_bmw))
	if s.fleet._bmw_failed or not s.fleet.failures.is_empty():error="parking resource"
	var region:Node=land.get_node_or_null(REGIONAL)
	var people:Node=land.get_node_or_null(PEOPLE)
	var traffic:=1
	var rigs:=1
	if is_instance_valid(region):
		var local:Node=region.get_node_or_null("LocalRoadTraffic")
		traffic=int(not region.route.ready)+int(region._day == -10000)+int(not is_instance_valid(local) or not local.routes_ready())
		var taxi:=region.get_node_or_null("SchoolMarketTaxis")
		# Only wait for initialized logical ranks, never for blocked
		# collision bodies. The bounded grace cannot strand startup.
		if traffic==0 and is_instance_valid(taxi) and taxi.service_window(float(region.clock.START)+region.clock.elapsed) and not taxi.ranks_ready and taxi_ready_checks<TAXI_READY_CHECK_LIMIT:
			taxi_ready_checks+=1;traffic+=1
	if is_instance_valid(people):
		rigs=int(people.stamp<0)
		# Only wait for rig IO actually requested for local residents. A far
		# building/absent character does not force an unrelated body load.
		for path:String in people.pool.pending:
			if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:rigs+=1
	var reflections:=0
	if is_instance_valid(s._reflection_bank) and s._spawn_probes_allowed:
		var bank:Node3D=s._reflection_bank
		reflections=bank._pending.size()
		# A newly requested local probe is not ready just because its scan has
		# not started. Both original spawn points lie within the probe radius.
		if not is_instance_valid(bank.probe) and is_instance_valid(s._reflection_clock) and s._reflection_clock.reflection_period()>=0 and not bank._candidate(s.visitor.global_position).is_empty():
			reflections=maxi(reflections,1)
	return {"sites":pages,"plants":plants,"parking":parking,"traffic":traffic,"people":rigs,"reflections":reflections}
func _pipelines()->int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))
func run(shell:Node,s:CanvasLayer,ticket:int)->bool:
	# Menu is full-screen opaque. SubViewport still renders the real spawn
	# camera after geometry settles, including its actual HDR/MSAA/scale.
	var headless:=DisplayServer.get_name()=="headless"
	# Some offline desktop QA explicitly turns drawing off to test physics.
	# Never skip the real presentation gate on a production Android launch.
	var desktop_simulation:=OS.get_name()!="Android" and OS.has_feature("editor") and not RenderingServer.is_render_loop_enabled()
	var dummy:=headless or desktop_simulation
	var active_ms:=0
	var wall_started:=Time.get_ticks_msec()
	var prev_ms:=wall_started
	var max_frame_gap:=0
	var last_label:=""
	var near_clear:=false
	var base:=0
	var quiet:=0
	var seen:=0
	var signature:=-1
	var peek:={}
	var last_diagnostic:=0
	var required_presentations:=VIEW_PRESENTS
	report={"renderer":RenderingServer.get_current_rendering_method(),"dummy":dummy,"simulation_reason":"headless" if headless else "desktop render loop deliberately disabled" if desktop_simulation else "","peak_pending":{},"geometry_checks":0,"presented":0,"quiet":0,"required_presented":required_presentations}
	var bench_diag:=OS.get_name()!="Android" and OS.get_environment("OROM_UHD_DIAG")=="1"
	var bench_next:=0
	if bench_diag:print("UHD_FENCE enter ms=",Time.get_ticks_msec()," dummy=",dummy)
	if not dummy:RenderingServer.frame_post_draw.connect(_post_draw)
	while _valid(shell,s,ticket):
		await shell.get_tree().process_frame
		if not _valid(shell,s,ticket):break
		var now:=Time.get_ticks_msec()
		if bench_diag and now>=bench_next:
			bench_next=now+5000
			print("UHD_FENCE tick ms=",now," focus=",s._app_focused," pause=",s._app_paused," previous_pending=",peek," presented=",presented," pipeline_total=",_pipelines())
		if s._app_paused or not s._app_focused:
			prev_ms=now
			_reset_support()
			continue
		var frame_gap:=now-prev_ms
		max_frame_gap=maxi(max_frame_gap,frame_gap)
		active_ms+=mini(10000,frame_gap);prev_ms=now
		peek=_queues(s)
		# A height/road lookup is not physics. Let the real locked player
		# settle against streamed collision in several distinct physics
		# observations; the renderer may call this twice in one physics tick.
		var grounded:bool=s.solo_start_supported() if s.has_method("solo_start_supported") else s.visitor.is_on_floor()
		var support:=_observe_support(grounded,s.visitor.global_position,Engine.get_physics_frames())
		peek.collision=int(support<SUPPORT_SAMPLES)
		# Do not bake a stationary reflection from a half-loaded neighbourhood.
		# Let the same original bounded probe scan see all initial static pages.
		if is_instance_valid(s._reflection_bank) and not s._spawn_probes_allowed and peek.sites==0 and peek.plants==0 and peek.parking==0 and peek.traffic==0 and peek.people==0 and peek.collision==0:
			s._spawn_probes_allowed=true
			peek.reflections=1 # Give the next physics tick a chance to start capture.
		report.geometry_checks+=1
		var waiting:=false
		for k:String in peek:
			report.peak_pending[k]=maxi(int(report.peak_pending.get(k,0)),int(peek[k]))
			if int(peek[k])>0:waiting=true
		var phase:="spawn_view"
		if peek.sites or peek.plants or peek.collision:phase="spawn_area"
		elif peek.parking or peek.traffic or peek.people:phase="spawn_life"
		elif peek.reflections:phase="spawn_light"
		if phase!=last_label:
			shell.record_mount_stage(phase)
			last_label=phase
		if not error.is_empty() or active_ms>TIMEOUT_MS:
			if error.is_empty():error="timed out: "+str(peek)
			break
		if waiting:
			if near_clear:s.viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
			near_clear=false
			continue
		if not near_clear:
			near_clear=true
			required_presentations=PROBE_PRESENTS if is_instance_valid(s._reflection_bank) and is_instance_valid(s._reflection_bank.probe) else VIEW_PRESENTS
			report.required_presented=required_presentations
			s.viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
			base=presented;seen=presented;signature=_pipelines();quiet=0
			if dummy:base=0;seen=0
		if dummy:
			# The test backend cannot present, compile GPU shaders, or measure
			# device FPS. Two real idle turns flush deferred registrations.
			seen+=1
			if seen<3:continue
		else:
			if active_ms-last_diagnostic>=5000 or last_diagnostic==0:
				last_diagnostic=active_ms
				print("OROM_STARTUP_RENDER frames=",presented-base,"/",required_presentations," quiet=",quiet,"/",QUIET," draw_loop=",RenderingServer.is_render_loop_enabled()," mode=",s.viewport.render_target_update_mode," primitives=",s.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)," size=",s.viewport.size," pipeline_total=",_pipelines())
			if presented==seen:continue
			seen=presented
			var after:=_pipelines()
			quiet=quiet+1 if after==signature else 0
			signature=after
			if presented-base<required_presentations or quiet<QUIET:continue
			if s.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)<=0:continue
		report.presented=0 if dummy else presented-base
		report.quiet=quiet
		report.primitives=0 if dummy else s.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
		report.final_pending=peek
		if is_instance_valid(s._reflection_bank):report.initial_reflection_tags=s._reflection_bank.tagged_count
		report.elapsed_ms=active_ms
		report.wall_elapsed_ms=Time.get_ticks_msec()-wall_started
		report.max_observed_foreground_frame_gap_ms=max_frame_gap
		report.grounded_physics_observations=_support_streak
		if not dummy:RenderingServer.frame_post_draw.disconnect(_post_draw)
		return true
	if not dummy and RenderingServer.frame_post_draw.is_connected(_post_draw):RenderingServer.frame_post_draw.disconnect(_post_draw)
	report.elapsed_ms=active_ms
	report.wall_elapsed_ms=Time.get_ticks_msec()-wall_started
	report.max_observed_foreground_frame_gap_ms=max_frame_gap
	report.grounded_physics_observations=_support_streak
	report.error=error
	report.final_pending=peek
	return false
