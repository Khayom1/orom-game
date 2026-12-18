extends Node
## An invite-only, two-player district. Only this node has a network API.
## RPCs exchange fixed primitives, not scene paths, objects, or resource names.
signal status_changed(message: String)
signal lobby_ready(can_start: bool)
signal game_requested()
signal peers_ready()
signal session_ended(reason: String)

const Avatar = preload("res://game/character_visual.gd")
const PORT := 27842
const VERSION := "orom-panj-yozgand/1"
const INTERVAL := 0.08 # At most 12.5 pose messages/sec, not a physics stream.
const CONNECT_MS := 15000
const LOAD_MS := 120000
const IDLE_MS := 30000
const HOST_MODEL := 0
const GUEST_MODEL := 2
var bind_address := "" # Optional explicit local address (e.g. QA); UI uses actual Wi-Fi.
var _bound_address := ""
var session_port := PORT # Both endpoints use the fixed default; QA can isolate simultaneous sessions.
var role := ""
var phase := "idle"
var remote_actor:Node3D
var remote_visual:Node3D
var received_snapshots := 0
var _api:SceneMultiplayer
var _enet:ENetMultiplayerPeer
var _friend := 0
var _compatible := false
var _mounted := false
var _other_mounted := false
var _world:Node3D
var _fleet:Node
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
var _goal := Vector3.ZERO
var _speed := Vector3.ZERO
var _facing := 0.0
var _flags := 0

func _ready() -> void:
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
	_begin_transport(peer,"guest","connecting")
	_until=Time.get_ticks_msec()+CONNECT_MS
	status_changed.emit("Ба мизбон пайваст шуда истодааст…")
	return OK

func _begin_transport(peer:ENetMultiplayerPeer,side:String,stage:String) -> void:
	role=side; phase=stage; _enet=peer
	_api.multiplayer_peer=peer
	set_process(true)

func leave() -> void:
	role=""; phase="idle"; _bound_address=""; _friend=0; _compatible=false
	_mounted=false; _other_mounted=false; _until=0
	_rx_time=-1; _rx_seq=-1; _tx_seq=0; _tx_time=0.0; received_snapshots=0
	_world=null; _actor=null; _fleet=null
	_car_tx_ms=-1; _car_rx_ms=-1; _car_rx_seq=-1; _last_parked=false; received_car_snapshots=0
	if is_instance_valid(remote_actor): remote_actor.queue_free()
	remote_actor=null; remote_visual=null
	if _api!=null: _api.multiplayer_peer=null
	if _enet!=null: _enet.close()
	_enet=null
	set_process(false)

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
	if _friend!=0 or phase!="lobby":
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
	_hello.rpc_id(1,VERSION)

@rpc("any_peer","call_remote","reliable",0)
func _hello(version:String) -> void:
	var sender:=_api.get_remote_sender_id()
	if role!="host" or phase!="lobby" or sender!=_friend or _compatible: return
	if version!=VERSION:
		_enet.disconnect_peer(sender)
		return
	_compatible=true; _until=0
	_welcome.rpc_id(sender,VERSION)
	lobby_ready.emit(true)
	status_changed.emit("Дӯст пайваст шуд. Метавонӣ бозиро оғоз кунӣ.")

@rpc("authority","call_remote","reliable",0)
func _welcome(version:String) -> void:
	if role!="guest" or phase!="connecting" or _api.get_remote_sender_id()!=1: return
	if version!=VERSION:
		_end("Версияи бозӣ мувофиқ нест.")
		return
	_compatible=true; phase="lobby"; _until=0
	lobby_ready.emit(false)
	status_changed.emit("Пайваст шудӣ. Интизори оғози мизбон.")

func _peer_disconnected(id:int) -> void:
	if role!="host" or id!=_friend: return
	if phase=="lobby":
		_friend=0; _compatible=false; _until=0
		lobby_ready.emit(false)
		status_changed.emit("Дӯст баромад. Метавонад аз нав пайваст шавад.")
	else:
		_end("Дӯст аз бозӣ баромад. Аз меню дубора пайваст шавед.")

func start_game() -> bool:
	if role!="host" or phase!="lobby" or not _compatible: return false
	_start_remote.rpc_id(_friend)
	_start()
	return true

@rpc("authority","call_remote","reliable",0)
func _start_remote() -> void:
	if role=="guest" and _api.get_remote_sender_id()==1 and phase=="lobby" and _compatible: _start()

func _start() -> void:
	phase="loading"; _until=Time.get_ticks_msec()+LOAD_MS
	game_requested.emit()

func mount_world(world:Node3D,actor:CharacterBody3D) -> void:
	if phase!="loading" or _mounted or not is_instance_valid(world) or not is_instance_valid(actor): return
	if not world.is_ancestor_of(actor) and world.get_world_3d()!=actor.get_world_3d(): return
	_world=world; _actor=actor; _mounted=true
	remote_actor=Node3D.new(); remote_actor.name="FriendAvatar"; remote_actor.visible=false
	_world.add_child(remote_actor)
	var vis:=Avatar.new()
	vis.name="AuthoredFriendHuman"; vis.model_index=GUEST_MODEL if role=="host" else HOST_MODEL
	remote_actor.add_child(vis); remote_visual=vis
	if role=="guest": _mounted_guest.rpc_id(1)
	else: _both_ready()

