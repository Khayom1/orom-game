extends MeshInstance3D
## Measured from the two protective-glass surfaces of the original BMW_Chassis;
## overlay occupies the driver screen only, not the centre navigation glass.
const FACE := preload("res://assets/bmw_cluster/cluster_face.png")
const DISPLAY := preload("res://game/yozgand/bmw_cluster.gdshader")
var kph:=-1
var rpm:=-1
var gear:=-2
var powered:=false
var lamps:=-1
var braking:=false
var panel:=ShaderMaterial.new()

func _init()->void:
	name="BMWLiveDriverCluster"
	var quad:=QuadMesh.new()
	quad.size=Vector2(.255,.061)
	mesh=quad
	position=Vector3(-.395,.885,-.6689)
	rotation.x=-atan(.3724)
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	visibility_range_end=5.5
	panel.shader=DISPLAY
	panel.set_shader_parameter("face",FACE)
	material_override=panel
	set_readings(0.,0.,0,false,0,false)

func set_readings(mps:float, revs:float, selected:int, running:bool, beam:int, stop:bool)->void:
	# Quantize to the displayed resolution. No duplicate material writes while steady.
	var speed:=clampi(roundi(absf(mps)*3.6),0,399)
	var rev:=clampi(roundi(revs/50.)*50,0,8000) if running else 0
	if speed!=kph:kph=speed;panel.set_shader_parameter("kph",float(kph))
	if rev!=rpm:rpm=rev;panel.set_shader_parameter("rpm",float(rpm))
	if selected!=gear:gear=selected;panel.set_shader_parameter("gear",gear)
	if running!=powered:powered=running;panel.set_shader_parameter("ignition",powered)
	if beam!=lamps:lamps=beam;panel.set_shader_parameter("lamps",lamps)
	if stop!=braking:braking=stop;panel.set_shader_parameter("braking",braking)
