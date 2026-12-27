extends Node
const RetireVisuals := preload("res://game/yozgand/transit_visual_retire.gd")
## A private district for one host and up to two guests. Only this node has a network API.
## RPCs exchange fixed primitives, not scene paths, objects, or resource names.
signal status_changed(message: String)
signal lobby_ready(can_start: bool)
signal game_requested()
signal peers_ready()
signal peer_presence_changed(present:bool)
signal guest_departure_ready()
signal session_ended(reason: String)
signal code_room_created(code:String,capacity:int)
signal call_state_changed(state:String)
signal call_status_changed(message:String)
signal ping_changed(ms:int)

const CivicWire := preload("res://game/yozgand/district_civic_wire.gd")
var _civic = CivicWire.new()

const Voice = preload("res://game/yozgand/district_lan_voice.gd")
const CALL_OFFER := 1
const CALL_ACCEPT := 2
const CALL_DECLINE := 3
const CALL_END := 4
const CALL_MUTED := 5
const CALL_UNMUTED := 6
const CALL_RING_MS := 24000
const CALL_RETRY_MS := 1100
const ANDROID_MIC := "android.permission.RECORD_AUDIO"

const PeerSteering := preload("res://game/yozgand/district_peer_steering.gd")
const Avatar = preload("res://game/character_visual.gd")
const PhonePose = preload("res://game/phone.gd")
const PhoneModel = preload("res://game/phone_model.gd")
const PORT := 27842
# v11 accepts only bits 0-1 of car flags. Its peers would drop the whole
# vehicle snapshot whenever a new driver enabled the headlights.
const RoomCars=preload("res://game/yozgand/lan_vehicle_catalog.gd")
const VERSION := "orom-panj-yozgand/13"
var resume_room_vehicle_tag:=-1
var _last_room_tag:=-1
# Same v12 RPC names and baseline field count. Probe the existing optional
# user-packet side channel; v12 peers ignore an unknown 5-byte feature tag.
# Only links which reply get the additional seat/rotation arguments.
const SEAT_MAGIC := 0x3154534f # OST1
var _seat_wire_host:=false
var _seat_probe_due:=0
var _seat_probe_count:=0
# Additional opt-in on the existing raw capability channel. Keep VERSION and
# every RPC signature stable; old peers still accept every transform.
var _lamp_wire_host:=false
var _lamp_probe_due:=0
var _lamp_probe_count:=0
var _wheel_wire_host:=false
var _wheel_probe_due:=0
var _wheel_probe_count:=0
var _last_car_flags:=-1
const RTCLink = preload("res://game/yozgand/district_webrtc_room.gd")
const RoomProtocol = preload("res://game/yozgand/district_room_protocol.gd")
const CODE_RESUME_PATH := "user://yozgand-panj-room-ticket.cfg"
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
var local_slot := -1
var _links: Dictionary = {} # Host-only: authenticated transport ID -> logical slot.
var _invites: Dictionary = {} # Host-only: stable logical slot -> private ticket and checkpoint.
var _groups: Dictionary = {} # Public live roster: logical slot -> transport generation.
var _avatars: Dictionary = {}
var _seat_requests: Dictionary = {} # Host-only: one current ride per rider slot.
var _group_epoch := 0
var _next_roster_repair:=0
var _roster_repairs:=0
var _car_seq: Dictionary = {}
var _voice_presence := false
var phase := "idle"
var remote_actor:Node3D
var remote_visual:Node3D
var remote_ear_phone:Node3D
var _remote_ear_mix:=0.0
var _public_handset_reader:Callable
var _public_torch_reader:Callable
const PUBLIC_TORCH:=256
# v13: one 4-bit visual weight sampled from the real stance controller.
const CROUCH_SHIFT:=9
const CROUCH_MASK:=15<<CROUCH_SHIFT

func supports_crouch()->bool:return true
var _torch_host:=false
var _torch_probe_ms:=-1000
var _torch_probe_count:=0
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
var _last_dial := -10000
var _call_app_paused := false
var _call_app_focused := true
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
var _room_peer:MultiplayerPeer
var _rtc_room:Node
var room_mode:=false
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
	_civic.setup(self,_api)
	_api.peer_packet.connect(_seat_capability)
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
	var err := peer.create_server(session_port,2,0)
	if err!=OK: return err
	_bound_address=addr
	local_slot=0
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

func _make_rtc_link()->Node:
	return RTCLink.new()

func host_room()->Error:
	return _begin_code_room("host","")

func join_room(raw:String)->Error:
	var token:=RoomProtocol.canonical_invite(raw)
	return _begin_code_room("guest",token) if not token.is_empty() else ERR_INVALID_PARAMETER

func _begin_code_room(side:String,token:String)->Error:
	if role!="":return ERR_ALREADY_IN_USE
	var link:=_make_rtc_link()
	add_child(link)
	# On fast local WSS the socket remains polled only after these lifecycle
	# fields are set, and no gameplay world mounts until a valid game welcome.
	link.prepared.connect(_room_started)
	link.failed.connect(_end)
	link.pending_peer_failed.connect(_room_peer_failed)
	var err:Error=link.begin(side,token)
	if err!=OK:
		link.queue_free()
		return err
	_rtc_room=link;room_mode=true;role=side;phase="connecting"
	if side=="guest":_guest_endpoint="room:"+token.sha256_text()
	else:local_slot=0
	set_process(true)
	return OK

func _room_started(peer:MultiplayerPeer,invite:String,_slot:int,capacity:int)->void:
	if not room_mode or role.is_empty():return
	_room_peer=peer
	if role=="guest":_until=Time.get_ticks_msec()+28000
	_api.multiplayer_peer=peer
	if role=="host":
		phase="lobby"
		code_room_created.emit(invite,capacity)

func _room_peer_failed(id:int,message:String)->void:
	if not room_mode or role!="host":return
	_peer_disconnected(id)
	status_changed.emit(message+" Ҳуҷраи дигарон боз аст.")

func room_invite_code()->String:
	return str(_rtc_room.code) if room_mode and role=="host" and is_instance_valid(_rtc_room) else ""

func room_capacity()->int:
	return int(_rtc_room.capacity) if room_mode and is_instance_valid(_rtc_room) else 2

func _active_transport()->MultiplayerPeer:
	return _room_peer if room_mode else _enet

func _net_connected()->bool:
	var transport:=_active_transport()
	return is_instance_valid(transport) and transport.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED

func realtime_channel_ready(id:int,channel:int)->bool:
	if not room_mode:return true
	return is_instance_valid(_rtc_room) and _rtc_room.channel_open(id,channel)

func _disconnect_link(id:int)->void:
	if room_mode and is_instance_valid(_rtc_room):
		_rtc_room.discard_peer(id)
	elif is_instance_valid(_enet):_enet.disconnect_peer(id)

func _begin_transport(peer:ENetMultiplayerPeer,side:String,stage:String) -> void:
	role=side; phase=stage; _enet=peer
	_api.multiplayer_peer=peer
	set_process(true)

