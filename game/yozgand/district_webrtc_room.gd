extends Node
## Private signaling with native RTC plus independently negotiated encrypted
## fallback for pending routes where direct network access is unavailable.
## Neither visitors nor signaling may reassign an OROM gameplay slot.
signal prepared(peer:MultiplayerPeer,code:String,slot:int,capacity:int)
signal failed(message:String)
signal pending_peer_failed(peer_id:int,message:String)
const Protocol=preload("res://game/yozgand/district_room_protocol.gd")
const Mixed=preload("res://game/yozgand/district_mixed_room_peer.gd")
const Box=preload("res://game/yozgand/district_relay_box.gd")
const EXTENSION:="res://addons/webrtc_native/webrtc_native.gdextension"
const ORDERED:=MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
const UNORDERED:=MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
# Game: pose/car/RTT/checkpoint are ordered; phone/proximity voice tolerate reordering.
const CHANNELS:=[ORDERED,ORDERED,UNORDERED,ORDERED,UNORDERED,ORDERED,ORDERED]
const RTC_RESERVED_CHANNELS:=3 # Reliable, ordered-unreliable, unordered-unreliable.
const JOIN_MS:=22000
const SIGNAL_WINDOW_MS:=8500
const RELAY_WAIT_MS:=12000
const MAX_ICE_WAIT:=24
const RELIABLE_QUEUE_LIMIT:=48
const RELIABLE_QUEUE_MS:=3000
var code:=""
var mode:=""
var rtc:WebRTCMultiplayerPeer
var transport:MultiplayerPeerExtension
var relay_tx_packets:=0
var relay_rx_packets:=0
var _admission:=""
var _secret:=PackedByteArray()
var _native_available:=false
var _reliable_relay:Array[Dictionary]=[]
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
	if not is_host and not Protocol.valid_invite(join_code):return ERR_INVALID_PARAMETER
	var endpoint:=Protocol.signaling_endpoint()
	if not Protocol.valid_wss_endpoint(endpoint):return ERR_UNCONFIGURED
	var invite:=Protocol.new_invite() if is_host else join_code
	if not Protocol.valid_invite(invite):return ERR_CANT_CREATE
	if not GDExtensionManager.is_extension_loaded(EXTENSION) and ResourceLoader.exists(EXTENSION):
		GDExtensionManager.load_extension(EXTENSION)
	_native_available=GDExtensionManager.is_extension_loaded(EXTENSION)
	var admission:=invite.left(36)
	var ws:=WebSocketPeer.new()
	ws.inbound_buffer_size=65536;ws.outbound_buffer_size=65536;ws.max_queued_packets=96
	ws.handshake_headers=PackedStringArray(["X-OROM-Room: "+admission,"X-OROM-Role: "+side])
	ws.heartbeat_interval=30.0
	# Uses Godot's default trusted CA bundle and WSS hostname verification.
	var err:=_connect_signaling(ws,endpoint)
	if err!=OK:return err
	signaling=ws
	_admission=admission
	_secret=invite.substr(37).hex_decode()
	relay_tx_packets=0;relay_rx_packets=0
	var option:Variant=ProjectSettings.get_setting(Protocol.ONLINE_STUN_SETTING,false)
	_enable_stun=option is bool and option
	mode=side;code=invite
	_until=Time.get_ticks_msec()+JOIN_MS
	set_process(true)
	return OK

