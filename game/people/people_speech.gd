extends Node
## One spatial speaker for the whole director. Existing contextual hand icon,
## no permanent NPC nameplates or new buttons. Outside class the crowd doesn't
## perform a chorus: one nearby speaker, a real listener, visibility and cooldown.
const Face:=preload("res://game/people/face_performance.gd")
const Words:=preload("res://game/people/dialogue.json")
const ACTION:=&"district_people_talk"
var director:Node3D
var session:CanvasLayer
var player:CharacterBody3D
var audio:=AudioStreamPlayer3D.new()
var caption:Label
var current_id:=""
var last_speaker:=""
var last_line:=""
var turns:={}
var snooze:=18.
var caption_time:=0.
var ambient_count:=0
var tap_count:=0
var mute_for_qa:=false
var live_face:WeakRef
var line_pose:Array=[]
var pose_age:=0.
func setup(d:Node3D)->void:
	director=d;session=d.session;player=d.player
	set_process(false)
	audio.name="SpatialTajikVoice";audio.unit_size=2.2;audio.max_distance=13.;audio.volume_db=-3.
	audio.max_db=-1.;audio.attenuation_filter_cutoff_hz=4800.
	d.add_child(audio)
	caption=Label.new();caption.name="LocalConversationCaption";caption.mouse_filter=Control.MOUSE_FILTER_IGNORE
	caption.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;caption.add_theme_font_size_override("font_size",21)
	caption.add_theme_constant_override("outline_size",7);caption.add_theme_color_override("font_outline_color",Color("#20211d"))
	caption.hide();session.layer_ui.add_child(caption)
	caption.anchor_left=.15;caption.anchor_right=.85;caption.anchor_top=.17;caption.anchor_bottom=.17
	session.visit_controls.action_requested.connect(_on_action)
func pause()->void:
	audio.stop();_end_pose();caption.hide();caption_time=0.;_release()
func _end_pose()->void:
	if live_face:
		var target:Node=live_face.get_ref()
		if is_instance_valid(target) and target.has_method("set_voice_level"):target.set_voice_level(0.)
	live_face=null;line_pose=[];pose_age=0.;set_process(false)
func _process(dt:float)->void:
	if not live_face:return
	var target:Node=live_face.get_ref()
	if not is_instance_valid(target) or line_pose.is_empty():_end_pose();return
	pose_age+=dt
	if not mute_for_qa and not audio.playing:_end_pose();return
	var t:float=pose_age if mute_for_qa else maxf(0.,audio.get_playback_position()+AudioServer.get_time_since_last_mix()-AudioServer.get_output_latency())
	if t>=float(line_pose[0])*.001:_end_pose();return
	target.set_voice_level(Face.level(line_pose,t))
func _exit_tree()->void:
	_end_pose()
	if is_instance_valid(caption):caption.queue_free()
func _release()->void:
	current_id=""
	if is_instance_valid(session) and is_instance_valid(session.visit_controls):
		var c:Control=session.visit_controls
		if c.context_action==ACTION:
			c.context_action=&"";c.context_label=""
			if str(c.get_meta(&"qualified_context_identity","")).begins_with("person:"):c.remove_meta(&"qualified_context_identity")
			c.queue_redraw()
func _available()->bool:
	var c:Control=session.visit_controls
	return c.enabled and c.hud_visible and not c.menu_open and not c.phone_focus and not c.vehicle_mode and not session._app_paused and session._app_focused and player.enabled and (not is_instance_valid(session.handset) or not session.handset.is_out()) and (not is_instance_valid(session.district_map) or not session.district_map.is_large_open())
func _los(p:Vector3)->bool:
	var query:=PhysicsRayQueryParameters3D.create(player.global_position+Vector3.UP*1.36,p,1|16)
	query.exclude=[player.get_rid()]
	return director.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func _identity(id:String)->Dictionary:
	var a:CharacterBody3D=director.walkers.get(id)
	if is_instance_valid(a) and a.crossing_lock:return {}
	if is_instance_valid(a):return {"where":a.global_position+Vector3.UP*(1.18 if a.person.category=="student" else 1.44),"action":a.activity,"p":a.person,"actor":a}
	var room:Node3D=director.room_for(id)
	if room:return {"where":room.point(room.seated[id])+Vector3.UP*.62,"action":"class","p":director.rows[id],"actor":null}
	return {}
