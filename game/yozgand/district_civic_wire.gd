extends RefCounted
## Optional stock SceneMultiplayer user-packet side channel. Existing LAN/12
## RPC lists, tickets, checkpoints, car input, relay config and voice unchanged.
## Old clients ignore these small packets; mixed rooms hide shared civilians.
const Services := preload("res://game/yozgand/district_room_services.gd")
const ASK := 3
const REPLY := 4
const Life := preload("res://game/yozgand/district_room_civilians.gd")
const Day := preload("res://game/yozgand/market_day.gd")
const MAGIC := 0x3143564f # OVC1; no object or Variant deserialization.
const POLL := 1
const TIME := 2
const HELLO_MS := 1300
const STABLE_MS := 4000
const STALE_MS := 14000
var lan: Node
var api: SceneMultiplayer
var view: Node3D
var epoch_ms := -1
var due := -1
var nonce := 0
var tx := -1
var rx := -1
var offset := 0.
var enabled := false
var peers := {}
var services:=Services.new()
var road_wire:=preload("res://game/yozgand/district_room_road_wire.gd").new()
var _features:={}
var _guest_caps:=0
var _local_caps:=0
var _attempts:=0
var _say_by_slot:={}
var _say_by_role:={}
var _utterance:=0
var _last_utterance:=-1
var received := 0
var sent := 0

func setup(session: Node, bus: SceneMultiplayer) -> void:
	lan=session; api=bus
	api.peer_packet.connect(_packet)

func mounted(world: Node3D, actor: CharacterBody3D) -> void:
	epoch_ms=Time.get_ticks_msec()
	view=Life.new(); view.name="RoomCivicLife"
	world.add_child(view)
	view.mount(world,actor,self)
	services.mount(self,world)
	_local_caps=8 # shared conversation gesture
	if ResourceLoader.exists(road_wire.PATH,"Script"):_local_caps|=road_wire.CAP
	if services.weather_available:_local_caps|=32
	if services._available_school:_local_caps|=1
	if services._available_fleet:_local_caps|=2
	if is_instance_valid(services.light) and services.light.has_method("release_room_clock"):_local_caps|=16
	if ResourceLoader.exists("res://game/people/voices/work_0.res"):_local_caps|=4

func reset() -> void:
	road_wire.clear()
	services.reset();_features.clear();_local_caps=0;_guest_caps=0;_attempts=0;_say_by_slot.clear();_say_by_role.clear();_utterance=0;_last_utterance=-1
	if is_instance_valid(view):
		view._clear_people();view.hide();view.queue_free()
	view=null; epoch_ms=-1; due=-1; nonce=0; tx=-1; rx=-1; offset=0.; enabled=false
	peers.clear(); received=0; sent=0

func forget(id: int) -> void:
	peers.erase(id);_features.erase(id);services.forget(id);road_wire.had.erase(id)

func _ready_room(now: int) -> bool:
	if lan.role!="host" or not lan._mounted or lan.phase!="playing": return false
	for id: int in lan._links:
		var row: Dictionary=lan._links[id]
		if row.state!="live": continue
		if now-int(peers.get(id,-STALE_MS-1))>STALE_MS: return false
	return true

func minutes() -> float:
	var now:=Time.get_ticks_msec()
	if epoch_ms<0 or not lan._mounted or lan.phase!="playing":return -1.
	if lan.role=="host":
		return Day.START+float(now-epoch_ms)*.001 if _ready_room(now) else -1.
	if not enabled or rx<0 or now-rx>STALE_MS: return -1.
	return Day.START+maxf(0.,float(now)+offset)*.001

func features()->int:
	if lan.role!="host":return _guest_caps
	var mask:=_local_caps
	for id:int in lan._links:
		if lan._links[id].state=="live":mask&=int(_features.get(id,0))
	return mask

func tick(now: int) -> void:
	services.tick(now);road_wire.tick(self,now)
	if lan.role!="guest" or not lan._has_host_link() or now<due: return
	# Only poll mounted participants: no extra control traffic in a lobby.
	due=now+(STABLE_MS if enabled else HELLO_MS)
	tx=now; nonce=(nonce+1)&0xffff
	_attempts+=1
	var extended:bool=enabled or _attempts%3!=0
	var msg:=PackedByteArray(); msg.resize(8 if extended else 7)
	if extended:msg[7]=_local_caps
	msg.encode_u32(0,MAGIC); msg[4]=POLL; msg.encode_u16(5,nonce)
	if api.send_bytes(msg,1,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE,0)==OK:sent+=1

