extends Node3D
## F90 interior accessories, all measurements in the supplied art's local metre datum.
## No continuously running phone UI, extra SubViewport, shadow map, timer on parked cars or duplicate driver input.
const CABIN_LIGHT_LAYER := 1 << 15
const HandsetArt = preload("res://game/phone_model.gd")
const Detail = preload("res://game/model.gd")
const DockShader = preload("res://game/yozgand/bmw_dock_screen.gdshader")
var dock := Node3D.new()
var handset := Node3D.new()
var screen := ShaderMaterial.new()
var front_lens: MeshInstance3D
var rear_lens: MeshInstance3D
var lamp_mat := StandardMaterial3D.new()
var courtesy := OmniLight3D.new()
var sky_fill := OmniLight3D.new()
var occupied := false
var door_left := 0.0
var intensity := 0.0
var _reading_left := 0.0
var _body: RigidBody3D
var _original_phone: Node
var _last_speed := -1
var _last_bearing := -1

func setup(shape: Node3D, chassis: RigidBody3D) -> void:
	name = "BMWHabitableCabin"
	_body = chassis
	shape.add_child(self)
	set_process(false)
	# Inboard of the main cluster, just to the driver side of the centre console.
	# Screen faces the driver without covering the road, instrument panel or passenger airbag.
	dock.name = "CentreVentCradle"
	add_child(dock)
	dock.position = Vector3(-.139,.983,-.554)
	dock.rotation = Vector3(-.16,-.27,0)
	var holder := Detail.new()
	var rubber := Color("34383d")
	var satin := Color("545a61")
	holder.soft_box(Vector3(0,0,-.015),Vector3(.064,.108,.018),.007,rubber,"rubber")
	holder.rod(Vector3(0,-.025,-.023),Vector3(0,-.061,-.074),.009,satin,"metal",12)
	holder.soft_box(Vector3(0,-.066,-.071),Vector3(.064,.016,.023),.005,rubber,"rubber")
	for x:float in [-.042,.042]:
		holder.soft_box(Vector3(x,-.009,-.004),Vector3(.007,.034,.021),.003,rubber,"rubber")
		holder.soft_box(Vector3(x*.93,-.012,.005),Vector3(.008,.030,.004),.0016,satin,"metal")
	for x:float in [-.024,.024]:
		holder.soft_box(Vector3(x,-.083,-.001),Vector3(.012,.006,.017),.002,rubber,"rubber")
	holder.finish(dock,"Adjustable cradle and vent clamp",5.0,false)
	handset.name = "MountedHandset"
	dock.add_child(handset)
	var art:Dictionary = HandsetArt.build(handset)
	screen.shader = DockShader
	screen.set_shader_parameter("atlas",preload("res://assets/bmw_cluster/dock_face.svg"))
	art.screen.material_override = screen
	for item in handset.get_children():
		if item is GeometryInstance3D:
			item.layers=1
			item.visibility_range_end=5.0
			item.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	handset.visible = false
	var shell := Detail.new()
	for z:float in [-.32,.53]:
		# Raked inner headliner; console trim, diffuser cut-outs and switch pair, not two floating lights.
		shell.soft_box(Vector3(0,1.279,z),Vector3(.181,.021,.124),.008,Color("66666a"),"matte")
		for x:float in [-.023,.023]:
			shell.soft_box(Vector3(x,1.266,z+.032),Vector3(.033,.007,.023),.003,Color("34383a"),"rubber")
	shell.finish(self,"Headliner consoles and switches",5.0,false)
	lamp_mat.albedo_color=Color("d3c6a3")
	lamp_mat.roughness=.64
	lamp_mat.emission_enabled=true
	lamp_mat.emission=Color("ffe1ae")
	lamp_mat.emission_energy_multiplier=0.0
	front_lens=_lens(-.32)
	rear_lens=_lens(.53)
	courtesy.name="CourtesyLight"
	courtesy.position=Vector3(0,1.21,.06)
	courtesy.omni_range=1.32
	courtesy.omni_attenuation=1.0
	courtesy.light_color=Color("ffedcc")
	courtesy.shadow_enabled=false
	courtesy.light_cull_mask=CABIN_LIGHT_LAYER
	courtesy.light_energy=0
	courtesy.visible=false
	add_child(courtesy)
	# Small, camera-local approximation of daylight bounced through the windshield.
	# Interior only; never two active lights and never a shadow/road lighting pass.
	sky_fill.name="WindshieldDaylightBounce"
	sky_fill.position=Vector3(-.16,1.11,-.49)
	sky_fill.omni_range=1.22
	sky_fill.omni_attenuation=1.0
	sky_fill.light_color=Color("e1efff")
	sky_fill.light_energy=.22
	sky_fill.light_cull_mask=CABIN_LIGHT_LAYER
	sky_fill.shadow_enabled=false
	sky_fill.visible=false
	add_child(sky_fill)
	_finish_materials(shape)