func _nearest(max_d:float, allow_seats:bool)->String:
	var best:=max_d*max_d;var candidate:=""
	var keys:Array=director.walkers.keys()
	if allow_seats:
		for current:Node3D in director.present_classrooms():keys+=current.seated.keys()
	for id:String in keys:
		var entry:=_identity(id);if entry.is_empty():continue
		var v:Vector3=entry.where
		var q:=player.global_position+Vector3.UP*1.35
		var dist:=q.distance_squared_to(v)
		if dist<best and _los(v):best=dist;candidate=id
	return candidate
func poll()->void:
	snooze=maxf(snooze-.29,0.);caption_time=maxf(caption_time-.29,0.)
	if caption_time<=0.:caption.hide()
	if not _available():_release();caption.hide();return
	var c:Control=session.visit_controls
	if c.context_action in [&"",ACTION]:
		var nearest:=_nearest(2.35,true)
		# A passer-by cannot keep a shop ledger, public drop box or till from
		# advertising its own action simply by standing beside it.
		var shop:Node=director.get_parent()
		if not nearest.is_empty() and is_instance_valid(shop) and shop.has_method("_reachable_desk") and shop._can_use_desk() and shop._reachable_desk()!=&"":
			_release();return
		if nearest.is_empty():_release()
		else:
			var change:bool=c.context_action!=ACTION or nearest!=current_id;current_id=nearest
			if change:
				c.context_action=ACTION;c.context_label="Суҳбат";c.context_icon="hand"
				c.set_meta(&"qualified_context_identity","person:"+nearest);c.queue_redraw()
	else:current_id=""
	if snooze>0. or audio.playing:return
	var nearest:=_nearest(8.5,false)
	if nearest.is_empty():return
	var item:=_identity(nearest)
	var audience:=false
	if item.action=="teach":
		for current:Node3D in director.present_classrooms():
			if current.school.global_position.distance_squared_to(item.where)<38.*38.:audience=true;break
	else:
		for id:String in director.walkers:
			if id==nearest:continue
			var other:=_identity(id)
			if not other.is_empty() and (other.where as Vector3).distance_squared_to(item.where)<3.25*3.25:audience=true;break
	if audience:_speak(nearest,false)
func _on_action(a:StringName)->void:
	if a!=ACTION or current_id.is_empty() or not _available() or session.visit_controls.context_action!=ACTION:return
	var id:=_nearest(2.35,true)
	if id==current_id and not audio.playing:_speak(id,true)
func _key(row:Dictionary,activity:String)->String:
	if activity in ["community_visit","neighbor_visit"]:return "community"
	if activity in ["tend_fruit","vine_check"]:return "orchard"
	if activity=="family":return "yard"
	if activity=="waiting":return "waiting"
	if activity in ["shopping","errand"]:return "buying"
	if activity=="paperwork":return "visitor"
	if row.category=="student":return "pupil"
	if row.category=="elder":return "elder"
	match String(row.role):
		"teaching":return "teacher"
		"clinic_admin","health_service":return "clinic"
		"public_reception":return "reception"
		"baker","food_processing","tea_service":return "market"
		"shop_work":return "shop"
		"transport","minibus_service":return "bus"
		"water_service":return "water"
		"orchard_work","gardening":return "orchard"
	return "work"
func _speak(id:String,explicit:bool)->void:
	var e:=_identity(id);if e.is_empty():return
	var row:Dictionary=e.p;var k:=_key(row,e.action)
	var i:=posmod(int(turns.get(id,0))+String(id).hash(),Words.data[k].size())
	turns[id]=int(turns.get(id,0))+1;last_speaker=id;last_line=Words.data[k][i]
	var stream_path:="res://game/people/voices/%s_%d.res"%[k,i]
	if ResourceLoader.exists(stream_path):
		audio.stream=load(stream_path);audio.global_position=e.where
		if not mute_for_qa:audio.play()
	_end_pose()
	var target:Node=e.actor
	if not is_instance_valid(target):
		var current:Node3D=director.room_for(id)
		if current:target=current.near_seats.get(id)
	if is_instance_valid(target) and target.has_method("set_voice_level"):
		line_pose=Face.Mouth.data.lines.get("%s_%d"%[k,i],[])
		if not line_pose.is_empty():
			live_face=weakref(target);pose_age=0.;set_process(true)
			if is_instance_valid(e.actor):
				if explicit:e.actor.face_listener(player.global_position)
				e.actor.speaking=maxf(e.actor.speaking,float(line_pose[0])*.001)
	if explicit:
		caption.text="%s: %s"%[row.name,last_line];caption.show()
		caption_time=clampf(last_line.length()*.087+1.,3.2,7.6)
		tap_count+=1
	else:ambient_count+=1
	snooze=25.+float(posmod((id+str(turns[id])).hash(),14))
