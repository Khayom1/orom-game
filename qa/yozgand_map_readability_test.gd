extends SceneTree
## Native map is tested through the stock Solo launch path.
var checks:=0
var misses:=0
func _initialize()->void:run.call_deferred()
func need(ok:bool,label:String)->void:
	checks+=1
	if not ok:misses+=1;printerr("DISTRICT_MAP_READ_FAIL ",label)
func frames(n:int)->void:
	for _i in n:await process_frame
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(3)
	if current_scene==null or current_scene.find_child("SoloButton",true,false)==null:quit(2);return
	current_scene.find_child("SoloButton",true,false).pressed.emit()
	var session:CanvasLayer
	for _i in 1600:
		await physics_frame
		session=current_scene.get("session")
		if is_instance_valid(session) and not current_scene._loading and is_instance_valid(session.get("district_map")):break
	if not is_instance_valid(session) or current_scene._loading:quit(2);return
	var m:Control=session.district_map
	m.open_map()
	var site:Dictionary={}
	for pin:Dictionary in m.pins:
		if pin.label=="Мактаб":site=pin;break
	if site.is_empty():printerr("No native school location");quit(2);return
	var font:Font=m.get_theme_default_font()
	var blocked:Array[Rect2]=[]
	m.zoom=2.6;m.map_center=site.p
	m.queue_redraw()
	var capture:=OS.get_environment("OROM_CAPTURE")
	if not capture.is_empty():
		await frames(4)
		var result:=root.get_texture().get_image().save_png(capture.path_join("civic-map.png"))
		if result!=OK:printerr("Capture failed ",result);quit(3);return
	if "--capture-only" in OS.get_cmdline_user_args():quit();return
	if not m.has_method("_site_labels"):printerr("No readable site layout");quit(2);return
	var labels:Array=m._site_labels(font,m.size*.5,m.map_center,m.zoom,blocked)
	need(not labels.is_empty(),"labels shown at usable zoom")
	need(labels.any(func(x:Dictionary)->bool:return x.label=="Мактаб"),"school name readable")
	need(labels.size()<=14,"bounded labels")
	var visible:=Rect2(10,89,maxf(0,m.size.x-24),maxf(0,m.size.y-141))
	for i in labels.size():
		var box:Rect2=labels[i].box
		need(visible.encloses(box),"label contained in map area")
		need(not box.intersects(m.locate_button.get_rect().grow(7)),"label clear of locate control")
		for j in range(i):
			need(not box.intersects(labels[j].box),"no text overlap")
	need(m._site_labels(font,m.size*.5,m.map_center,1.9,blocked).is_empty(),"quiet overview")
	m.close_map()
	need(not m.is_large_open() and not m.close_button.visible and not m.locate_button.visible,"no extra ordinary HUD elements")
	print("DISTRICT_MAP_READABILITY ",checks-misses,"/",checks)
	current_scene.queue_free()
	await frames(2)
	quit(1 if misses else 0)
