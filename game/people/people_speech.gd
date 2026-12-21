extends Node
## Two visible adult residents exchange recorded Tajik lines at a local destination.
## This controller never leases a HUD action or responds to player taps.
const Face:=preload("res://game/people/face_performance.gd")
const Words:=preload("res://game/people/dialogue.json")
const STEP:=.29
const EARSHOT:=10.
const RANGE:=3.8
const INQUIRY:=1.45
const LINE_TAIL_LIMIT:=2.5 # bounded audio/physics-clock divergence
var director:Node3D
var session:CanvasLayer
var player:CharacterBody3D
var audio:=AudioStreamPlayer3D.new()
var caption:Label
var pair:Array[Dictionary]=[]
var reply:=false
var line_remaining:=0.
var tail_remaining:=0.
var site_cooldown:={}
var scan_in:=0.
var completed:=0
var scan_count:=0
var last_speaker:=""
var last_line:=""
var snooze:=4.
var ambient_count:=0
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
	caption.anchor_left=.15;caption.anchor_right=.85;caption.anchor_top=.23;caption.anchor_bottom=.23

func pause()->void:
	_cancel();scan_in=INQUIRY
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
	if is_instance_valid(audio):audio.queue_free()
func _available()->bool:
	return is_instance_valid(session) and is_instance_valid(player) and session.active() and not session._app_paused and session._app_focused and session.visit_controls.enabled and not session.visit_controls.menu_open
func _cancel()->void:
	for entry:Dictionary in pair:
		var actor:=_body(entry)
		if is_instance_valid(actor) and actor.has_method("face_listener"):actor.speaking=0.
	pair.clear();reply=false;line_remaining=0.;tail_remaining=0.
	audio.stop();_end_pose();caption.hide()
func _ray(a:Vector3,b:Vector3)->bool:
	var query:=PhysicsRayQueryParameters3D.create(a,b,1|16)
	query.exclude=[player.get_rid()]
	return director.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
func _site_kind(site:String)->String:
	if site.begins_with("home_") or site.begins_with("facade_"):return "yard"
	if site in ["y_shop","panj_shop","panj_bazaar"]:return "stall"
	if site in ["panj_hospital","y_clinic"]:return "clinic"
	if site in ["panj_pharmacy","y_pharmacy"]:return "pharmacy"
	if site=="panj_reception":return "desk"
	if site in ["panj_school","y_school","y_mosque","y_bus"]:return "social"
	return ""
func _entry(id:String,b:Node3D,site:String,kind:String,duty:String,who:String)->Dictionary:
	return {"id":id,"body":weakref(b),"site":site,"kind":kind,"duty":duty,"who":who}
func _at_yard(b:Node3D)->bool:
	return String(b.site).begins_with("facade_") and b.activity=="neighbor_visit" and b.guided and b.guided_arrived and not b.road.is_empty() and b.global_position.distance_squared_to(b.road[-1])<.8*.8
func _entries()->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	for id:String in director.walkers:
		var b:CharacterBody3D=director.walkers[id]
		if not is_instance_valid(b) or b.is_queued_for_deletion() or not b.visible:continue
		var k:=_site_kind(b.site)
		if k=="":continue
		if b.person.get("category","") not in ["adult","elder"] or int(b.person.get("age",0))<18:continue
		if b.retiring or (b.guided and not _at_yard(b)) or b.seated_transit or b.sitting_down or b.activity in ["departure","arrival","journey","indoors","sleep","class","teach","off_shift"]:continue
		var origin:Vector3
		if _at_yard(b):origin=b.road[-1]
		elif director.landmarks.has(b.site):origin=director.landmarks[b.site][0]
		else:continue
		var body_xz:=Vector2(b.global_position.x,b.global_position.z)
		if body_xz.distance_squared_to(Vector2(origin.x,origin.z))>15.*15.:continue
		var duty:String=b.activity
		result.append(_entry(id,b,b.site,k,duty,b.person.name))
	# Real seller/customers use a different existing controller from the
	# households. An exchange is legal only once they are at the stall; don't
	# stop, reroute, or duplicate a buyer walking between work and the market.
	var market:Node3D=director.get_parent()
	if not is_instance_valid(market) or not "market_customers" in market:return result
	# A rostered doctor and the existing local clinic assistant belong to
	# separate directors. Admit already-stationed staff at their physical
	# desk; do not create a second doctor or invite anyone in transit to stop.
	for spec:Array in [
		[&"clinic_attendant","y_clinic","clinic","health_service"],
		[&"panj_hospital_orderly","panj_hospital","clinic","health_service"],
		[&"panj_grocery_clerk","panj_shop","stall","shop_counter"],
		[&"panj_pharmacy_assistant","panj_pharmacy","pharmacy","pharmacy_counter"]]:
		var role:StringName=spec[0];var b:Node3D=market.workers.get(role)
		if not is_instance_valid(b) or b.is_queued_for_deletion() or not b.route.is_empty() or market.market_customers.owns(role):continue
		if not market.anchors.has(role):continue
		var on_post:=false
		for post:Vector3 in market.anchors[role]:
			if b.global_position.distance_squared_to(post)<1.2*1.2:on_post=true;break
		if on_post:result.append(_entry("staff:"+String(role),b,spec[1],spec[2],spec[3],str(b.display_name)))
	var seller:Node3D=market.workers.get(&"seller")
	if not is_instance_valid(seller) or seller.is_queued_for_deletion() or not market.state.get("stall_open",false):return result
	result.append(_entry("post:seller",seller,"panj_bazaar","stall","selling","Фурӯшанда"))
	for record:Dictionary in market.market_customers.shoppers.values():
		var b:CharacterBody3D=record.body
		if record.phase not in [&"study",&"exchange"] or not is_instance_valid(b) or b.is_queued_for_deletion():continue
		result.append(_entry("buyer:"+str(b.get_instance_id()),b,"panj_bazaar","stall","shopping","Харидор"))
	return result
