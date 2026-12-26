extends SceneTree
# Native user-entry startup QA. Run once per menu location, and once with
# --test-cancel; use a real rendering backend to require presented frames.
var bad:=0
var seen_lock:=false
var saw_preparation:=false
func ck(ok:bool,what:String)->void:
	if not ok:bad+=1
	print("PREP37 ", "PASS " if ok else "FAIL ", what)
func _initialize()->void:run.call_deferred()
func tap(g:Node,key:String)->bool:
	var b:=g.find_child(key,true,false) as Button
	if not is_instance_valid(b) or not b.is_visible_in_tree():return false
	var pos:=b.get_global_rect().get_center()
	for down:bool in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=pos;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
		await process_frame;await process_frame
	return true
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,720)
	# Pass --test-recovery only with an isolated QA user:// directory.
	var ultra:bool="--test-ultra" in OS.get_cmdline_user_args()
	if ultra or "--test-recovery" in OS.get_cmdline_user_args():
		var cfg:=ConfigFile.new()
		cfg.set_value("menu","quality",3 if ultra else 2)
		cfg.set_value("menu","mobile_quality_version",2)
		if cfg.save("user://district-start.cfg")!=OK:quit(1);return
		if not ultra:
			var log_file:=FileAccess.open("user://orom-startup-stage.txt",FileAccess.WRITE)
			if log_file==null:quit(1);return
			log_file.store_line("spawn_view");log_file.close()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for i in 6:await physics_frame
	var g:=current_scene
	if ultra:ck(g.quality==3,"actual Ultra selection retained")
	if "--test-recovery" in OS.get_cmdline_user_args():ck(g.quality==2 and g.menu.recovering_startup,"interrupted startup preserves the chosen graphics profile")
	if "--test-village" in OS.get_cmdline_user_args():ck(await tap(g,"SpawnYozgand"),"select Yozgand")
	ck(await tap(g,"SoloButton"),"native Solo press")
	for i in 4000:
		await process_frame
		if not g._loading:break
		if not is_instance_valid(g.session) or not is_instance_valid(g.session.visitor) or not is_instance_valid(g.session.fleet):continue
		seen_lock=true
		if not g.menu.visible or g.menu.page!="loading" or g.session.visitor.controls!=null or not g.session.viewport.gui_disable_input:
			ck(false,"player accepted input/was revealed while area was preparing")
			break
		if String(g.mount_stage).begins_with("spawn_"):
			saw_preparation=true
			if "--test-cancel" in OS.get_cmdline_user_args():
				var old:int=g._mount_sequence
				g._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
				for j in 10:await process_frame
				ck(not g._loading and not is_instance_valid(g.session) and g.menu.visible and g.menu.page=="home" and g._mount_sequence>old,"back during prewarm leaves clean menu")
				quit(bad);return
	ck(seen_lock and saw_preparation,"title remained over the loading location; controls detached")
	ck(g.mount_stage=="ready" and not g.menu.visible and is_instance_valid(g.session),"stock title reveals real terrain")
	if not is_instance_valid(g.session):quit(1);return
	var s:CanvasLayer=g.session
	ck(s.visitor.controls==s.visit_controls and s.visit_controls.enabled and not s.viewport.gui_disable_input,"input released exactly at handoff")
	var data:Dictionary=g.last_spawn_preparation
	print("PREP37 RESULT ",JSON.stringify(data))
	ck(data.has("final_pending"),"world readiness report is present")
	if not data.has("final_pending"):quit(1);return
	var cleared:=true
	for v:int in data.final_pending.values():
		if v!=0:cleared=false
	ck(cleared and int(data.geometry_checks)>0,"all required local queues and traffic paths ready")
	ck(s.visitor.is_on_floor() and int(data.get("grounded_physics_observations",0))>=3,"real collision settles for three distinct native physics observations before control")
	ck(data.final_pending.has("collision") and int(data.get("wall_elapsed_ms",-1))>=int(data.elapsed_ms),"collision gate and monotonic wall time explicitly reported")
	var regional:Node=s.world.get_node("PanjMarketTaxi/RegionalRoadTraffic")
	ck(regional.route.ready and regional.get_node("LocalRoadTraffic").routes_ready(),"traffic road registry actually populated before control")
	ck(is_equal_approx(s.viewport.scaling_3d_scale,1.) and s.viewport.size==root.size,"unchanged native render dimensions")
	ck(data.dummy or (int(data.presented)>=int(data.required_presented) and int(data.quiet)>=3 and int(data.primitives)>0),"hardware/software graphical backend presented initialized view")
	ck(s.viewport.render_target_update_mode==SubViewport.UPDATE_WHEN_VISIBLE,"warmup render policy released")
	if ultra:
		ck(s._spawn_probes_allowed and is_instance_valid(s._reflection_bank) and is_instance_valid(s._reflection_bank.probe),"local probe prepared after actual neighborhood queues")
		ck(int(data.get("initial_reflection_tags",0))>0 and s._reflection_bank.captures>=1,"stationary probe contains tagged real scene geometry")
	quit(bad)
