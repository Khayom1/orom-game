extends SceneTree
const Prop = preload("res://game/yozgand/props/compact_sidearm_view.gd")
var fails:=0
var checks:=0
var prop:Node3D
var drawn:=0
var tucked:=0
var filled:=0
var captures:=OS.get_environment("OROM_PROP_CAPTURES")
var camera:Camera3D
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:fails+=1;print("FAILED: ",label)

func _initialize()->void:run.call_deferred()

func save_frame(label:String)->void:
	if captures.is_empty():return
	prop.set_process(false)
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	check(im.save_png(captures.path_join(label+".png"))==OK,label+" capture")

func run()->void:
	var scene:=Node3D.new();root.add_child(scene)
	var world:=WorldEnvironment.new();var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR;env.background_color=Color("#c6cfca")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR;env.ambient_light_color=Color("#e5dcca");env.ambient_light_energy=.85
	world.environment=env;scene.add_child(world)
	var sun:=DirectionalLight3D.new();sun.rotation_degrees=Vector3(-37,-34,8);sun.light_energy=1.45;scene.add_child(sun)
	camera=Camera3D.new();camera.fov=65;scene.add_child(camera);camera.current=true
	prop=Prop.new();camera.add_child(prop)
	prop.draw_finished.connect(func():drawn+=1);prop.holster_finished.connect(func():tucked+=1);prop.reload_finished.connect(func():filled+=1)
	check(not prop.visible and not prop.is_processing(),"initial hidden and idle")
	await save_frame("00_hidden")
	prop.play_shot();prop.play_reload();prop.play_empty()
	check(not prop.get_node("Illustration/Flash").visible and not prop.get_node("Impulse").playing and not prop.get_node("ClothAndClicks").playing,"unarmed actions produce no cue")
	prop.draw_prop();prop._process(.21);check(prop.visible and drawn==0,"mid-draw visible but not ready")
	await save_frame("01_drawing")
	prop._process(.22);check(drawn==1 and prop.visible and not prop.is_processing(),"draw completes exactly once")
	prop._process(.5);check(drawn==1,"no duplicate completion")
	var grip_a:Vector3=prop.hand_contact_world()
	await save_frame("02_ready")
	prop.set_aimed(true);prop._process(.09)
	var grip_b:Vector3=prop.hand_contact_world();check(grip_a.distance_to(grip_b)>.02,"cosmetic aim moves held shell")
	prop._process(.25);check(not prop.is_processing(),"no idle per-frame work after focus")
	await save_frame("03_focus")
	prop.play_shot();check(prop.get_node("Impulse").playing and prop.get_node("Illustration/Flash").visible,"original sound and burst start together")
	await save_frame("04_burst")
	prop._process(.07);check(not prop.get_node("Illustration/Flash").visible,"flash gone after one short pulse")
	prop._process(.12)
	var token:=prop.get_node("Illustration/RefillToken") as Node3D
	var seat:=token.position
	prop.play_reload(1.);prop._process(.43)
	check(filled==0 and (token.position-seat).length()>4. and prop.get_node("ClothAndClicks").stream==Prop.SWAP,"refill token visibly separated with swap audio")
	await save_frame("05_refill")
	prop._process(.34);check(prop.get_node("ClothAndClicks").stream==Prop.SEAT,"distinct seat cue")
	prop._process(.33);check(filled==1 and token.position.is_equal_approx(seat),"token reseated and one completion")
	prop.play_empty();check(prop.get_node("ClothAndClicks").stream==Prop.EMPTY,"different empty cue")
	prop.play_reload(.3);prop._process(.08);prop.holster_prop();prop._process(.25)
	check(filled==1 and tucked==1 and not prop.visible,"interrupted refill cannot finish")
	prop.draw_prop();prop._process(.05);prop.reset_hidden();prop._process(2.)
	check(not prop.visible and drawn==1 and not prop.get_node("Impulse").playing and not prop.get_node("ClothAndClicks").playing,"hard cancellation silences and unmounts")
	var tri_count:=0
	for mesh:Mesh in [Prop.BODY,Prop.TOKEN,Prop.SPARK]:
		check(mesh.get_surface_count()==1,"one surface per graphic")
		tri_count+=mesh.surface_get_array_index_len(0)/3
	check(tri_count<=2200 and tri_count>=600,"bounded mobile geometry")
	for clip:AudioStreamWAV in [Prop.SHOT,Prop.EMPTY,Prop.SWAP,Prop.SEAT,Prop.FABRIC]:
		check(clip.mix_rate==16000 and not clip.stereo and clip.get_length()>0.04 and clip.get_length()<.3,"short mono game cue")
		var lo:=0;var hi:=0;var rms:=0.;var data:=clip.data
		for i:int in data.size()/2:
			var sample:=data.decode_s16(i*2);lo=mini(lo,sample);hi=maxi(hi,sample);rms+=sample*sample
		rms=sqrt(rms/(data.size()/2))/32768.
		check(lo< -300 and hi>300 and lo> -29000 and hi<29000 and rms>.004,"audible unclipped two-sided sample")
		if not captures.is_empty():check(clip.save_to_wav(captures.path_join(clip.resource_path.get_file().get_basename()+".wav"))==OK,"export audit wave")
	print("PROP_ART: ",checks-fails,"/",checks,"; ",tri_count," visible triangles including burst (ordinary 2096); ",drawn," draw, ",tucked," stow, ",filled," refill.")
	scene.queue_free();await process_frame
	# Let the Dummy mixer retire its stopped one-shots before shutting down.
	await create_timer(.36).timeout
	quit(1 if fails else 0)
