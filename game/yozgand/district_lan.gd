extends Node
## An invite-only, two-player district. Only this node has a network API.
## RPCs exchange fixed primitives, not scene paths, objects, or resource names.
signal status_changed(message: String)
signal lobby_ready(can_start: bool)
signal game_requested()
signal peers_ready()
signal peer_presence_changed(present:bool)
signal guest_departure_ready()
signal session_ended(reason: String)
signal call_state_changed(state:String)
signal call_status_changed(message:String)
signal ping_changed(ms:int)

const Voice = preload("res://game/yozgand/district_lan_voice.gd")
const CALL_OFFER := 1
const CALL_ACCEPT := 2
const CALL_DECLINE := 3
const CALL_END := 4
const CALL_MUTED := 5
const CALL_UNMUTED := 6
const CALL_RING_MS := 24000
const ANDROID_MIC := "android.permission.RECORD_AUDIO"

const Avatar = preload("res://game/character_visual.gd")
const PhonePose = preload("res://game/phone.gd")
const PhoneModel = preload("res://game/phone_model.gd")
const PORT := 27842
const VERSION := "orom-panj-yozgand/9"
const Resume = preload("res://game/yozgand/district_resume.gd")
const RESUME_PATH := "user://yozgand-panj-lan-ticket.cfg"
const FINAL_ACK_MS := 650
const INTERVAL := 0.08 # At most 12.5 pose messages/sec, not a physics stream.
const CONNECT_MS := 15000
const LOAD_MS := 120000
const IDLE_MS := 30000
const PLAYER_MODEL := 0
var bind_address := "" # Optional explicit local address (e.g. QA); UI uses actual Wi-Fi.
var _bound_address := ""
var session_port := PORT # Both endpoints use the fixed default; QA can isolate simultaneous sessions.
var role := ""
var phase := "idle"
var remote_actor:Node3D
var remote_visual:Node3D
var remote_ear_phone:Node3D
var _remote_ear_mix:=0.0
var _remote_ear_dt:=0.0
var received_snapshots := 0
var voice:Node
var call_state := "idle"
var call_muted := false
var _handset_answer_gate:Callable
var voice_sent_packets := 0
var voice_received_packets := 0
var _call_id := 0
var _ring_timeout := 0
var _last_offer := -10000
var _peer_muted := false
var _voice_seq_out := 0
var _voice_seq_in := 0
var _voice_previous_ms := 0
var _voice_quota := 7.0
var _ping := -1
var _ping_last := -1
var _ping_echo_last := -10000
var _ping_next := 0
var _ping_token := 0
var _ping_started_us := 0
var _api:SceneMultiplayer
var _enet:ENetMultiplayerPeer
var _friend := 0
var _compatible := false
var _mounted := false
var _other_mounted := false
var _guest_loading := false
var _peer_live := false
var _world:Node3D
var _fleet:Node
var _seat_request_ms := -10000
var _car_tx_ms := -1
var _car_rx_ms := -1
var _car_rx_seq := -1
var _last_parked := false
var received_car_snapshots := 0
var _actor:CharacterBody3D
var _until := 0
var _tx_time := 0.0
var _rx_time := -1
var _tx_seq := 0
var _rx_seq := -1
var _room_ticket := ""
var _reserve_ticket := false
var _guest_endpoint := ""
var _guest_saved:Array=[]
var _resume_in:Array=[]
var _resume_condition:=PackedByteArray()
var _guest_condition:=PackedByteArray()
var _condition_tx_due:=0
var _condition_rx_at:=-1
var _checkpoint_seq := -1
var _checkpoint_ms := -1
var _departing := false
var _departure_max := 0
var _goal := Vector3.ZERO
var _speed := Vector3.ZERO
var _facing := 0.0
var _flags := 0

func _ready() -> void:
	voice=Voice.new()
	voice.name="DistrictPhoneVoice"
	add_child(voice)
	voice.packet_ready.connect(_send_voice)
	_api = SceneMultiplayer.new()
	_api.allow_object_decoding = false
	_api.server_relay = false
	get_tree().set_multiplayer(_api, get_path())
	_api.peer_connected.connect(_peer_connected)
	_api.peer_disconnected.connect(_peer_disconnected)
	_api.connected_to_server.connect(_connected)
	_api.connection_failed.connect(_failed)
	_api.server_disconnected.connect(_server_gone)
	set_process(false)

func _exit_tree() -> void:
	leave()
	if is_instance_valid(_api):
		get_tree().set_multiplayer(null, get_path())

static func _local_ipv4(ip:String) -> bool:
	if ":" in ip or not ip.is_valid_ip_address(): return false
	var p := ip.split(".")
	if p.size()!=4: return false
	for s in p:
		if not s.is_valid_int() or str(int(s))!=s or int(s)<0 or int(s)>255: return false
	var a := int(p[0]); var b := int(p[1])
	return a==10 or a==127 or (a==192 and b==168) or (a==172 and b>=16 and b<=31) or (a==169 and b==254)

