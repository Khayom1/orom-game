extends RefCounted
## Local Solo startup fence. Existing distance-based streamers keep ownership
## of their queues: wait for current requests, never request the whole map.
const REGIONAL:=NodePath("PanjMarketTaxi/RegionalRoadTraffic")
const PEOPLE:=NodePath("DistrictMarketLife/DistrictResidents")
const TIMEOUT_MS:=180000
const PRESENTS:=8 # six reflection faces, then the actual initial view
const QUIET:=3
var presented:=0
var error:=""
var report:Dictionary={}
func _post_draw()->void:presented+=1
func _valid(shell,scene,ticket:int)->bool:
	return is_instance_valid(shell) and shell.is_inside_tree() and ticket==shell._mount_sequence and shell._loading and is_instance_valid(scene) and not scene.is_queued_for_deletion() and shell.session==scene
func _pages_left(n:Node)->int:
	if not is_instance_valid(n):return 0
	if not n.failed.is_empty():error="facade resource"
	return n.queued.size()+int(n.read_index>=0)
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
	if is_instance_valid(people):
		rigs=int(people.stamp<0)
		# Only wait for rig IO actually requested for local residents. A far
		# building/absent character does not force an unrelated body load.
		for path:String in people.pool.pending:
			if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:rigs+=1
	var reflections:=0
	if is_instance_valid(s._reflection_bank):reflections=s._reflection_bank._pending.size()
	return {"sites":pages,"plants":plants,"parking":parking,"traffic":traffic,"people":rigs,"reflections":reflections}
func _pipelines()->int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_CANVAS))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW))+int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION))
func run(shell:Node,s:CanvasLayer,ticket:int)->bool:
	# Menu is full-screen opaque. SubViewport still renders the real spawn
	# camera after geometry settles, including its actual HDR/MSAA/scale.
	var dummy:=DisplayServer.get_name()=="headless"
	var active_ms:=0
	var prev_ms:=Time.get_ticks_msec()
	var last_label:=""
	var near_clear:=false
	var base:=0
	var quiet:=0
	var seen:=0
	var signature:=-1
	var peek:={}
	report={"renderer":RenderingServer.get_current_rendering_method(),"dummy":dummy,"peak_pending":{},"geometry_checks":0,"presented":0,"quiet":0}
	if not dummy:RenderingServer.frame_post_draw.connect(_post_draw)
	while _valid(shell,s,ticket):
		await shell.get_tree().process_frame
		if not _valid(shell,s,ticket):break
		var now:=Time.get_ticks_msec()
		if s._app_paused or not s._app_focused:
			prev_ms=now
			continue
		active_ms+=mini(1000,now-prev_ms);prev_ms=now
		peek=_queues(s)
		report.geometry_checks+=1
		var waiting:=false
		for k:String in peek:
			report.peak_pending[k]=maxi(int(report.peak_pending.get(k,0)),int(peek[k]))
			if int(peek[k])>0:waiting=true
		var phase:="spawn_view"
		if peek.sites or peek.plants:phase="spawn_area"
		elif peek.parking or peek.traffic or peek.people:phase="spawn_life"
		elif peek.reflections:phase="spawn_light"
		if phase!=last_label:
			shell.record_mount_stage(phase)
			last_label=phase
		if not error.is_empty() or active_ms>TIMEOUT_MS:
			if error.is_empty():error="timed out: "+str(peek)
			break
		if waiting:
			near_clear=false
			continue
		if not near_clear:
			near_clear=true
			s.viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
			base=presented;seen=presented;signature=_pipelines();quiet=0
			if dummy:base=0;seen=0
		if dummy:
			# The test backend cannot present, compile GPU shaders, or measure
			# device FPS. Two real idle turns flush deferred registrations.
			seen+=1
			if seen<3:continue
		else:
			if presented==seen:continue
			seen=presented
			var after:=_pipelines()
			quiet=quiet+1 if after==signature else 0
			signature=after
			if presented-base<PRESENTS or quiet<QUIET:continue
			if s.viewport.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)<=0:continue
		report.presented=0 if dummy else presented-base
		report.quiet=quiet
		report.final_pending=peek
		report.elapsed_ms=active_ms
		if not dummy:RenderingServer.frame_post_draw.disconnect(_post_draw)
		return true
	if not dummy and RenderingServer.frame_post_draw.is_connected(_post_draw):RenderingServer.frame_post_draw.disconnect(_post_draw)
	return false
