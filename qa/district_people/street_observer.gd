extends SceneTree
## Observe stock Solo NPCs. QA-only clock and observer seeks BETWEEN samples;
## no NPC positioning, no artificial NPC creation, no destination intervention.
const Poses:={
 "yozgand_lane":[Vector3(-145,0,-16.6),Vector3(-115,0,-19.7)],
 "dehbaland_lane":[Vector3(-327.47,0,382.59),Vector3(-375,0,404)],
 "panj_street":[Vector3(3042.9,0,5507.4),Vector3(2995.9,0,5545.)],
 "panj_market":[Vector3(2860.75,0,5558.08),Vector3(2865.87,0,5576.29)]
}
const CLOCKS=[510,750,1020]
var game:Node
var s:CanvasLayer
var market:Node3D
var d:Node3D
var view:SubViewport
var cam:Camera3D
var all_rows:Array=[]
func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
 for i in n:await physics_frame
func travel(point:Vector3,target:Vector3)->void:
 var p:=Vector3(point.x,s.world.visit_floor_at(point.x,point.z)+.15,point.z)
 var t:=Vector3(target.x,s.world.visit_floor_at(target.x,target.z)+1.2,target.z)
 s.visitor.reset_motion();s.visitor.global_position=p;s.visitor.last_safe_position=p;s.visitor.velocity=Vector3.ZERO;s.world.set_visit_focus(p)
 cam.global_position=p+Vector3.UP*1.5;cam.look_at(t);cam.make_current()
func watched(p:Vector3)->bool:
 return cam.is_position_in_frustum(p+Vector3.UP*.9)
func bodies()->Dictionary:
 var rows:Dictionary={}
 for id:String in d.walkers:
  var a:CharacterBody3D=d.walkers[id]
  if is_instance_valid(a):
   rows[id]={"at":a.global_position,"instance":a.get_instance_id(),"activity":a.activity,"walked":a.distance_walked,"ground":a.is_on_floor(),"seen":watched(a.global_position),"art":is_instance_valid(a.body_art)}
 # Other genuine worker/market actor layer, kept distinct from resident IDs.
 for worker_key in market.workers:
  var a=market.workers[worker_key]
  if a is CharacterBody3D and is_instance_valid(a):
   rows["work:"+str(worker_key)]={"at":a.global_position,"instance":a.get_instance_id(),"activity":str(a.get_meta("market_duty","worker")),"walked":0.,"ground":a.is_on_floor(),"seen":watched(a.global_position),"art":true}
 return rows
func measure(region:String,minute:int)->void:
 var pair:Array=Poses[region];travel(pair[0],pair[1]);await ticks(80)
 market.clock.elapsed=float(minute-476)
 await ticks(120)
 var initial:=bodies();var points:Dictionary={};var seen_ids:Dictionary={};var all_ids:Dictionary={};var delta:Dictionary={};var acts:Dictionary={};var dup:=0;var max_speed:=0.;var watched_drop:=0;var prev:Dictionary={}
 for f in range(13):
  var now:=bodies()
  var inst:Dictionary={}
  for id in now:
   var p:Dictionary=now[id];all_ids[id]=true
   if p.seen and p.art:seen_ids[id]=true
   acts[p.activity]=int(acts.get(p.activity,0))+1
   if inst.has(p.instance):dup+=1
   inst[p.instance]=id
   if prev.has(id) and prev[id].instance==p.instance:
    var gap:=Vector2(p.at.x-prev[id].at.x,p.at.z-prev[id].at.z).length()
    delta[id]=float(delta.get(id,0.))+gap
    max_speed=maxf(max_speed,gap*2.)
  for id in prev:
   if not now.has(id) and prev[id].seen and prev[id].at.distance_to(s.visitor.global_position)<35.:watched_drop+=1
  prev=now
  if f<12:await ticks(30)
 var moved:=0;var visible_moved:=0;var total_m:=0.
 for id in delta:
  total_m+=delta[id]
  if delta[id]>.55:
   moved+=1
   if seen_ids.has(id):visible_moved+=1
 var row={"zone":region,"minute_start":minute,"observed_ids":all_ids.size(),"visible_ids":seen_ids.size(),"moving_ids":moved,"visible_moving_ids":visible_moved,"actual_walk_m":snappedf(total_m,.01),"peak_sample_speed_mps":snappedf(max_speed,.01),"duplicate_bodies":dup,"near_watched_disappearances":watched_drop,"activity_samples":acts}
 all_rows.append(row);print("NPC_STREET_OBSERVE ",JSON.stringify(row))
func run()->void:
 root.size=Vector2i(1280,720);RenderingServer.set_render_loop_enabled(false)
 change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(6)
 game=current_scene;game.find_child("SoloButton",true,false).pressed.emit()
 for i in 2600:
  await physics_frame
  if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready:break
 if not is_instance_valid(game.session) or game._loading or not game.session.active():printerr("NPC_STREET_START_FAIL");quit(2);return
 s=game.session;view=s.viewport
 market=s.world.get_node_or_null("DistrictMarketLife")
 d=market.get_node_or_null("DistrictResidents") if market else null
 if not d:printerr("NPC_STREET_DIRECTOR_FAIL");quit(2);return
 cam=Camera3D.new();cam.name="StreetObserverOnly";cam.fov=61.;view.add_child(cam)
 for z:String in Poses:
  for minute:int in CLOCKS:
   await measure(z,minute)
 var fp:=OS.get_environment("OROM_OBSERVER_OUTPUT")
 if not fp.is_empty():
  var out:=FileAccess.open(fp,FileAccess.WRITE)
  if out:out.store_string(JSON.stringify(all_rows,"\t"))
 print("NPC_STREET_OBSERVE_COMPLETE ",all_rows.size()," native samples")
 game.queue_free();await process_frame;quit()