func leave() -> void:
	_civic.reset()
	if role=="host":
		for id:int in _links:_room_closed.rpc_id(id)
	_drop_peer()
	resume_room_vehicle_tag=-1;_last_room_tag=-1
	_room_ticket="";_reserve_ticket=false;_guest_saved=[];_resume_in=[]
	_links.clear();_invites.clear();_groups.clear();_car_seq.clear();_seat_requests.clear()
	local_slot=-1;_group_epoch=0;_next_roster_repair=0;_roster_repairs=0
	_guest_condition.clear();_resume_condition.clear()
	_guest_endpoint="";_departing=false;_departure_max=0
	_handset_answer_gate=Callable();_public_handset_reader=Callable();_public_torch_reader=Callable()
	role=""; phase="idle"; _bound_address=""
	_mounted=false
	_world=null; _actor=null; _fleet=null
	if _api!=null: _api.multiplayer_peer=null
	if is_instance_valid(_rtc_room):
		_rtc_room.close()
		_rtc_room.queue_free()
	_rtc_room=null;_room_peer=null;room_mode=false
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
	_last_offer=-10000;_last_dial=-10000;_seat_request_ms=-10000
	_friend=0; _compatible=false; _other_mounted=false; _guest_loading=false; _until=0
	_checkpoint_seq=-1;_checkpoint_ms=-1;_condition_rx_at=-1;_condition_tx_due=0
	_rx_time=-1; _rx_seq=-1; _tx_seq=0; _tx_time=0.0; received_snapshots=0
	_seat_wire_host=false;_seat_probe_due=0;_seat_probe_count=0
	_torch_host=false;_torch_probe_ms=-1000;_torch_probe_count=0
	_lamp_wire_host=false;_lamp_probe_due=0;_lamp_probe_count=0;_last_car_flags=-1
	_wheel_wire_host=false;_wheel_probe_count=0;_wheel_probe_due=0
	_car_tx_ms=-1; _car_rx_ms=-1; _car_rx_seq=-1; _last_parked=false; received_car_snapshots=0
	_goal=Vector3.ZERO; _speed=Vector3.ZERO; _facing=0.0; _flags=0
	for row:Dictionary in _avatars.values():
		if is_instance_valid(row.actor):
			RetireVisuals.detach(row.actor);row.actor.queue_free()
	_avatars.clear()
	_voice_presence=false
	remote_actor=null; remote_visual=null; remote_ear_phone=null; _remote_ear_mix=0.0
	if is_instance_valid(_fleet) and _fleet.has_method("clear_peer_car_state"):
		_fleet.clear_peer_car_state()
	if was_live:peer_presence_changed.emit(false)

func _end(reason:String) -> void:
	if role=="": return
	leave()
	session_ended.emit(reason)

func _failed() -> void:
	_end("Ба ҳуҷраи интернетӣ пайваст нашуд. Рамз ва интернетро санҷ." if room_mode else "Ба мизбон пайваст нашуд. Суроға ва шабакаи Wi-Fi-ро санҷ.")

func _server_gone() -> void:
	_end("Пайваст бо мизбон қатъ шуд.")

func _peer_connected(id:int) -> void:
	if role!="host":return
	if _links.size()>=room_capacity() or phase not in ["lobby","loading","playing"]:
		_disconnect_link(id);return
	if room_mode:
		if not is_instance_valid(_rtc_room) or not _rtc_room.has_room_peer(id):return
	else:
		if not is_instance_valid(_enet):return
		var link := _enet.get_peer(id)
		var ip := link.get_remote_address().trim_prefix("::ffff:") if link!=null else ""
		if not _local_ipv4(ip):
			_disconnect_link(id);return
	_links[id]={"slot":-1,"deadline":Time.get_ticks_msec()+CONNECT_MS,"state":"joining","epoch":0,"pose_seq":-1,"pose_ms":-1,"car_seq":-1,"car_ms":-1,"checkpoint_seq":-1,"checkpoint_ms":-1,"condition_ms":-1}

func _connected() -> void:
	if role=="guest":_hello.rpc_id(1,VERSION,_load_ticket())

func guest_count()->int:
	var result:=0
	for row:Dictionary in _links.values():
		if int(row.slot)>0:result+=1
	return result

func _link_for(slot:int)->int:
	for peer:int in _links:
		if _links[peer].slot==slot:return peer
	return 0

func _active_source(id:int)->int:
	if role!="host" or not _links.has(id) or _links[id].state!="live":return -1
	return int(_links[id].slot)

@rpc("any_peer","call_remote","reliable",0)
func _hello(version:String,ticket:String)->void:
	var sender:=_api.get_remote_sender_id()
	if role!="host" or not _links.has(sender) or _links[sender].state!="joining":return
	var member:Dictionary=_links[sender]
	if version!=VERSION:
		# Old clients understand this existing rejection path; do not join a room
		# that can render one owner slot as two different vehicle models.
		_welcome.rpc_id(sender,VERSION,"",-1);member.state="refused";member.deadline=Time.get_ticks_msec()+900;return
	var slot:=-1
	for idx in [1,2]:
		if _invites.has(idx) and Resume.token_ok(ticket) and _invites[idx].ticket==ticket:
			if _link_for(idx)==0:slot=idx
			break
	if slot<0 and not (Resume.token_ok(ticket) and (_invites.get(1,{}).get("ticket")==ticket or _invites.get(2,{}).get("ticket")==ticket)):
		for idx in [1,2]:
			if not _invites.has(idx):
				slot=idx
				var new_ticket:=Crypto.new().generate_random_bytes(32).hex_encode()
				if not Resume.token_ok(new_ticket):
					_disconnect_link(sender);return
				_invites[idx]={"ticket":new_ticket,"checkpoint":[],"condition":PackedByteArray()}
				break
	if slot<0:
		_join_refused.rpc_id(sender);member.state="refused";member.deadline=Time.get_ticks_msec()+900
		return
	_group_epoch+=1
	member.slot=slot;member.epoch=_group_epoch;member.state="lobby";member.deadline=0
	_welcome.rpc_id(sender,VERSION,_invites[slot].ticket,slot)
	if phase=="lobby":
		lobby_ready.emit(true)
		status_changed.emit("Меҳмонон: %d аз %d."%[guest_count(),room_capacity()])
	else:_begin_guest_load(sender)

@rpc("authority","call_remote","reliable",0)
func _welcome(version:String,ticket:String,slot:int) -> void:
	if role!="guest" or phase!="connecting" or _api.get_remote_sender_id()!=1:return
	if version!=VERSION or not Resume.token_ok(ticket) or slot<1 or slot>2:
		_end("Версияи бозӣ мувофиқ нест.");return
	_store_ticket(ticket)
	local_slot=slot;_friend=1;_compatible=true;phase="lobby";_until=0
	lobby_ready.emit(false)
	status_changed.emit("Пайваст шудӣ. Интизори оғози мизбон.")

func _peer_disconnected(id:int) -> void:
	if role!="host" or not _links.has(id):return
	var slot:int=_links[id].slot
	_civic.forget(id)
	_links.erase(id)
	if slot>0:
		_forget_rides(slot)
		if phase=="playing":_publish_roster()
	if phase=="lobby":lobby_ready.emit(guest_count()>0)
	status_changed.emit("Як меҳмон баромад. Ҷойяш барои бозгашт нигоҳ дошта шуд.")

func start_game() -> bool:
	if role!="host" or phase!="lobby":return false
	for id:int in _links.keys():_begin_guest_load(id)
	_start()
	return true

func _begin_guest_load(id:int) -> void:
	var row:Dictionary=_links[id]
	if role!="host" or row.state!="lobby":return
	row.state="loading";row.deadline=Time.get_ticks_msec()+LOAD_MS
	var data:Dictionary=_invites[row.slot]
	_start_remote.rpc_id(id,_safe_resume_for_join(row.slot),data.condition,int(data.get("car_tag",RoomCars.baseline(row.slot))))

@rpc("authority","call_remote","reliable",0)
func _start_remote(receipt:Array,condition:PackedByteArray,tag:=-1) -> void:
	if role=="guest" and _api.get_remote_sender_id()==1 and phase=="lobby" and _compatible:
		resume_room_vehicle_tag=tag if RoomCars.valid(tag) else RoomCars.baseline(local_slot)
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
	if phase!="loading" or _mounted or not is_instance_valid(world) or not is_instance_valid(actor):return
	if not world.is_ancestor_of(actor) and world.get_world_3d()!=actor.get_world_3d():return
	_world=world;_actor=actor;_mounted=true
	_civic.mounted(world,actor)
	if role=="guest":_mounted_guest.rpc_id(1)
	else:
		phase="playing"
		for id:int in _links.keys():
			if _links[id].state=="mounted":_make_live(id)
		_publish_roster()