func _packet(id: int, data: PackedByteArray) -> void:
	if epoch_ms<0 or lan.phase!="playing" or data.size()<7 or data.decode_u32(0)!=MAGIC:return
	var now:=Time.get_ticks_msec()
	if data[4]==road_wire.KIND:
		road_wire.apply(self,id,data,now);return
	if data[4]==Services.FRAME:
		services.receive(id,data,now);return
	if data[4]==ASK and data.size()==7 and lan.role=="host":
		var slot:int=lan._active_source(id)
		if slot>0 and peers.has(id): _speak(slot,int(data[5]),now)
		return
	if data[4]==REPLY and data.size()==10 and lan.role=="guest" and id==1 and lan._has_host_link() and minutes()>=0.:
		var index:=int(data[5]);var slot:=int(data[6]);var order:=data.decode_u16(7)
		var gap:=posmod(order-_last_utterance,65536)
		if slot>2 or index>=Life.KEYS.size() or (_last_utterance>=0 and (gap==0 or gap>=32768)):return
		_last_utterance=order
		var p:=_person_position(slot,now)
		if p.is_finite():view.hear_civic(index,slot,order,p)
		return
	if data[4]==POLL and data.size() in [7,8] and lan.role=="host" and lan._active_source(id)>0:
		if peers.has(id) and now-int(peers[id])<450:return
		peers[id]=now
		if data.size()==8:_features[id]=int(data[7])&127
		var reply:=PackedByteArray(); reply.resize(13 if data.size()==8 else 12)
		if data.size()==8:reply[12]=features()
		reply.encode_u32(0,MAGIC); reply[4]=TIME; reply.encode_u16(5,data.decode_u16(5))
		reply.encode_u32(7,now-epoch_ms); reply[11]=int(_ready_room(now))
		if api.send_bytes(reply,id,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE,0)==OK:sent+=1
	elif data[4]==TIME and data.size() in [12,13] and lan.role=="guest" and id==1 and lan._has_host_link():
		if data.decode_u16(5)!=nonce or tx<0 or now-tx>1500 or data[11]>1:return
		var sample:=float(data.decode_u32(7))+.5*float(now-tx)-float(now)
		# First sample (including after background/reconnect) snaps before
		# showing people; later updates correct moderate transport jitter.
		offset=sample if rx<0 or now-rx>STALE_MS else lerpf(offset,sample,.38)
		rx=now; tx=-1; enabled=bool(data[11]); _guest_caps=(int(data[12])&_local_caps) if data.size()==13 else 0; received+=1

func _person_position(slot:int, now:int) -> Vector3:
	if slot==lan.local_slot:
		if is_instance_valid(lan._actor) and (not is_instance_valid(lan._fleet) or not lan._fleet.aboard):
			return lan._actor.global_position
	elif lan._avatars.has(slot):
		var row:Dictionary=lan._avatars[slot]
		if int(row.seq)>=0 and now-int(row.ms)<1500 and (int(row.flags)&8)==0:return row.goal
	return Vector3.INF

func request_greeting(index:int) -> void:
	if index<0 or index>=Life.KEYS.size() or minutes()<0.:return
	if lan.role=="host":_speak(0,index,Time.get_ticks_msec());return
	if lan.role!="guest" or not lan._has_host_link():return
	var m:=PackedByteArray();m.resize(7);m.encode_u32(0,MAGIC);m[4]=ASK;m[5]=index
	api.send_bytes(m,1,MultiplayerPeer.TRANSFER_MODE_RELIABLE,0)

func _speak(slot:int,index:int,now:int)->void:
	var stamp:=minutes()
	if stamp<0. or (features()&8)==0 or index<0 or index>=Life.KEYS.size():return
	if now-int(_say_by_slot.get(slot,-9000))<3000 or now-int(_say_by_role.get(index,-9000))<3200:return
	var p:=_person_position(slot,now)
	var where:Vector3=view.nominal_position(index,stamp)
	if not p.is_finite() or not where.is_finite() or absf(p.y-where.y)>.95 or p.distance_squared_to(where)>3.15*3.15:return
	_say_by_slot[slot]=now;_say_by_role[index]=now;_utterance=(_utterance+1)&0xffff
	view.hear_civic(index,slot,_utterance,p)
	var m:=PackedByteArray();m.resize(10);m.encode_u32(0,MAGIC);m[4]=REPLY;m[5]=index;m[6]=slot;m.encode_u16(7,_utterance)
	for id:int in peers:
		var peer_slot:int=lan._active_source(id)
		if peer_slot<0 or not lan._avatars.has(peer_slot):continue
		var near:Dictionary=lan._avatars[peer_slot]
		if near.seq>=0 and Vector3(near.goal).distance_squared_to(where)<20.*20.:api.send_bytes(m,id,MultiplayerPeer.TRANSFER_MODE_RELIABLE,0)