func local_address_text() -> String:
	if not _bound_address.is_empty(): return _bound_address
	if not bind_address.is_empty(): return bind_address if _local_ipv4(bind_address) else ""
	# Android Wi-Fi and Wi-Fi hotspot first. Never bind the wildcard, cellular
	# WWAN, VPN or container bridge. No DNS, STUN, UPnP, broadcast or discovery.
	var chosen:=""; var score:=-1
	for map:Dictionary in IP.get_local_interfaces():
		var iface:=str(map.get("name","")).to_lower()
		if iface.begins_with("rmnet") or iface.begins_with("wwan") or iface.begins_with("pdp_ip") or iface.begins_with("tun") or iface.begins_with("utun") or iface.begins_with("tap") or iface.begins_with("docker") or iface.begins_with("veth") or iface.begins_with("br-") or iface.begins_with("wg"): continue
		var wifi:=iface.begins_with("wl") or iface.begins_with("wifi") or iface.begins_with("swlan") or iface.begins_with("ap") or iface.begins_with("softap") or "wi-fi" in str(map.get("friendly","")).to_lower()
		for address:String in map.get("addresses",PackedStringArray()):
			if not _local_ipv4(address) or address.begins_with("127."): continue
			var rank:=(100 if wifi else 10) - (2 if address.begins_with("169.254.") else 0)
			if rank>score or (rank==score and address<chosen):
				chosen=address; score=rank
	return chosen

func host() -> Error:
	if role!="": return ERR_ALREADY_IN_USE
	var addr:=local_address_text()
	if addr.is_empty(): return ERR_UNAVAILABLE
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(addr)
	var err := peer.create_server(session_port,1,0)
	if err!=OK: return err
	_bound_address=addr
	_begin_transport(peer,"host","lobby")
	status_changed.emit("Мизбон омода аст. Суроғаи Wi-Fi-ро ба дӯстат деҳ.")
	return OK

func join(address:String) -> Error:
	if role!="": return ERR_ALREADY_IN_USE
	address=address.strip_edges()
	if not _local_ipv4(address): return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address,session_port,0)
	if err!=OK: return err
	_guest_endpoint="%s:%d"%[address,session_port]
	_begin_transport(peer,"guest","connecting")
	_until=Time.get_ticks_msec()+CONNECT_MS
	status_changed.emit("Ба мизбон пайваст шуда истодааст…")
	return OK

func _begin_transport(peer:ENetMultiplayerPeer,side:String,stage:String) -> void:
	role=side; phase=stage; _enet=peer
	_api.multiplayer_peer=peer
	set_process(true)

func leave() -> void:
	if role=="host" and _peer_live and _friend>0:_room_closed.rpc_id(_friend)
	_drop_peer()
	_room_ticket="";_reserve_ticket=false;_guest_saved=[];_resume_in=[]
	_guest_condition.clear();_resume_condition.clear()
	_guest_endpoint="";_departing=false;_departure_max=0
	_handset_answer_gate=Callable()
	role=""; phase="idle"; _bound_address=""
	_mounted=false
	_world=null; _actor=null; _fleet=null
	if _api!=null: _api.multiplayer_peer=null
	if _enet!=null: _enet.close()
	_enet=null
	set_process(false)

func _drop_peer() -> void:
	# Peer churn does not own or reset the local gameplay scene, actor, roster,
	# local vehicle or handset. Only resources belonging to this link are reset.
	var was_live:=_peer_live
	_peer_live=false
	_reset_call()
	_reset_ping()
	_last_offer=-10000;_seat_request_ms=-10000
	_friend=0; _compatible=false; _other_mounted=false; _guest_loading=false; _until=0
	_checkpoint_seq=-1;_checkpoint_ms=-1;_condition_rx_at=-1;_condition_tx_due=0
	_rx_time=-1; _rx_seq=-1; _tx_seq=0; _tx_time=0.0; received_snapshots=0
	_car_tx_ms=-1; _car_rx_ms=-1; _car_rx_seq=-1; _last_parked=false; received_car_snapshots=0
	_goal=Vector3.ZERO; _speed=Vector3.ZERO; _facing=0.0; _flags=0
	if is_instance_valid(remote_actor):
		remote_actor.hide()
		remote_actor.queue_free()
	remote_actor=null; remote_visual=null; remote_ear_phone=null; _remote_ear_mix=0.0; _remote_ear_dt=0.0
	if is_instance_valid(_fleet) and _fleet.has_method("clear_peer_car_state"):
		_fleet.clear_peer_car_state()
	if was_live:peer_presence_changed.emit(false)

func _end(reason:String) -> void:
	if role=="": return
	leave()
	session_ended.emit(reason)

func _failed() -> void:
	_end("Ба мизбон пайваст нашуд. Суроға ва шабакаи Wi-Fi-ро санҷ.")

func _server_gone() -> void:
	_end("Пайваст бо мизбон қатъ шуд.")

func _peer_connected(id:int) -> void:
	if role!="host": return
	if _friend!=0 or phase not in ["lobby","loading","playing"]:
		_enet.disconnect_peer(id)
		return
	var link := _enet.get_peer(id)
	var ip := link.get_remote_address().trim_prefix("::ffff:") if link!=null else ""
	if not _local_ipv4(ip):
		_enet.disconnect_peer(id)
		return
	_friend=id
	_until=Time.get_ticks_msec()+CONNECT_MS

