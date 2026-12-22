extends Node
const Ducks = preload("res://game/shore_ducks.gd")
var ducks: Node3D
const Rural=preload("res://game/rural_layout.gd")
## One finite stone body per world, host-owned physics and exclusive LAN claims.
## The original interaction's authored contact event remains the pickup/release
## commit point. Clients never predict a free rigid body's physical trajectory.
signal claim_result(peer_id: int, stone_id: int, accepted: bool, reason: String)
signal ownership_changed(stone_id: int, peer_id: int)
const MAX_STONES := 32
const MAX_BIRDS := 16
const CLAIM_TIMEOUT_MS := 5000
const STALE_PEER_MS := 3000
const PICKUP_REACH := 1.16
var game: Node3D
var product: Node
var lan: Node
var interaction: Node
var stones: Array[RigidBody3D]=[]
var birds: Array[Node3D]=[]
var replica := false
var metrics := {"claims":0,"denied":0,"contacts":0,"releases":0,"timeouts":0,"snapshots":0,"splashes":0,"rejected_packets":0}
var _claims: Array[Dictionary]=[]
var _targets: Array[Dictionary]=[]
var _bird_targets: Array[Dictionary]=[]
var _splash: Array[Dictionary]=[]
var _seen_splash: Array[int]=[]
var _sequence := 0
var _revision := 0
var _nonce := 0
var _pending_id := -1
var _pending_nonce := 0
var _pending_at := 0
var _pending_release := -1
var _request_times := {}
var _bird_clock := 0.0
var _bird_sample_age: Array[float] = []
var _last_state := "offline"
var _paused := false
var _received_baseline := false

func setup(world: Node3D, world_product: Node) -> void:
	name="SharedObjects"
	game=world;product=world_product;lan=product.lan;interaction=game.interaction
	for child in game.stones.get_children():
		if child is RigidBody3D and child.is_in_group("orom_stone") and stones.size()<MAX_STONES:
			var index:=stones.size()
			stones.append(child);_claims.append(_empty_claim());_targets.append({})
			_splash.append({"serial":0,"at":Vector2.ZERO,"power":0.0});_seen_splash.append(0)
			child.set_meta("shared_stone_id",index)
			child.touched_water.connect(_water_event.bind(index))
	for bird in game.life.birds:
		if birds.size()>=MAX_BIRDS:break
		birds.append(bird);_bird_targets.append({});_bird_sample_age.append(0.0)
	game.life.bird_observer_provider = bird_authority_observers
	if game.get("rural_fauna") != null:
		ducks = Ducks.new()
		add_child(ducks)
		ducks.setup(game)
	interaction.item_available=item_available
	interaction.performed.connect(_performed)
	lan.peer_left.connect(_peer_left)
	role_changed(lan.state=="connected")

func _empty_claim() -> Dictionary:
	return {"owner":0,"token":0,"phase":"free","deadline":0,"revision":0}

func _connected() -> bool:return lan!=null and lan.is_connected_session()
func _host() -> bool:return _connected() and lan.is_host()
func _local_id() -> int:return int(lan.local_peer_id()) if _connected() else 1
func stone_id(stone: Node) -> int:return stones.find(stone)
func owner_of(index: int) -> int:return int(_claims[index].owner) if index>=0 and index<_claims.size() else 0

func item_available(stone: Node3D, _actor: Node3D) -> bool:
	if not _connected():return true
	var index:=stone_id(stone)
	if index<0:return false
	if interaction.pending_action==&"pickup" and interaction.pending_stone==stone:
		return owner_of(index)==_local_id() and _claims[index].phase=="reserved"
	return owner_of(index) in [0,_local_id()] and (owner_of(index)==0 or _claims[index].phase=="reserved")

