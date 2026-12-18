extends Node
## Private room signaling and independently timed peer-to-host RTC links.
## Neither visitors nor signaling may reassign an OROM gameplay slot.
signal prepared(peer:WebRTCMultiplayerPeer,code:String,slot:int,capacity:int)
signal failed(message:String)
signal pending_peer_failed(peer_id:int,message:String)
const Protocol=preload("res://game/yozgand/district_room_protocol.gd")
const EXTENSION:="res://addons/webrtc_native/webrtc_native.gdextension"
const ORDERED:=MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
const UNORDERED:=MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
# Game: pose/car/RTT/checkpoint are ordered; phone/proximity voice tolerate reordering.
const CHANNELS:=[ORDERED,ORDERED,UNORDERED,ORDERED,UNORDERED,ORDERED,ORDERED]
const RTC_RESERVED_CHANNELS:=3 # Reliable, ordered-unreliable, unordered-unreliable.
const JOIN_MS:=14500
const SIGNAL_WINDOW_MS:=14200
const MAX_ICE_WAIT:=24
var code:=""
var mode:=""
var rtc:WebRTCMultiplayerPeer
var signaling:WebSocketPeer
var slot:=0
var capacity:=1
var links:Dictionary={}
var _until:=0
var _requested:=false
var _enable_stun:=false

func begin(side:String,join_code:String="")->Error:
	if mode!="" or side not in ["host","guest"]:return ERR_INVALID_PARAMETER
	var is_host:=side=="host"
	if not is_host and not Protocol.valid_code(join_code):return ERR_INVALID_PARAMETER
	var endpoint:=Protocol.signaling_endpoint()
	if not Protocol.valid_wss_endpoint(endpoint):return ERR_UNCONFIGURED
	if not GDExtensionManager.is_extension_loaded(EXTENSION):
		if not ResourceLoader.exists(EXTENSION):return ERR_UNAVAILABLE
		if GDExtensionManager.load_extension(EXTENSION)!=GDExtensionManager.LOAD_STATUS_OK:return ERR_UNAVAILABLE
	var invite:=Protocol.room_code() if is_host else join_code
	if not Protocol.valid_code(invite):return ERR_CANT_CREATE
	var ws:=WebSocketPeer.new()
	ws.inbound_buffer_size=65536;ws.outbound_buffer_size=65536;ws.max_queued_packets=96
	ws.handshake_headers=PackedStringArray(["X-OROM-Room: "+invite,"X-OROM-Role: "+side])
	ws.heartbeat_interval=30.0
	# Uses Godot's default trusted CA bundle and WSS hostname verification.
	var err:=ws.connect_to_url(endpoint)
	if err!=OK:return err
	signaling=ws
	var option:Variant=ProjectSettings.get_setting(Protocol.ONLINE_STUN_SETTING,false)
	_enable_stun=option is bool and option
	mode=side;code=invite
	_until=Time.get_ticks_msec()+JOIN_MS
	set_process(true)
	return OK

func _room_ice_options()->Dictionary:
	return {"iceServers":[{"urls":[Protocol.PUBLIC_STUN]}]} if _enable_stun else {"iceServers":[]}

func _send(data:Dictionary)->void:
	if signaling!=null and signaling.get_ready_state()==WebSocketPeer.STATE_OPEN:
		signaling.send_text(JSON.stringify(data))

func _process(_delta:float)->void:
	if signaling==null or mode.is_empty():return
	signaling.poll()
	var state:=signaling.get_ready_state()
	if state==WebSocketPeer.STATE_CLOSED:
		_fail("Рамзи ҳуҷра кор намекунад ё пайваст бо сервер қатъ шуд." if mode=="guest" else "Пайваст бо сервери ҳуҷра қатъ шуд ё сервер дастрас нест.")
		return
	var now:=Time.get_ticks_msec()
	if _until>0 and now>=_until:
		_fail("Хидмати рамзи ҳуҷра дастрас нест.")
		return
	if state!=WebSocketPeer.STATE_OPEN:return
	if not _requested:
		_requested=true
		_send({"op":"create"} if mode=="host" else {"op":"join","code":code})
	for i in mini(32,signaling.get_available_packet_count()):
		var raw:=signaling.get_packet()
		if raw.size()>Protocol.LIMIT or not signaling.was_string_packet():
			_fail("Паёми ҳуҷра нодуруст аст.")
			return
		var data:Variant=JSON.parse_string(raw.get_string_from_utf8())
		if not data is Dictionary:
			_fail("Паёми ҳуҷра нодуруст аст.")
			return
		_receive(data)
		if mode.is_empty():return
	for id:int in links.keys():
		if not links.has(id):continue
		var row:Dictionary=links[id]
		var conn:WebRTCPeerConnection=row.connection
		var stage:=conn.get_connection_state()
		if not rtc.has_peer(id) or stage in [WebRTCPeerConnection.STATE_FAILED,WebRTCPeerConnection.STATE_CLOSED]:
			discard_peer(id,"Пайвасти мустақим қатъ шуд.")
		elif bool(rtc.get_peer(id).connected):row.until=0
		elif int(row.until)>0 and now>=int(row.until):
			discard_peer(id,"Роҳи мустақим ба дӯст пайдо нашуд.")

