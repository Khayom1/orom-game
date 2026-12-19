extends Node3D
## Isolated test strip using the same compressed models, roster and stage as the district.
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Art=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Rows=preload("res://game/yozgand/district_fleet_roster.json")
var cars:Array[RigidBody3D]=[]
var cam:=Camera3D.new()
var hud:=Label.new()
var active:=0
var cockpit:=false
var driving:=false
var angle:=-2.4
var elevation:=.19
var distance:=6.2
var bench:="--bench" in OS.get_cmdline_user_args()

func box(at:Vector3,size:Vector3,rgb:Color)->void:
	var item:=MeshInstance3D.new()
	var shape:=BoxMesh.new()
	shape.size=size
	item.mesh=shape
	var surface:=StandardMaterial3D.new()
	surface.albedo_color=rgb
	item.material_override=surface
	add_child(item)
	item.position=at

func _ready()->void:
	var floor_body:=StaticBody3D.new()
	var floor_shape:=CollisionShape3D.new()
	var strip:=BoxShape3D.new()
	strip.size=Vector3(480.,1.,16000.)
	floor_shape.shape=strip
	floor_body.add_child(floor_shape)
	add_child(floor_body)
	floor_body.position=Vector3(0,-.5,-7000.)
	box(floor_body.position,strip.size,Color("4c545e"))
	for i in [-6,-2,2,6]:
		box(Vector3(i,.001,-7000),Vector3(.075,.002,16000),Color("e9e7d7"))
	for i in 100:
		for sign_x in [-1,1]:
			box(Vector3(sign_x*8,.4,-i*15),Vector3(.13,.8,.13),Color("ff9e38") if i%5==0 else Color.WHITE)
	var world:=WorldEnvironment.new()
	world.environment=Environment.new()
	var env:=world.environment
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	env.sky.sky_material=ProceduralSkyMaterial.new()
	env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy=1.45
	add_child(world)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-48.,-32.,0.)
	sun.light_energy=1.12
	add_child(sun)
	var art:=Art.new()
	var condition:=Condition.new()
	for row:Dictionary in Rows.data.vehicles:
		var car:=Stage.new()
		if not car.init_stage(row,art,condition):
			push_error("Unable to attach " + row.instance_id)
			get_tree().quit(2)
			return
		car.position=Vector3(4.*(cars.size()-1),car.get_spawn_origin_height_m(),0)
		add_child(car)
		car.far_visual(false)
		cars.append(car)
		car.freeze=true
		car.request_control(0.,1.,0.,true,0.)
	add_child(cam)
	cam.near=.04
	cam.make_current()
	hud.position=Vector2(22,18)
	hud.add_theme_color_override("font_color",Color.WHITE)
	hud.add_theme_constant_override("outline_size",6)
	hud.add_theme_font_size_override("font_size",19)
	add_child(hud)
	if bench:measure.call_deferred()

func _unhandled_input(event:InputEvent)->void:
	if bench:return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		angle-=event.relative.x*.007
		elevation=clampf(elevation+event.relative.y*.004,.04,1.42)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_WHEEL_UP:distance=maxf(2.5,distance-.3)
		if event.button_index==MOUSE_BUTTON_WHEEL_DOWN:distance=minf(14.,distance+.3)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_TAB:
				if not driving:active=(active+1)%cars.size()
			KEY_E:
				if cars[active].linear_velocity.length()<.5:
					driving=not driving
					cars[active].freeze=not driving
					cars[active].linear_velocity=Vector3.ZERO
					cars[active].sync_visual_wheels(0.)
					cockpit=driving
					angle=0.
			KEY_C:cockpit=not cockpit
			KEY_R:get_tree().reload_current_scene()

func _physics_process(_dt:float)->void:
	if driving and not bench:
		var throttle:=float(Input.is_key_pressed(KEY_W))-float(Input.is_key_pressed(KEY_S))
		var steer:=float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A))
		cars[active].request_control(throttle,float(Input.is_key_pressed(KEY_SPACE)),steer,false,0.)

func _process(_dt:float)->void:
	if bench or cars.is_empty():return
	var car:=cars[active]
	var origin:Transform3D=car.global_transform.translated_local(car.get_visual_datum_local_m())
	cam.fov=77. if cockpit else 31.
	if cockpit:
		cam.global_transform=origin*Transform3D(Basis(Vector3.RIGHT,-.34),Vector3(-.36,1.155,.013))
	else:
		var center:Vector3=origin*Vector3(0,.73,0)
		var offset:=Vector3(0,sin(elevation),cos(elevation)).rotated(Vector3.UP,angle)
		cam.look_at_from_position(center+origin.basis*offset*distance,center)
	var kmh:=Vector2(car.linear_velocity.x,car.linear_velocity.z).length()*3.6
	hud.text="OROM    /    %s     ·     %05.1f km/h\nTab  интихоб    E  нишастан ё баромадан    C  камера    R  аз нав\nW S  ҳаракат    A D  рул    Space  тормоз" % [car.instance_id,kmh]

func measure()->void:
	var car:=cars[1]
	car.freeze=false
	car.request_control(1.,1.,0.,false,0.)
	for i in 150:await get_tree().physics_frame
	car.sync_visual_wheels(0.)
	var dial:Node3D=car._art.instruments.NeedleSpeed
	var hold_speed:=Vector2(car.linear_velocity.x,car.linear_velocity.z).length()*3.6
	print("ASTRA HOLD throttle+brake rpm=",car.observed().engine_rpm," kmh=",hold_speed," dial_deg=",rad_to_deg(dial.rotation.z))
	var ok:=hold_speed<.1 and absf(dial.rotation.z)<.002
	car.request_control(1.,0.,0.,false,0.)
	var peak:=0.
	var time100:=-1.
	var slip:=0.
	for i in 7200:
		await get_tree().physics_frame
		car.sync_visual_wheels(1./60.)
		var speed:=Vector2(car.linear_velocity.x,car.linear_velocity.z).length()*3.6
		if speed>=100 and time100<0:time100=(i+1)/60.
		peak=maxf(peak,speed)
		slip=maxf(slip,absf(car.get_telemetry().wheels[0].slip_ratio))
		ok=ok and dial.basis.is_equal_approx(Basis(Vector3.BACK,deg_to_rad(240.*minf(speed,220.)/220.)))
		if i%1200==1199:print("t=",(i+1)/60.," speed=",speed," gear=",car.observed().gear)
	car.request_control(0.,1.,0.,false,0.)
	for i in 600:await get_tree().physics_frame
	car.sync_visual_wheels(0.)
	print("ASTRA TRACK 0-100 s=",time100," peak kmh=",peak," max_slip=",slip," stopped m/s=",car.linear_velocity.length()," hold=",car.observed().hold," dial_ok=",ok)
	get_tree().quit(0 if ok and peak>1 and car.linear_velocity.length()<.15 else 1)