func handle_action(action: StringName) -> bool:
	if not _connected():return false
	if action==&"pickup":
		if interaction.busy:return true
		interaction.refresh_context()
		if interaction.action!=&"pickup":return true
		var index:=stone_id(interaction.target)
		if index>=0:request_pickup(index)
		return true
	if action in [&"throw",&"secondary"] and is_instance_valid(interaction.held):
		var index:=stone_id(interaction.held)
		if index<0:return false
		if interaction.busy:return true
		if owner_of(index)!=_local_id() or _claims[index].phase!="held":
			_notice("Тасдиқи мизбонро интизор шавед.");return true
		var kind:="throw" if action==&"throw" else "place"
		if _host():_begin_release(_local_id(),index,int(_claims[index].token),kind)
		else:_request_begin_release.rpc_id(1,index,int(_claims[index].token),kind)
		# Ordinary execute() starts the original animation; contact arrives via
		# the performed signal. No physical release happens on this input edge.
		return false
	return false

func request_pickup(index: int) -> bool:
	if not _connected() or index<0 or index>=stones.size() or interaction.busy or is_instance_valid(interaction.held):return false
	if not game.player.enabled or game.player.swimming or game.player.sitting:return false
	if _host():
		var grant:=_reserve(_local_id(),index)
		claim_result.emit(_local_id(),index,bool(grant.ok),str(grant.reason))
		if not grant.ok:_notice(grant.reason);return false
		_begin_local_pickup(index)
		return true
	if _pending_id>=0:return false
	_nonce+=1;_pending_nonce=_nonce;_pending_id=index;_pending_at=Time.get_ticks_msec()
	interaction.busy=true;interaction.refresh_context()
	_request_claim.rpc_id(1,index,_pending_nonce)
	return true

func _begin_local_pickup(index: int) -> void:
	interaction.busy=false
	if not game.player.enabled or game.player.swimming or game.player.sitting:
		_cancel_local_reservation(index);return
	var stone:=stones[index]
	stone.held=false
	interaction.pending_stone=stone
	interaction._set_hand_target(stone.global_position)
	interaction._start_action(&"pickup")

func _reserve(peer_id: int, index: int) -> Dictionary:
	var reason:=_validate_pickup(peer_id,index)
	if not reason.is_empty():metrics.denied+=1;return {"ok":false,"reason":reason}
	for claim in _claims:
		if int(claim.owner)==peer_id:return {"ok":false,"reason":"Аввал санги дар дастбударо гузоред."}
	_sequence+=1;_revision+=1
	_claims[index]={"owner":peer_id,"token":_sequence,"phase":"reserved","deadline":Time.get_ticks_msec()+CLAIM_TIMEOUT_MS,"revision":_revision}
	metrics.claims+=1
	ownership_changed.emit(index,peer_id)
	_remote_action(peer_id,index,"pickup")
	return {"ok":true,"reason":"","token":_sequence,"revision":_revision}

func _validate_pickup(peer_id: int, index: int, contact:=false) -> String:
	if index<0 or index>=stones.size():return "Санг дастрас нест."
	if not _peer_exists(peer_id):return "Пайваст қатъ шуд."
	if not contact and owner_of(index)!=0:return "Ин сангро каси дигар гирифтааст."
	var state:=_actor_state(peer_id)
	if state.is_empty():return "Ҳолати бозигар нав нашудааст."
	if str(state.pose) in ["swim","jump","sit","drive","phone"]:return "Аввал дар назди санг истед."
	var at:Vector3=state.position
	var stone:=stones[index]
	if at.distance_to(stone.global_position)>PICKUP_REACH:return "Ба санг наздиктар шавед."
	if stone.linear_velocity.length()>0.8 or (stone.held and not (contact and peer_id==_local_id())):return "Аввал санг бояд ором шавад."
	if game.has_method("_shore_height"):
		var ground:float=game._shore_height(at.x,at.z)
		if absf(at.y-ground)>0.55 or ground< -0.30:return "Барои гирифтан ба замин бароед."
	if not _line_clear(peer_id,at+Vector3.UP,stone.global_position,stone):return "Миёни шумо ва санг монеа ҳаст."
	return ""

func _actor_state(peer_id: int) -> Dictionary:
	if peer_id==_local_id():
		return {"position":game.player.global_position,"yaw":game.player.yaw,"pose":product._pose()}
	var state:Dictionary=lan.player_states.get(peer_id,{})
	if state.is_empty() or Time.get_ticks_msec()-int(state.get("host_tick",0))>STALE_PEER_MS:return {}
	return state