func _range_guest(id:int)->bool:
	return id>=2 and id<=capacity+1

func has_room_peer(id:int)->bool:
	return links.has(id)

func channel_open(id:int,channel:int)->bool:
	if not links.has(id) or channel<1 or channel>CHANNELS.size():return false
	var handles:Array=links[id].get("channels",[])
	var index:=RTC_RESERVED_CHANNELS+channel-1
	if index>=handles.size():return false
	var stream:=handles[index] as WebRTCDataChannel
	return is_instance_valid(stream) and stream.get_ready_state()==WebRTCDataChannel.STATE_OPEN

func _route_ok(raw:Variant)->bool:
	if not raw is String or raw.length()!=24:return false
	return raw.is_valid_hex_number(false) and raw.hex_decode().size()==12 and raw.hex_decode().hex_encode()==raw

func _read_num(raw:Variant,low:int,high:int)->int:
	if typeof(raw) not in [TYPE_INT,TYPE_FLOAT]:return 0
	var n:=float(raw)
	return int(n) if is_finite(n) and n>=low and n<=high and int(n)==n else 0

func _receive(data:Dictionary)->void:
	match str(data.get("op","")):
		"created":
			if mode!="host" or slot!=0:return
			var seats:=_read_num(data.get("capacity"),1,Protocol.MAX_GUESTS)
			if data.get("room_hash")!=code.sha256_text() or _read_num(data.get("slot"),1,1)!=1 or seats==0:
				_fail("Рамз ё қоидаи ҳуҷра нодуруст аст.")
				return
			slot=1;capacity=seats
			rtc=WebRTCMultiplayerPeer.new()
			if rtc.create_server(CHANNELS)!=OK:
				_fail("Ҳуҷраи WebRTC кушода нашуд.")
				return
			_until=0
			prepared.emit(rtc,code,slot,capacity)
		"joined":
			if mode!="guest" or slot!=0:return
			var seats:=_read_num(data.get("capacity"),1,Protocol.MAX_GUESTS)
			var guest:=_read_num(data.get("slot"),2,seats+1)
			if guest==0 or not _route_ok(data.get("route")):
				_fail("Ҷойи меҳмон дар ҳуҷра нодуруст аст.")
				return
			slot=guest;capacity=seats
			rtc=WebRTCMultiplayerPeer.new()
			if rtc.create_client(slot,CHANNELS)!=OK:
				_fail("Меҳмони WebRTC омода нашуд.")
				return
			_until=0
			prepared.emit(rtc,code,slot,capacity)
			_open_peer(1,data.route,false)
		"arrived":
			var id:=_read_num(data.get("slot"),2,capacity+1)
			if mode=="host" and slot==1 and _range_guest(id) and _route_ok(data.get("route")):
				if links.has(id):
					if links[id].route==data.route:return
					_close_peer(id)
				_open_peer(id,data.route,true)
		"departed":
			var id:=_read_num(data.get("slot"),2,capacity+1)
			if mode=="host" and links.has(id) and links[id].route==data.get("route"):_close_peer(id)
		"sdp","ice":
			_signal_data(data)
		"full","error":
			_fail("Рамзи ҳуҷра нодуруст, кӯҳна ё ҳуҷра пур аст.")
		"closed":
			_fail("Мизбон ҳуҷраро баст.")