func _lens(z:float)->MeshInstance3D:
	var m:=MeshInstance3D.new()
	var panel:=BoxMesh.new()
	panel.size=Vector3(.138,.006,.049)
	m.mesh=panel
	m.material_override=lamp_mat
	m.name="DomeDiffuser"
	m.position=Vector3(0,1.265,z-.014)
	m.visibility_range_end=5.0
	m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)
	return m

func _finish_materials(shape:Node3D)->void:
	# Restrict changes to cockpit material slots. Original maps, normals, trim, exterior optics and paint stay intact.
	var shell:=shape.find_child("BMW_Chassis",true,false) as MeshInstance3D
	if shell==null or shell.mesh==null:return
	shell.layers |= CABIN_LIGHT_LAYER
	for i in shell.mesh.get_surface_count():
		var old:=shell.get_active_material(i) as StandardMaterial3D
		if old==null:continue
		var material_name:=old.resource_name
		if not material_name.begins_with("Cabin"):continue
		if not ("Padded dashboard" in material_name or "Black chrome" in material_name):continue
		var finish:=old.duplicate() as StandardMaterial3D
		finish.albedo_color=old.albedo_color.lightened(.065 if "Padded dashboard" in material_name else .085)
		finish.roughness=clampf(old.roughness+.06,0,1)
		shell.set_surface_override_material(i,finish)

func door_passage(onboard:bool,phone_controller:Node)->void:
	occupied=onboard
	sky_fill.visible=false
	_original_phone=phone_controller if occupied else null
	door_left=3.0 if occupied else 4.0
	_reading_left=0.0
	handset.visible=occupied and not _held()
	# The game's existing interaction instantly completes the door passage; keep the courtesy delay afterwards.
	_update_light(1.0)
	_update_reading()
	set_process(true)

func _held()->bool:
	if not is_instance_valid(_original_phone):return false
	var phone:Node=_original_phone.get("phone")
	if not is_instance_valid(phone):return false
	var held_model:Node3D=phone.get("model")
	return is_instance_valid(held_model) and held_model.visible

func _update_light(level:float)->void:
	intensity=level
	courtesy.visible=level>.001
	courtesy.light_energy=level*.95
	lamp_mat.emission_energy_multiplier=level*1.65

func _update_reading()->void:
	if not occupied or not is_instance_valid(_body) or not _body.is_inside_tree():return
	var kph:=clampi(roundi(Vector2(_body.linear_velocity.x,_body.linear_velocity.z).length()*3.6),0,399)
	var bearing:=posmod(roundi(rad_to_deg(atan2(-_body.global_basis.z.x,_body.global_basis.z.z))),360)
	if kph!=_last_speed:
		screen.set_shader_parameter("speed",float(kph))
		_last_speed=kph
	if bearing!=_last_bearing:
		screen.set_shader_parameter("bearing",deg_to_rad(float(bearing)))
		_last_bearing=bearing

func _process(delta:float)->void:
	if occupied:
		handset.visible=not _held()
		_reading_left-=delta
		if _reading_left<=0:
			_reading_left=.2
			_update_reading()
	if door_left>0:
		door_left=maxf(0,door_left-delta)
		var value:=smoothstep(0,.85,door_left)
		if not is_equal_approx(value,intensity):_update_light(value)
	if occupied and not courtesy.visible:
		var cam:=get_viewport().get_camera_3d()
		sky_fill.visible=is_instance_valid(cam) and cam.get_parent()==_body
	else:sky_fill.visible=false
	if not occupied and door_left<=0:set_process(false)