# The local player is already sampled by Bird. No avatar interpolation,
# profile data, unapproved RPC row or stale map location enters perception.
func bird_authority_observers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if replica or not _host():
		return result
	for key in lan.peers:
		if result.size() >= lan.MAX_PLAYERS - 1:
			break
		if typeof(key) != TYPE_INT or key <= 0 or key == _local_id():
			continue
		var row := _actor_state(key)
		if not row.has("host_tick") or int(row.host_tick) > Time.get_ticks_msec():
			continue
		if not row.get("position") is Vector3 or not row.position.is_finite():
			continue
		if not row.get("velocity") is Vector3 or not row.velocity.is_finite():
			continue
		result.append({"peer_id": key, "position": row.position, "velocity": row.velocity})
	return result

func _peer_exists(peer_id: int) -> bool:
	return peer_id>0 and (peer_id==_local_id() or lan.peers.has(peer_id))

func _actor(peer_id: int) -> Node3D:
	return game.player if peer_id==_local_id() else product.remote_guests.get(peer_id,null)

func _line_clear(peer_id: int, from: Vector3, to: Vector3, candidate: Node3D) -> bool:
	var query:=PhysicsRayQueryParameters3D.create(from,to,1|4|16)
	var actor:=_actor(peer_id)
	if actor is CollisionObject3D:query.exclude=[actor.get_rid()]
	var hit:=game.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider==candidate or candidate.is_ancestor_of(hit.collider) or (hit.position as Vector3).distance_to(to)<0.14

func _allowed(peer_id: int, kind: String, interval:=120) -> bool:
	var key:=str(peer_id)+":"+kind
	var now:=Time.get_ticks_msec()
	if now-int(_request_times.get(key,-10000))<interval:return false
	_request_times[key]=now
	return true

@rpc("any_peer","call_remote","reliable",2)
func _request_claim(index: int, nonce: int) -> void:
	var peer_id:=multiplayer.get_remote_sender_id()
	if not _host() or not _peer_exists(peer_id) or not _allowed(peer_id,"claim"):return
	var result:=_reserve(peer_id,index)
	claim_result.emit(peer_id,index,bool(result.ok),str(result.reason))
	_receive_claim.rpc_id(peer_id,index,nonce,bool(result.ok),int(result.get("token",0)),int(result.get("revision",0)),str(result.reason))

@rpc("authority","call_remote","reliable",2)
func _receive_claim(index: int, nonce: int, accepted: bool, token: int, revision: int, reason: String) -> void:
	if not replica or not _connected():return
	claim_result.emit(_local_id(),index,accepted,reason)
	if not accepted:metrics.denied+=1
	if index!=_pending_id or nonce!=_pending_nonce:
		if accepted:_request_cancel.rpc_id(1,index,token)
		return
	_pending_id=-1;interaction.busy=false
	if not accepted:_notice(reason);interaction.refresh_context();return
	if index<0 or index>=stones.size():return
	_claims[index]={"owner":_local_id(),"token":token,"phase":"reserved","deadline":Time.get_ticks_msec()+CLAIM_TIMEOUT_MS,"revision":revision}
	_begin_local_pickup(index)

func _performed(kind: StringName, target: Node3D) -> void:
	if not _connected() or kind not in [&"pickup",&"throw",&"place"]:return
	var index:=stone_id(target)
	if index<0:return
	var token:=int(_claims[index].token)
	if owner_of(index)!=_local_id():
		if replica:_clear_local_hand(index)
		return
	if kind==&"pickup":
		if _host():_confirm_pickup(_local_id(),index,token)
		else:_request_contact.rpc_id(1,index,token)
	else:
		if _host():_finish_release(index)
		else:
			_pending_release=index
			target.freeze=true;target.collision_layer=0;target.collision_mask=0
			var direction:Vector3=-game.player.camera.global_basis.z
			_request_release.rpc_id(1,index,token,kind==&"throw",direction)