# Only the two-client QA subclass supplies its own CA-verified loopback
# endpoint; export callers always use the original configured public WSS.
func _connect_signaling(ws:WebSocketPeer, endpoint:String)->Error:
	return ws.connect_to_url(endpoint)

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
		signaling.set_no_delay(true)
		_send({"op":"create"} if mode=="host" else {"op":"join","code":_admission})
	for i in mini(96,signaling.get_available_packet_count()):
		var raw:=signaling.get_packet()
		if not signaling.was_string_packet():
			_receive_relay(raw)
			continue
		if raw.size()>Protocol.LIMIT:
			_fail("Паёми ҳуҷра нодуруст аст.")
			return
		var data:Variant=JSON.parse_string(raw.get_string_from_utf8())
		if not data is Dictionary:
			_fail("Паёми ҳуҷра нодуруст аст.")
			return
		_receive(data)
		if mode.is_empty():return
	_flush_reliable(now)
	if mode.is_empty():return
	for id:int in links.keys():
		if not links.has(id):continue
		var row:Dictionary=links[id]
		var path:=link_transport(id)
		if path=="relay":continue
		if path=="direct":
			row.until=0
			row.went_direct=true
			continue
		if bool(row.went_direct):
			# The friend already played over RTC; do not switch mid-session
			# with stale voice/poses. Their normal reconnect opens a fresh path.
			discard_peer(id,"Пайвасти мустақим қатъ шуд.")
		elif bool(row.relay_requested):
			if now>=int(row.until):discard_peer(id,"Роҳи мустақим ва пайвасти захиравӣ дастрас нест.")
		elif rtc==null or not rtc.has_peer(id) or now>=int(row.until):
			_request_relay(id)

func _range_guest(id:int)->bool:
	return id>=2 and id<=capacity+1

func has_room_peer(id:int)->bool:
	return links.has(id)

func link_transport(id:int)->String:
	if not links.has(id):return ""
	if transport!=null:
		var path:String=transport.kind(id)
		if not path.is_empty():return path
	return "pending"

func _start_transport(id:int)->void:
	if _native_available:
		rtc=WebRTCMultiplayerPeer.new()
		var err:=rtc.create_server(CHANNELS) if id==1 else rtc.create_client(id,CHANNELS)
		if err!=OK:rtc=null
	transport=Mixed.new()
	transport.setup(id,rtc,_send_relay,discard_peer)

func channel_open(id:int,channel:int)->bool:
	if not links.has(id) or channel<1 or channel>CHANNELS.size():return false
	if link_transport(id)=="relay":
		return signaling!=null and signaling.get_ready_state()==WebSocketPeer.STATE_OPEN and signaling.get_current_outbound_buffered_amount()<12288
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
			if data.get("room_hash")!=_admission.sha256_text() or _read_num(data.get("slot"),1,1)!=1 or seats==0:
				_fail("Рамз ё қоидаи ҳуҷра нодуруст аст.")
				return
			slot=1;capacity=seats
			_start_transport(slot)
			_until=0
			prepared.emit(transport,code,slot,capacity)
		"joined":
			if mode!="guest" or slot!=0:return
			var seats:=_read_num(data.get("capacity"),1,Protocol.MAX_GUESTS)
			var guest:=_read_num(data.get("slot"),2,seats+1)
			if guest==0 or not _route_ok(data.get("route")):
				_fail("Ҷойи меҳмон дар ҳуҷра нодуруст аст.")
				return
			slot=guest;capacity=seats
			_start_transport(slot)
			_until=0
			prepared.emit(transport,code,slot,capacity)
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
		"relay_request":
			var id:=_read_num(data.get("from"),2,capacity+1)
			if mode=="host" and links.has(id) and links[id].route==data.get("route"):_request_relay(id)
		"relay":
			_enable_relay(data)
		"full","error":
			if data.get("reason")=="relay_limit":
				var text:="Пайвасти мустақим нашуд ё вақти роҳи захиравии ройгон тамом шуд."
				if mode=="guest":_fail(text)
				else:pending_peer_failed.emit(0,text)
			else:_fail("Рамзи ҳуҷра нодуруст, кӯҳна ё ҳуҷра пур аст.")
		"closed":
			_fail("Мизбон ҳуҷраро баст.")

