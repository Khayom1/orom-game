extends "res://qa/a35_uhd_render_benchmark.gd"
func run()->void:
 root.size=Vector2i(1280,720)
 if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
 for i in 12:await process_frame
 g=current_scene
 if not check(is_instance_valid(g) and g.mobile_startup_profile,"actual stock title"):quit(2);return
 if not check(await tap("SettingsButton"),"touch settings"):quit(2);return
 for i in 4:
  if g.quality==3:break
  if not check(await tap("QualityButton"),"touch quality"):quit(2);return
 if not check(g.quality==3,"quality Ultra"):quit(2);return
 if g.ultra_smaa and not await tap("UltraAaButton"):quit(2);return
 if not check(not g.ultra_smaa,"stock MSAA preference"):quit(2);return
 if not check(await tap("MenuBack"),"touch back"):quit(2);return
 for choice:String in ["SpawnYozgand","SpawnPanj"]:
  if not check(await tap(choice),"touch spawn "+choice):quit(2);return
  if not check(String(g.menu.solo_start)==("yozgand" if choice=="SpawnYozgand" else "panj"),"selected "+choice):quit(2);return
 if not check(await tap("SoloButton"),"touch Solo start"):quit(2);return
 var deadline:=Time.get_ticks_msec()+180000
 while Time.get_ticks_msec()<deadline:
  await process_frame
  if is_instance_valid(g.session) and not g._loading and g.mount_stage=="ready":break
 s=g.session
 if not check(is_instance_valid(s) and g.mount_stage=="ready" and not g._loading and is_instance_valid(s.world) and is_instance_valid(s.visitor) and s.lan_role.is_empty(),"actual live Solo Ultra mount"):quit(2);return
 if not check(bool(s.viewport.get_meta(&"orom_ultra",false)) and s.viewport.scaling_3d_scale==1.,"native profile metadata, not rendered GPU"):quit(2);return
 print("A35_UHD_MENU_SMOKE_PASS")
 g.return_to_menu();await process_frame;g.queue_free();await process_frame;quit(0)