@rpc("any_peer","call_remote","reliable",0)
func _mounted_guest() -> void:
	if role!="host" or phase!="loading" or _api.get_remote_sender_id()!=_friend: return
	_other_mounted=true; _both_ready()

func _both_ready() -> void:
	if not (_mounted and _other_mounted) or phase!="loading": return
	_activate_remote.rpc_id(_friend)
	_activate()

@rpc("authority","call_remote","reliable",0)
func _activate_remote() -> void:
	if role=="guest" and phase=="loading" and _api.get_remote_sender_id()==1 and _mounted: _activate()

func _activate() -> void:
	phase="playing"; _until=Time.get_ticks_msec()+IDLE_MS; _tx_time=INTERVAL
	peers_ready.emit()

func _process(delta:float) -> void:
	var now:=Time.get_ticks_msec()
	if _until>0 and now>=_until:
		if role=="host" and phase=="lobby" and _friend!=0:
			var id:=_friend
			_peer_disconnected(id)
			_enet.disconnect_peer(id)
		else: _end("Пайваст қатъ шуд. Аз меню дубора кӯшиш кун.")
		return
	if phase!="playing" or not is_instance_valid(_actor) or not is_instance_valid(remote_actor): return
	_tx_time+=delta
	if _tx_time>=INTERVAL:
		_tx_time=0.0
		_send_state()
	if _rx_seq<0: return
	var alpha:=1.0-exp(-clampf(delta,0.0,0.25)*19.0)
	remote_actor.global_position=remote_actor.global_position.lerp(_goal,alpha)
	var motion:=_speed if now-_rx_time<400 else Vector3.ZERO
	remote_visual.call("update_motion",delta,motion,bool(_flags&1),bool(_flags&2),bool(_flags&4),_facing,false)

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
	var flags:=int(sitting or in_car) | (int(water)<<1) | (int(_actor.is_on_floor() or in_car)<<2) | (int(in_car)<<3)
	_tx_seq+=1
	if role=="host": _host_pose.rpc_id(_friend,_tx_seq,p,facing,v,flags)
	else: _guest_pose.rpc_id(1,_tx_seq,p,facing,v,flags)
	if not car.is_empty(): _send_car(car)

@rpc("any_peer","call_remote","unreliable_ordered",1)
func _guest_pose(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int) -> void:
	if role=="host" and _api.get_remote_sender_id()==_friend: _accept_pose(seq,p,yaw,v,flags)

@rpc("authority","call_remote","unreliable_ordered",1)
func _host_pose(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int) -> void:
	if role=="guest" and _api.get_remote_sender_id()==1: _accept_pose(seq,p,yaw,v,flags)

func _accept_pose(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int) -> void:
	if phase!="playing" or not _mounted or not is_instance_valid(_world) or not is_instance_valid(remote_actor): return
	if seq<=_rx_seq or seq<=0 or not p.is_finite() or not v.is_finite() or not is_finite(yaw): return
	if absf(p.x)>20000.0 or absf(p.z)>20000.0 or absf(p.y)>4000.0 or v.length_squared()>22500.0 or flags<0 or flags>15: return
	var now:=Time.get_ticks_msec()
	if _rx_time>=0 and now-_rx_time<20: return
	if _world.has_method("valid_visit_position") and not bool(_world.call("valid_visit_position",p)): return
	if _rx_seq<0:
		remote_actor.global_position=p
		remote_actor.visible=true
	if bool(flags&8)!=bool(_flags&8): remote_visual.call("set_instant_vehicle_pose",bool(flags&8))
	if bool(flags&2)!=bool(_flags&2): remote_visual.call("set_swimming",bool(flags&2))
	_goal=p; _facing=wrapf(yaw,-PI,PI); _speed=v; _flags=flags
	_rx_seq=seq; _rx_time=now; _until=now+IDLE_MS; received_snapshots+=1

## The fleet chooses the owned car solely from its local role: remote data
## carries no car index/path. Parking snapshots are a low-rate heartbeat.
func mount_fleet(fleet:Node) -> void:
	if _mounted and is_instance_valid(fleet) and fleet.has_method("owned_car_state") and fleet.has_method("apply_peer_car_state"):
		_fleet=fleet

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
	if phase!="playing" or not is_instance_valid(_world) or not is_instance_valid(_fleet): return
	if seq<=0 or seq<=_car_rx_seq or not p.is_finite() or not v.is_finite() or not is_finite(yaw) or not is_finite(rpm) or not is_finite(load_value): return
	if flags<0 or flags>3 or rpm<0.0 or rpm>12000.0 or load_value<0.0 or load_value>1.0 or v.length_squared()>15625.0: return
	if absf(p.x)>20000.0 or absf(p.z)>20000.0 or absf(p.y)>4000.0: return
	var now:=Time.get_ticks_msec()
	if _car_rx_ms>=0 and now-_car_rx_ms<20: return
	if _world.has_method("valid_visit_position") and not bool(_world.call("valid_visit_position",p)): return
	_fleet.call("apply_peer_car_state",{"position":p,"yaw":wrapf(yaw,-PI,PI),"velocity":v,"active":bool(flags&1),"engine":bool(flags&2),"rpm":rpm,"load":load_value})
	_car_rx_ms=now; _car_rx_seq=seq; received_car_snapshots+=1