func _open_peer(id:int,route:String,make_offer:bool)->void:
	if not is_instance_valid(rtc) or links.has(id):return
	var p:=WebRTCPeerConnection.new()
	links[id]={"connection":p,"route":route,"remote_sdp":false,"pending":[],"until":Time.get_ticks_msec()+SIGNAL_WINDOW_MS}
	if p.initialize(_room_ice_options())!=OK or rtc.add_peer(p,id,150)!=OK:
		discard_peer(id,"WebRTC-и аслӣ дар ин муҳит дастрас нест.")
		return
	# Reuse native channel refs instead of allocating a get_peer dictionary
	# and array every audio packet. Membership alone can lag channel closure.
	links[id].channels=rtc.get_peer(id).channels
	p.session_description_created.connect(_description.bind(id,p))
	p.ice_candidate_created.connect(_ice.bind(id,p))
	if make_offer and p.create_offer()!=OK:discard_peer(id,"Оғози WebRTC муяссар нашуд.")

func _description(kind:String,sdp:String,id:int,p:WebRTCPeerConnection)->void:
	if not links.has(id) or links[id].connection!=p:return
	var msg:={"op":"sdp","kind":kind,"sdp":Protocol.redact_sdp(sdp)}
	if not Protocol.safe_signal(msg,true,_enable_stun) or p.set_local_description(kind,sdp)!=OK:
		# Native extension callbacks may run inside MultiplayerPeer.poll()'s
		# peer-map iterator. Do not remove that entry inside the callback.
		_discard_current.call_deferred(id,p,"Тавсифи WebRTC нодуруст аст.")
		return
	if not links.has(id) or links[id].connection!=p:return
	msg.peer=id;msg.route=links[id].route
	_send(msg)

func _ice(mid:String,index:int,candidate:String,id:int,p:WebRTCPeerConnection)->void:
	if not links.has(id) or links[id].connection!=p:return
	var msg:={"op":"ice","mid":mid,"index":index,"candidate":candidate}
	if not Protocol.safe_signal(msg,true,_enable_stun):return
	msg.candidate=Protocol.redact_candidate(candidate)
	msg.peer=id;msg.route=links[id].route
	_send(msg)

func _signal_data(data:Dictionary)->void:
	var id:=_read_num(data.get("from"),1,capacity+1)
	if not links.has(id) or data.get("route")!=links[id].route:return
	var clean:=data.duplicate()
	clean.erase("from");clean.erase("route")
	if not Protocol.safe_signal(clean,true,_enable_stun):return
	var row:Dictionary=links[id]
	var conn:WebRTCPeerConnection=row.connection
	if data.op=="sdp":
		if row.remote_sdp or (mode=="host" and data.kind!="answer") or (mode=="guest" and data.kind!="offer"):return
		if conn.set_remote_description(data.kind,data.sdp)!=OK:
			discard_peer(id,"Роҳи WebRTC тасдиқ нашуд.")
			return
		row.remote_sdp=true
		for entry:Dictionary in row.pending:conn.add_ice_candidate(entry.mid,int(entry.index),entry.candidate)
		row.pending.clear()
	elif row.remote_sdp:conn.add_ice_candidate(clean.mid,int(clean.index),clean.candidate)
	elif row.pending.size()<MAX_ICE_WAIT:row.pending.append(clean)

func _close_peer(id:int)->void:
	if not links.has(id):return
	var p:WebRTCPeerConnection=links[id].connection
	links.erase(id)
	if rtc!=null and rtc.has_peer(id):rtc.remove_peer(id)
	p.close()

func _discard_current(id:int,p:WebRTCPeerConnection,message:String)->void:
	if links.has(id) and links[id].connection==p:discard_peer(id,message)

func discard_peer(id:int,message:String="Роҳи мустақим қатъ шуд.")->void:
	if not links.has(id):return
	if mode=="host" and slot==1 and rtc!=null:
		_send({"op":"discard","peer":id,"route":links[id].route})
		_close_peer(id)
		pending_peer_failed.emit(id,message)
	else:_fail(message)

func close()->void:
	if mode.is_empty():return
	mode=""
	_send({"op":"leave"})
	if signaling!=null:
		signaling.poll()
		signaling.close()
	signaling=null
	for id:int in links.keys():_close_peer(id)
	if rtc!=null:rtc.close()
	rtc=null;code="";slot=0;capacity=1;_until=0;_requested=false;_enable_stun=false
	set_process(false)

func _fail(message:String)->void:
	close()
	failed.emit(message)
