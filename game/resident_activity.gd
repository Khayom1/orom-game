extends Node3D
## Finite tangible activity props for a real resident; never changes their AI
## destination, awards fish, invents messages, or opens an extra render viewport.
## setup(guest,observer); automatic physics tick, or automatic=false + tick(dt).
const PhoneModel = preload("res://game/phone_model.gd")
const Model = preload("res://game/model.gd")
const POLE_DIRECTION := Vector3(-0.12,0.47,-0.874)
const POLE_LENGTH := 2.34
static var _screen_texture: Texture2D
var guest: CharacterBody3D
var observer: Node3D
var automatic := true
var phone_prop: Node3D
var rod_prop: Node3D
var bobber: Node3D
var fishing_line: MeshInstance3D
var reel_handle: Node3D
var line_mesh: ImmediateMesh
var phone_amount := 0.0
var fishing_amount := 0.0
var fish_blocked := false
var active_activity := ""
var float_position := Vector3.ZERO
var tip_position := Vector3.ZERO
var _clock := 0.0
var _line_clock := 0.0
var _phone_owned := false
var _rod_owned := false
var _reel_phase := 0.0

func setup(resident: CharacterBody3D, viewer: Node3D) -> void:
	guest = resident
	observer = viewer
	name = "ResidentActivity"
	set_physics_process(automatic)

func _physics_process(delta: float) -> void:
	if automatic: tick(delta)

func _screen() -> Texture2D:
	if _screen_texture != null: return _screen_texture
	# A tiny original offline prop screen. Shared by every resident, without a
	# second active PhoneUI or recursively rendered smartphone viewport.
	var image := Image.create(96,192,false,Image.FORMAT_RGB8)
	image.fill(Color("102b43"))
	image.fill_rect(Rect2i(7,10,39,3),Color("cde3ec"))
	image.fill_rect(Rect2i(73,10,16,4),Color("75bbac"))
	image.fill_rect(Rect2i(6,29,84,41),Color("2a4f68"))
	image.fill_rect(Rect2i(13,39,27,6),Color("d0e7e4"))
	image.fill_rect(Rect2i(13,52,58,3),Color("8bb6c6"))
	var colors := [Color("459cc8"),Color("63bfa1"),Color("dba363"),Color("8f7dc2"),Color("bf7795"),Color("639cb0")]
	for i in 6:
		var at := Vector2i(9+(i%3)*29,85+(i/3)*36)
		image.fill_rect(Rect2i(at,Vector2i(20,20)),colors[i])
		image.fill_rect(Rect2i(at+Vector2i(6,5),Vector2i(8,10)),Color("e6eeee"))
	image.fill_rect(Rect2i(7,166,82,17),Color("26485e"))
	for i in 4: image.fill_rect(Rect2i(12+i*20,170,12,9),colors[i])
	image.generate_mipmaps()
	_screen_texture = ImageTexture.create_from_image(image)
	return _screen_texture

func _prop_layers(node: Node) -> void:
	if node is GeometryInstance3D:
		# The playable phone's capture layer is excluded from its own lens.
		# Resident phones belong to the world and must remain photographable.
		node.layers = 1
		node.visibility_range_end = 25.0
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children(): _prop_layers(child)

func _create_phone() -> void:
	if phone_prop != null: return
	phone_prop = Node3D.new()
	phone_prop.name = "ResidentHandset"
	add_child(phone_prop)
	PhoneModel.build(phone_prop,_screen())
	_prop_layers(phone_prop)
	phone_prop.visible = false

