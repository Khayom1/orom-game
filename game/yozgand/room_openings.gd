extends "res://game/yozgand/solo_openings.gd"
## House leaves belong to this mounted room, never the Solo save. One host
## sweeps the native leaf; clients only apply accepted poses to art + collider.
const MAGIC:=0x314f524f # ORO1, envelopes are fixed-size little-endian primitives.
const COUNT:=5
const HELLO:=0
const ASK:=1
const FRAME:=2
const CONTACT_LAYER:=1<<22
var lan:Node
var api:SceneMultiplayer
var valid_catalog:=false
var ready_guest:=false
var peers:Dictionary={}
var proxies:Dictionary={}
var last_frame:=PackedByteArray()
var rx_seq:=-1
var seq:=0
var tick_at:=0
var probe_at:=0
var pending:Dictionary={}
var last_ask:Dictionary={}

func _solo_panes()->bool:return false
func _pause_motion()->bool:return false # host's local HUD is not the room's pause switch

func setup(host:CanvasLayer)->void:
	super.setup(host)
	lan=host.game.lan
	api=lan._api
	valid_catalog=leaves.size()==COUNT
	var addresses:=[121,123,121,122,130]
	for i in mini(COUNT,leaves.size()):
		valid_catalog=valid_catalog and leaves[i].address==addresses[i] and bool(leaves[i].window)==(i==2)
		leaves[i].query.collision_mask |= CONTACT_LAYER
	if not valid_catalog:return
	api.peer_packet.connect(_packet)
	set_process(true)

func _available()->bool:
	return valid_catalog and is_instance_valid(lan) and lan.phase=="playing" and (lan.role=="host" or ready_guest) and super._available()

func _new(op:int,size:int)->PackedByteArray:
	var d:=PackedByteArray();d.resize(size);d.encode_u32(0,MAGIC);d[4]=op;return d
func _send(d:PackedByteArray,id:int)->void:
	api.send_bytes(d,id,MultiplayerPeer.TRANSFER_MODE_RELIABLE,0)

func _packet(id:int,d:PackedByteArray)->void:
	if d.size()<5 or d.size()>29 or d.decode_u32(0)!=MAGIC or not valid_catalog or lan.phase!="playing":return
	if lan.role=="host":
		var slot:int=lan._active_source(id)
		if slot<1:return
		if d[4]==HELLO and d.size()==5:
			if not peers.has(id):
				peers[id]=slot
				_send(_frame(),id)
		elif d[4]==ASK and d.size()==7 and peers.has(id) and d[5]<COUNT and d[6]<=1:
			var now:=Time.get_ticks_msec()
			if now-int(last_ask.get(id,-1000))<240:return
			last_ask[id]=now
			pending[id]=Vector2i(d[5],d[6])
	elif lan.role=="guest" and id==1 and d[4]==FRAME and d.size()==24:
		var serial:int=d.decode_u32(5)
		if serial<=rx_seq:return
		for i in COUNT:
			if d[11+3*i]>15:return
		rx_seq=serial;ready_guest=true
		for i in COUNT:
			var r:Dictionary=leaves[i];var b:AnimatableBody3D=r.body
			var progress:=float(d.decode_u16(9+i*3))/65535.;var flags:=int(d[11+i*3])
			var pose:=lerpf(float(r.closed),float(r.opened),progress)
			if r.get("slider",false):b.get_parent()._slide(pose)
			else:b.rotation.y=pose
			r.goal_open=(flags&1)!=0;r.moving=(flags&2)!=0;r.blocked=(flags&4)!=0;r.stream_paused=(flags&8)!=0
			r.retry_closed_opening=r.blocked and r.goal_open and progress<=.00002
		_refresh_time=0.

func _frame()->PackedByteArray:
	var d:=_new(FRAME,24);d.encode_u32(5,seq)
	for i in COUNT:
		var r:Dictionary=leaves[i];var b:AnimatableBody3D=r.body
		var pose:=b.position.x if r.get("slider",false) else b.rotation.y
		var progress:=clampf(inverse_lerp(float(r.closed),float(r.opened),pose),0.,1.)
		d.encode_u16(9+i*3,roundi(progress*65535.))
		d[11+i*3]=int(r.goal_open)|(int(r.moving)<<1)|(int(r.blocked)<<2)|(int(r.stream_paused)<<3)
	return d

func input_action(action:StringName)->bool:
	if action!=ACTION:return false
	if not _available() or session.visit_controls.context_action!=ACTION:return true
	var i:=_nearest()
	if i<0 or i!=candidate:return true
	if lan.role=="host":_start_native(i)
	elif ready_guest:
		var d:=_new(ASK,7);d[5]=i;d[6]=int(leaves[i].goal_open);_send(d,1)
	return true

