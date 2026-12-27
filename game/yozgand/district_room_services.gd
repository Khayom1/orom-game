extends RefCounted
## Optional bounded service vehicles + passive classroom on the shared clock.
## No changes to player cars, player RPCs, seat reservations, or local controls.
const TRANSIT:="res://game/yozgand/room_transit_service.gd"
const WalkPacket:=preload("room_transit_walkers.gd")
const TransitPacket:=preload("room_transit_packet.gd")
var _available_transit:=false
var transit:Node
const WEATHER := "res://game/yozgand/room_weather.gd"
const FLEET := "res://game/yozgand/room_service_fleet.gd"
const SCHOOL := "res://game/people/friends_classroom.gd"
const FRAME := 5
const STEP := 250
const TTL := 1700
const VIEW_DISTANCE := 180.
const ROW_BYTES := 17
var w:RefCounted
var world:Node3D
var folk:Node
var fleet:Node
var _to_send := {}
var _next := 0
var _seq := 0
var _got := -1
var _received := -1
var _enabled := false
var _caps := -1
var _available_fleet := false
var _available_school := false
var weather_available:=false
var weather:Node3D
var _display_minute:=-1
var light:Node
var _before_mode:=0
var _before_visible:=true
var _linked_day:RefCounted
class DayLink extends RefCounted:
	var owner:WeakRef
	func now()->int:
		var source:RefCounted=owner.get_ref() as RefCounted
		return floori(float(source.minutes())) if source else -1
var publications:=0
var receipts:=0

func mount(owner: RefCounted, map: Node3D) -> void:
	w=owner;world=map
	_available_transit=map.has_method("visit_floor_at") and is_instance_valid(map.get("corridor")) and ResourceLoader.exists(TRANSIT,"Script")
	weather_available=map.has_method("set_district_weather") and ResourceLoader.exists(WEATHER,"Script")
	_available_fleet=ResourceLoader.exists(FLEET,"Script")
	_available_school=ResourceLoader.exists(SCHOOL,"Script")
	var main:Node=w.lan.get_parent()
	var s:CanvasLayer=main.get("session") as CanvasLayer if is_instance_valid(main) and "session" in main else null
	if s and is_instance_valid(s.layer_ui):
		light=s.layer_ui.get_node_or_null("DistrictLightingPreview")

func release() -> void:
	if is_instance_valid(world) and world.has_meta(&"room_civic_clock_minute"):world.remove_meta(&"room_civic_clock_minute")
	_display_minute=-1
	if is_instance_valid(weather):
		weather.clear_weather();weather.set_physics_process(false);weather.queue_free()
	weather=null
	if _linked_day!=null and is_instance_valid(light):light.release_room_clock(_linked_day,_before_mode,_before_visible)
	_linked_day=null
	if is_instance_valid(transit):transit.queue_free()
	transit=null
	if is_instance_valid(fleet):fleet.queue_free()
	if is_instance_valid(folk):folk.queue_free()
	fleet=null;folk=null;_enabled=false;_caps=-1;_got=-1;_received=-1;_next=0;_seq=0
	_to_send.clear()

func reset()->void:
	release()
	# Break the RefCounted services <-> wire retention after leaving a room.
	w=null;world=null;light=null;publications=0;receipts=0

func attach(script_path:String, name:String)->Node:
	var main:Node=w.lan.get_parent()
	var session:CanvasLayer=main.get("session") as CanvasLayer if is_instance_valid(main) and "session" in main else null
	if not is_instance_valid(session):return null
	var script:Script=load(script_path) as Script
	if not script or not script.can_instantiate():return null
	var node:Node=script.new()
	node.name=name;world.add_child(node)
	if script_path==WEATHER:node.setup_room(session,Callable(w,"minutes"),light)
	else:node.setup(session,Callable(w,"minutes"))
	return node

