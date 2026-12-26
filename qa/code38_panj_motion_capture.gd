extends SceneTree
## Optical proof from the running Panj Solo district. No teleports, artificial
## poses/cameras, substituted assets, save injection, movie-making or game edits.
## Use the shell runner below on a host with a genuine display/renderer.
var s:CanvasLayer
var n:=0
var dry:=false
var out:=""
var rows:Array[Dictionary]=[]
var fail_reason:=""
var jumped:=false
var gestured:=false
var peak_jump:=0.
var jump_y:=0.
var max_seat_switch_m:=0.0
var max_exit_switch_m:=0.0
var route_complete:=false
const MAX_TRANSITION_FRAME_METRES:=.35
func _initialize()->void:_run.call_deferred()
func key(code:Key,pressed:bool)->void:
	var e:=InputEventKey.new();e.physical_keycode=code;e.pressed=pressed
	Input.parse_input_event(e);Input.flush_buffered_events()
func stop_keys()->void:
	for k:Key in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_SHIFT,KEY_SPACE]:key(k,false)
func button(g:Node,k:String)->Button:return g.find_child(k,true,false) as Button
func click(g:Node,k:String)->bool:
	var b:=button(g,k)
	if not is_instance_valid(b) or not b.is_visible_in_tree():return false
	for down:bool in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=0;e.position=b.get_global_rect().get_center();e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();await process_frame;await process_frame
	return true
func where(p:Vector3)->Array:return [snappedf(p.x,.0001),snappedf(p.y,.0001),snappedf(p.z,.0001)]
func write_report()->void:
	if out.is_empty():return
	var f:=FileAccess.open(out.path_join("motion.json"),FileAccess.WRITE)
	if f:f.store_string(JSON.stringify({"game_version":Engine.get_version_info().string,"source":OS.get_environment("OROM_SOURCE_COMMIT"),"scope":"actual untouched Panj Solo session, control input and native viewport; no phone FPS measurement","renderer":RenderingServer.get_video_adapter_name(),"captured_png":not dry,"route_complete":route_complete,"max_entry_frame_m":max_seat_switch_m,"max_exit_frame_m":max_exit_switch_m,"transition_gate_m":MAX_TRANSITION_FRAME_METRES,"resolution":str(root.size),"frames":n,"jump_rise_m":peak_jump,"max_punch_overlay_observed":gestured,"complete":fail_reason.is_empty(),"failure":fail_reason,"observations":rows},"\t"))
func finish(msg:String)->void:
	stop_keys();fail_reason=msg;write_report()
	if msg.is_empty():print("PANJ_REAL_MOTION_OK ",n," frames")
	else:push_error("PANJ_REAL_MOTION_NOT_COMPLETE "+msg)
	quit(0 if msg.is_empty() else 1)
func frame(label:String)->bool:
	await process_frame
	var a:Node3D=s.visitor.avatar
	if not dry:
		await RenderingServer.frame_post_draw
		var im:Image=s.viewport.get_texture().get_image()
		if im==null or im.is_empty() or im.get_size()!=root.size or im.save_png(out.path_join("%05d.png"%n))!=OK:
			finish("native viewport readback failed at "+label);return false
	var r:Skeleton3D=a.skeleton
	var row:Dictionary={"frame":n,"state":label,"clip":str(a.active_clip),"air":str(a.jump_phase),"player":where(s.visitor.global_position),"ground":s.visitor.is_on_floor(),"seated":s.fleet.aboard,"fist":snappedf(a.solo_punch_weight,.0001)}
	for b:String in ["Head","Pelvis","L Foot","R Foot","L Hand","R Hand"]:
		var idx:=r.find_bone("Bip01 "+b)
		if idx<0:finish("missing real bone "+b);return false
		row[b]=where(r.global_transform*r.get_bone_global_pose(idx).origin)
	if not rows.is_empty() and bool(rows.back().seated)!=bool(row.seated):
		var previous:Array=rows.back().Pelvis
		var next:Array=row.Pelvis
		var gap:=Vector3(previous[0],previous[1],previous[2]).distance_to(Vector3(next[0],next[1],next[2]))
		if row.seated:max_seat_switch_m=maxf(max_seat_switch_m,gap)
		else:max_exit_switch_m=maxf(max_exit_switch_m,gap)
	rows.append(row);n+=1
	if label=="jump":
		jumped=jumped or not s.visitor.is_on_floor();peak_jump=maxf(peak_jump,s.visitor.global_position.y-jump_y)
	if label=="gesture":gestured=gestured or a.solo_punch_weight>.15
	return true
func block(label:String,count:int)->bool:
	for i in count:
		if not await frame(label):return false
	return true
func walk_towards(point:Vector3)->void:
	var d:Vector3=point-s.visitor.global_position
	d=Basis(Vector3.UP,-s.visitor.yaw)*d
	if d.length_squared()>.001:d=d.normalized()
	for kv:Array in [[KEY_W,d.z<-.33],[KEY_S,d.z>.33],[KEY_A,d.x<-.33],[KEY_D,d.x>.33]]:
		if bool(s.visit_controls.keyboard_keys.get(kv[0],false))!=bool(kv[1]):key(kv[0],kv[1])
