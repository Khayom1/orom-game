extends "res://qa/yozgand_world_physics_stress.gd"
const D=preload("res://game/yozgand/a35_diagnostic.gd")
func mount_solo()->bool:
 root.size=Vector2i(1280,720)
 if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:return false
 await ticks(12)
 game=current_scene
 if not is_instance_valid(game):return false
 var b:=game.find_child("SoloButton",true,false) as Button
 var scroll:=game.find_child("MobileMenuScroll",true,false) as ScrollContainer
 if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
 if is_instance_valid(scroll) and scroll.is_ancestor_of(b):
  scroll.ensure_control_visible(b);await process_frame
 for down:bool in [true,false]:
  var e:=InputEventScreenTouch.new();e.index=2;e.pressed=down;e.position=root.get_final_transform()*b.get_global_rect().get_center()
  Input.parse_input_event(e);Input.flush_buffered_events();await ticks(2)
 for i in 2200:
  if mounted():break
  await physics_frame
 if not mounted():return false
 world=game.session.world;actor=game.session.visitor
 return true
func run()->void:
 var enabled:=D.enabled()
 check(D.percentile(PackedFloat64Array([1.,3.,2.,7.]),.95)==7.,"synthetic percentile")
 check(D.percentile(PackedFloat64Array(),.95)==-1.,"missing data not zero")
 var sample:Dictionary={"exact_extent_quality":true,"seconds":20.,"fps":60.,"frame_ms":{"p95":16.},"gpu_ms":{"p95":10.},"gpu_missing":0,"skipped_draw_indices":0,"duplicate_draw_indices":0,"interrupted":false}
 check(D.measured_pass(sample),"synthetic sufficient sample")
 for key in ["seconds","fps","gpu_missing","skipped_draw_indices","duplicate_draw_indices","interrupted","exact_extent_quality"]:
  var bad:=sample.duplicate(true)
  bad[key]={"seconds":10.,"fps":50.,"gpu_missing":1,"skipped_draw_indices":1,"duplicate_draw_indices":1,"interrupted":true,"exact_extent_quality":false}[key]
  check(not D.measured_pass(bad),"reject synthetic "+key)
 var bad_gpu:=sample.duplicate(true);bad_gpu.gpu_ms.p95=-1.
 check(not D.measured_pass(bad_gpu),"reject missing GPU")
 var bad_frame:=sample.duplicate(true);bad_frame.frame_ms.p95=20.
 check(not D.measured_pass(bad_frame),"reject frame budget failure")
 if not check(await mount_solo(),"actual mounted Solo"):quit(2);return
 await ticks(8)
 var session:Node=game.session
 var native:Vector2i=session.viewport.size
 if enabled:
  check(is_instance_valid(game.a35_diagnostic) and game.quality==3 and not game.ultra_smaa,"diagnostic-only Ultra controller")
  check(game.lan==null,"diagnostic offline LAN excluded")
  check(not session.request_a35_extent(Vector2i(2560,1440)),"reject unapproved extent")
  check(session.viewport.size==native,"rejection keeps native")
  check(session.request_a35_extent(D.UHD),"request true UHD internal surface")
  await ticks(8)
  check(session.viewport.size==D.UHD and session.viewport.scaling_3d_scale==1.,"exact 3840x2160 viewport metadata, no render claim")
  var container:=session.layer_ui.get_node("VillageSurface") as SubViewportContainer
  check(is_equal_approx(container.scale.x,container.scale.y),"UHD uniform aspect presentation")
  check(session.request_a35_extent(Vector2i.ZERO),"restore native request")
  await ticks(8)
  check(session.viewport.size==native and container.position==Vector2.ZERO,"restore native target and origin")
  var d:Node=game.a35_diagnostic
  d.report={"status":"fixture","phases":[]};d._persist()
  d.report={"status":"fixture_replaced","phases":[]};d._persist()
  var back:Variant=JSON.parse_string(FileAccess.get_file_as_string(D.REPORT_PATH))
  check(back is Dictionary and back.status=="fixture_replaced","local report atomic replacement")
  var stage:Variant=JSON.parse_string(FileAccess.get_file_as_string(D.STARTUP_PATH))
  check(stage is Dictionary and stage.stage=="ready" and stage.rows.size()>4,"actual stage journal ready")
  check(not FileAccess.file_exists("user://orom-district-solo-v1.json"),"separate diagnostic no solo fixture save")
 else:
  check(game.a35_diagnostic==null,"ordinary game has no diagnostic controller")
  check(not session.request_a35_extent(D.UHD),"ordinary game refuses diagnostic UHD")
  check(session.viewport.size==native,"ordinary viewport unchanged")
  check(not FileAccess.file_exists(D.REPORT_PATH),"ordinary game no diagnostic report")
 print("A35_DIAG_TEST ",checks-failures,"/",checks," enabled=",enabled)
 game.return_to_menu();await ticks(12);game.queue_free();await ticks(12);quit(1 if failures else 0)