func _process(_dt:float)->void:
	if not valid_catalog or not is_instance_valid(lan) or lan.phase!="playing":return
	var now:=Time.get_ticks_msec()
	if lan.role=="guest":
		if not ready_guest and now>=probe_at:
			probe_at=now+950;_send(_new(HELLO,5),1)
		return
	if lan.role!="host" or now<tick_at:return
	if lan._avatars.is_empty() and peers.is_empty() and proxies.is_empty():return
	tick_at=now+50
	_update_contacts()
	for id:int in peers.keys():
		if lan._active_source(id)<1:
			peers.erase(id);pending.erase(id);last_ask.erase(id)
	for id:int in pending.keys():
		var v:Vector2i=pending[id]
		var slot:int=lan._active_source(id)
		if not lan._avatars.has(slot):continue
		var avatar:Dictionary=lan._avatars[slot]
		if now-int(avatar.ms)>900 or int(avatar.seq)<0 or (int(avatar.flags)&27)!=0 or ((int(avatar.flags)>>5)&7)!=0:continue
		if v.y!=int(leaves[v.x].goal_open) or _nearest_origin(avatar.goal+Vector3.UP*1.37,RID())!=v.x:continue
		_start_native(v.x)
	pending.clear()
	if peers.is_empty():return
	var d:=_frame()
	# Compare payload only. Ordered reliable updates stop when last safe pose rests.
	if d.slice(9)==last_frame:return
	last_frame=d.slice(9);seq+=1;d.encode_u32(5,seq)
	for id:int in peers:_send(d,id)

func _update_contacts()->void:
	var homes=session.world.family_layer
	var foci:Array[Vector2]=[]
	for slot:int in lan._avatars:
		var r:Dictionary=lan._avatars[slot]
		if int(r.seq)<0:continue
		var foot:Vector3=r.goal
		# If a live peer stops sending, conservatively retain its last occupied
		# spot until it leaves the roster rather than closing a door through it.
		foci.append(Vector2(foot.x,foot.z))
		if (int(r.flags)&8)!=0:
			if proxies.has(slot):proxies[slot].collision_layer=0
			continue
		if not proxies.has(slot):
			var body:=StaticBody3D.new();body.name="RoomDoorOccupant%d"%slot;body.collision_mask=0;body.collision_layer=CONTACT_LAYER
			var col:=CollisionShape3D.new();var cap:=CapsuleShape3D.new()
			var native:=session.visitor.collision_shape.shape as CapsuleShape3D
			cap.radius=native.radius;cap.height=session.visitor._standing_height
			col.shape=cap;col.position.y=cap.height*.5;body.add_child(col);session.world.add_child(body);proxies[slot]=body
		var body:StaticBody3D=proxies[slot];body.collision_layer=CONTACT_LAYER;body.global_position=foot
		var col:=body.get_child(0) as CollisionShape3D
		var cap:=col.shape as CapsuleShape3D
		var crouch:=float((int(r.flags)&lan.CROUCH_MASK)>>lan.CROUCH_SHIFT)/15.
		var height:=lerpf(float(session.visitor._standing_height),preload("res://game/yozgand/crouch_motion.gd").LOW_HEIGHT,crouch)
		if not is_equal_approx(cap.height,height):cap.height=height;col.position.y=height*.5
	for slot:int in proxies.keys():
		if not lan._avatars.has(slot):
			proxies[slot].queue_free();proxies.erase(slot)
	# The host's standing collider needn't be nearby: allow remote-only
	# house contact, but don't wake distant houses untouched by the feature.
	var changed:bool=homes.room_opening_focus.size()!=foci.size()
	if not changed:
		for i in foci.size():
			if foci[i].distance_squared_to(homes.room_opening_focus[i])>=16.:changed=true;break
	if changed:
		homes.room_opening_focus=foci
		var at:Vector3=session.visitor.global_position;homes.set_collision_focus(at.x,at.z)

func _physics_process(dt:float)->void:
	if not valid_catalog or lan.role!="host":return
	super._physics_process(dt)
	# A remote capsule or a native prop may block the very first sample too:
	# pressing again once it clears must retry opening, not 'close' a shut leaf.
	for r in leaves:
		if r.blocked and r.goal_open and not r.window:
			var b:AnimatableBody3D=r.body
			if is_equal_approx(b.position.x if r.get("slider",false) else b.rotation.y,r.closed):r.retry_closed_opening=true