func _run()->void:
	dry="--dry-motion" in OS.get_cmdline_user_args()
	out=OS.get_environment("OROM_MOTION_OUTPUT")
	if out.is_empty() or not out.is_absolute_path():finish("provide absolute empty OROM_MOTION_OUTPUT");return
	if DirAccess.dir_exists_absolute(out) and not DirAccess.get_files_at(out).is_empty():out="";finish("capture directory not empty");return
	if DirAccess.make_dir_recursive_absolute(out)!=OK:finish("cannot create capture directory");return
	if not dry and DisplayServer.get_name()=="headless":finish("headless has no optical framebuffer; use xvfb-run or select explicit --dry-motion");return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.size=Vector2i(960,540)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for i in 12:await process_frame
	var g:=current_scene
	if not is_instance_valid(g) or not await click(g,"SoloButton"):finish("fresh stock title/start not reached");return
	for i in 5500:
		await process_frame
		if not g._loading and g.mount_stage=="ready" and is_instance_valid(g.session) and g.session.fleet.parking_ready:break
	if not is_instance_valid(g.session) or g.mount_stage!="ready":finish("world startup did not finish");return
	s=g.session
	if not s.visitor.is_on_floor() or not s.visitor.avatar.ready_for_animation:finish("real player not grounded or skin not restored");return
	if s.visitor.first_person:s.visitor.toggle_camera()
	if not await block("idle",26):return
	var from:Vector3=s.visitor.global_position
	key(KEY_W,true)
	if not await block("walk",28):return
	key(KEY_SHIFT,true)
	if not await block("run",20):return
	stop_keys()
	if from.distance_to(s.visitor.global_position)<1.4:finish("actual on-foot walk/run impeded");return
	jump_y=s.visitor.global_position.y
	key(KEY_SPACE,true)
	if not await frame("jump"):return
	key(KEY_SPACE,false)
	if not await block("jump",45):return
	if not jumped or peak_jump<.47 or peak_jump>.61 or not s.visitor.is_on_floor():finish("actual ground-to-ground jump not observed");return
	s.visit_controls._activate(&"solo_punch")
	if not await block("gesture",27):return
	if not gestured:finish("real gesture did not play");return
	# A safe refusal is expected in a crowded or inaccessible location:
	# actually walk to another position rather than move the avatar by code.
	for attempt in 5:
		if not s.fleet.cars.is_empty():break
		if attempt>0:
			var direction:Key=[KEY_W,KEY_D,KEY_S,KEY_A][attempt-1]
			key(direction,true)
			if not await block("walk_to_order_space",100):return
			stop_keys()
			if not await block("settle_for_order",14):return
		# Cooldown is wall-clock, not the deterministic video frame count.
		while Time.get_ticks_msec()<s.fleet.orders.next_request:
			await process_frame
		s.handset.toggle()
		for i in 12:await process_frame
		var phone:Node3D=s.handset.phone
		if not is_instance_valid(phone) or phone.district_order_fleet!=s.fleet:finish("real handset not attached");return
		var ui:Control=phone.ui
		ui.open_app("cars")
		var request:Button
		for b:Button in ui.content.find_children("*","Button",true,false):
			if b.text=="Фармоиш" and not b.disabled:request=b;break
		if not is_instance_valid(request):finish("no usable in-world order button");return
		request.pressed.emit()
		for i in 8:await process_frame
		print("PANJ_REAL_ORDER ",attempt," foot=",s.visitor.global_position," status=",s.fleet.orders.status)
		s.handset.pocket()
		for i in 18:await process_frame
	var car:RigidBody3D
	var dist:=INF
	for c:RigidBody3D in s.fleet.cars:
		var point:Vector3=s.fleet.door_position(c,0)
		if point.distance_to(s.visitor.global_position)<dist:dist=point.distance_to(s.visitor.global_position);car=c
	if not is_instance_valid(car) or dist>25.:finish("no walkable nearby driver door");return
	for i in 170:
		if s.fleet.selected==car and s.fleet.selected_seat==0 and s.visit_controls.context_action==&"district_vehicle_enter":break
		walk_towards(s.fleet.door_position(car,0))
		if not await frame("walk_to_car"):return
	stop_keys()
	if not await block("settle_at_door",10):return
	if s.fleet.selected!=car or s.fleet.selected_seat!=0 or s.visit_controls.context_action!=&"district_vehicle_enter":finish("no real door interaction reached; no teleport substituted");return
	s.visit_controls._activate(&"context")
	if not await block("hand_reach_entry",58):return
	if not s.fleet.is_driver() or s.fleet.current!=car:finish("actual seat attachment not observed");return
	if not await block("seated",23):return
	s.visit_controls._activate(&"exit_vehicle")
	if not await block("quick_exit",25):return
	if s.fleet.aboard:finish("exit interaction was rejected");return
	route_complete=true
	# A successful interaction is not a natural animation. Reject visibly
	# discontinuous root/pelvis transitions; do not publish them as proof.
	if maxf(max_seat_switch_m,max_exit_switch_m)>MAX_TRANSITION_FRAME_METRES:
		finish("seating motion rejected: one-frame pelvis jump entry %.3f m / exit %.3f m"%[max_seat_switch_m,max_exit_switch_m]);return
	finish("")
