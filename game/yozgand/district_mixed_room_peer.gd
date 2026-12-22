extends MultiplayerPeerExtension
## A single authenticated SceneMultiplayer identity across native RTC and the
## encrypted WSS fallback. It never forwards guests to one another.
const MAX_PACKET:=1200
const MAX_QUEUE:=192
var _rtc:WebRTCMultiplayerPeer
var _id:=0
var _active:Dictionary={}
var _incoming:Array[Dictionary]=[]
var _send_relay:Callable
var _request_disconnect:Callable
var _target:=0
var _channel:=0
var _mode:MultiplayerPeer.TransferMode=TRANSFER_MODE_RELIABLE
var _status:MultiplayerPeer.ConnectionStatus=CONNECTION_DISCONNECTED
var _refuse:=false

func setup(id:int,rtc:WebRTCMultiplayerPeer,send_relay:Callable,request_disconnect:Callable)->void:
	_id=id;_rtc=rtc;_send_relay=send_relay;_request_disconnect=request_disconnect
	_status=CONNECTION_CONNECTED if id==1 else CONNECTION_CONNECTING
	if rtc!=null:
		rtc.peer_connected.connect(_direct_up)
		rtc.peer_disconnected.connect(_direct_down)

func kind(id:int)->String:
	return str(_active.get(id,""))

func activate_relay(id:int)->void:
	if is_refusing_new_connections() and _id==1 and not _active.has(id):return
	_activate(id,"relay")

func _activate(id:int,path:String)->void:
	if _id==0 or id<=0 or id==_id or (_id!=1 and id!=1):return
	var existed:=_active.has(id)
	_active[id]=path
	_status=CONNECTION_CONNECTED
	if not existed:peer_connected.emit(id)

func forget(id:int,notify:bool=true)->void:
	if not _active.has(id):return
	_active.erase(id)
	for j in range(_incoming.size()-1,-1,-1):
		if int(_incoming[j].peer)==id:_incoming.remove_at(j)
	if _id!=1:_status=CONNECTION_DISCONNECTED
	if notify:peer_disconnected.emit(id)

func _direct_up(id:int)->void:
	if not _refuse and kind(id)!="relay":_activate(id,"direct")

func _direct_down(id:int)->void:
	if kind(id)=="direct":forget(id)

func enqueue_relay(peer:int,channel:int,mode:int,bytes:PackedByteArray)->void:
	if kind(peer)=="relay":_enqueue(peer,channel,mode,bytes)

func _enqueue(peer:int,channel:int,mode:int,bytes:PackedByteArray)->void:
	if bytes.is_empty() or bytes.size()>MAX_PACKET:return
	if _incoming.size()>=MAX_QUEUE:
		if mode!=TRANSFER_MODE_RELIABLE:return
		for i in _incoming.size():
			if _incoming[i].mode!=TRANSFER_MODE_RELIABLE:
				_incoming.remove_at(i)
				break
		if _incoming.size()>=MAX_QUEUE:return
	_incoming.append({"peer":peer,"channel":channel,"mode":mode,"bytes":bytes})

func _poll()->void:
	if _rtc==null:return
	_rtc.poll()
	for i in mini(MAX_QUEUE,_rtc.get_available_packet_count()):
		var from:=_rtc.get_packet_peer()
		var channel:=_rtc.get_packet_channel()
		var mode:=_rtc.get_packet_mode()
		var bytes:=_rtc.get_packet()
		if from>0 and kind(from)=="direct":_enqueue(from,channel,mode,bytes)

func _get_available_packet_count()->int:return _incoming.size()
func _get_packet_peer()->int:return int(_incoming[0].peer) if not _incoming.is_empty() else 0
func _get_packet_channel()->int:return int(_incoming[0].channel) if not _incoming.is_empty() else 0
func _get_packet_mode()->MultiplayerPeer.TransferMode:return int(_incoming[0].mode) as MultiplayerPeer.TransferMode if not _incoming.is_empty() else TRANSFER_MODE_RELIABLE
func _get_packet_script()->PackedByteArray:
	if _incoming.is_empty():return PackedByteArray()
	var row:Dictionary=_incoming.pop_front()
	return row.bytes
func _get_max_packet_size()->int:return MAX_PACKET
func _get_unique_id()->int:return _id
func _is_server()->bool:return _id==1
func _get_connection_status()->MultiplayerPeer.ConnectionStatus:return _status
func _set_target_peer(peer:int)->void:_target=peer
func _get_transfer_channel()->int:return _channel
func _set_transfer_channel(channel:int)->void:_channel=channel
func _get_transfer_mode()->MultiplayerPeer.TransferMode:return _mode
func _set_transfer_mode(mode:MultiplayerPeer.TransferMode)->void:_mode=mode
func _is_refusing_new_connections()->bool:return _refuse
func _set_refuse_new_connections(enable:bool)->void:
	_refuse=enable
	if _rtc!=null:_rtc.refuse_new_connections=enable
func _is_server_relay_supported()->bool:return false

func _put_packet_script(buffer:PackedByteArray)->Error:
	if buffer.is_empty() or buffer.size()>MAX_PACKET or _channel<0 or _channel>7:return ERR_INVALID_PARAMETER
	if _target>0:return _send_one(_target,buffer)
	for id:int in _active.keys():
		if id!=-_target:
			var err:=_send_one(id,buffer)
			if err!=OK and _mode==TRANSFER_MODE_RELIABLE:return err
	return OK

func _send_one(id:int,buffer:PackedByteArray)->Error:
	match kind(id):
		"relay":
			if not _send_relay.is_valid():return ERR_UNCONFIGURED
			return int(_send_relay.call(id,_channel,int(_mode),buffer)) as Error
		"direct":
			if _rtc==null or not _rtc.has_peer(id):return ERR_UNAVAILABLE
			_rtc.transfer_channel=_channel
			_rtc.transfer_mode=_mode
			_rtc.set_target_peer(id)
			return _rtc.put_packet(buffer)
	return ERR_UNAVAILABLE

func _disconnect_peer(peer:int,_force:bool)->void:
	if _request_disconnect.is_valid():_request_disconnect.call(peer)

func _close()->void:
	_id=0
	_active.clear()
	_incoming.clear()
	_status=CONNECTION_DISCONNECTED
	if _rtc!=null:_rtc.close()
	_rtc=null