func _create_rod() -> void:
	if rod_prop != null: return
	rod_prop = Node3D.new()
	rod_prop.name = "FishingRod"
	add_child(rod_prop)
	var art := Model.new()
	# Tapered original carbon shaft with cork handle, ferrules and line guides.
	for i in 12:
		var start: float = float(i)/12.0*POLE_LENGTH
		var end: float = float(i+1)/12.0*POLE_LENGTH
		var a := _pole_point(start)
		var b := _pole_point(end)
		art.rod(a,b,lerpf(0.012,0.0028,start/POLE_LENGTH),Color("263f45"),"paint",10,lerpf(0.012,0.0028,end/POLE_LENGTH))
	art.rod(-POLE_DIRECTION*0.25,POLE_DIRECTION*0.16,0.025,Color("ba9565"),"matte",14)
	for place in [-0.23,-0.15,-0.07,0.01,0.09,0.15]:
		art.rod(POLE_DIRECTION*(place-0.008),POLE_DIRECTION*(place+0.008),0.0255,Color("69523b"),"matte",12)
	for distance in [0.54,1.12,1.67,2.13,2.31]:
		var at := _pole_point(distance)
		art.rod(at-POLE_DIRECTION*0.014,at+POLE_DIRECTION*0.014,0.013-0.008*distance/POLE_LENGTH,Color("b7bcb2"),"metal",10)
		var center := at+Vector3(0,-0.025,0.01)
		for j in 10:
			var a := center+Vector3(cos(TAU*j/10.0)*0.016,0,sin(TAU*j/10.0)*0.016)
			var b := center+Vector3(cos(TAU*(j+1)/10.0)*0.016,0,sin(TAU*(j+1)/10.0)*0.016)
			art.rod(a,b,0.0015,Color("b7bcb2"),"metal",4)
	var reel := Vector3(0.028,-0.09,0.018)
	art.rod(Vector3(0,0.03,0),reel,0.012,Color("4c5558"),"metal",8)
	art.rod(reel-Vector3.RIGHT*0.033,reel+Vector3.RIGHT*0.033,0.046,Color("d5c8a5"),"metal",20)
	for side in [-1,1]:art.rod(reel+Vector3.RIGHT*(0.031*side),reel+Vector3.RIGHT*(0.038*side),0.053,Color("303b3b"),"metal",20)
	art.finish(rod_prop,"CarbonPoleAndSpool",32.0,false)
	reel_handle = Node3D.new()
	reel_handle.position = reel+Vector3.RIGHT*0.040
	rod_prop.add_child(reel_handle)
	var crank := Model.new()
	crank.rod(Vector3.ZERO,Vector3(0,0.041,0),0.005,Color("c4c5b9"),"metal",6)
	crank.rod(Vector3(0,0.041,0),Vector3(0.025,0.041,0),0.008,Color("4b3930"),"matte",10)
	crank.finish(reel_handle,"ReelCrank",22.0,false)
	fishing_line = MeshInstance3D.new()
	fishing_line.name = "FishingLine"
	line_mesh = ImmediateMesh.new()
	fishing_line.mesh = line_mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(0.39,0.47,0.42,0.78)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fishing_line.material_override = material
	fishing_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fishing_line.visibility_range_end = 20.0
	add_child(fishing_line)
	bobber = Node3D.new()
	bobber.name = "Float"
	add_child(bobber)
	var float_art := Model.new()
	float_art.rod(Vector3(0,-0.025,0),Vector3(0,0.032,0),0.014,Color("e4d8bb"),"paint",12,0.009)
	float_art.rod(Vector3(0,0.032,0),Vector3(0,0.080,0),0.005,Color("d65b34"),"paint",10,0.003)
	float_art.finish(bobber,"CorkFloat",20.0,false)
	rod_prop.visible = false
	bobber.visible = false
	fishing_line.visible = false

func _pole_point(distance: float) -> Vector3:
	var tip_bend := pow(distance/POLE_LENGTH,3.0)*0.075
	return POLE_DIRECTION*distance+Vector3(0,-tip_bend,0)

func _line_clear_to_water(target: Vector3) -> bool:
	var start := Vector2(guest.global_position.x,guest.global_position.z)
	var end := Vector2(target.x,target.z)
	var segment := end-start
	var length_squared := segment.length_squared()
	if length_squared<0.01: return false
	var people: Array[Node] = get_tree().get_nodes_in_group("orom_human")
	if is_instance_valid(observer) and observer not in people: people.append(observer)
	for person in people:
		if person==guest or not person is Node3D or person.global_position.y>0.48: continue
		var p := Vector2(person.global_position.x,person.global_position.z)
		var along := clampf((p-start).dot(segment)/length_squared,0.0,1.0)
		if along>0.15 and p.distance_to(start+segment*along)<1.25: return false
	return true