func _confirm_pickup(peer_id: int, index: int, token: int) -> bool:
	if not _claim_matches(peer_id,index,token,"reserved"):metrics.rejected_packets+=1;return false
	var reason:="" if peer_id==_local_id() and interaction.held==stones[index] else _validate_pickup(peer_id,index,true)
	if not reason.is_empty():_drop_claim(index,reason);return false
	_revision+=1;_claims[index].phase="held";_claims[index].deadline=0;_claims[index].revision=_revision
	stones[index].pick_up()
	metrics.contacts+=1
	return true

@rpc("any_peer","call_remote","reliable",2)
func _request_contact(index: int, token: int) -> void:
	var peer_id:=multiplayer.get_remote_sender_id()
	if not _host() or not _peer_exists(peer_id) or not _allowed(peer_id,"contact"):return
	_confirm_pickup(peer_id,index,token)

func _claim_matches(peer_id: int, index: int, token: int, phase: String="") -> bool:
	return index>=0 and index<_claims.size() and owner_of(index)==peer_id and int(_claims[index].token)==token and (phase.is_empty() or _claims[index].phase==phase)

func _begin_release(peer_id: int, index: int, token: int, kind: String) -> bool:
	if not _claim_matches(peer_id,index,token,"held") or kind not in ["throw","place"]:metrics.rejected_packets+=1;return false
	_revision+=1;_claims[index].phase="releasing";_claims[index].deadline=Time.get_ticks_msec()+CLAIM_TIMEOUT_MS;_claims[index].revision=_revision
	_remote_action(peer_id,index,kind)
	return true

@rpc("any_peer","call_remote","reliable",2)
func _request_begin_release(index: int, token: int, kind: String) -> void:
	var peer_id:=multiplayer.get_remote_sender_id()
	if not _host() or not _peer_exists(peer_id) or not _allowed(peer_id,"begin_release"):return
	_begin_release(peer_id,index,token,kind)

@rpc("any_peer","call_remote","reliable",2)
func _request_release(index: int, token: int, throwing: bool, direction: Vector3) -> void:
	var peer_id:=multiplayer.get_remote_sender_id()
	if not _host() or not _peer_exists(peer_id) or not _allowed(peer_id,"release"):return
	if not _claim_matches(peer_id,index,token,"releasing") or not direction.is_finite() or direction.length()<0.5 or direction.length()>1.5:
		metrics.rejected_packets+=1;return
	var state:=_actor_state(peer_id)
	if state.is_empty():_drop_claim(index,"Пайваст қатъ шуд.");return
	var at:=_safe_hand(peer_id,index,state)
	var launch:=direction.normalized()*12.0+Vector3.UP*1.7 if throwing else direction.normalized()*0.25
	stones[index].release(at,launch)
	_finish_release(index)

func _safe_hand(peer_id: int, index: int, state: Dictionary) -> Transform3D:
	var body:Vector3=state.position
	var facing:=Basis(Vector3.UP,float(state.yaw))
	var at:=Transform3D(facing,body+Vector3.UP*1.15+facing*Vector3(0.22,0,-0.40))
	var actor:=_actor(peer_id)
	if actor!=null and actor.get("avatar")!=null:
		var actual:Transform3D=actor.avatar.get_hand_transform()
		if actual.origin.is_finite() and actual.origin.distance_to(body)<2.0:at=actual.orthonormalized()
	var start:=body+Vector3.UP*1.05
	var motion:Vector3=at.origin-start
	if motion.length()>1.0:at.origin=start+motion.normalized();motion=at.origin-start
	var shape:=SphereShape3D.new();shape.radius=0.078
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.transform=Transform3D(Basis.IDENTITY,start);query.motion=motion
	query.collision_mask=1|4|8|16
	var excluded:Array[RID]=[stones[index].get_rid()]
	if actor is CollisionObject3D:excluded.append(actor.get_rid())
	query.exclude=excluded
	var fraction:=game.get_world_3d().direct_space_state.cast_motion(query)
	if fraction.size()==2 and fraction[0]<1.0:at.origin=start+motion*maxf(0,fraction[0]-0.03/maxf(motion.length(),0.001))
	return at