func _connected() -> void:
	if role!="guest": return
	_friend=1
	_hello.rpc_id(1,VERSION,_load_ticket())

@rpc("any_peer","call_remote","reliable",0)
func _hello(version:String,ticket:String) -> void:
	var sender:=_api.get_remote_sender_id()
	if role!="host" or phase not in ["lobby","loading","playing"] or sender!=_friend or _compatible: return
	if version!=VERSION:
		_enet.disconnect_peer(sender)
		return
	if _reserve_ticket and (not Resume.token_ok(ticket) or ticket!=_room_ticket):
		_join_refused.rpc_id(sender)
		# A little time for the ordered explanation to arrive before release.
		_until=Time.get_ticks_msec()+900
		return
	if not _reserve_ticket:
		_room_ticket=Crypto.new().generate_random_bytes(32).hex_encode()
		if not Resume.token_ok(_room_ticket):_enet.disconnect_peer(sender);return
	_compatible=true; _until=0
	_welcome.rpc_id(sender,VERSION,_room_ticket)
	if phase=="lobby":
		lobby_ready.emit(true)
		status_changed.emit("Дӯст пайваст шуд. Метавонӣ бозиро оғоз кунӣ.")
	else:
		_begin_guest_load()

@rpc("authority","call_remote","reliable",0)
func _welcome(version:String,ticket:String) -> void:
	if role!="guest" or phase!="connecting" or _api.get_remote_sender_id()!=1: return
	if version!=VERSION or not Resume.token_ok(ticket):
		_end("Версияи бозӣ мувофиқ нест.")
		return
	_store_ticket(ticket)
	_compatible=true; phase="lobby"; _until=0
	lobby_ready.emit(false)
	status_changed.emit("Пайваст шудӣ. Интизори оғози мизбон.")

func _peer_disconnected(id:int) -> void:
	if role!="host" or id!=_friend: return
	_drop_peer()
	if phase=="lobby":lobby_ready.emit(false)
	status_changed.emit("Дӯст баромад. Ҳуҷра боз аст, ӯ метавонад аз нав пайваст шавад.")

func start_game() -> bool:
	if role!="host" or phase!="lobby": return false
	if _compatible:_begin_guest_load()
	_start()
	return true

func _begin_guest_load() -> void:
	if role!="host" or not _compatible or _friend==0 or _guest_loading:return
	_guest_loading=true
	_until=Time.get_ticks_msec()+LOAD_MS
	_start_remote.rpc_id(_friend,_safe_resume_for_join(),_guest_condition)

@rpc("authority","call_remote","reliable",0)
func _start_remote(receipt:Array,condition:PackedByteArray) -> void:
	if role=="guest" and _api.get_remote_sender_id()==1 and phase=="lobby" and _compatible:
		_resume_in=receipt.duplicate() if receipt.size()==Resume.WIDTH else []
		_resume_condition=condition if not _resume_in.is_empty() and condition.size()<=1200 else PackedByteArray()
		_start()

func take_resume_checkpoint()->Array:
	var receipt:=_resume_in
	_resume_in=[]
	return receipt

func take_resume_condition()->PackedByteArray:
	var condition:=_resume_condition
	_resume_condition=PackedByteArray()
	return condition

func _start() -> void:
	phase="loading"
	if role=="guest":_until=Time.get_ticks_msec()+LOAD_MS
	game_requested.emit()

func mount_world(world:Node3D,actor:CharacterBody3D) -> void:
	if phase!="loading" or _mounted or not is_instance_valid(world) or not is_instance_valid(actor): return
	if not world.is_ancestor_of(actor) and world.get_world_3d()!=actor.get_world_3d(): return
	_world=world; _actor=actor; _mounted=true
	if role=="guest":
		_mounted_guest.rpc_id(1)
	else:
		# Normal local world starts now, whether a friend is loading or absent.
		# Only the peer readiness barrier uses the guest timeout, not this world.
		phase="playing"
		_both_ready()

func _create_remote() -> bool:
	if is_instance_valid(remote_actor):return true
	if not is_instance_valid(_world):return false
	remote_actor=Node3D.new(); remote_actor.name="FriendAvatar"; remote_actor.visible=false
	_world.add_child(remote_actor)
	var vis:=Avatar.new()
	vis.name="AuthoredFriendHuman"; vis.model_index=PLAYER_MODEL
	remote_actor.add_child(vis); remote_visual=vis
	vis.phone_ear_pose_update=_remote_phone_frame
	return true

@rpc("any_peer","call_remote","reliable",0)
func _mounted_guest() -> void:
	if role!="host" or phase not in ["loading","playing"] or not _compatible or not _guest_loading or _other_mounted or _api.get_remote_sender_id()!=_friend: return
	_other_mounted=true
	_reserve_ticket=true
	_both_ready()

func _both_ready() -> void:
	if not (_mounted and _other_mounted and _guest_loading and _compatible) or _peer_live or phase!="playing": return
	if not _create_remote():return
	_activate_remote.rpc_id(_friend)
	_activate()

