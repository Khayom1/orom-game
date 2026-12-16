extends Node
## Native local ENet experiment, not the stock protocol or actual seat grant.
const HOST_ID:=1
const REVISION:=2
const PREFIX:="LR127_ENET "
var harness: SceneTree
var role := ""
var scope := ""
var expected_sha := ""
var registry: Array = []
var indexed := {}
var expected_responses := {}
var by_id := {}
var received := 0
var receive_holds := 0
var host_reads := 0
var host_holds := 0
var last_sequence := {}
var connected_id := 0
var ended := false
var live_adapter: RefCounted
var live_bodies: Dictionary={}
var live_samples := 0
var read_speed_min := 120.0

func _active_candidate() -> bool:
 return scope=="detached_isolated_candidate"

func _mount_host_live(config: Dictionary) -> bool:
 var resource: Resource=load(config.adapter)
 if not resource is Script:
  return false
 live_adapter=resource.new()
 var floor:=StaticBody3D.new()
 var collision:=CollisionShape3D.new()
 var box:=BoxShape3D.new()
 box.size=Vector3(1000,.8,500)
 collision.shape=box
 floor.add_child(collision)
 floor.position.y=-.4
 floor.collision_layer=1
 floor.collision_mask=2
 add_child(floor)
 for i in config.instances.size():
  if i%2==0:
   await harness.physics_frame
  var row: Dictionary=config.instances[i]
  var car: RigidBody3D=live_adapter.spawn(row)
  if car==null:
   return false
  car.position=Vector3((i-11.5)*10.0,live_adapter.spawn_height(car),0)
  add_child(car)
  live_bodies[row.instance_id]=car
 for i in 125:
  await harness.physics_frame
 for car: RigidBody3D in live_bodies.values():
  if not live_adapter.set_control(car,.77,0.0,0.0,false,0.0):
   return false
 for tick in 100:
  await harness.physics_frame
  if tick%5!=0:
   continue
  var all_moving:=true
  for car: RigidBody3D in live_bodies.values():
   var k: Dictionary=live_adapter.observe(car)
   if float(k.get("forward_speed_m_s",0.0))<.65:
    all_moving=false
  if all_moving:
   return live_bodies.size()==registry.size()
 return false

func _live_read(key: String) -> Dictionary:
 if not _active_candidate() or not live_bodies.has(key):
  return {}
 var x: Dictionary=live_adapter.observe(live_bodies[key])
 return {"id":key,"physics_sample":x.sample,"forward_speed_m_s":x.forward_speed_m_s,
  "rpm":x.engine_rpm,"gear":x.gear,"grounded_wheels":x.contact_count,"fuel_ml":x.fuel_ml,
  "scope":"live_detached_solver_read_only"}

func _valid_live(data: Variant,key: String) -> bool:
 if not data is Dictionary or data.size()!=8 or data.get("id")!=key or data.get("scope")!="live_detached_solver_read_only":
  return false
 for f in ["physics_sample","forward_speed_m_s","rpm","grounded_wheels","gear","fuel_ml"]:
  if typeof(data.get(f)) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(data[f])):
   return false
 return data.physics_sample>0 and data.forward_speed_m_s>.4 and data.rpm>120 and data.gear>=1 and data.grounded_wheels>=3 and data.fuel_ml>0


func prepare(root_tree: SceneTree,which: String,port: int,config: Dictionary) -> void:
 harness=root_tree
 role=which
 scope=config.scope
 expected_sha=config.wire_sha256
 if role=="host":
  registry=config.wire_rows
  for r in registry:
   indexed[r.instance_id]=r
  if indexed.size()!=registry.size() or _digest(registry)!=expected_sha or registry.size()<21:
   _end(false,"host fixture registry",{})
   return
 if role=="host" and _active_candidate() and not await _mount_host_live(config):
  _end(false,"actual detached native host did not launch all bodies",{})
  return
 var api:=get_multiplayer()
 var peer:=ENetMultiplayerPeer.new()
 var code:=ERR_UNAVAILABLE
 if role=="host":
  peer.set_bind_ip("127.0.0.1")
  code=peer.create_server(port,2)
  api.peer_connected.connect(_connected)
 else:
  code=peer.create_client("127.0.0.1",port)
  api.connection_failed.connect(func():_end(false,"client connection_failed",{}))
 if code!=OK:
  _end(false,"loopback ENet initialization %s"%code,{})
  return
 api.multiplayer_peer=peer
 if role=="host":
  print("LR127_ENET_LISTENING")
 harness.create_timer(12.0).timeout.connect(func():_end(false,"loopback timeout",{}))

func _digest(x: Array) -> String:
 return JSON.stringify(x,"",true).sha256_text()

func _connected(id: int) -> void:
 if connected_id!=0:
  _end(false,"unexpected second peer",{})
  return
 connected_id=id
 receive_snapshot.rpc_id(id,registry,REVISION,expected_sha)