func _finish_release(index: int) -> void:
	_revision+=1;_claims[index]=_empty_claim();_claims[index].revision=_revision
	metrics.releases+=1;ownership_changed.emit(index,0)

func _cancel_local_reservation(index: int) -> void:
	if index<0 or index>=stones.size() or owner_of(index)!=_local_id() or _claims[index].phase!="reserved":return
	if _host():_drop_claim(index,"")
	elif _allowed(_local_id(),"cancel",200):_request_cancel.rpc_id(1,index,int(_claims[index].token))

@rpc("any_peer","call_remote","reliable",2)
func _request_cancel(index: int, token: int) -> void:
	var peer_id:=multiplayer.get_remote_sender_id()
	if _host() and _peer_exists(peer_id) and _allowed(peer_id,"cancel",150) and _claim_matches(peer_id,index,token,"reserved"):_drop_claim(index,"")

func _drop_claim(index: int, reason: String) -> void:
	var owner:=owner_of(index)
	var stone:=stones[index]
	if stone.held:stone.release(stone.global_transform,Vector3.ZERO)
	if owner==_local_id():_clear_local_hand(index)
	_revision+=1;_claims[index]=_empty_claim();_claims[index].revision=_revision
	ownership_changed.emit(index,0)
	if not reason.is_empty() and owner==_local_id():_notice(reason)

func _clear_local_hand(index: int) -> void:
	if index<0 or index>=stones.size():return
	if interaction.held==stones[index]:interaction.held=null
	if interaction.pending_stone==stones[index]:
		interaction.pending_stone=null;interaction.pending_action=&"";interaction.busy=false
	if game.player.avatar!=null:game.player.avatar.set_carrying(false)
	interaction.refresh_context()

func _remote_action(peer_id: int, index: int, action: String) -> void:
	if peer_id==_local_id():return
	var actor:=_actor(peer_id)
	if actor!=null and actor.get("avatar")!=null:
		if action=="pickup":actor.avatar.set_interaction_target(stones[index].global_position)
		actor.avatar.play_action(action)

func _peer_left(peer_id: int) -> void:
	if not _host():return
	for index in stones.size():
		if owner_of(index)==peer_id:_drop_claim(index,"")
	for key in _request_times.keys():
		if str(key).begins_with(str(peer_id)+":"):_request_times.erase(key)

func _notice(message: String) -> void:
	if game.has_method("_show_subtitle"):game._show_subtitle(message,"",2.8)

func _water_event(at: Vector2, power: float, index: int) -> void:
	if replica:return
	_splash[index].serial=int(_splash[index].serial)+1;_splash[index].at=at;_splash[index].power=clampf(power,0,1)

func role_changed(is_replica: bool) -> void:
	replica=is_replica
	if ducks != null: ducks.role_changed(replica)
	var state:=str(lan.state)
	if state!=_last_state:
		if _pending_id>=0:interaction.busy=false
		_received_baseline=false;_pending_id=-1;_pending_release=-1;_request_times.clear()
		for index in stones.size():
			_claims[index]=_empty_claim();_targets[index]={}
			var stone:=stones[index]
			if not replica:
				if stone.held and interaction.held!=stone:stone.release(stone.global_transform,Vector3.ZERO)
				stone.freeze=stone.held
				stone.collision_layer=0 if stone.held else 8;stone.collision_mask=0 if stone.held else 1|4|8|16
			else:
				_clear_local_hand(index);stone.held=false;stone.freeze=true;stone.collision_mask=0
		_last_state=state
	_bird_clock = 0.0
	for index in birds.size():
		_bird_targets[index] = {}
		_bird_sample_age[index] = 0.0
		birds[index].set_simulation_authority(not replica)