@rpc("any_peer","call_remote","reliable",0)
func _mounted_guest() -> void:
	var id:=_api.get_remote_sender_id()
	if role!="host" or not _links.has(id) or _links[id].state!="loading":return
	_links[id].state="mounted"
	if _mounted and phase=="playing":
		_make_live(id)
		_publish_roster()

func _make_live(id:int)->void:
	_links[id].state="live"
	_links[id].deadline=Time.get_ticks_msec()+IDLE_MS

func _live_epochs()->Vector3i:
	var epochs:=Vector3i(1,0,0)
	for row:Dictionary in _links.values():
		if row.state=="live":epochs[int(row.slot)]=int(row.epoch)
	return epochs

func _send_live_roster(epochs:Vector3i)->void:
	for id:int in _links:
		if _links[id].state=="live":_room_roster.rpc_id(id,epochs)

func _publish_roster()->void:
	if not _mounted:return
	var epochs:=_live_epochs()
	_set_roster(epochs)
	_send_live_roster(epochs)
	if room_mode:
		# A temporary TCP/WSS send queue or client stall must not leave
		# departed avatars on another endpoint. Three brief repeats are
		# idempotent and do not reload or reset the host's world.
		_roster_repairs=3;_next_roster_repair=Time.get_ticks_msec()+450

@rpc("authority","call_remote","reliable",0)
func _room_roster(epochs:Vector3i)->void:
	if role!="guest" or not _mounted or _api.get_remote_sender_id()!=1 or local_slot<1 or epochs.x!=1 or epochs[local_slot]<=0:return
	var first:=phase=="loading"
	phase="playing";_until=Time.get_ticks_msec()+IDLE_MS
	var current:=Vector3i(int(_groups.get(0,0)),int(_groups.get(1,0)),int(_groups.get(2,0)))
	if first or current!=epochs:_set_roster(epochs)
	if first:peers_ready.emit()

func _set_roster(epochs:Vector3i)->void:
	for slot in [0,1,2]:
		var previous:=int(_groups.get(slot,0))
		if previous>0 and previous!=epochs[slot]:
			_groups.erase(slot);_car_seq.erase(slot)
			if _avatars.has(slot):
				RetireVisuals.detach(_avatars[slot].actor);_avatars[slot].actor.queue_free();_avatars.erase(slot)
			if is_instance_valid(_fleet):_fleet.clear_peer_car_state(slot)
		if epochs[slot]<=0:continue
		_groups[slot]=epochs[slot]
		if slot==local_slot or _avatars.has(slot):continue
		var actor:=Node3D.new();actor.name="FriendSlot%d"%slot;actor.visible=false
		_world.add_child(actor)
		var vis:=Avatar.new();vis.name="AuthoredFriendHuman";vis.model_index=PLAYER_MODEL
		actor.add_child(vis)
		_avatars[slot]={"actor":actor,"visual":vis,"seq":-1,"ms":-1,"goal":Vector3.ZERO,"velocity":Vector3.ZERO,"yaw":0.,"flags":0,"handset":null,"shutter":null,"draw":0.0,"ear":0.0,"aim":0.0,"dt":0.0}
		vis.phone_ear_pose_update=_remote_phone_frame.bind(slot)
	var primary:=0 if role=="guest" else (1 if _avatars.has(1) else 2)
	var old_actor:=remote_actor
	if _avatars.has(primary):
		remote_actor=_avatars[primary].actor;remote_visual=_avatars[primary].visual
		_friend=1 if role=="guest" else _link_for(primary)
	else:
		remote_actor=null;remote_visual=null;_friend=0
	if old_actor!=remote_actor:
		remote_ear_phone=null;_remote_ear_mix=0.;_rx_seq=-1;_rx_time=-1;_goal=Vector3.ZERO;_flags=0
	_peer_live=not _avatars.is_empty();_tx_time=INTERVAL;_car_tx_ms=-1
	var ready:=phone_ready()
	if ready!=_voice_presence or old_actor!=remote_actor:
		_last_offer=-10000;_last_dial=-10000
		_reset_call();_reset_ping();_voice_presence=ready
		peer_presence_changed.emit(ready)
	if role=="host" and _peer_live and old_actor!=remote_actor:peers_ready.emit()

func player_ready(slot:int)->bool:
	return _net_connected() and phase=="playing" and slot!=local_slot and _groups.has(slot)

func room_player_count()->int:return _groups.size()

func _has_host_link()->bool:
	return role=="guest" and _peer_live and phase=="playing" and _net_connected()

func _process(delta:float) -> void:
	var now:=Time.get_ticks_msec()
	if _mounted and phase=="playing": _civic.tick(now)
	if _departure_max>0 and now>=_departure_max:
		_departure_max=0;guest_departure_ready.emit();return
	if role=="host":
		if room_mode and phase=="playing" and _roster_repairs>0 and now>=_next_roster_repair:
			_roster_repairs-=1;_next_roster_repair=now+800
			_send_live_roster(_live_epochs())
		for peer:int in _links.keys():
			var limit:int=_links[peer].deadline
			if limit>0 and limit<=now:
				_peer_disconnected(peer);_disconnect_link(peer)
	elif _until>0 and now>=_until:
		_end("Пайваст қатъ шуд. Аз меню дубора кӯшиш кун.");return
	if not _peer_live or phase!="playing" or not is_instance_valid(_actor):return
	if phone_ready():_tick_phone(now)
	if role=="guest" and not _departing and now>=_condition_tx_due:
		_condition_tx_due=now+4000
		var condition:=_capture_condition()
		if not condition.is_empty():_guest_condition_frame.rpc_id(1,condition)
	_tx_time+=delta
	if _tx_time>=INTERVAL:
		_tx_time=0.0;_send_state()
	var alpha:=1.0-exp(-clampf(delta,0.0,0.25)*19.0)
	for slot:int in _avatars:
		var row:Dictionary=_avatars[slot]
		if row.seq<0:continue
		_present_avatar(slot,row,alpha,delta,now)