func _open_peer(id:int,route:String,make_offer:bool)->void:
	if transport==null or links.has(id):return
	var p:=WebRTCPeerConnection.new() if rtc!=null else null
	links[id]={"connection":p,"route":route,"remote_sdp":false,"pending":[],"until":Time.get_ticks_msec()+SIGNAL_WINDOW_MS,"relay_requested":false,"went_direct":false}
	if p==null or p.initialize(_room_ice_options())!=OK or rtc.add_peer(p,id,150)!=OK:
		_request_relay(id)
		return
	# Reuse native channel refs instead of allocating a get_peer dictionary
	# and array every audio packet. Membership alone can lag channel closure.
	links[id].channels=rtc.get_peer(id).channels
	p.session_description_created.connect(_description.bind(id,p))
	p.ice_candidate_created.connect(_ice.bind(id,p))
	if make_offer and p.create_offer()!=OK:_request_relay(id)

func _description(kind:String,sdp:String,id:int,p:WebRTCPeerConnection)->void:
	if not links.has(id) or links[id].connection!=p:return
	var msg:={"op":"sdp","kind":kind,"sdp":Protocol.redact_sdp(sdp)}
	if not Protocol.safe_signal(msg,true,_enable_stun) or p.set_local_description(kind,sdp)!=OK:
		# Native extension callbacks may run inside MultiplayerPeer.poll()'s
		# peer-map iterator. Do not remove that entry inside the callback.
		_fallback_current.call_deferred(id,p)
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
	if not links.has(id) or data.get("route")!=links[id].route or links[id].connection==null or link_transport(id)=="relay":return
	var clean:=data.duplicate()
	clean.erase("from");clean.erase("route")
	if not Protocol.safe_signal(clean,true,_enable_stun):return
	var row:Dictionary=links[id]
	var conn:WebRTCPeerConnection=row.connection
	if data.op=="sdp":
		if row.remote_sdp or (mode=="host" and data.kind!="answer") or (mode=="guest" and data.kind!="offer"):return
		if conn.set_remote_description(data.kind,data.sdp)!=OK:
			_request_relay(id)
			return
		row.remote_sdp=true
		for entry:Dictionary in row.pending:conn.add_ice_candidate(entry.mid,int(entry.index),entry.candidate)
		row.pending.clear()
	elif row.remote_sdp:conn.add_ice_candidate(clean.mid,int(clean.index),clean.candidate)
	elif row.pending.size()<MAX_ICE_WAIT:row.pending.append(clean)

func _request_relay(id:int)->void:
	if not links.has(id) or link_transport(id) not in ["pending"] or bool(links[id].relay_requested):return
	links[id].relay_requested=true
	links[id].until=Time.get_ticks_msec()+RELAY_WAIT_MS
	_send({"op":"relay" if mode=="host" else "relay_request","peer":id,"route":links[id].route})

func _enable_relay(data:Dictionary)->void:
	var id:=_read_num(data.get("from"),1,capacity+1)
	if not links.has(id) or links[id].route!=data.get("route") or link_transport(id)=="relay":return
	# Only the Worker can acknowledge this control on the authenticated WSS
	# socket. A guest cannot switch a different reservation or replay an old ack.
	var box:=Box.new()
	if not box.setup(_secret,links[id].route,slot,id):
		discard_peer(id,"Пайвасти захиравӣ муҳофизат нашуд.")
		return
	links[id].box=box
	links[id].until=0
	transport.activate_relay(id)
	var p:WebRTCPeerConnection=links[id].connection
	links[id].connection=null
	links[id].channels=[]
	links[id].pending.clear()
	if rtc!=null and rtc.has_peer(id):rtc.remove_peer(id)
	if p!=null:p.close()