func capture_state() -> Dictionary:
	var stone_rows:Array=[]
	for index in stones.size():
		var stone:=stones[index]
		var claim:=_claims[index]
		stone_rows.append({"id":index,"at":stone.global_transform,"v":stone.linear_velocity,"w":stone.angular_velocity,
			"owner":claim.owner,"token":claim.token,"phase":claim.phase,"revision":claim.revision,
			"wet":stone.submerged,"skips":stone.skips,"splash":_splash[index].duplicate()})
	var bird_rows:Array=[]
	for index in birds.size():
		var bird:=birds[index]
		bird_rows.append({"id":index,"position":bird.global_position,"rotation":bird.rotation,"heading":bird.heading,"state":bird.state,"age":bird.state_age,
			"flight_start":bird.flight_start,"flight_end":bird.flight_end,"flight_elapsed":bird.flight_elapsed,"flight_duration":bird.flight_duration,"flight_height":bird.flight_height,"landing":bird._landing_state})
	var state := {"stones":stone_rows,"birds":bird_rows,"clock":game.life.clock_seconds}
	if ducks != null: state.ducks = ducks.capture_state()
	return state

func receive_state(value: Dictionary) -> void:
	if not replica or not _connected():return
	if not value.get("stones") is Array or value.stones.size()>MAX_STONES or not value.get("birds") is Array or value.birds.size()>MAX_BIRDS:return
	for row in value.stones:
		if not row is Dictionary or not _valid_stone_row(row):continue
		var index:=int(row.id)
		if int(row.revision)<int(_claims[index].revision):continue
		var old_owner:=owner_of(index)
		var old_phase:=str(_claims[index].phase)
		_claims[index]={"owner":int(row.owner),"token":int(row.token),"phase":str(row.phase),"deadline":Time.get_ticks_msec()+CLAIM_TIMEOUT_MS,"revision":int(row.revision)}
		_targets[index]=row
		var stone:=stones[index]
		stone.freeze=true;stone.linear_velocity=row.v;stone.angular_velocity=row.w
		stone.submerged=bool(row.wet);stone.skips=int(row.skips)
		stone.held=int(row.owner)!=0 and row.phase!="reserved"
		stone.collision_layer=0 if stone.held else 8;stone.collision_mask=0
		if int(row.owner)!=_local_id() and (interaction.held==stone or interaction.pending_stone==stone):_clear_local_hand(index)
		if old_owner!=int(row.owner):ownership_changed.emit(index,int(row.owner))
		if int(row.owner)!=_local_id() and (old_owner!=int(row.owner) or old_phase!=str(row.phase)):
			if row.phase=="reserved":_remote_action(int(row.owner),index,"pickup")
		if not _received_baseline:stone.global_transform=row.at
		if row.get("splash") is Dictionary:
			var splash:Dictionary=row.splash
			if int(splash.get("serial",0))>_seen_splash[index]:
				if _received_baseline and splash.get("at") is Vector2 and splash.at.is_finite():
					game._add_ripple(splash.at,clampf(float(splash.get("power",0.3)),0,1));metrics.splashes+=1
				_seen_splash[index]=int(splash.get("serial",0))
	for row in value.birds:
		if not row is Dictionary or not _valid_bird_row(row):
			continue
		var index: int = row.id
		if _bird_targets[index].is_empty():
			birds[index].global_position = row.position
		_bird_targets[index] = row.duplicate()
		_bird_sample_age[index] = 0.0
	var clock: Variant = value.get("clock")
	if typeof(clock) in [TYPE_INT, TYPE_FLOAT] and is_finite(clock) and clock >= 0.0:
		_bird_clock = clock
	if ducks != null: ducks.receive_state(value.get("ducks"))
	_received_baseline=true;metrics.snapshots+=1