func _present_avatar(slot:int,row:Dictionary,alpha:float,delta:float,now:int)->void:
	var in_car:bool=(int(row.flags)&8)!=0
	var code:=int(row.get("seat_code",-1))
	# A legacy peer can still seat a driver or an owner-authorized passenger.
	var anchor:=Transform3D(Basis.IDENTITY,Vector3.INF)
	var car:Node3D=null
	if in_car and is_instance_valid(_fleet) and "cars" in _fleet:
		var owner:=code>>2
		if code>=0:
			anchor=_fleet.friend_passenger_anchor(slot,owner,code&3)
		elif (int(row.flags)&16)!=0:
			owner=local_slot;anchor=_fleet.friend_passenger_anchor(slot)
		else:
			owner=slot;anchor=_fleet.friend_passenger_anchor(slot,owner,0)
		if anchor.origin.is_finite() and owner>=0 and owner<_fleet.cars.size():car=_fleet.cars[owner]
	var body:Node3D=row.actor
	var visual:Node3D=row.visual
	var mounted:=is_instance_valid(car) and anchor.origin.is_finite()
	var attached:bool=row.get("attached",false)
	var grip:=false
	if mounted:
		if body.get_parent()!=car:
			body.reparent(car,false)
			visual.rotation=Vector3.ZERO
			body.transform=car.global_transform.affine_inverse()*anchor
			body.reset_physics_interpolation()
		else:body.transform=car.global_transform.affine_inverse()*anchor
		var seat:int=code&3 if code>=0 else (int(_fleet._friend_passengers.get(slot,{}).get("seat",0)) if (int(row.flags)&16)!=0 else 0)
		if not attached or int(row.get("foot_seat",-1))!=seat or row.get("foot_car")!=car:
			var foot_solver=preload("res://game/yozgand/chassis_seat_constraint.gd")
			visual.set_cabin_feet(car,foot_solver.foot_points(car,seat,_fleet._seat_local(car,seat)),foot_solver.foot_pitch(car,seat),foot_solver.foot_knee_bias(car,seat),foot_solver.torso_bend(car,seat))
			row.foot_seat=seat;row.foot_car=car
		if seat==0:
			var angle:=lerpf(float(row.get("wheel_shown",0.)),float(row.get("wheel_target",0.)),alpha)
			row.wheel_shown=angle
			PeerSteering.wheel(car,angle)
			# A passenger is never rigged to a wheel. A real handheld gesture
			# takes priority, but looking at the BMW dock leaves palms on the rim.
			if ((int(row.flags)>>5)&7)==PhonePose.PUBLIC_POCKET and float(row.draw)<.01:
				PeerSteering.Grip.apply(visual,car,angle)
				grip=true
		row.attached=true
	else:
		if attached:
			visual.clear_cabin_feet();row.erase("foot_seat");row.erase("foot_car")
			body.reparent(_world,false)
			body.global_transform=Transform3D(Basis.IDENTITY,row.goal)
			visual.rotation=Vector3(0.,float(row.yaw)+PI,0.)
			body.reset_physics_interpolation();row.attached=false
		else:body.global_position=body.global_position.lerp(row.goal,alpha)
	if not grip and bool(row.get("wheel_grip",false)):visual.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.)
	row.wheel_grip=grip
	var crouch_target:=float((int(row.flags)&CROUCH_MASK)>>CROUCH_SHIFT)/15. if not mounted and (int(row.flags)&3)==0 else 0.
	var crouch:=lerpf(float(row.get("crouch_weight",0.)),crouch_target,alpha)
	row.crouch_weight=crouch
	visual.set_crouch_walk_pose(crouch if crouch>.008 else 0.)
	var motion:Vector3=row.velocity if now-int(row.ms)<400 and not mounted else Vector3.ZERO
	row.dt=minf(delta,.1)
	# seat_local_visual_frame already contains the authored +Z art correction.
	# Avatar.update_motion adds PI internally, therefore -PI requests local zero.
	visual.call("update_motion",delta,motion,bool(row.flags&1),bool(row.flags&2),bool(row.flags&4),-PI if mounted else float(row.yaw),false)


func set_public_handset_reader(reader:Callable)->void:
	_public_handset_reader=reader

func set_public_torch_reader(reader:Callable)->void:
	_public_torch_reader=reader

func _remote_phone_frame(slot:int)->void:
	# All slots, including non-primary guests. Only a generic prop is replicated.
	if not _avatars.has(slot):return
	var row:Dictionary=_avatars[slot]
	var now:=Time.get_ticks_msec()
	var mode:int=((int(row.flags)>>5)&7) if row.seq>=0 else PhonePose.PUBLIC_POCKET
	if mode==PhonePose.PUBLIC_SHUTTER and now-int(row.ms)>350:mode=PhonePose.PUBLIC_AIM
	if mode==PhonePose.PUBLIC_POCKET and float(row.draw)<=0.:return
	var vis:Node3D=row.visual
	var dt:float=row.dt
	row.draw=move_toward(float(row.draw),1.0 if mode!=PhonePose.PUBLIC_POCKET else 0.0,dt/.46)
	row.ear=move_toward(float(row.ear),1.0 if mode==PhonePose.PUBLIC_EAR else 0.0,dt/.35)
	row.aim=move_toward(float(row.aim),1.0 if mode>=PhonePose.PUBLIC_AIM else 0.0,dt/.20)
	if not is_instance_valid(row.handset):
		var prop:=Node3D.new()
		prop.name="PeerHandset";row.actor.add_child(prop);row.handset=prop
		PhoneModel.build(prop) # no screen texture, viewport, microphone, UI, or owner data
		for mesh:MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
			mesh.layers=1 # remote props can appear in other players' photos
		var cue:=MeshInstance3D.new();cue.name="ShutterGlint"
		var disc:=QuadMesh.new();disc.size=Vector2(.009,.009)
		var material:=StandardMaterial3D.new()
		material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color=Color(1,.94,.78)
		disc.material=material;cue.mesh=disc;cue.rotation.y=PI
		cue.position=Vector3(-.008,.043,-.0049);cue.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(cue);row.shutter=cue
		var torch:=SpotLight3D.new();torch.name="PeerTorch";torch.visible=false
		torch.position=Vector3(-.008,.043,-.007);torch.spot_range=12.;torch.spot_angle=31.
		torch.light_energy=.9;torch.light_color=Color("e3efff");torch.shadow_enabled=false
		prop.add_child(torch);row.torch=torch
	var model:Node3D=row.handset
	var facing:=vis.global_basis.orthonormalized()*Basis(Vector3.UP,-PI) if bool(row.get("attached",false)) else Basis(Vector3.UP,vis.global_rotation.y-PI)
	var ease:=smoothstep(.35,1.,float(row.draw))
	var pocket:=Vector3(.21,.98,-.06);var held:=Vector3(.14,1.40,-.31)
	var seated:=bool(int(row.flags)&1)
	# An in-car avatar is transmitted at the authored seat rig, not foot/world origin.
	if seated:
		var head:Transform3D=vis.phone_head_frame()
		pocket=facing.inverse()*(head.origin-vis.global_position)+Vector3(.19,-.40,-.06)
		held=facing.inverse()*(head.origin-vis.global_position)+Vector3(.115,-.17,-.27)
	held+=Vector3(-.015,.065,-.055)*float(row.aim)
	var chest:=Transform3D(facing*Basis(Vector3.UP,-.27*ease)*Basis(Vector3.RIGHT,lerpf(-.90,-.58+.17*float(row.aim),ease))*Basis(Vector3.FORWARD,lerpf(-.36,.015,ease)),vis.global_position+facing*pocket.lerp(held,ease))
	var world:=chest
	if float(row.ear)>0.:
		var ear:=PhonePose.ear_phone_transform(vis)
		var t:=smoothstep(0.,1.,float(row.ear))*ease
		world=chest.interpolate_with(ear,t)
		world.origin-=ear.basis.z*.077*sin(t*PI)
	model.global_transform=world;model.visible=ease>.006
	row.shutter.visible=mode==PhonePose.PUBLIC_SHUTTER and model.visible
	row.torch.visible=now-int(row.ms)<2500 and (int(row.flags)&PUBLIC_TORCH)!=0 and mode in [PhonePose.PUBLIC_HAND,PhonePose.PUBLIC_AIM,PhonePose.PUBLIC_SHUTTER] and model.visible
	var grip:=world*PhoneModel.player_grip_frame(true)
	vis.set_phone_ear_blend(float(row.ear))
	vis.set_phone_pose(grip*PhoneModel.GRIP_OFFSET,smoothstep(0.,.40,float(row.draw)),grip.basis,true)
	# Backward-compatible inspection of the primary friend's call animation.
	if row.actor==remote_actor:
		remote_ear_phone=model;_remote_ear_mix=float(row.ear)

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
	var handset:=clampi(int(_public_handset_reader.call()),0,PhonePose.PUBLIC_SHUTTER) if _public_handset_reader.is_valid() else 0
	flags|=handset<<5
	if not in_car and not sitting and not water and _actor.has_method("crouch_weight"):
		flags|=clampi(roundi(_actor.crouch_weight()*15.),0,15)<<CROUCH_SHIFT
	if handset in [PhonePose.PUBLIC_HAND,PhonePose.PUBLIC_AIM,PhonePose.PUBLIC_SHUTTER] and _public_torch_reader.is_valid() and bool(_public_torch_reader.call()):flags|=PUBLIC_TORCH
	_tx_seq+=1
	var seat_code:=-1
	if in_car and is_instance_valid(_fleet) and "seat_index" in _fleet and int(_fleet.seat_index) in [0,1,2,3]:
		var owner:=int(_fleet.passenger_owner_slot()) if passenger else local_slot
		if owner>=0 and owner<=2:seat_code=owner*4+int(_fleet.seat_index)
	if role=="host":_relay_pose(0,_tx_seq,p,facing,v,flags,seat_code)
	else:
		if not _torch_host:
			flags &= ~PUBLIC_TORCH
			var now:=Time.get_ticks_msec()
			if _torch_probe_count<8 and now-_torch_probe_ms>=1000:
				_torch_probe_count+=1;_torch_probe_ms=now;_seat_wire_packet(1,5)
		if _seat_wire_host:_guest_pose.rpc_id(1,_tx_seq,p,facing,v,flags,seat_code)
		else:
			_guest_pose.rpc_id(1,_tx_seq,p,facing,v,flags)
			if _seat_probe_count<8 and Time.get_ticks_msec()>=_seat_probe_due:
				_seat_probe_count+=1;_seat_probe_due=Time.get_ticks_msec()+1000
				_seat_wire_packet(1,1)
		if not _departing:_guest_checkpoint.rpc_id(1,_tx_seq,Resume.capture(_actor,_fleet),int(car.get("order_tag",RoomCars.baseline(local_slot))))
	if not car.is_empty(): _send_car(car)

