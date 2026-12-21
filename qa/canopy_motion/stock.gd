extends SceneTree
## Real stock district mount, then input-independent material/weather/quality checks. No rendered picture.
var good:=0
var bad:Array[String]=[]
func ck(ok:bool,msg:String)->bool:
	if ok:good+=1
	else:bad.append(msg);printerr("FAIL ",msg)
	return ok
func _initialize()->void:go.call_deferred()
func frames(n:int)->void:
	for i in n:await process_frame
func go()->void:
	if FileAccess.file_exists("user://district-start.cfg"):printerr("Use a fresh XDG_DATA_HOME; never overwrite a player save");quit(2);return
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(6)
	var g=current_scene
	if not ck(g!=null and g.mobile_startup_profile,"Android-shaped stock title"):quit(2);return
	g.find_child("SettingsButton",true,false).pressed.emit();await frames(2)
	for i in 4:
		if g.quality==2:break
		g.find_child("QualityButton",true,false).pressed.emit();await frames(2)
	ck(g.quality==2,"stock High");g.find_child("MenuBack",true,false).pressed.emit();await frames(2)
	g.find_child("SoloButton",true,false).pressed.emit();var session
	for i in 1800:
		await physics_frame;session=g.session
		if is_instance_valid(session) and not g._loading and session.active() and session.fleet.parking_ready:break
	if not ck(is_instance_valid(session) and not g._loading and session.world.build_ok and session.fleet.parking_ready,"stock Solo world and existing fleet"):quit(1);return
	var v:SubViewport=session.viewport;var w:Node3D=session.world
	var b=w.get_node("OrchardsCourtyardsAndTreeLines")
	if not ck(b.has_method("configure_canopy") and v.has_meta("orom_breeze_bank"),"stock visit hook"):quit(1);return
	ck(v.get_meta("orom_breeze_bank").get_ref()==b,"unique live bank")
	ck(v.get_meta("orom_breeze_quality")==2,"quality persisted to active game only")
	var originals:Array=[];var cell_count:int=w.settlement_plants.count
	var pres:int=b.placed.size();var scale0:float=v.scaling_3d_scale;var size0:Vector2i=v.size
	ck(cell_count>0 and pres>0,"both native plant inventories retained");ck(is_equal_approx(scale0,1.),"native High")
	for k in 3:
		originals.append(b._far[k].surface_get_material(0))
		ck(w.settlement_plants._near[k]==b._near[k],"same tree buffers in both native inventories")
	for level in [0,1,2,0]:
		session._frame_guard._set_level(level)
		for k in 3:
			var mat=b._near[k].surface_get_material(0)
			if level<2:
				ck(mat==b._breeze_materials[k],"native animated material")
				ck(is_equal_approx(mat.get_shader_parameter("reach"),50. if level==0 else 34.),"native radius gate")
			else:ck(mat==b._leaf_material,"returns original native material")
			ck(b._far[k].surface_get_material(0)==originals[k],"far/LOD material untouched")
		ck(v.size==size0 and v.scaling_3d_scale==scale0 and b.placed.size()==pres and w.settlement_plants.count==cell_count,"resolution and placed population intact")
	var weather=session._local_weather
	if ck(is_instance_valid(weather),"native weather object"):
		weather._update_breeze(.99,Vector2(-.5,.25))
		for m in b._breeze_materials:ck(m.get_shader_parameter("wind_world").x<0.,"existing weather → real stock leaves")
		weather._update_breeze(0.,Vector2.ZERO)
		for m in b._breeze_materials:ck(m.get_shader_parameter("wind_world").is_equal_approx(Vector2(.75,.30)),"dry state returns")
	print("CANOPY_STOCK ",JSON.stringify({"passed":good,"errors":bad,"main_inventory":pres,"shared_mapped_inventory":cell_count,"scale":scale0,"viewport":str(size0),"headless":DisplayServer.get_name()=="headless"}))
	g.queue_free();await frames(3);quit(0 if bad.is_empty() else 1)