@rpc("authority","call_remote","reliable",0)
func _activate_remote() -> void:
	if role=="guest" and phase=="loading" and _compatible and _api.get_remote_sender_id()==1 and _mounted and _create_remote(): _activate()

func _activate() -> void:
	phase="playing"; _peer_live=true; _until=Time.get_ticks_msec()+IDLE_MS; _tx_time=INTERVAL
	peer_presence_changed.emit(true)
	peers_ready.emit()

func _process(delta:float) -> void:
	var now:=Time.get_ticks_msec()
	if _departure_max>0 and now>=_departure_max:
		_departure_max=0
		guest_departure_ready.emit()
		return
	if _until>0 and now>=_until:
		if role=="host" and _friend!=0:
			var id:=_friend
			_peer_disconnected(id)
			_enet.disconnect_peer(id)
		else: _end("Пайваст қатъ шуд. Аз меню дубора кӯшиш кун.")
		return
	if not _peer_live or phase!="playing" or not is_instance_valid(_actor) or not is_instance_valid(remote_actor): return
	_tick_phone(now)
	if role=="guest" and not _departing and now>=_condition_tx_due:
		_condition_tx_due=now+4000
		var condition:=_capture_condition()
		if not condition.is_empty():_guest_condition_frame.rpc_id(1,condition)
	_tx_time+=delta
	if _tx_time>=INTERVAL:
		_tx_time=0.0
		_send_state()
	if _rx_seq<0: return
	var alpha:=1.0-exp(-clampf(delta,0.0,0.25)*19.0)
	var passenger:=Transform3D(Basis.IDENTITY,Vector3.INF)
	if (_flags&16)!=0 and is_instance_valid(_fleet):passenger=_fleet.friend_passenger_anchor()
	var anchored:=passenger.origin.is_finite()
	remote_actor.global_position=passenger.origin if anchored else remote_actor.global_position.lerp(_goal,alpha)
	var motion:=_speed if now-_rx_time<400 else Vector3.ZERO
	_remote_ear_dt=delta
	var yaw:=passenger.basis.get_euler().y if anchored else _facing
	remote_visual.call("update_motion",delta,Vector3.ZERO if anchored else motion,bool(_flags&1),bool(_flags&2),bool(_flags&4),yaw,false)

func _remote_phone_frame()->void:
	# Same accepted call already exists on both peers; do not send an extra
	# pose RPC or instantiate the far player's UI, camera or microphone.
	var at_ear:=call_state=="active" and not bool(_flags&10)
	if not at_ear and not is_instance_valid(remote_ear_phone):return
	if not is_instance_valid(remote_ear_phone):
		remote_ear_phone=Node3D.new()
		remote_ear_phone.name="PeerCallHandset"
		remote_actor.add_child(remote_ear_phone)
		PhoneModel.build(remote_ear_phone)
	if not at_ear and _remote_ear_mix<=0.0:return
	_remote_ear_mix=move_toward(_remote_ear_mix,1.0 if at_ear else 0.0,minf(_remote_ear_dt,0.1)/.32)
	var xform:Transform3D=PhonePose.ear_phone_transform(remote_visual)
	var lowered:Vector3=remote_visual.global_position+remote_visual.global_basis*Vector3(-.15,1.04,.26)
	xform.origin=lowered.lerp(xform.origin,smoothstep(0.0,1.0,_remote_ear_mix))
	remote_ear_phone.global_transform=xform
	remote_ear_phone.visible=_remote_ear_mix>.01
	var grip:=xform*PhoneModel.player_grip_frame(true)
	remote_visual.set_phone_ear_blend(_remote_ear_mix)
	remote_visual.set_phone_pose(grip*PhoneModel.GRIP_OFFSET,_remote_ear_mix,grip.basis,true)


func _send_state() -> void:
	if not _actor.global_position.is_finite(): return
	var sitting:=bool(_actor.get("sitting"))
	var water:=bool(_actor.get("in_water"))
	var car:Dictionary={}
	if is_instance_valid(_fleet): car=_fleet.call("owned_car_state")
	var facing:=float(_actor.get("seated_facing")) if sitting else float(_actor.get("yaw"))
	var v:=_actor.velocity
	if not sitting and not bool(_actor.get("first_person")) and Vector2(v.x,v.z).length_squared()>0.04: facing=atan2(-v.x,-v.z)
	var in_car:=bool(car.get("active",false))
	if is_instance_valid(_fleet) and "aboard" in _fleet: in_car=bool(_fleet.get("aboard"))
	var p:=_actor.global_position
	if in_car and "avatar" in _actor:
		var vis:=_actor.get("avatar") as Node3D
		if is_instance_valid(vis): p=vis.global_position # actual cushion + authored body offset
		facing=float(_actor.get("yaw"))
	var passenger:bool=in_car and is_instance_valid(_fleet) and _fleet.is_friend_passenger()
	var flags:=int(sitting or in_car) | (int(water)<<1) | (int(_actor.is_on_floor() or in_car)<<2) | (int(in_car)<<3) | (int(passenger)<<4)
	_tx_seq+=1
	if role=="host": _host_pose.rpc_id(_friend,_tx_seq,p,facing,v,flags)
	else:
		_guest_pose.rpc_id(1,_tx_seq,p,facing,v,flags)
		if not _departing:_guest_checkpoint.rpc_id(1,_tx_seq,Resume.capture(_actor,_fleet))
	if not car.is_empty(): _send_car(car)