@rpc("any_peer","call_remote","unreliable_ordered",1)
func _guest_pose(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,seat_code:int=-1)->void:
	var id:=_api.get_remote_sender_id()
	var slot:=_active_source(id)
	if slot<1 or not _pose_valid(p,yaw,v,flags,bool(_links[id].get("torch_wire",false))):return
	var link:Dictionary=_links[id]
	var now:=Time.get_ticks_msec()
	if seq<=int(link.pose_seq) or seq<=0 or (link.pose_ms>=0 and now-link.pose_ms<20):return
	link.pose_seq=seq;link.pose_ms=now;link.deadline=now+IDLE_MS
	if (flags&8)==0:seat_code=-1
	elif (flags&16)!=0:
		var held:Dictionary=_seat_requests.get(slot,{})
		if bool(held.get("accepted",false)):
			seat_code=int(held.owner)*4+int(held.seat)
		else:flags &= ~25;seat_code=-1
	elif seat_code<0 or seat_code>11 or (seat_code>>2)!=slot:
		seat_code=slot*4
	_accept_pose_slot(slot,seq,p,yaw,v,flags,seat_code)
	_relay_pose(slot,seq,p,yaw,v,flags,seat_code)

func _relay_pose(slot:int,seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,seat_code:int=-1)->void:
	for id:int in _links:
		var row:Dictionary=_links[id]
		if row.state!="live" or row.slot==slot:continue
		var wire_flags:=flags if bool(row.get("torch_wire",false)) else flags & ~PUBLIC_TORCH
		if row.get("seat_wire",false):_host_pose.rpc_id(id,slot,int(_groups[slot]),seq,p,yaw,v,wire_flags,seat_code)
		else:_host_pose.rpc_id(id,slot,int(_groups[slot]),seq,p,yaw,v,wire_flags)

@rpc("authority","call_remote","unreliable_ordered",1)
func _host_pose(slot:int,epoch:int,seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,seat_code:int=-1)->void:
	if role!="guest" or int(_groups.get(slot,0))!=epoch or not _pose_valid(p,yaw,v,flags,_torch_host) or seat_code < -1 or seat_code>11:return
	_until=Time.get_ticks_msec()+IDLE_MS
	_accept_pose_slot(slot,seq,p,yaw,v,flags,seat_code)

func _pose_valid(p:Vector3,yaw:float,v:Vector3,flags:int,torch_wire:=false)->bool:
	if (flags&CROUCH_MASK)!=0:
		if (flags&27)!=0:return false # seated/swimming/driver/passenger
		flags &= ~CROUCH_MASK
	if (flags&PUBLIC_TORCH)!=0:
		if not torch_wire or ((flags>>5)&7) not in [PhonePose.PUBLIC_HAND,PhonePose.PUBLIC_AIM,PhonePose.PUBLIC_SHUTTER]:return false
		flags &= ~PUBLIC_TORCH
	if not p.is_finite() or not v.is_finite() or not is_finite(yaw) or not is_instance_valid(_world):return false
	if absf(p.x)>20000.0 or absf(p.z)>20000.0 or absf(p.y)>4000.0 or v.length_squared()>22500.0 or flags<0 or (flags>>5)>PhonePose.PUBLIC_SHUTTER or ((flags&16)!=0 and (flags&8)==0):return false
	return not _world.has_method("valid_visit_position") or _world.valid_visit_position(p)

func _accept_pose_slot(slot:int,seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,seat_code:int=-1)->void:
	if not _avatars.has(slot):return
	var row:Dictionary=_avatars[slot]
	if seq<=int(row.seq) or seq<=0:return
	if row.seq<0:
		row.actor.global_position=p;row.actor.visible=true
	if (flags&24)!=(int(row.flags)&24) or seat_code!=int(row.get("seat_code",-1)):
		row.visual.set_instant_vehicle_pose(bool(flags&8),bool(flags&16) or (seat_code>=0 and (seat_code&3)!=0))
	row.seat_code=seat_code if (flags&8)!=0 else -1
	if (flags&2)!=(int(row.flags)&2):row.visual.set_swimming(bool(flags&2))
	row.goal=p;row.yaw=wrapf(yaw,-PI,PI);row.velocity=v;row.flags=flags;row.seq=seq;row.ms=Time.get_ticks_msec()
	if row.actor==remote_actor:
		_goal=p;_facing=row.yaw;_speed=v;_flags=flags;_rx_seq=seq;_rx_time=row.ms
	received_snapshots+=1

func mount_fleet(fleet:Node) -> void:
	if _mounted and is_instance_valid(fleet) and fleet.has_method("owned_car_state"):
		_fleet=fleet;_fleet.bind_lan(self)

# Host routes authenticated peers by stable logical slot. Vehicle owner
# verifies the actual exterior handle, speed and its seat availability.
func request_passenger(ticket:int,seat:int,owner_slot:int=-1)->bool:
	if owner_slot<0:owner_slot=0 if role=="guest" else (1 if player_ready(1) else 2)
	if not player_ready(owner_slot) or seat<1 or seat>3 or ticket<=0 or not is_instance_valid(_actor):return false
	var foot:=_actor.global_position
	if role=="host":_reserve_ride.call_deferred(local_slot,owner_slot,ticket,seat,foot)
	else:_ride_request.rpc_id(1,owner_slot,ticket,seat,foot)
	return true

func release_passenger(ticket:int,owner_slot:int=-1)->void:
	if owner_slot<0:owner_slot=0 if role=="guest" else (1 if player_ready(1) else 2)
	if ticket<=0:return
	if role=="host":_release_ride(0,owner_slot,ticket)
	elif _has_host_link():_ride_release.rpc_id(1,owner_slot,ticket)

@rpc("any_peer","call_remote","reliable",0)
func _ride_request(owner:int,ticket:int,seat:int,foot:Vector3)->void:
	var rider:=_active_source(_api.get_remote_sender_id())
	if rider<1 or not _avatars.has(rider):return
	var row:Dictionary=_avatars[rider]
	var now:=Time.get_ticks_msec()
	if now-int(row.get("last_ride",-10000))<220:return
	row.last_ride=now
	if row.ms<0 or now-int(row.ms)>=850 or (int(row.flags)&8)!=0 or not foot.is_finite() or foot.distance_squared_to(row.goal)>=1.25:
		_return_ride(rider,owner,ticket,seat,false);return
	_reserve_ride(rider,owner,ticket,seat,foot)