func tick(delta: float) -> void:
	if not is_instance_valid(guest):
		set_physics_process(false)
		return
	_clock += delta
	_line_clock += delta
	var distance := guest.global_position.distance_to(observer.global_position) if is_instance_valid(observer) else 0.0
	var activity := str(guest.get("state"))
	var route: Array = guest.get("route") if guest.get("route") is Array else []
	var stopped := route.is_empty() and Vector2(guest.velocity.x,guest.velocity.z).length()<0.18
	var phone_active := activity=="phone" and stopped and distance<28.0
	var fish_active := activity=="fish" and stopped and distance<32.0
	var avatar: Node3D = guest.get("avatar") as Node3D
	active_activity = "phone" if phone_active else ("fish" if fish_active else "")
	if phone_active: _create_phone()
	if fish_active: _create_rod()
	phone_amount = move_toward(phone_amount,1.0 if phone_active else 0.0,delta*3.6)
	fishing_amount = move_toward(fishing_amount,1.0 if fish_active else 0.0,delta*4.0)
	var facing: float = float(guest.get("facing")) if guest.get("facing")!=null else guest.rotation.y
	var basis := Basis(Vector3.UP,facing)
	var pose := Transform3D(basis,guest.global_position)
	if phone_prop != null:
		var ease := smoothstep(0.0,1.0,phone_amount)
		var held := Vector3(0.16,1.32,-0.33)
		var pocket := Vector3(0.21,0.76,-0.06)
		if bool(guest.get("seated")):
			held.y-=0.29
			pocket.y-=0.26
		phone_prop.global_transform = Transform3D(basis*Basis(Vector3.RIGHT,lerpf(-0.9,0.12,ease))*Basis(Vector3.FORWARD,lerpf(-0.36,0.025,ease)),pose*(pocket.lerp(held,ease)+Vector3(0,sin(_clock*1.55)*0.0008*ease,0)))
		phone_prop.visible = phone_amount>0.01 and distance<30.0
		if avatar != null and avatar.has_method("set_phone_pose"):
			avatar.set_phone_pose(phone_prop.to_global(Vector3(-0.024,-0.075,-0.040)),phone_amount,phone_prop.global_basis)
			_phone_owned = phone_amount>0.0
	if rod_prop != null:
		rod_prop.global_transform = Transform3D(basis*Basis(Vector3.RIGHT,sin(_clock*0.42)*0.014),pose*Vector3(0.14,1.20,-0.21))
		rod_prop.visible = fishing_amount>0.01 and distance<34.0
		rod_prop.scale = Vector3.ONE*maxf(0.01,smoothstep(0.0,0.5,fishing_amount))
		tip_position = rod_prop.to_global(_pole_point(POLE_LENGTH))
		float_position = pose*Vector3(-0.14,0,-3.9)
		float_position.y = 0.025+sin(_clock*1.49-float_position.z*1.92)*0.014
		fish_blocked = not _line_clear_to_water(float_position)
		var show_line := fish_active and fishing_amount>0.9 and not fish_blocked and distance<23.0
		bobber.visible = show_line
		fishing_line.visible = show_line
		bobber.global_position = float_position
		bobber.rotation.z = sin(_clock*1.4)*0.12
		if show_line and _line_clock>=0.05:
			_line_clock = 0.0
			_update_line()
		var reel_turn := smoothstep(7.2,8.0,fposmod(_clock,11.0))*(1.0-smoothstep(8.6,9.1,fposmod(_clock,11.0)))
		_reel_phase += delta*5.0*reel_turn if not fish_blocked else 0.0
		reel_handle.rotation.x = _reel_phase
		if avatar != null and avatar.has_method("set_driving_pose"):
			var shaft := (rod_prop.global_basis*POLE_DIRECTION).normalized()
			var finger_up := Vector3.UP.slide(shaft).normalized()
			var right_basis := Basis(finger_up,(-shaft).cross(finger_up),-shaft).orthonormalized()
			var left_basis := Basis(finger_up,shaft.cross(finger_up),shaft).orthonormalized()
			var right_wrist := rod_prop.global_position-right_basis*Vector3(0.079,0.028,0)
			var left_wrist := rod_prop.to_global(POLE_DIRECTION*0.26)-left_basis*Vector3(0.079,0.028,0)
			var grips: Array[Basis] = [right_basis,left_basis]
			avatar.set_driving_pose(right_wrist,left_wrist,fishing_amount,0.94,grips)
			_rod_owned = fishing_amount>0.0
	if avatar != null and avatar.has_method("set_gaze_target"):
		if phone_active: avatar.set_gaze_target(phone_prop.global_position)
		elif fish_active: avatar.set_gaze_target(float_position)

func _update_line() -> void:
	line_mesh.clear_surfaces()
	line_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 9:
		var weight := float(i)/8.0
		var at := tip_position.lerp(float_position,weight)
		at.y -= sin(weight*PI)*0.14
		at.x += sin(weight*PI)*sin(_clock*0.8)*0.023
		line_mesh.surface_add_vertex(to_local(at))
	line_mesh.surface_end()

func diagnostics() -> Dictionary:
	return {"activity":active_activity,"phone":phone_prop!=null and phone_prop.visible,"rod":rod_prop!=null and rod_prop.visible,"line":fishing_line!=null and fishing_line.visible,"blocked":fish_blocked,"phone_weight":phone_amount,"fishing_weight":fishing_amount,"shared_screen":_screen_texture!=null,"extra_viewports":0}

func _exit_tree() -> void:
	if not is_instance_valid(guest): return
	var avatar: Node3D = guest.get("avatar") as Node3D
	if avatar == null: return
	if _phone_owned and avatar.has_method("set_phone_pose"): avatar.set_phone_pose(Vector3.ZERO,0.0)
	if _rod_owned and avatar.has_method("set_driving_pose"): avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