@rpc("authority","call_remote","reliable")
func receive_snapshot(rows: Array, revision: int, digest: String) -> void:
 if role!="client" or get_multiplayer().get_remote_sender_id()!=HOST_ID or digest!=expected_sha or digest!=_digest(rows) or revision!=REVISION:
  _end(false,"unverified snapshot revision or sender",{})
  return
 var ids: Dictionary={}
 var plates: Dictionary={}
 var keys: Dictionary={}
 var seq:=1
 for row in rows:
  if not row is Dictionary or ids.has(row.instance_id) or plates.has(row.fictional_plate):
   _end(false,"duplicate received identity",{})
   return
  ids[row.instance_id]=true
  plates[row.fictional_plate]=true
  keys[row.model_key]=true
  by_id[row.instance_id]=row
  expected_responses[seq]={"code":"READ_ONLY_BRIEF","id":row.instance_id}
  readback.rpc_id(HOST_ID,seq,revision,row.instance_id,"inspect")
  seq+=1
 if rows.size()<21 or keys.size()<8:
  _end(false,"client fleet coverage",{})
  return
 var first: Dictionary=rows[0]
 expected_responses[seq]={"code":"STALE_REGISTRY_REVISION"}
 readback.rpc_id(HOST_ID,seq,revision-1,first.instance_id,"inspect")
 seq+=1
 expected_responses[seq]={"code":"UNKNOWN_INSTANCE_ID"}
 readback.rpc_id(HOST_ID,seq,revision,first.fictional_plate,"inspect")
 seq+=1
 expected_responses[seq]={"code":"WRITER_NOT_ADMITTED"}
 readback.rpc_id(HOST_ID,seq,revision,first.instance_id,"claim_seat")
 # Repeat this exact sequence and require explicit replay denial too.
 expected_responses[-seq]={"code":"REPLAYED_SEQUENCE"}
 readback.rpc_id(HOST_ID,seq,revision,first.instance_id,"inspect")

@rpc("any_peer","call_remote","reliable")
func readback(seq: int, revision: int, key: String, action: String) -> void:
 if role!="host":
  return
 var sender:=get_multiplayer().get_remote_sender_id()
 if sender!=connected_id or sender<=HOST_ID or seq<=0:
  _end(false,"unregistered peer",{})
  return
 if seq<=last_sequence.get(sender,0):
  host_holds+=1
  receive_reply.rpc_id(sender,-seq,{"code":"REPLAYED_SEQUENCE"})
  return
 last_sequence[sender]=seq
 var reply: Dictionary={}
 if revision!=REVISION:
  reply["code"]="STALE_REGISTRY_REVISION"
 elif action!="inspect":
  reply["code"]="WRITER_NOT_ADMITTED"
 elif not indexed.has(key):
  reply["code"]="UNKNOWN_INSTANCE_ID"
 else:
  reply={"code":"READ_ONLY_BRIEF","row":indexed[key]}
  if _active_candidate():
   var observed:=_live_read(key)
   if not _valid_live(observed,key):
    _end(false,"native host observation held",{})
    return
   reply["live"]=observed
   live_samples+=1
   read_speed_min=minf(read_speed_min,float(observed.forward_speed_m_s))
 if reply.code=="READ_ONLY_BRIEF":
  host_reads+=1
 else:
  host_holds+=1
 receive_reply.rpc_id(sender,seq,reply)

@rpc("authority","call_remote","reliable")
func receive_reply(seq: int, reply: Dictionary) -> void:
 if role!="client" or get_multiplayer().get_remote_sender_id()!=HOST_ID or not expected_responses.has(seq):
  _end(false,"unexpected response identity",{})
  return
 var wanted: Dictionary=expected_responses[seq]
 if reply.get("code")!=wanted.code:
  _end(false,"unexpected response reason",{})
  return
 if wanted.code=="READ_ONLY_BRIEF":
  var row: Variant=reply.get("row")
  if not row is Dictionary or row.get("instance_id")!=wanted.id or row!=by_id[wanted.id]:
   _end(false,"wrong immutable brief",{})
   return
  if _active_candidate():
   var live: Variant=reply.get("live")
   if not _valid_live(live,wanted.id):
    _end(false,"actual solver readback invalid",{})
    return
   live_samples+=1
   read_speed_min=minf(read_speed_min,float(live.forward_speed_m_s))
  received+=1
 else:
  if reply.size()!=1:
   _end(false,"negative response exposed a row",{})
   return
  receive_holds+=1
 expected_responses.erase(seq)
 if expected_responses.is_empty():
  client_done.rpc_id(HOST_ID,received,receive_holds,expected_sha)

@rpc("any_peer","call_remote","reliable")
func client_done(reads: int, holds: int, digest: String) -> void:
 if (role!="host" or get_multiplayer().get_remote_sender_id()!=connected_id or
   reads!=registry.size() or holds!=4 or host_reads!=reads or host_holds!=holds or
   digest!=expected_sha or _digest(registry)!=expected_sha):
  _end(false,"readback tally or changed host registry",{})
  return
 result_done.rpc_id(connected_id,reads,holds,digest)
 # Leave the local transport enough time to flush the final reliable packet.
 harness.create_timer(.24).timeout.connect(func():
  _end(true,"",{"immutable_registry_sha256":digest,"briefs":reads,"holds":holds,"real_client":true})
 )

@rpc("authority","call_remote","reliable")
func result_done(reads: int, holds: int, digest: String) -> void:
 if (role!="client" or get_multiplayer().get_remote_sender_id()!=HOST_ID or
   reads!=received or holds!=receive_holds or digest!=expected_sha or holds!=4):
  _end(false,"receipt mismatch",{})
  return
 _end(true,"",{"immutable_registry_sha256":digest,"briefs":reads,"holds":holds,"real_host":true})

func _end(ok: bool, why: String, extra: Dictionary) -> void:
 if ended:
  return
 ended=true
 var packet={"scope":scope,"engine":Engine.get_version_info().string,"role":role,"ok":ok,"reason":why,
  "bind":"127.0.0.1","stock_wire_compatibility":false,"live_writer_or_seat_authority":false,
  "external_peer_used":false,"native_live_physics_observations":live_samples,
  "minimum_transferred_forward_speed_m_s":read_speed_min if live_samples>0 else null,
  "drive_controls_replicated":false}
 packet.merge(extra)
 print(PREFIX+JSON.stringify(packet))
 harness.quit(0 if ok else 2)
