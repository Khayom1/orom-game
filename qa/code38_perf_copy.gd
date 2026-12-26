extends SceneTree
const Report=preload("res://game/yozgand/district_perf_report.gd")
var n:=0
var failures:=0
func ck(ok:bool,msg:String):
 n+=1
 if not ok:failures+=1
 print("PASS " if ok else "FAIL ",msg)
func _initialize():run.call_deferred()
func ticks(x:int):
 for i in x:await physics_frame
func run():
 var data={"fps":20.0,"gpu_ms":42.,"process_ms":7.,"physics_ms":6.,"render_cpu_ms":8.,"scale":1.,"quality":3,"resolution":Vector2i(2340,1080),"frames":60,"seconds":3.,"ram_total":8589934592.}
 var report:String=Report.format_report(data)
 ck("GPU/тасвир" in report and "42.00 мс" in report,"GPU inference only with measured threshold")
 ck("100%" in report and "2340 × 1080" in report and "8192.0 MiB" in report,"native resolution and RAM values copied")
 ck("дастрас нест" in report and "Ҳарорат" in report,"unknown metrics explicitly unavailable")
 ck("CPU" in Report.reason(20.,0.,0.,42.,2.),"CPU-bound candidate")
 ck("исботшуда" in Report.reason(20.,0.,0.,0.,0.),"unknown bottleneck does not fabricate")
 root.size=Vector2i(1280,720)
 if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(1);return
 for i in 360:
  await process_frame
  if is_instance_valid(current_scene) and is_instance_valid(current_scene.find_child("SoloButton",true,false)):break
 var g:=current_scene
 if not is_instance_valid(g):ck(false,"actual title loaded");quit(1);return
 var solo:=g.find_child("SoloButton",true,false) as Button
 if not is_instance_valid(solo):quit(1);return
 solo.pressed.emit()
 for i in 4600:
  await physics_frame
  if is_instance_valid(g.session) and g.mount_stage=="ready" and not g._loading:break
 if not is_instance_valid(g.session) or g.mount_stage!="ready":ck(false,"production Solo mount");quit(1);return
 var s:CanvasLayer=g.session
 var fps:Label=s.live_fps_label
 ck(is_instance_valid(fps) and fps.mouse_filter==Control.MOUSE_FILTER_IGNORE and fps.anchor_top==0. and fps.offset_top==5.,"small top overlay not intercepting input")
 await ticks(300)
 ck(fps.text.begins_with("FPS ") and fps.text!="FPS --","live FPS displayed")
 var menu:Button=s.menu_button
 ck(is_instance_valid(menu) and menu.text=="⋯","actual three-dot entry")
 menu.pressed.emit();await ticks(3)
 var copy:=s.options_panel.find_child("CopyGameplayDiagnostics",true,false) as Button
 ck(is_instance_valid(copy) and copy.is_visible_in_tree() and not fps.visible,"one diagnostic copy button and no gameplay overlay in menu")
 ck(s.options_panel.find_children("*","Label",true,false).is_empty(),"no long performance label in three-dot menu")
 var copied:String=s.gameplay_diagnostics_text()
 print("PERF_SAMPLE_HEADER ",copied.substr(0,110))
 ck("ТАШХИСИ МАҲАЛЛИИ" in copied and "фармонҳои соя" in copied and "Ҳарорат" in copied,"actual completed gameplay sample retained across pause")
 if is_instance_valid(copy):
  copy.pressed.emit()
  if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
   ck(DisplayServer.clipboard_get()==copied and copy.text=="Нусха шуд","real native clipboard copy")
  else:
   ck(copy.text=="Нусха дастрас нест","headless clipboard unavailable stated rather than false success")
 menu.pressed.emit();await ticks(3)
 ck(fps.visible and not s.options_panel.visible,"resume brings back only FPS overlay")
 s._set_clean_view(true);ck(not fps.visible,"clean screenshot mode hides FPS too")
 s._set_clean_view(false)
 g.return_to_menu();await ticks(12)
 ck(not is_instance_valid(fps),"FPS overlay freed with session")
 print("CODE38_PERF_COPY ",n-failures,"/",n)
 quit(int(failures>0))