@rpc("any_peer","call_remote","unreliable_ordered",1)
func _guest_pose(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int) -> void:
	if role=="host" and _api.get_remote_sender_id()==_friend: _accept_pose(seq,p,yaw,v,flags)

@rpc("authority","call_remote","unreliable_ordered",1)
func _host_pose(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int) -> void:
	if role=="guest" and _api.get_remote_sender_id()==1: _accept_pose(seq,p,yaw,v,flags)

func _accept_pose(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int) -> void:
	if not _peer_live or phase!="playing" or not _mounted or not is_instance_valid(_world) or not is_instance_valid(remote_actor): return
	if seq<=_rx_seq or seq<=0 or not p.is_finite() or not v.is_finite() or not is_finite(yaw): return
	if absf(p.x)>20000.0 or absf(p.z)>20000.0 or absf(p.y)>4000.0 or v.length_squared()>22500.0 or flags<0 or flags>31 or ((flags&16)!=0 and (flags&8)==0): return
	var now:=Time.get_ticks_msec()
	if _rx_time>=0 and now-_rx_time<20: return
	if _world.has_method("valid_visit_position") and not bool(_world.call("valid_visit_position",p)): return
	if _rx_seq<0:
		remote_actor.global_position=p
		remote_actor.visible=true
	if (flags&24)!=(_flags&24): remote_visual.call("set_instant_vehicle_pose",bool(flags&8),bool(flags&16))
	if bool(flags&2)!=bool(_flags&2): remote_visual.call("set_swimming",bool(flags&2))
	_goal=p; _facing=wrapf(yaw,-PI,PI); _speed=v; _flags=flags
	_rx_seq=seq; _rx_time=now; _until=now+IDLE_MS; received_snapshots+=1

## The fleet chooses the owned car solely from its local role: remote data
## carries no car index/path. Parking snapshots are a low-rate heartbeat.
func mount_fleet(fleet:Node) -> void:
	if _mounted and is_instance_valid(fleet) and fleet.has_method("owned_car_state") and fleet.has_method("apply_peer_car_state"):
		_fleet=fleet
		_fleet.bind_lan(self)

# A ride request can reserve only a numbered passenger seat in the recipient's
# own Astra. No vehicle ID, transform, authority, or controls cross this RPC.
func request_passenger(ticket:int,seat:int)->bool:
	if not phone_ready() or seat<1 or seat>3 or ticket<=0 or not is_instance_valid(_actor):return false
	_ride_request.rpc_id(_friend,ticket,seat,_actor.global_position)
	return true

func release_passenger(ticket:int)->void:
	if phone_ready() and ticket>0:_ride_release.rpc_id(_friend,ticket)

@rpc("any_peer","call_remote","reliable",0)
func _ride_request(ticket:int,seat:int,foot:Vector3)->void:
	if not _good_phone_sender() or not is_instance_valid(_fleet) or not is_instance_valid(_world):return
	if ticket<=0 or ticket>=0x40000000 or seat<1 or seat>3 or not foot.is_finite():return
	var now:=Time.get_ticks_msec()
	if now-_seat_request_ms<220:return
	_seat_request_ms=now
	# Both the previous accepted on-foot snapshot AND the proposed position
	# must be nearby; owner rechecks the visible handle and its own speed.
	var valid:bool=_rx_time>=0 and now-_rx_time<850 and (_flags&8)==0 and _goal.distance_squared_to(foot)<1.25 and _world.valid_visit_position(foot)
	var accepted:bool=valid and _fleet.authorize_friend_passenger(ticket,seat,foot)
	_ride_result.rpc_id(_friend,ticket,seat,accepted)

@rpc("any_peer","call_remote","reliable",0)
func _ride_result(ticket:int,seat:int,accepted:bool)->void:
	if _good_phone_sender() and is_instance_valid(_fleet):
		_fleet.accept_passenger_result(ticket,seat,accepted)

@rpc("any_peer","call_remote","reliable",0)
func _ride_release(ticket:int)->void:
	if _good_phone_sender() and is_instance_valid(_fleet) and ticket>0:
		_fleet.release_friend_passenger(ticket)

func _send_car(car:Dictionary) -> void:
	if not (car.get("position") is Vector3 and car.get("velocity") is Vector3): return
	var p:Vector3=car.position
	var v:Vector3=car.velocity
	var yaw:=float(car.get("yaw",0.0))
	var rpm:=float(car.get("rpm",0.0))
	var load_value:=float(car.get("load",0.0))
	if not p.is_finite() or not v.is_finite() or not is_finite(yaw) or not is_finite(rpm) or not is_finite(load_value): return
	var flags:=int(bool(car.get("active",false))) | (int(bool(car.get("engine",false)))<<1)
	var parked:=flags==0 and v.length_squared()<0.01
	var now:=Time.get_ticks_msec()
	if parked and _last_parked and now-_car_tx_ms<1000: return
	_last_parked=parked; _car_tx_ms=now
	yaw=wrapf(yaw,-PI,PI); rpm=clampf(rpm,0.0,12000.0); load_value=clampf(load_value,0.0,1.0)
	if role=="host": _host_car.rpc_id(_friend,_tx_seq,p,yaw,v,flags,rpm,load_value)
	else: _guest_car.rpc_id(1,_tx_seq,p,yaw,v,flags,rpm,load_value)