func _reserve_ride(rider:int,owner:int,ticket:int,seat:int,foot:Vector3)->void:
	if rider==owner or not _groups.has(rider) or not _groups.has(owner) or ticket<=0 or ticket>=0x40000000 or seat<1 or seat>3 or not foot.is_finite():return
	if _seat_requests.has(rider) or not _world.valid_visit_position(foot):
		_return_ride(rider,owner,ticket,seat,false);return
	_seat_requests[rider]={"owner":owner,"ticket":ticket,"seat":seat,"accepted":false}
	if owner==0:
		var accepted:bool=is_instance_valid(_fleet) and _fleet.authorize_friend_passenger(ticket,seat,foot,rider)
		_finish_ride(rider,owner,ticket,seat,accepted)
	else:_ride_owner_offer.rpc_id(_link_for(owner),rider,ticket,seat,foot)

@rpc("authority","call_remote","reliable",0)
func _ride_owner_offer(rider:int,ticket:int,seat:int,foot:Vector3)->void:
	if not _has_host_link() or not player_ready(rider):return
	var accepted:bool=is_instance_valid(_fleet) and _fleet.authorize_friend_passenger(ticket,seat,foot,rider)
	_ride_owner_reply.rpc_id(1,rider,ticket,seat,accepted)

@rpc("any_peer","call_remote","reliable",0)
func _ride_owner_reply(rider:int,ticket:int,seat:int,accepted:bool)->void:
	var owner:=_active_source(_api.get_remote_sender_id())
	if owner>0:_finish_ride(rider,owner,ticket,seat,accepted)

func _finish_ride(rider:int,owner:int,ticket:int,seat:int,accepted:bool)->void:
	var row:Dictionary=_seat_requests.get(rider,{})
	if row.get("owner")!=owner or row.get("ticket")!=ticket or row.get("seat")!=seat:return
	if accepted:row.accepted=true
	else:_seat_requests.erase(rider)
	_return_ride(rider,owner,ticket,seat,accepted)

func _return_ride(rider:int,owner:int,ticket:int,seat:int,accepted:bool)->void:
	if rider==0:
		if is_instance_valid(_fleet):_fleet.accept_passenger_result(ticket,seat,accepted,owner)
	else:
		var id:=_link_for(rider)
		if id>0:_ride_result.rpc_id(id,owner,ticket,seat,accepted)

@rpc("authority","call_remote","reliable",0)
func _ride_result(owner:int,ticket:int,seat:int,accepted:bool)->void:
	if _has_host_link() and is_instance_valid(_fleet):_fleet.accept_passenger_result(ticket,seat,accepted,owner)

@rpc("any_peer","call_remote","reliable",0)
func _ride_release(owner:int,ticket:int)->void:
	var rider:=_active_source(_api.get_remote_sender_id())
	if rider>0:_release_ride(rider,owner,ticket)

func _release_ride(rider:int,owner:int,ticket:int)->void:
	var row:Dictionary=_seat_requests.get(rider,{})
	if row.get("owner")!=owner or row.get("ticket")!=ticket:return
	_seat_requests.erase(rider)
	if owner==0:
		if is_instance_valid(_fleet):_fleet.release_friend_passenger(ticket,rider)
	else:
		var target:=_link_for(owner)
		if target>0:_ride_owner_release.rpc_id(target,rider,ticket)

@rpc("authority","call_remote","reliable",0)
func _ride_owner_release(rider:int,ticket:int)->void:
	if _has_host_link() and is_instance_valid(_fleet):_fleet.release_friend_passenger(ticket,rider)

func _forget_rides(slot:int)->void:
	for rider:int in _seat_requests.keys():
		var row:Dictionary=_seat_requests[rider]
		if rider==slot or row.owner==slot:_release_ride(rider,row.owner,row.ticket)

# Flag layout: legacy active/engine/lamp bits stay 0..2. Modern peers opt in
# to parked lights, distinct high beam and service stop lamps in bits 2..4.
static func car_flags(car:Dictionary)->int:
	var active:=bool(car.get("active",false))
	var beam:=clampi(int(car.get("beam_mode",1 if bool(car.get("headlights",false)) else 0)),0,2)
	return int(active) | (int(bool(car.get("engine",false)))<<1) | (int(beam>0)<<2) | (int(beam==2)<<3) | (int(active and bool(car.get("braking",false)))<<4)

static func legacy_car_flags(flags:int)->int:
	return flags&7 if (flags&1)!=0 else flags&3

static func valid_car_flags(flags:int,modern:bool)->bool:
	if not modern:return flags>=0 and flags<=7 and ((flags&4)==0 or (flags&1)!=0)
	return flags>=0 and flags<=31 and ((flags&8)==0 or (flags&4)!=0) and ((flags&16)==0 or (flags&1)!=0)

func _send_car(car:Dictionary) -> void:
	if not (car.get("position") is Vector3 and car.get("velocity") is Vector3):return
	var p:Vector3=car.position
	var v:Vector3=car.velocity
	var yaw:=float(car.get("yaw",0.))
	var rpm:=float(car.get("rpm",0.))
	var load_value:=float(car.get("load",0.))
	if not p.is_finite() or not v.is_finite() or not is_finite(yaw) or not is_finite(rpm) or not is_finite(load_value):return
	var tag:=int(car.get("order_tag",RoomCars.baseline(local_slot)))
	if not RoomCars.valid(tag):return
	var flags:=car_flags(car)
	var parked:bool=(flags&3)==0 and v.length_squared()<0.01
	var now:=Time.get_ticks_msec()
	if role=="guest" and not _lamp_wire_host and _lamp_probe_count<8 and now>=_lamp_probe_due:
		_lamp_probe_count+=1;_lamp_probe_due=now+1000
		_seat_wire_packet(1,3)
	if role=="guest" and not _wheel_wire_host and _wheel_probe_count<8 and now>=_wheel_probe_due:
		_wheel_probe_count+=1;_wheel_probe_due=now+1000
		_seat_wire_packet(1,9)
	# Illuminated but stationary cars retain the one-Hz parked cadence.
	# Send changes to light switch, brakes or ignition immediately.
	if parked and _last_parked and tag==_last_room_tag and _last_car_flags==flags and _car_tx_ms>=0 and now-_car_tx_ms<1000:return
	_last_room_tag=tag;_last_parked=parked;_last_car_flags=flags;_car_tx_ms=now
	yaw=wrapf(yaw,-PI,PI);rpm=clampf(rpm,0.0,12000.0);load_value=clampf(load_value,0.0,1.0)
	var q:Quaternion=car.get("orientation",Quaternion(Vector3.UP,yaw))
	if not _orientation_valid(q):return
	if (flags&1)!=0 and is_instance_valid(_fleet) and is_instance_valid(_fleet.current):
		flags=PeerSteering.pack_angle(flags,_fleet.current.get_steering_center_rad())
	if role=="host":_relay_car(0,_tx_seq,p,yaw,v,flags,rpm,load_value,q,tag)
	else:
		var wire_flags:=PeerSteering.wire_flags(flags,_lamp_wire_host,_wheel_wire_host)
		if _seat_wire_host:_guest_car.rpc_id(1,_tx_seq,p,yaw,v,wire_flags,rpm,load_value,q,tag)
		else:_guest_car.rpc_id(1,_tx_seq,p,yaw,v,wire_flags,rpm,load_value,null,tag)

func _relay_car(slot:int,seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,rpm:float,load_value:float,q:Variant=null,tag:=-1)->void:
	for id:int in _links:
		var row:Dictionary=_links[id]
		if row.state!="live" or row.slot==slot:continue
		var wire_flags:=PeerSteering.wire_flags(flags,bool(row.get("lamp_wire",false)),bool(row.get("wheel_wire",false)))
		if row.get("seat_wire",false) and q!=null:_host_car.rpc_id(id,slot,int(_groups[slot]),seq,p,yaw,v,wire_flags,rpm,load_value,q,tag)
		else:_host_car.rpc_id(id,slot,int(_groups[slot]),seq,p,yaw,v,wire_flags,rpm,load_value,null,tag)

