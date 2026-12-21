extends RefCounted
## Optional private district traffic. The transport adapter drives the cars on
## the host; only tiny route samples (not RPCs, meshes or drive commands) travel.
const PATH := "res://game/yozgand/room_road_traffic.gd"
const CAP := 64
const KIND := 6
const MAGIC := 0x3143564f
const STEP_MS := 250
const TTL_MS := 1350
const ROW := 9
var room:Node
var sent:=0
var received:=0
var next_ms:=0
var seq:=0
var last:=-1
var last_ms:=-1
var had:={}
func clear()->void:
	if is_instance_valid(room):
		room.set_physics_process(false);room._clear();room.queue_free()
	room=null;sent=0;received=0;next_ms=0;seq=0;last=-1;last_ms=-1;had.clear()

func tick(w:RefCounted,now:int)->void:
	if (w.features()&CAP)==0 or not is_instance_valid(w.services.world) or w.minutes()<0.:
		if is_instance_valid(room):clear()
		return
	if not is_instance_valid(room):
		room=w.services.attach(PATH,"SharedRegionalCommuters")
		if not is_instance_valid(room):return
	if w.lan.role!="host":
		if last_ms>=0 and now-last_ms>TTL_MS:
			room.apply_road_frame([]);last_ms=-1;last=-1
		return
	if now<next_ms:return
	next_ms=now+STEP_MS
	var viewers:={}
	for id:int in w.peers:
		var slot:int=w.lan._active_source(id)
		if slot<=0 or not w.lan._avatars.has(slot):continue
		var peer:Dictionary=w.lan._avatars[slot]
		if peer.seq>=0 and now-int(peer.ms)<TTL_MS:viewers[id]=peer.goal
	room.set_road_observers(viewers.values())
	seq=(seq+1)&65535
	for id:int in viewers:
		var rows:Array=room.capture_road_frame(viewers[id])
		if rows.is_empty() and not had.get(id,false):continue
		had[id]=not rows.is_empty()
		var data:=pack(rows,seq)
		if not data.is_empty() and w.api.send_bytes(data,id,MultiplayerPeer.TRANSFER_MODE_UNRELIABLE,0)==OK:sent+=1

static func pack(rows:Array,order:int)->PackedByteArray:
	var b:=PackedByteArray()
	if rows.size()>2:return b
	b.resize(8+ROW*rows.size());b.encode_u32(0,MAGIC);b[4]=KIND;b.encode_u16(5,order);b[7]=rows.size()
	for i in rows.size():
		var r:Array=rows[i];var k:=8+ROW*i
		b.encode_s32(k,int(r[0]));b[k+4]=int(r[1])
		# Station in eighths of a metre (up to 8191.875m), speed mm/s.
		if float(r[2])<0. or float(r[2])>8191.875:return PackedByteArray()
		b.encode_u16(k+5,roundi(float(r[2])*8.));b.encode_u16(k+7,roundi(float(r[3])*1000.))
	return b

func apply(w:RefCounted,id:int,b:PackedByteArray,now:int)->void:
	if w.lan.role!="guest" or id!=1 or not w.lan._has_host_link() or (w.features()&CAP)==0 or not is_instance_valid(room) or not room.route.ready:return
	if b.size()<8 or b[7]>2 or b.size()!=8+ROW*int(b[7]):return
	var order:=b.decode_u16(5);var gap:=posmod(order-last,65536)
	if last>=0 and last_ms>=0 and (gap==0 or gap>=32768):return
	var rows:Array=[];var seen:={}
	for i in int(b[7]):
		var k:=8+i*ROW;var trip:=b.decode_s32(k);var direction:=int(b[k+4]);var station:=float(b.decode_u16(k+5))/8.;var speed:=float(b.decode_u16(k+7))*.001
		if direction>1 or seen.has(trip) or speed>12. or not room._valid_id(trip,direction):return
		var route:RefCounted=room.route.outbound if direction==0 else room.route.inbound
		if station>float(route.limit_m)+.063:return
		rows.append([trip,direction,minf(station,float(route.limit_m)),speed]);seen[trip]=true
	room.apply_road_frame(rows);last=order;last_ms=now;received+=1