@rpc("authority","call_remote","unreliable_ordered",2)
func _host_car(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,rpm:float,load_value:float) -> void:
	if role=="guest" and _api.get_remote_sender_id()==1: _accept_car(seq,p,yaw,v,flags,rpm,load_value)

@rpc("any_peer","call_remote","unreliable_ordered",2)
func _guest_car(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,rpm:float,load_value:float) -> void:
	if role=="host" and _api.get_remote_sender_id()==_friend: _accept_car(seq,p,yaw,v,flags,rpm,load_value)

func _accept_car(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,rpm:float,load_value:float) -> void:
	if not _peer_live or phase!="playing" or not is_instance_valid(_world) or not is_instance_valid(_fleet): return
	if seq<=0 or seq<=_car_rx_seq or not p.is_finite() or not v.is_finite() or not is_finite(yaw) or not is_finite(rpm) or not is_finite(load_value): return
	if flags<0 or flags>3 or rpm<0.0 or rpm>12000.0 or load_value<0.0 or load_value>1.0 or v.length_squared()>15625.0: return
	if absf(p.x)>20000.0 or absf(p.z)>20000.0 or absf(p.y)>4000.0: return
	var now:=Time.get_ticks_msec()
	if _car_rx_ms>=0 and now-_car_rx_ms<20: return
	if _world.has_method("valid_visit_position") and not bool(_world.call("valid_visit_position",p)): return
	_fleet.call("apply_peer_car_state",{"position":p,"yaw":wrapf(yaw,-PI,PI),"velocity":v,"active":bool(flags&1),"engine":bool(flags&2),"rpm":rpm,"load":load_value})
	_car_rx_ms=now; _car_rx_seq=seq; received_car_snapshots+=1

# Phone calls use the existing one-friend connection. The phone never dials a
# real number, address, chat room or public service.
func phone_ready() -> bool:
	return _peer_live and phase=="playing" and _compatible and _friend>0 and is_instance_valid(_enet) and _enet.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED

func phone_ping_ms() -> int:
	return _ping if phone_ready() else -1

func dial() -> bool:
	if not phone_ready() or call_state!="idle":return false
	call_status_changed.emit("")
	_call_id=(randi() & 0x3fffffff)+1
	_ring_timeout=Time.get_ticks_msec()+CALL_RING_MS
	_set_call_state("outgoing")
	_call_wire.rpc_id(_friend,_call_id,CALL_OFFER)
	return true

func set_handset_answer_gate(gate:Callable) -> void:
	_handset_answer_gate=gate

func call_answer(accept:bool) -> bool:
	if not phone_ready() or call_state!="incoming":return false
	# A ring is only a notification. Accept requires the local, visible,
	# focused handset screen, never the HUD or a network message alone.
	if accept and (not _handset_answer_gate.is_valid() or not bool(_handset_answer_gate.call())):return false
	_call_wire.rpc_id(_friend,_call_id,CALL_ACCEPT if accept else CALL_DECLINE)
	if accept:_begin_call()
	else:_reset_call()
	return true

func call_hangup() -> void:
	if phone_ready() and _call_id>0 and call_state!="idle":
		_call_wire.rpc_id(_friend,_call_id,CALL_END)
	_reset_call()

func call_set_muted(muted:bool) -> void:
	if call_state!="active" or muted==call_muted:return
	call_muted=muted
	if muted:
		voice.capture(false)
		if phone_ready():_call_wire.rpc_id(_friend,_call_id,CALL_MUTED)
		call_status_changed.emit("Микрофон хомӯш аст.")
	else:
		call_status_changed.emit("")
		_enable_mic_if_allowed()
	call_state_changed.emit(call_state)

func _good_phone_sender() -> bool:
	return phone_ready() and _api.get_remote_sender_id()==_friend

@rpc("any_peer","call_remote","reliable",0)
func _call_wire(id:int, op:int) -> void:
	if not _good_phone_sender() or id<=0 or id>0x40000000:return
	if op==CALL_OFFER:
		var now:=Time.get_ticks_msec()
		if now-_last_offer<1100:return
		_last_offer=now
		# Simultaneous outgoing calls: host's offer wins. The guest still
		# explicitly answers because its previous ID was a different call.
		if call_state=="outgoing" and role=="guest":_reset_call()
		if call_state!="idle":return
		_call_id=id
		_ring_timeout=now+CALL_RING_MS
		call_status_changed.emit("")
		_set_call_state("incoming")
		return
	if _call_id!=id:return
	match op:
		CALL_ACCEPT:
			if call_state=="outgoing":_begin_call()
		CALL_DECLINE:
			if call_state=="outgoing":
				_reset_call()
				call_status_changed.emit("Дӯст зангро рад кард.")
		CALL_END:
			if call_state!="idle":
				_reset_call()
				call_status_changed.emit("Занг анҷом ёфт.")
		CALL_MUTED,CALL_UNMUTED:
			if call_state=="active":
				_peer_muted=(op==CALL_MUTED)
				voice.receive_mute(_peer_muted)