func tick(now:int)->void:
	if not is_instance_valid(world):return
	var active:bool=w.minutes()>=0.
	if not active:
		if _enabled:release()
		return
	var caps:int=w.features()
	if not _enabled or _caps!=caps:
		if _enabled:release()
		_enabled=true;_caps=caps
		if (caps&16)!=0 and is_instance_valid(light):
			_before_mode=light.mode;_before_visible=light.mode_button.visible
			var d:=DayLink.new();d.owner=weakref(w);_linked_day=d;light.bind_district_clock(d)
		if weather_available and (caps&32)!=0:weather=attach(WEATHER,"DistrictRoomWeather")
		if _available_school and (caps&1)!=0:folk=attach(SCHOOL,"SharedSchoolSchedule")
		if _available_fleet and (caps&2)!=0:fleet=attach(FLEET,"RoomServiceFleet")
		if _available_transit and (caps&64)!=0:transit=attach(TRANSIT,"RoomBookedTransit")
	if _linked_day!=null:
		var display:=posmod(floori(float(w.minutes())),1440)
		if _display_minute!=display:
			_display_minute=display;world.set_meta(&"room_civic_clock_minute",display)
	if not is_instance_valid(fleet):return
	if w.lan.role=="guest":
		if _received>=0 and now-_received>TTL:
			fleet.apply_service_frame([]);_received=-1
		return
	if now<_next:return
	_next=now+STEP
	var observer:={}
	for id:int in w.peers:
		var slot:int=w.lan._active_source(id)
		if slot<=0 or not w.lan._avatars.has(slot):continue
		var a:Dictionary=w.lan._avatars[slot]
		if a.seq>=0 and now-int(a.ms)<1800:observer[id]=a.goal
	if is_instance_valid(transit):
		transit.observers(observer.values())
		var mask:PackedByteArray=transit.lease_mask()
		for peer:int in observer:
			var vehicles:Array=transit.rows(observer[peer])
			var packet:=TransitPacket.make(vehicles,mask,(_seq+1)&65535)
			if not packet.is_empty():w.api.send_bytes(packet,peer,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE,0)
			var feet:=WalkPacket.make(transit.walker_rows(observer[peer]),(_seq+1)&65535)
			if not feet.is_empty():w.api.send_bytes(feet,peer,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE,0)
	fleet.set_service_observers(observer.values())
	var rows:Array=fleet.capture_service_frame()
	if rows.size()>3:return
	_seq=(_seq+1)&0xffff
	for id:int in observer:
		var selected:Array=[]
		for r:Variant in rows:
			if is_row(r) and Vector3(r[1]).distance_squared_to(observer[id])<=VIEW_DISTANCE*VIEW_DISTANCE:selected.append(r)
		if selected.is_empty() and not _to_send.get(id,false):continue
		_to_send[id]=not selected.is_empty()
		var msg:=pack(selected,_seq)
		if w.api.send_bytes(msg,id,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE,0)==OK:publications+=1

static func is_row(r:Variant)->bool:
	return r is Array and r.size()==4 and r[0] is int and r[0]>=0 and r[0]<3 and r[1] is Vector3 and r[1].is_finite() and absf(r[1].x)<20000. and absf(r[1].z)<20000. and absf(r[1].y)<4000. and (r[2] is float or r[2] is int) and is_finite(r[2]) and (r[3] is float or r[3] is int) and is_finite(r[3]) and absf(r[3])<=120.

static func pack(rows:Array,seq:int)->PackedByteArray:
	var buf:=PackedByteArray();buf.resize(8+ROW_BYTES*rows.size())
	buf.encode_u32(0,0x3143564f);buf[4]=FRAME;buf.encode_u16(5,seq);buf[7]=rows.size()
	for i:int in rows.size():
		var r:Array=rows[i];var k:=8+i*ROW_BYTES;var p:Vector3=r[1]
		buf[k]=r[0];buf.encode_float(k+1,p.x);buf.encode_float(k+5,p.y);buf.encode_float(k+9,p.z)
		buf.encode_s16(k+13,roundi(wrapf(r[2],-PI,PI)*32760./PI));buf.encode_s16(k+15,roundi(r[3]*100.))
	return buf

func receive(id:int,buf:PackedByteArray,now:int)->void:
	if w.lan.role!="guest" or id!=1 or not w.lan._has_host_link() or not _enabled or not is_instance_valid(fleet):return
	if buf.size()<8 or buf[7]>3 or buf.size()!=8+int(buf[7])*ROW_BYTES:return
	var seq:=buf.decode_u16(5)
	var gap:=posmod(seq-_got,65536)
	if _got>=0 and _received>=0 and (gap==0 or gap>=32768):return
	var rows:Array=[];var mask:=0
	for i:int in int(buf[7]):
		var k:=8+i*ROW_BYTES
		var r:=[int(buf[k]),Vector3(buf.decode_float(k+1),buf.decode_float(k+5),buf.decode_float(k+9)),float(buf.decode_s16(k+13))*PI/32760.,float(buf.decode_s16(k+15))*.01]
		if not is_row(r) or mask&(1<<int(r[0])):return
		mask|=1<<int(r[0]);rows.append(r)
	_received=now;_got=seq;receipts+=1;fleet.apply_service_frame(rows)

func receive_transit(id:int,buf:PackedByteArray)->void:
	if w==null or w.lan.role!="guest" or id!=1 or not w.lan._has_host_link() or not _enabled or (_caps&64)==0 or not is_instance_valid(transit):return
	if buf.size()>=8 and buf[4]==WalkPacket.FRAME:
		var sample:=WalkPacket.read(buf)
		if not sample.is_empty():transit.apply_walkers(sample.rows,sample.seq)
		return
	var data:=TransitPacket.read(buf)
	if not data.is_empty():transit.apply(data.rows,data.mask,data.seq)

func forget(id:int)->void:_to_send.erase(id)
