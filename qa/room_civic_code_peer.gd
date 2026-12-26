extends "res://qa/room_civic_peer.gd"
## Real menu, signaling state machine, relay, room protocol, two gameplay
## worlds and host clock. Only DNS destination and its local test CA differ.
## No public DNS, STUN/TURN, overrides of encryption, auth, or validation.
const Protocol = preload("res://game/yozgand/district_room_protocol.gd")
class LocalLink extends "res://game/yozgand/district_webrtc_room.gd":
	func _connect_signaling(ws: WebSocketPeer,_endpoint:String) -> Error:
		var ca:=X509Certificate.new()
		if ca.load(OS.get_environment("OROM_ROOM_QA_CA"))!=OK:return ERR_FILE_NOT_FOUND
		return ws.connect_to_url("wss://127.0.0.1:28744/v1/room",TLSOptions.client(ca))
	func _room_ice_options()->Dictionary:return {"iceServers":[]}
class LocalLAN extends "res://game/yozgand/district_lan.gd":
	func _make_rtc_link()->Node:return LocalLink.new()
class LocalMain extends "res://game/yozgand/district_main.gd":
	func _make_network_node()->Node:return LocalLAN.new()
func run()->void:
	var a:=OS.get_cmdline_user_args()
	if a.size()<2 or a[0] not in ["host","guest"]:quit(2);return
	role=a[0];directory=a[1];root.size=Vector2i(1280,720)
	game=LocalMain.new();game.name="OROMDistrict";root.add_child(game);current_scene=game
	await frames(8)
	if not check(await tap("FriendButton") and await wait_for(func()->bool:return game.menu.page=="friends",5.),"Friends opened through actual title"):quit(1);return
	if not check(await tap("CodeFriendButton") and await wait_for(func()->bool:return game.menu.page=="code",5.),"Internet menu entered from actual Friends screen"):quit(1);return
	var token:=""
	if role=="host":
		if not check(await tap("CodeHostButton"),"create private Internet room touch"):quit(1);return
		if not check(await wait_for(func()->bool:
			var fld:=game.menu.find_child("CodeLobbyInvite",true,false) as LineEdit
			return is_instance_valid(fld) and Protocol.valid_invite(fld.text),24.),"controlled local Worker returned visible full room invite"):quit(1);return
		token=game.menu.find_child("CodeLobbyInvite",true,false).text
		mark("qa-private-invite",token)
		if not check(await tap("LobbyStartButton"),"Host starts actual district"):quit(1);return
	else:
		if not check(await wait_for(func()->bool:return seen("qa-private-invite"),25.),"host obtained valid room invite"):quit(1);return
		token=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("qa-private-invite")))
		var field:=game.menu.find_child("CodeJoinField",true,false) as LineEdit
		field.text=token
		if not check(await tap("CodeJoinButton"),"guest enters full invite through bundled UI"):quit(1);return
	if not check(await wait_for(func()->bool:return (
		is_instance_valid(game.session) and game.session.active() and is_instance_valid(game.session.fleet) and game.session.fleet.parking_ready
		and game.lan.phase=="playing" and is_instance_valid(game.lan.remote_actor) and game.lan.received_snapshots>1 and game.lan.received_car_snapshots>2),120.),"two independent worlds exchange player and vehicle states via the local private room"):quit(1);return
	var b=game.lan._rtc_room
	check(b._native_available,"pinned native WebRTC plug-in loaded in Linux game process")
	check(b.relay_rx_packets>0 and b.relay_tx_packets>0,"ordinary fallback carried real game packets without a public or paid service")
	s=game.session;actor=s.visitor;map=s.world;controls=s.visit_controls
	await compare()
	print("ROOM_CIVIC_WSS ",role," ",checks-failures,"/",checks)
	quit(1 if failures else 0)