func _begin_call() -> void:
	_ring_timeout=0
	_voice_seq_out=0
	_voice_seq_in=0
	_peer_muted=false
	_voice_quota=7.0
	_voice_previous_ms=Time.get_ticks_msec()
	voice_sent_packets=0
	voice_received_packets=0
	call_muted=false
	voice.start()
	_set_call_state("active")
	_enable_mic_if_allowed()

func _set_call_state(state:String) -> void:
	if call_state==state:return
	call_state=state
	if is_instance_valid(voice):
		voice.ring(state if state=="incoming" or state=="outgoing" else "")
	call_state_changed.emit(state)

func _reset_call() -> void:
	_call_id=0
	_ring_timeout=0
	_peer_muted=false
	call_muted=false
	_voice_seq_out=0
	_voice_seq_in=0
	if is_instance_valid(voice):voice.stop()
	_set_call_state("idle")

func _enable_mic_if_allowed() -> void:
	if call_state!="active" or call_muted or not phone_ready():return
	if OS.get_name()=="Android" and ANDROID_MIC not in OS.get_granted_permissions():
		_deny_mic()
		return
	_mic_ready()

func _mic_ready() -> void:
	if call_state!="active" or call_muted or not phone_ready():return
	voice.capture(true)
	_call_wire.rpc_id(_friend,_call_id,CALL_UNMUTED)
	call_status_changed.emit("")

func _deny_mic() -> void:
	if call_state!="active":return
	call_muted=true
	voice.capture(false)
	if phone_ready():_call_wire.rpc_id(_friend,_call_id,CALL_MUTED)
	call_status_changed.emit("Дастрасии микрофон нест. Ҳоло танҳо садои дӯстатро мешунавӣ.")
	call_state_changed.emit(call_state)

func _notification(what:int) -> void:
	# Never keep the hardware capturing if Android backgrounds OROM. A
	# permission dialog can pause the app before capture exists.
	if what==NOTIFICATION_APPLICATION_PAUSED and call_state=="active":
		call_set_muted(true)

func _send_voice(data:PackedByteArray) -> void:
	if call_state!="active" or call_muted or not phone_ready() or data.size()!=Voice.BYTES:return
	_voice_seq_out+=1
	_phone_pcm.rpc_id(_friend,_call_id,_voice_seq_out,data)
	voice_sent_packets+=1

@rpc("any_peer","call_remote","unreliable",3)
func _phone_pcm(id:int,seq:int,data:PackedByteArray) -> void:
	if not _good_phone_sender() or call_state!="active" or id!=_call_id or _peer_muted or seq<=0 or seq<_voice_seq_in-8 or data.size()!=Voice.BYTES:return
	var now:=Time.get_ticks_msec()
	_voice_quota=minf(7.0,_voice_quota+clampf((now-_voice_previous_ms)*0.060,0.0,7.0))
	_voice_previous_ms=now
	if _voice_quota<1.0:return
	_voice_quota-=1.0
	_voice_seq_in=maxi(_voice_seq_in,seq)
	if voice.receive(seq,data):voice_received_packets+=1

func _tick_phone(now:int) -> void:
	if _ring_timeout>0 and now>=_ring_timeout:
		call_hangup()
		call_status_changed.emit("Ба занг ҷавоб надоданд.")
	if _ping_last>=0 and now-_ping_last>5000:_set_ping(-1)
	if now>=_ping_next and phone_ready():
		_ping_token=(randi() & 0x3fffffff)+1
		_ping_started_us=Time.get_ticks_usec()
		_ping_next=now+1800
		_ping_offer.rpc_id(_friend,_ping_token)

@rpc("any_peer","call_remote","unreliable_ordered",4)
func _ping_offer(token:int) -> void:
	if not _good_phone_sender() or token<=0 or token>0x40000000:return
	var now:=Time.get_ticks_msec()
	if now-_ping_echo_last<250:return
	_ping_echo_last=now
	_ping_reply.rpc_id(_friend,token)

@rpc("any_peer","call_remote","unreliable_ordered",4)
func _ping_reply(token:int) -> void:
	if not _good_phone_sender() or token!=_ping_token or _ping_started_us<=0:return
	var elapsed:=Time.get_ticks_usec()-_ping_started_us
	_ping_started_us=0
	if elapsed<0 or elapsed>3500000:return
	_ping_last=Time.get_ticks_msec()
	_set_ping(roundi(float(elapsed)/1000.0))

func _set_ping(ms:int) -> void:
	if ms==_ping:return
	_ping=ms
	ping_changed.emit(ms)

func _reset_ping() -> void:
	_ping_next=0
	_ping_last=-1
	_ping_echo_last=-10000
	_ping_token=0
	_ping_started_us=0
	_set_ping(-1)

