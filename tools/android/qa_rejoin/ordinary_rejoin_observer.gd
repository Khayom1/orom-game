extends "res://qa/room_local_menu_rejoin.gd"
## QA observer only. The inherited fixture still runs its untouched 85s deadline,
## same join buttons, same remote actor + phone + car/pose requirements. No world,
## ENet, scene-generation, cache, timers, clock or spatial state is altered here.
var _epoch:=0
var _last_poll:=0
var _last_beat:=0
var _last_frame_tick:=0
var _frame_gap:=0
var _current_world_id:=0
var _current_menu_id:=0
var _watched_exterior_id:=0
var _begun:=0
var _first_cell_tick:=-1
var _last_cell_tick:=-1
var _longest_cell_gap:=0
var _last_cell_name:=""
var _last_shape:=""
var _last_poses:=-1
var _last_cars:=-1
var _last_pose_change:=-1
var _last_car_change:=-1
func _initialize()->void:
 _epoch=Time.get_ticks_msec()
 process_frame.connect(_trace_frame)
 super()
func _world_from_live_session()->Node:
 if not is_instance_valid(game) or not is_instance_valid(game.session):return null
 return game.session.world if is_instance_valid(game.session.world) else null
func _watch_world(w:Node)->void:
 var id:=int(w.get_instance_id()) if is_instance_valid(w) else 0
 if id==_current_world_id:return
 _current_world_id=id;_watched_exterior_id=0;_begun=0;_first_cell_tick=-1;_last_cell_tick=-1;_longest_cell_gap=0;_last_cell_name=""
 if not w:return
 if w.has_signal("initial_build_stage"):
  w.initial_build_stage.connect(_trace_stage.bind(id))
 w.child_entered_tree.connect(_watch_new_child.bind(id))
 var existing:=w.get_node_or_null("ExteriorOnlyBuildings")
 if existing:_watch_new_child(existing,id)
func _watch_new_child(child:Node,world_id:int)->void:
 if world_id!=_current_world_id or child.name!=&"ExteriorOnlyBuildings":return
 var id:=int(child.get_instance_id())
 if id==_watched_exterior_id:return
 _watched_exterior_id=id
 _begun=child.get_child_count()
 child.child_entered_tree.connect(_cell_begin.bind(id))
func _cell_begin(child:Node,scope:int)->void:
 if scope!=_watched_exterior_id or not child.has_meta(&"yoz_exterior_zone"):return
 var now:=Time.get_ticks_msec()
 if _first_cell_tick<0:_first_cell_tick=now
 if _last_cell_tick>=0:_longest_cell_gap=maxi(_longest_cell_gap,now-_last_cell_tick)
 _last_cell_tick=now;_last_cell_name=String(child.name);_begun+=1
func _trace_stage(label:String,id:int)->void:
 if id==_current_world_id:_emit("stage:"+label,Time.get_ticks_msec())
# The ordinary stock menu signal is observed, but its address is never recorded.
func _watch_menu()->void:
 if not is_instance_valid(game) or not is_instance_valid(game.menu):return
 var id:=int(game.menu.get_instance_id())
 if id==_current_menu_id:return
 _current_menu_id=id
 game.menu.join_requested.connect(_on_join_requested)
func _on_join_requested(_address:String)->void:
 _emit("stock_menu_join_requested",Time.get_ticks_msec())
func _trace_frame()->void:
 var now:=Time.get_ticks_msec()
 if _last_frame_tick>0:_frame_gap=maxi(_frame_gap,now-_last_frame_tick)
 _last_frame_tick=now
 if now-_last_poll<250:return
 _last_poll=now
 _watch_menu()
 var w:=_world_from_live_session()
 _watch_world(w)
 var connected:bool=is_instance_valid(game) and is_instance_valid(game.lan)
 var role_now:=String(game.lan.role) if connected else ""
 var shape:="%d:%s:%s:%d:%d"%[_current_world_id,String(w.build_stage) if w else "-",role_now,int(game.lan._mounted) if connected else -1,int(game.lan._other_mounted) if connected else -1]
 if shape!=_last_shape or now-_last_beat>=1000:
  _last_shape=shape;_last_beat=now;_emit("poll",now)
func _emit(event:String,now:int)->void:
 var w:=_world_from_live_session()
 var exterior:=w.get_node_or_null("ExteriorOnlyBuildings") if w else null
 var row:={"event":event,"role":role,"elapsed_ms":now-_epoch,"unix":Time.get_unix_time_from_system(),"world":int(w.get_instance_id()) if w else 0,
 "stage":String(w.build_stage) if w else "-","frames":Engine.get_process_frames(),"physics":Engine.get_physics_frames(),"max_frame_gap_since_row_ms":_frame_gap,
 "cells_entered":_begun,"first_cell_elapsed_ms":_first_cell_tick-_epoch if _first_cell_tick>=0 else -1,
 "last_cell_elapsed_ms":_last_cell_tick-_epoch if _last_cell_tick>=0 else -1,"max_adjacent_cell_begin_gap_ms":_longest_cell_gap,"last_cell":_last_cell_name,
 "exterior_children":exterior.get_child_count() if exterior else -1,"exterior_buildings":int(exterior._stats.get("buildings",0)) if exterior else -1,
 "exterior_cells":int(exterior._stats.get("cells",0)) if exterior else -1}
 _frame_gap=0
 if is_instance_valid(game):
  row.loading=game._loading;row.mount_ticket=game._mount_sequence
  row.session_active=is_instance_valid(game.session) and game.session.active()
  var net=game.lan
  if is_instance_valid(net):
   row.phase=net.phase;row.net_role=net.role;row.players=net.room_player_count();row.avatars=net._avatars.size();row.remote=is_instance_valid(net.remote_actor);row.phone_ready=net.phone_ready()
   row.mounted=net._mounted;row.other_mounted=net._other_mounted;row.peer_live=net._peer_live;row.slot=net.local_slot
   row.guest_deadline_remaining_ms=int(net._until)-now if int(net._until)>0 else -1
   var links_seen:Array=[]
   for link:Dictionary in net._links.values():
    links_seen.append({"state":String(link.get("state","?")),"until_ms":int(link.get("deadline",0))-now if int(link.get("deadline",0))>0 else -1})
   row.host_links=links_seen
   var poses:int=net.received_snapshots;var cars:int=net.received_car_snapshots
   if poses!=_last_poses:_last_poses=poses;_last_pose_change=now
   if cars!=_last_cars:_last_cars=cars;_last_car_change=now
   row.pose_rx=poses;row.car_rx=cars;row.ms_since_observed_pose_counter_change=now-_last_pose_change;row.ms_since_observed_car_counter_change=now-_last_car_change
 print("REJOIN_TRACE ",JSON.stringify(row))
func check(v:bool,why:String)->bool:
 _emit(("pass:" if v else "fail:")+why,Time.get_ticks_msec())
 return super.check(v,why)
