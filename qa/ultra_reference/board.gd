extends SceneTree
## QA-only image board. Input files stay outside the project and outside Android.
## All images are provided separately, never downloaded or copied by this script.
class Board extends Control:
	var images:Array[Texture2D]=[]
	var labels=["GTA V   ·   Rockstar Games", "OROM   ·   High", "OROM   ·   Ultra"]
	var active:=-1
	var zoom:=1.0
	var face:Font
	func _draw()->void:
		if images.size()!=3: return
		draw_rect(Rect2(Vector2.ZERO,size),Color("#131a1e"))
		var font_size:=clampi(roundi(size.x/43.),16,29)
		var titlesize:=font_size+5
		draw_string(face,Vector2(18.,titlesize+8.),"Муқоисаи графика  /  OROM",HORIZONTAL_ALIGNMENT_LEFT,-1,titlesize,Color("#f1f5f3"))
		var heading:=float(titlesize+21)
		var footer:=float(font_size+19)
		var view_count:=3 if active<0 else 1
		var h:float=(size.y-heading-footer)/float(view_count)
		for ix in view_count:
			var i:int=ix if active<0 else active
			var y:=heading+h*ix
			draw_string(face,Vector2(18.,y+font_size),labels[i],HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#9fdbc8") if i==2 else Color("#d0d6dc"))
			var region:=Rect2(14.,y+font_size+6.,size.x-28.,h-font_size-15.)
			draw_rect(region,Color("#0b1014"))
			var dim:=images[i].get_size()
			var normalized_crop:=Rect2(dim*.5-dim*.5/zoom,dim/zoom)
			var s:=minf(region.size.x/normalized_crop.size.x,region.size.y/normalized_crop.size.y)
			var out_size:=normalized_crop.size*s
			draw_texture_rect_region(images[i],Rect2(region.get_center()-out_size*.5,out_size),normalized_crop)
		draw_string(face,Vector2(18.,size.y-12.),"GTA V: акси намунавӣ    •    OROM: як камера дар Solo",HORIZONTAL_ALIGNMENT_LEFT,-1,maxi(14,font_size-2),Color("#aebac2"))
	func _input(event:InputEvent)->void:
		if not event is InputEventKey or not event.pressed or event.echo: return
		match event.keycode:
			KEY_0: active=-1
			KEY_1: active=0
			KEY_2: active=1
			KEY_3: active=2
			KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: zoom=minf(2.,zoom+.25)
			KEY_MINUS, KEY_KP_SUBTRACT: zoom=maxf(1.,zoom-.25)
			KEY_ESCAPE: get_tree().quit()
			_: return
		queue_redraw()

func _initialize()->void:start.call_deferred()
func opts()->Dictionary:
	var args:={}
	for arg in OS.get_cmdline_user_args():
		var eq=arg.find("=")
		if eq>2 and arg.begins_with("--"):args[arg.substr(2,eq-2)]=arg.substr(eq+1)
	return args
func fail(msg:String)->void:
	printerr("PHOTO_BOARD: ",msg)
	quit(2)
func start()->void:
	var args:=opts()
	if DisplayServer.get_name()=="headless":fail("A render display is required; no placeholder images generated.");return
	var panel:=Board.new()
	for key in ["reference","high","ultra"]:
		var path:String=args.get(key,"")
		if not path.is_absolute_path() or path.begins_with("res://") or path.begins_with("user://") or not FileAccess.file_exists(path):
			panel.free();fail("Expected existing absolute file path for --"+key);return
		if not path.get_extension().to_lower() in ["png","jpg","jpeg","webp"]:
			panel.free();fail("Unknown picture format: "+key);return
		var img=Image.load_from_file(path)
		if img==null or img.is_empty():
			panel.free();fail("Cannot decode "+key);return
		panel.images.append(ImageTexture.create_from_image(img))
		print("PHOTO_INPUT ",key," ",img.get_size())
	var out:String=args.get("output","")
	if out!="" and (not out.is_absolute_path() or out.get_extension().to_lower()!="png"):
		panel.free();fail("--output must be a local absolute .png path.");return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(960,1832) if out!="" else Vector2i(840,920)
	root.title="OROM · GTA V | High | Ultra"
	root.add_child(panel);panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.face=ThemeDB.fallback_font
	panel.queue_redraw()
	if out=="":
		print("PHOTO_BOARD_INTERACTIVE 0=all 1=GTA 2=High 3=Ultra +/-=zoom Esc=close");return
	for i in 3:await RenderingServer.frame_post_draw
	var result:=root.get_texture().get_image()
	if result==null or result.is_empty() or result.get_size()!=root.size or result.save_png(out)!=OK:
		fail("The comparison PNG could not be saved.");return
	print("PHOTO_BOARD_SAVED ",result.get_size()," ",out)
	quit()