# Only a cryptographic one-room bearer ticket is written on the guest device.
# Address and ticket are never logged, sent beyond this peer, or used across
# rooms; the host erases its local key and saved state on room closure.
func _load_ticket()->String:
	var cfg:=ConfigFile.new()
	if _guest_endpoint.is_empty() or cfg.load(RESUME_PATH)!=OK:return ""
	var id:=str(cfg.get_value("room","ticket",""))
	return id if str(cfg.get_value("room","endpoint",""))==_guest_endpoint and Resume.token_ok(id) else ""

func _store_ticket(ticket:String)->void:
	if _guest_endpoint.is_empty() or not Resume.token_ok(ticket):return
	var cfg:=ConfigFile.new()
	cfg.set_value("room","endpoint",_guest_endpoint)
	cfg.set_value("room","ticket",ticket)
	cfg.save(RESUME_PATH)

@rpc("authority","call_remote","reliable",0)
func _join_refused()->void:
	if role=="guest" and phase=="connecting" and _api.get_remote_sender_id()==1:
		_end("Ҷойи меҳмон барои бозигари пешина нигоҳ дошта шудааст.")

@rpc("authority","call_remote","reliable",0)
func _room_closed()->void:
	if role!="guest" or _api.get_remote_sender_id()!=1:return
	if not _load_ticket().is_empty():DirAccess.remove_absolute(RESUME_PATH)
	_end("Мизбон ҳуҷраро баст.")

@rpc("any_peer","call_remote","unreliable_ordered",6)
func _guest_checkpoint(seq:int,receipt:Array)->void:
	if _good_phone_sender() and role=="host":_accept_guest_checkpoint(seq,receipt,false)

@rpc("any_peer","call_remote","reliable",0)
func _guest_final_checkpoint(seq:int,receipt:Array,condition:PackedByteArray)->void:
	if not _good_phone_sender() or role!="host":return
	_accept_guest_checkpoint(seq,receipt,true)
	_accept_guest_condition(condition,true)
	_guest_final_ack.rpc_id(_friend,seq)

func _accept_guest_checkpoint(seq:int,receipt:Array,final:bool)->void:
	if seq<=_checkpoint_seq or seq<=0:return
	var now:=Time.get_ticks_msec()
	if not final and _checkpoint_ms>=0 and now-_checkpoint_ms<40:return
	var checked:=Resume.read(_world,receipt)
	if checked.is_empty():return
	_checkpoint_seq=seq;_checkpoint_ms=now
	_guest_saved=checked

func finish_guest_departure()->bool:
	if role!="guest" or not phone_ready() or not is_instance_valid(_actor) or _departing:return false
	_departing=true;_departure_max=Time.get_ticks_msec()+FINAL_ACK_MS
	_tx_seq+=1
	_guest_final_checkpoint.rpc_id(1,_tx_seq,Resume.capture(_actor,_fleet),_capture_condition())
	return true

@rpc("authority","call_remote","reliable",0)
func _guest_final_ack(_seq:int)->void:
	if role!="guest" or not _departing or _departure_max<=0 or _api.get_remote_sender_id()!=1:return
	_departure_max=0
	guest_departure_ready.emit()

func _safe_resume_for_join()->Array:
	if _guest_saved.is_empty() or not is_instance_valid(_actor) or not is_instance_valid(_world):return []
	var receipt:=Resume.read(_world,_guest_saved)
	if receipt.is_empty():return []
	# A returning player never overlaps a live host. A blocked vehicle still
	# allows the exact foot point if separately clear on the rejoining device.
	var p:Vector3=receipt[0]
	var hp:=_actor.global_position
	if p.distance_squared_to(hp)<1.0:return []
	if receipt[6]!=null:
		var t:Transform3D=receipt[6]
		var hostcar:Dictionary=_fleet.owned_car_state() if is_instance_valid(_fleet) else {}
		var hostcar_at:Vector3=hostcar.get("position",Vector3.INF)
		if t.origin.distance_squared_to(hp)<6.25 or (hostcar_at.is_finite() and t.origin.distance_squared_to(hostcar_at)<9.61):
			receipt[5]=-1;receipt[6]=null;receipt[7]=Vector3.ZERO;receipt[8]=Vector3.ZERO
	return receipt


func _capture_condition()->PackedByteArray:
	if not is_instance_valid(_fleet) or not _fleet.has_method("checkpoint_guest_condition"):return PackedByteArray()
	var data:PackedByteArray=_fleet.checkpoint_guest_condition()
	return data if data.size()<=1200 else PackedByteArray()

@rpc("any_peer","call_remote","unreliable_ordered",7)
func _guest_condition_frame(condition:PackedByteArray)->void:
	if _good_phone_sender() and role=="host":_accept_guest_condition(condition,false)

func _accept_guest_condition(data:PackedByteArray,final:bool)->void:
	if data.is_empty() or data.size()>1200 or not is_instance_valid(_fleet) or not _fleet.has_method("valid_guest_condition"):return
	var now:=Time.get_ticks_msec()
	if not final and _condition_rx_at>=0 and now-_condition_rx_at<2200:return
	_condition_rx_at=now
	if _fleet.valid_guest_condition(data):_guest_condition=data