func _body(e:Dictionary)->Node3D:
	return (e.body as WeakRef).get_ref() as Node3D
func _point(b:Node3D)->Vector3:
	return b.global_position+Vector3.UP*1.44
func _pair_ok(a:Dictionary,b:Dictionary,eyes:bool)->bool:
	if a.site!=b.site or a.id==b.id:return false
	var l:=_body(a);var r:=_body(b)
	if not is_instance_valid(l) or not is_instance_valid(r) or l==r or l.is_queued_for_deletion() or r.is_queued_for_deletion() or not l.is_visible_in_tree() or not r.is_visible_in_tree():return false
	for entry:Dictionary in [a,b]:
		var actor:=_body(entry)
		if "site" in actor:
			if actor.site!=entry.site or actor.activity!=entry.duty or actor.retiring or (actor.guided and not _at_yard(actor)) or actor.seated_transit:return false
		elif String(entry.id).begins_with("staff:") and not actor.route.is_empty():return false
		elif entry.duty=="shopping" and actor.get_meta(&"market_phase",&"") not in [&"browse",&"queue",&"exchange"]:return false
	var p:=_point(l);var q:=_point(r);var listener:=player.global_position+Vector3.UP*1.38
	if absf(p.y-q.y)>.8 or p.distance_squared_to(q)>RANGE*RANGE or maxf(listener.distance_squared_to(p),listener.distance_squared_to(q))>EARSHOT*EARSHOT:return false
	return not eyes or (_ray(p,q) and _ray(listener,p) and _ray(listener,q))
func _lines(a:Dictionary,b:Dictionary)->Array:
	match a.kind:
		"stall":
			var a_buyer:bool=a.duty in ["shopping","errand"];var b_buyer:bool=b.duty in ["shopping","errand"]
			if a_buyer and not b_buyer:return ["buying_0","shop_0"]
			if b_buyer and not a_buyer:return ["shop_0","buying_0"]
			if a_buyer and b_buyer:return ["buying_1","buying_0"]
			return ["market_0","market_1"]
		"clinic":
			if a.duty=="waiting" and b.duty=="waiting":return ["waiting_1","waiting_0"]
			if a.duty=="waiting" and b.duty!="waiting":return ["waiting_1","clinic_1"]
			if b.duty=="waiting" and a.duty!="waiting":return ["clinic_1","waiting_0"]
		"pharmacy":
			if a.duty in ["shopping","waiting","errand"]:return ["waiting_0","work_0"]
			if b.duty in ["shopping","waiting","errand"]:return ["work_0","waiting_0"]
		"desk":
			if a.duty=="paperwork" and b.duty!="paperwork":return ["visitor_0","reception_1"]
			if b.duty=="paperwork" and a.duty!="paperwork":return ["reception_0","visitor_0"]
		"yard":
			return ["community_0","yard_1"] if posmod(completed,2)==0 else ["community_1","colleague_3"]
	# Two working adults, neither a patient nor a customer. These are actual
	# ordinary exchanges, not patient directions or a question about a yard.
	return ["colleague_0","colleague_1"] if posmod(completed,2)==0 else ["colleague_2","colleague_3"]