func _send_relay(id:int,channel:int,transfer:int,payload:PackedByteArray)->Error:
	if link_transport(id)!="relay" or signaling==null or signaling.get_ready_state()!=WebSocketPeer.STATE_OPEN:return ERR_UNAVAILABLE
	var queued:=signaling.get_current_outbound_buffered_amount()
	var reliable:=transfer==MultiplayerPeer.TRANSFER_MODE_RELIABLE
	if not reliable:
		# Do not use reliable-reserved capacity for stale audio/world frames.
		if queued>=12288 or not _reliable_relay.is_empty():return OK
		return _write_relay(id,channel,transfer,payload)
	if queued<24576 and _reliable_relay.is_empty():
		var err:=_write_relay(id,channel,transfer,payload)
		if err==OK:return OK
		if err not in [ERR_BUSY,ERR_OUT_OF_MEMORY]:return err
	if _reliable_relay.size()>=RELIABLE_QUEUE_LIMIT:
		_drop_if_same.call_deferred(id,str(links[id].route))
		return ERR_OUT_OF_MEMORY
	# Encrypt only when sending so every successfully enqueued frame retains
	# the same ordering as the per-direction authentication sequence.
	_reliable_relay.append({"id":id,"route":links[id].route,"channel":channel,"bytes":payload.duplicate(),"at":Time.get_ticks_msec()})
	return OK

func _write_relay(id:int,channel:int,transfer:int,payload:PackedByteArray)->Error:
	var frame:PackedByteArray=links[id].box.seal(payload,channel,transfer)
	if frame.is_empty():return ERR_INVALID_DATA
	var err:=signaling.send(frame,WebSocketPeer.WRITE_MODE_BINARY)
	if err==OK:relay_tx_packets+=1
	return err

func _flush_reliable(now:int)->void:
	for i in mini(16,_reliable_relay.size()):
		if _reliable_relay.is_empty() or signaling==null:return
		var item:Dictionary=_reliable_relay[0]
		var id:=int(item.id)
		if link_transport(id)!="relay" or links[id].route!=item.route:
			_reliable_relay.pop_front();continue
		if now-int(item.at)>=RELIABLE_QUEUE_MS:
			_reliable_relay.pop_front()
			_drop_if_same(id,item.route)
			continue
		if signaling.get_current_outbound_buffered_amount()>=24576:return
		var err:=_write_relay(id,item.channel,MultiplayerPeer.TRANSFER_MODE_RELIABLE,item.bytes)
		if err in [ERR_BUSY,ERR_OUT_OF_MEMORY]:return
		_reliable_relay.pop_front()
		if err!=OK:_drop_if_same(id,item.route)

func _drop_if_same(id:int,route:String)->void:
	if links.has(id) and links[id].route==route:
		discard_peer(id,"Пайвасти захиравӣ суст шуд. Дубора ҳамроҳ шавед.")

func _receive_relay(frame:PackedByteArray)->void:
	if frame.size()<Box.MIN_FRAME or frame.size()>Box.MAX_FRAME or frame[0]!=Box.MAGIC or frame[2]!=slot:return
	var id:=int(frame[1])
	if link_transport(id)!="relay":return
	var data:PackedByteArray=links[id].box.open(frame)
	if data.is_empty():return
	relay_rx_packets+=1
	transport.enqueue_relay(id,int(frame[3]),int(frame[4]),data)

func _close_peer(id:int)->void:
	if not links.has(id):return
	var p:WebRTCPeerConnection=links[id].connection
	links.erase(id)
	if transport!=null:transport.forget(id)
	if rtc!=null and rtc.has_peer(id):rtc.remove_peer(id)
	if p!=null:p.close()

func _fallback_current(id:int,p:WebRTCPeerConnection)->void:
	if links.has(id) and links[id].connection==p:_request_relay(id)

func discard_peer(id:int,message:String="Роҳи мустақим қатъ шуд.")->void:
	if not links.has(id):return
	if mode=="host" and slot==1 and transport!=null:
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
	if transport!=null:transport.close()
	rtc=null;transport=null;code="";_admission="";_secret.resize(0)
	_reliable_relay.clear()
	slot=0;capacity=1;_until=0;_requested=false;_enable_stun=false;_native_available=false
	set_process(false)

func _fail(message:String)->void:
	close()
	failed.emit(message)