@rpc("authority","call_remote","unreliable_ordered",2)
func _host_car(slot:int,epoch:int,seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,rpm:float,load_value:float,q:Variant=null,tag:=-1)->void:
	if role!="guest" or int(_groups.get(slot,0))!=epoch or slot<0 or slot>2:return
	if tag==-1:tag=RoomCars.baseline(slot)
	if not RoomCars.valid(tag):return
	if _car_valid(p,yaw,v,flags,rpm,load_value,_lamp_wire_host,_wheel_wire_host) and _orientation_valid(q):
		_accept_car_slot(slot,seq,p,yaw,v,flags,rpm,load_value,q,tag)

@rpc("any_peer","call_remote","unreliable_ordered",2)
func _guest_car(seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,rpm:float,load_value:float,q:Variant=null,tag:=-1)->void:
	var id:=_api.get_remote_sender_id()
	var slot:=_active_source(id)
	if slot<1:return
	var link:Dictionary=_links[id]
	var now:=Time.get_ticks_msec()
	if not _car_valid(p,yaw,v,flags,rpm,load_value,bool(link.get("lamp_wire",false)),bool(link.get("wheel_wire",false))) or not _orientation_valid(q):return
	if seq<=int(link.car_seq) or seq<=0 or (link.car_ms>=0 and now-link.car_ms<20):return
	if tag==-1:tag=RoomCars.baseline(slot)
	if not RoomCars.valid(tag):return
	var old_tag:=int(_invites[slot].get("car_tag",RoomCars.baseline(slot)))
	if tag!=old_tag:
		if now-int(link.get("last_order_ms",-5000))<4000:return
		for ride:Dictionary in _seat_requests.values():
			if int(ride.owner)==slot:return
		link.last_order_ms=now
		# Never pair a prior model's condition/receipt with the new chassis.
		_invites[slot].checkpoint=[];_invites[slot].condition=PackedByteArray()
		_invites[slot].car_tag=tag
	link.car_seq=seq;link.car_ms=now
	_accept_car_slot(slot,seq,p,yaw,v,flags,rpm,load_value,q,tag)
	_relay_car(slot,seq,p,yaw,v,flags,rpm,load_value,q,tag)

func _seat_wire_packet(id:int,kind:int)->void:
	var data:=PackedByteArray();data.resize(5)
	data.encode_u32(0,SEAT_MAGIC);data[4]=kind
	_api.send_bytes(data,id,MultiplayerPeer.TRANSFER_MODE_RELIABLE,0)

func _seat_capability(id:int,data:PackedByteArray)->void:
	if data.size()!=5 or data.decode_u32(0)!=SEAT_MAGIC:return
	if role=="host" and data[4]==1 and _active_source(id)>0:
		var row:Dictionary=_links[id]
		var now:=Time.get_ticks_msec()
		if now-int(row.get("seat_offer_at",-1000))<500:return
		row.seat_wire=true;row.seat_offer_at=now
		_seat_wire_packet(id,2)
	elif role=="guest" and id==1 and data[4]==2 and _seat_probe_count>0 and _has_host_link():
		_seat_wire_host=true
	elif role=="host" and data[4]==3 and _active_source(id)>0:
		var row:Dictionary=_links[id]
		var now:=Time.get_ticks_msec()
		if now-int(row.get("lamp_offer_at",-1000))<500:return
		row.lamp_wire=true;row.lamp_offer_at=now
		_seat_wire_packet(id,4)
	elif role=="guest" and id==1 and data[4]==4 and _lamp_probe_count>0 and _has_host_link():
		_lamp_wire_host=true
		_car_tx_ms=-1

	elif role=="host" and data[4]==5 and _active_source(id)>0:
		var row:Dictionary=_links[id]
		var now:=Time.get_ticks_msec()
		if now-int(row.get("torch_offer_at",-1000))<500:return
		row.torch_wire=true;row.torch_offer_at=now;_seat_wire_packet(id,6)
	elif role=="guest" and id==1 and data[4]==6 and _torch_probe_count>0 and _has_host_link():
		_torch_host=true
	elif role=="host" and data[4]==9 and _active_source(id)>0:
		var row:Dictionary=_links[id]
		var now:=Time.get_ticks_msec()
		if now-int(row.get("wheel_offer_at",-1000))<500:return
		row.wheel_wire=true;row.wheel_offer_at=now;_seat_wire_packet(id,10)
	elif role=="guest" and id==1 and data[4]==10 and _wheel_probe_count>0 and _has_host_link():
		_wheel_wire_host=true

func _orientation_valid(q:Variant)->bool:
	return q==null or (q is Quaternion and q.is_finite() and absf(q.length_squared()-1.)<=.015)

func _car_valid(p:Vector3,yaw:float,v:Vector3,flags:int,rpm:float,load_value:float,modern:=false,wheel:=false)->bool:
	if not is_instance_valid(_world) or not p.is_finite() or not v.is_finite() or not is_finite(yaw) or not is_finite(rpm) or not is_finite(load_value):return false
	if not PeerSteering.valid(flags,modern and wheel) or not valid_car_flags(flags&PeerSteering.BASE,modern) or rpm<0.0 or rpm>12000.0 or load_value<0.0 or load_value>1.0 or v.length_squared()>15625.0:return false
	if absf(p.x)>20000.0 or absf(p.z)>20000.0 or absf(p.y)>4000.0:return false
	return not _world.has_method("valid_visit_position") or _world.valid_visit_position(p)

func _accept_car_slot(slot:int,seq:int,p:Vector3,yaw:float,v:Vector3,flags:int,rpm:float,load_value:float,q:Variant=null,tag:=-1)->void:
	if slot==local_slot or seq<=int(_car_seq.get(slot,-1)) or not is_instance_valid(_fleet):return
	var state:={"order_tag":RoomCars.baseline(slot) if tag==-1 else tag,"position":p,"yaw":wrapf(yaw,-PI,PI),"velocity":v,"active":bool(flags&1),"engine":bool(flags&2),"headlights":bool(flags&4),"beam_mode":2 if bool(flags&8) else 1 if bool(flags&4) else 0,"braking":bool(flags&16),"rpm":rpm,"load":load_value}
	if q!=null:state.orientation=q.normalized()
	if _avatars.has(slot):_avatars[slot].wheel_target=PeerSteering.decode_angle(flags)
	_fleet.apply_peer_car_state(state,slot)
	_car_seq[slot]=seq;received_car_snapshots+=1

# Phone calls use the existing one-friend connection. The phone never dials a
# real number, address, chat room or public service.
func phone_ready() -> bool:
	return _groups.size()==2 and _peer_live and phase=="playing" and _friend>0 and _net_connected()

func phone_ping_ms() -> int:
	return _ping if phone_ready() else -1

func _call_foreground()->bool:
	return not _call_app_paused and _call_app_focused

func dial() -> bool:
	if not phone_ready() or call_state!="idle" or not _call_foreground():return false
	var now:=Time.get_ticks_msec()
	if now-_last_dial<CALL_RETRY_MS:
		call_status_changed.emit("Як лаҳза интизор шав ва дубора занг зан.")
		return false
	_last_dial=now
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
	if accept and (not _call_foreground() or not _handset_answer_gate.is_valid() or not bool(_handset_answer_gate.call())):return false
	_call_wire.rpc_id(_friend,_call_id,CALL_ACCEPT if accept else CALL_DECLINE)
	if accept:_begin_call()
	else:_reset_call()
	return true

func call_hangup() -> void:
	if phone_ready() and _call_id>0 and call_state!="idle":
		_call_wire.rpc_id(_friend,_call_id,CALL_END)
	_reset_call()