func _say(entry:Dictionary,other:Dictionary,clip:String)->bool:
	var speaker:=_body(entry);var partner:=_body(other)
	if not is_instance_valid(speaker) or not is_instance_valid(partner):return false
	var path:="res://game/people/voices/"+clip+".res"
	if not ResourceLoader.exists(path):return false
	var stream:=load(path) as AudioStream
	if not stream:return false
	_end_pose();audio.stream=stream;audio.global_position=_point(speaker)
	if not mute_for_qa:audio.play()
	line_remaining=maxf(.45,stream.get_length())+.32
	tail_remaining=LINE_TAIL_LIMIT
	# At a real sale the seller waits for the customer’s sentence. The market
	# still owns the transaction, parcel and money; never extend a walking
	# leg or a whole queue, and never wait just because an observer is near.
	if entry.id=="post:seller" or other.id=="post:seller":
		var buyer:Node3D=partner if entry.id=="post:seller" else speaker
		var market:Node3D=director.get_parent()
		var mgr:RefCounted=market.market_customers
		if mgr.serving>=0 and mgr.shoppers.has(mgr.serving):
			var visit:Dictionary=mgr.shoppers[mgr.serving]
			if visit.body==buyer and visit.phase==&"exchange":
				visit.dwell=maxf(visit.dwell,minf(6.,line_remaining+1.35))
	for actor:Node3D in [speaker,partner]:
		if actor.has_method("face_listener"):
			actor.face_listener(partner.global_position if actor==speaker else speaker.global_position)
			actor.speaking=maxf(actor.speaking,STEP*2.)
	if speaker.has_method("set_voice_level"):
		line_pose=Face.Mouth.data.lines.get(clip,[])
		if not line_pose.is_empty():live_face=weakref(speaker);pose_age=0.;set_process(true)
	last_speaker=entry.id;last_line=Words.data[clip.get_slice("_",0)][int(clip.get_slice("_",1))]
	caption.text="%s: %s"%[entry.who,last_line];caption.show()
	ambient_count+=1
	return true
func poll()->void:
	if not _available():
		if not pair.is_empty():pause()
		return
	if not pair.is_empty():
		if not _pair_ok(pair[0],pair[1],false):
			_cancel();snooze=3.;return
		line_remaining-=STEP
		if line_remaining<=0. and audio.playing and not mute_for_qa:
			tail_remaining-=STEP
			if tail_remaining<=0.:
				_cancel();snooze=3.;return
		if line_remaining>0. or (audio.playing and not mute_for_qa):
			# Physics and the actual audio mixer have separate clocks, plus the
			# director polls every STEP. One-shot actor timers could expire and
			# walkers head back to work behind a door before their partner replies.
			# Renew only while this validated pair owns the active turn and bound
			# the overrun. Duties, geometric LOS and distance still win.
			for entry:Dictionary in pair:
				var actor:=_body(entry)
				if is_instance_valid(actor) and actor.has_method("face_listener"):
					actor.speaking=maxf(actor.speaking,STEP*2.)
			return
		if not reply and _pair_ok(pair[0],pair[1],true):
			reply=true
			if _say(pair[1],pair[0],_lines(pair[0],pair[1])[1]):return
		if reply:completed+=1
		_cancel();snooze=14.;return
	snooze=maxf(0.,snooze-STEP);scan_in-=STEP
	for s:String in site_cooldown.keys():
		site_cooldown[s]=float(site_cooldown[s])-STEP
		if float(site_cooldown[s])<=0.:site_cooldown.erase(s)
	if snooze>0. or scan_in>0.:return
	scan_in=INQUIRY;scan_count+=1
	var entries:=_entries();var near:Array=[]
	for i in entries.size():
		var a:Dictionary=entries[i]
		if site_cooldown.has(a.site):continue
		for j in range(i+1,entries.size()):
			var b:Dictionary=entries[j]
			if _pair_ok(a,b,false):
				var ap:=_body(a).global_position;var bp:=_body(b).global_position
				near.append([ap.distance_squared_to(player.global_position)+bp.distance_squared_to(player.global_position),i,j])
	near.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0])
	for n in mini(near.size(),3):
		var a:Dictionary=entries[near[n][1]];var b:Dictionary=entries[near[n][2]]
		if not _pair_ok(a,b,true):continue
		if posmod(completed,2)!=0:
			var old:=a;a=b;b=old
		pair=[a,b];reply=false
		if not _say(a,b,_lines(a,b)[0]):_cancel();return
		site_cooldown[a.site]=40.+float(posmod((String(a.id)+String(b.id)).hash(),14));return
