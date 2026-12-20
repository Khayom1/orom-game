extends RefCounted
## Optional stock SceneMultiplayer user-packet side channel. Existing LAN/12
## RPC lists, tickets, checkpoints, car input, relay config and voice unchanged.
## Old clients ignore these small packets; mixed rooms hide shared civilians.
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

func reset() -> void:
	if is_instance_valid(view):
		view.hide(); view.queue_free()
	view=null; epoch_ms=-1; due=-1; nonce=0; tx=-1; rx=-1; offset=0.; enabled=false
	peers.clear(); received=0; sent=0

func forget(id: int) -> void:
	peers.erase(id)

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

func tick(now: int) -> void:
	if lan.role!="guest" or not lan._has_host_link() or now<due: return
	# Only poll mounted participants: no extra control traffic in a lobby.
	due=now+(STABLE_MS if enabled else HELLO_MS)
	tx=now; nonce=(nonce+1)&0xffff
	var msg:=PackedByteArray(); msg.resize(7)
	msg.encode_u32(0,MAGIC); msg[4]=POLL; msg.encode_u16(5,nonce)
	if api.send_bytes(msg,1,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE,0)==OK:sent+=1

func _packet(id: int, data: PackedByteArray) -> void:
	if epoch_ms<0 or lan.phase!="playing" or data.size()<7 or data.decode_u32(0)!=MAGIC:return
	var now:=Time.get_ticks_msec()
	if data[4]==POLL and data.size()==7 and lan.role=="host" and lan._active_source(id)>0:
		if peers.has(id) and now-int(peers[id])<450:return
		peers[id]=now
		var reply:=PackedByteArray(); reply.resize(12)
		reply.encode_u32(0,MAGIC); reply[4]=TIME; reply.encode_u16(5,data.decode_u16(5))
		reply.encode_u32(7,now-epoch_ms); reply[11]=int(_ready_room(now))
		if api.send_bytes(reply,id,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE,0)==OK:sent+=1
	elif data[4]==TIME and data.size()==12 and lan.role=="guest" and id==1 and lan._has_host_link():
		if data.decode_u16(5)!=nonce or tx<0 or now-tx>1500 or data[11]>1:return
		var sample:=float(data.decode_u32(7))+.5*float(now-tx)-float(now)
		# First sample (including after background/reconnect) snaps before
		# showing people; later updates correct moderate transport jitter.
		offset=sample if rx<0 or now-rx>STALE_MS else lerpf(offset,sample,.38)
		rx=now; tx=-1; enabled=bool(data[11]); received+=1