func call_set_muted(muted:bool) -> void:
	if call_state!="active" or muted==call_muted or (not muted and not _call_foreground()):return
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
		if not _call_foreground() or now-_last_offer<CALL_RETRY_MS:
			# Reliable offer delivery does not guarantee that the peer can ring.
			# End this distinct attempt immediately rather than ringing only locally.
			if call_state=="idle":_call_wire.rpc_id(_friend,id,CALL_END)
			return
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
	if call_state!="active" or call_muted or not _call_foreground() or not phone_ready():return
	if OS.get_name()=="Android" and ANDROID_MIC not in OS.get_granted_permissions():
		_deny_mic()
		return
	_mic_ready()

func _mic_ready() -> void:
	if call_state!="active" or call_muted or not _call_foreground() or not phone_ready():return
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
	match what:
		NOTIFICATION_APPLICATION_PAUSED:_call_app_paused=true
		NOTIFICATION_APPLICATION_RESUMED:_call_app_paused=false
		NOTIFICATION_APPLICATION_FOCUS_OUT:_call_app_focused=false
		NOTIFICATION_APPLICATION_FOCUS_IN:_call_app_focused=true
		_:return
	if not _call_foreground():
		if call_state=="active":call_set_muted(true)
		elif call_state in ["incoming","outgoing"]:call_hangup()

func _send_voice(data:PackedByteArray) -> void:
	if call_state!="active" or call_muted or not phone_ready() or data.size()!=Voice.BYTES or not realtime_channel_ready(_friend,3):return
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
	if _guest_endpoint.is_empty() or cfg.load(CODE_RESUME_PATH if room_mode else RESUME_PATH)!=OK:return ""
	var id:=str(cfg.get_value("room","ticket",""))
	return id if str(cfg.get_value("room","endpoint",""))==_guest_endpoint and Resume.token_ok(id) else ""

func _store_ticket(ticket:String)->void:
	if _guest_endpoint.is_empty() or not Resume.token_ok(ticket):return
	var cfg:=ConfigFile.new()
	cfg.set_value("room","endpoint",_guest_endpoint)
	cfg.set_value("room","ticket",ticket)
	cfg.save(CODE_RESUME_PATH if room_mode else RESUME_PATH)

@rpc("authority","call_remote","reliable",0)
func _join_refused()->void:
	if role=="guest" and phase=="connecting" and _api.get_remote_sender_id()==1:
		_end("Ҷойи меҳмон барои бозигари пешина нигоҳ дошта шудааст.")

@rpc("authority","call_remote","reliable",0)
func _room_closed()->void:
	if role!="guest" or _api.get_remote_sender_id()!=1:return
	if not _load_ticket().is_empty():DirAccess.remove_absolute(CODE_RESUME_PATH if room_mode else RESUME_PATH)
	_end("Мизбон ҳуҷраро баст.")

@rpc("any_peer","call_remote","unreliable_ordered",6)
func _guest_checkpoint(seq:int,receipt:Array,tag:=-1)->void:
	var id:=_api.get_remote_sender_id()
	if _active_source(id)>0:_accept_guest_checkpoint(id,seq,receipt,false,tag)

@rpc("any_peer","call_remote","reliable",0)
func _guest_final_checkpoint(seq:int,receipt:Array,condition:PackedByteArray,tag:=-1)->void:
	var id:=_api.get_remote_sender_id()
	if _active_source(id)<1:return
	_accept_guest_checkpoint(id,seq,receipt,true,tag)
	_accept_guest_condition(id,condition,true)
	_guest_final_ack.rpc_id(id,seq)

func _accept_guest_checkpoint(id:int,seq:int,receipt:Array,final:bool,tag:=-1)->void:
	var row:Dictionary=_links[id]
	# Checkpoints travel on a different channel. A delayed pre-order receipt
	# must not restore a new model at the previous model's seat/pose.
	if tag==-1:tag=RoomCars.baseline(row.slot)
	if tag!=int(_invites[row.slot].get("car_tag",RoomCars.baseline(row.slot))):return
	if seq<=int(row.checkpoint_seq) or seq<=0:return
	var now:=Time.get_ticks_msec()
	if not final and row.checkpoint_ms>=0 and now-row.checkpoint_ms<40:return
	var checked:=Resume.read(_world,receipt)
	if checked.is_empty():return
	row.checkpoint_seq=seq;row.checkpoint_ms=now
	_invites[row.slot].checkpoint=checked

func finish_guest_departure()->bool:
	if not _has_host_link() or not is_instance_valid(_actor) or _departing:return false
	_departing=true;_departure_max=Time.get_ticks_msec()+FINAL_ACK_MS
	_tx_seq+=1
	var car:Dictionary=_fleet.owned_car_state() if is_instance_valid(_fleet) and _fleet.has_method("owned_car_state") else {}
	_guest_final_checkpoint.rpc_id(1,_tx_seq,Resume.capture(_actor,_fleet),_capture_condition(),int(car.get("order_tag",RoomCars.baseline(local_slot))))
	return true

@rpc("authority","call_remote","reliable",0)
func _guest_final_ack(_seq:int)->void:
	if role!="guest" or not _departing or _departure_max<=0 or _api.get_remote_sender_id()!=1:return
	_departure_max=0;guest_departure_ready.emit()

func _safe_resume_for_join(slot:int)->Array:
	var saved:Array=_invites[slot].checkpoint
	if saved.is_empty() or not is_instance_valid(_actor) or not is_instance_valid(_world):return []
	var receipt:=Resume.read(_world,saved)
	if receipt.is_empty():return []
	var p:Vector3=receipt[0]
	var occupants:Array[Vector3]=[_actor.global_position]
	for other:int in _avatars:
		if other!=slot and _avatars[other].seq>=0:occupants.append(_avatars[other].goal)
	for location:Vector3 in occupants:
		if p.distance_squared_to(location)<1.0:return []
	if receipt[6]!=null:
		var t:Transform3D=receipt[6]
		for location:Vector3 in occupants:
			if t.origin.distance_squared_to(location)<6.25:
				receipt[5]=-1;receipt[6]=null;receipt[7]=Vector3.ZERO;receipt[8]=Vector3.ZERO;break
		if receipt[6]!=null and is_instance_valid(_fleet):
			for car:RigidBody3D in _fleet.cars:
				if int(car.get_meta("initial_slot",-1))!=slot and t.origin.distance_squared_to(car.global_position)<9.61:
					receipt[5]=-1;receipt[6]=null;receipt[7]=Vector3.ZERO;receipt[8]=Vector3.ZERO;break
	return receipt

func _capture_condition()->PackedByteArray:
	if not is_instance_valid(_fleet) or not _fleet.has_method("checkpoint_guest_condition"):return PackedByteArray()
	var data:PackedByteArray=_fleet.checkpoint_guest_condition()
	return data if data.size()<=1200 else PackedByteArray()

@rpc("any_peer","call_remote","unreliable_ordered",7)
func _guest_condition_frame(condition:PackedByteArray)->void:
	var id:=_api.get_remote_sender_id()
	if _active_source(id)>0:_accept_guest_condition(id,condition,false)

func _accept_guest_condition(id:int,data:PackedByteArray,final:bool)->void:
	if data.is_empty() or data.size()>1200 or not is_instance_valid(_fleet):return
	var row:Dictionary=_links[id]
	var now:=Time.get_ticks_msec()
	if not final and row.condition_ms>=0 and now-row.condition_ms<2200:return
	row.condition_ms=now
	if _fleet.valid_guest_condition(data,row.slot):_invites[row.slot].condition=data

# Absolute game minutes. One real second = one game minute. -1 means a
# legacy/missing peer cannot participate in the shared civilian presentation.
func civilian_clock_seconds() -> float:
	return _civic.minutes()