# Accept only fields already sent by capture_state; malformed rows leave
# the previous valid pose and its local presentation clock untouched.
func _valid_bird_row(row: Dictionary) -> bool:
	if typeof(row.get("id")) != TYPE_INT or row.id < 0 or row.id >= birds.size():
		return false
	if row.get("state") not in ["forage","drink","rest","alert","fly","perch"]:
		return false
	if row.get("landing") not in ["forage","drink","rest","alert","perch"]:
		return false
	for field in ["position", "rotation", "flight_start", "flight_end"]:
		if not row.get(field) is Vector3 or not row[field].is_finite():
			return false
	for field in ["heading", "age", "flight_elapsed", "flight_height", "flight_duration"]:
		if typeof(row.get(field)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(row[field]):
			return false
	return (row.age >= 0.0 and row.flight_elapsed >= 0.0 and row.flight_height >= 0.0
		and row.flight_duration > 0.0)

func _valid_stone_row(row: Dictionary) -> bool:
	var index:=int(row.get("id",-1))
	if index<0 or index>=stones.size() or not row.get("at") is Transform3D or not row.get("v") is Vector3 or not row.get("w") is Vector3:return false
	var at:Transform3D=row.at
	return Rural.contains_position(at.origin,5.0) and at.basis.is_finite() and row.v.is_finite() and row.w.is_finite() and int(row.get("owner",-1))>=0 and str(row.get("phase","")) in ["free","reserved","held","releasing"] and row.has("revision") and row.has("token") and row.has("wet") and row.has("skips")

func _physics_process(delta: float) -> void:
	if game==null or not _connected() or _paused:return
	if _pending_id>=0 and Time.get_ticks_msec()-_pending_at>CLAIM_TIMEOUT_MS:
		_pending_id=-1;interaction.busy=false;interaction.refresh_context();_notice("Мизбон ҷавоб надод.")
	for index in stones.size():
		var owner:=owner_of(index)
		var claim:=_claims[index]
		if replica:
			if _targets[index].is_empty():continue
			if interaction.held!=stones[index] and not (_pending_release==index and owner==_local_id()):
				var target:Transform3D=_targets[index].at
				stones[index].global_transform=stones[index].global_transform.interpolate_with(target,1.0-exp(-delta*18.0))
			if _pending_release==index and owner==0:_pending_release=-1
		else:
			if owner!=0 and (not _peer_exists(owner) or (owner!=_local_id() and _actor_state(owner).is_empty())):_drop_claim(index,"");continue
			if owner!=0 and int(claim.deadline)>0 and Time.get_ticks_msec()>int(claim.deadline):
				metrics.timeouts+=1;_drop_claim(index,"");continue
			if owner!=0 and owner!=_local_id() and claim.phase in ["held","releasing"]:
				var state:=_actor_state(owner)
				stones[index].global_transform=_safe_hand(owner,index,state)
		if owner==_local_id() and claim.phase=="reserved" and not interaction.busy and interaction.pending_stone==null and interaction.held!=stones[index]:_cancel_local_reservation(index)
	# Carrying is a visual pose for observers; ownership and physics stay above.
	for peer_id in product.remote_guests:
		var actor:Node3D=product.remote_guests[peer_id]
		if actor.get("avatar")==null:continue
		var carrying:=false
		for claim in _claims:
			if int(claim.owner)==int(peer_id) and claim.phase in ["held","releasing"]:carrying=true;break
		actor.avatar.set_carrying(carrying)
	if replica:_tick_birds(delta)

func _tick_birds(delta: float) -> void:
	_bird_clock+=delta
	for index in birds.size():
		var row:=_bird_targets[index]
		if row.is_empty():continue
		var bird:=birds[index]
		bird.global_position=bird.global_position.lerp(row.position,1.0-exp(-delta*15.0))
		var weight := 1.0 - exp(-delta * 15.0)
		var pose := bird.rotation.lerp(row.rotation, weight)
		pose.y = lerp_angle(bird.rotation.y, row.rotation.y, weight)
		bird.rotation = pose
		_bird_sample_age[index] += delta
		bird.heading = row.heading
		bird.state = row.state
		bird.state_age = row.age + _bird_sample_age[index]
		bird.flight_start = row.flight_start
		bird.flight_end = row.flight_end
		bird.flight_duration = row.flight_duration
		bird.flight_height = row.flight_height
		bird.flight_elapsed = row.flight_elapsed
		if row.state == "fly":
			# Only the phase advances. A replica cannot choose a landing.
			bird.flight_elapsed = minf(row.flight_elapsed + _bird_sample_age[index], row.flight_duration)
		bird._landing_state = row.landing
		bird._animate(delta,_bird_clock)

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:_paused=true
	elif what in [NOTIFICATION_APPLICATION_RESUMED,NOTIFICATION_APPLICATION_FOCUS_IN]:_paused=false
