extends Node3D
const Companion = preload("res://companion.gd")
var dog: Node3D
var cat: Node3D
var elapsed: float = 0.0

func _ready() -> void:
	dog=Companion.new()
	dog.name="Dog"
	dog.fixture_id="fixture:preview-dog"
	dog.position=Vector3(-.41,0,0)
	add_child(dog)
	cat=Companion.new()
	cat.name="Cat"
	cat.species="cat"
	cat.fixture_id="fixture:preview-cat"
	cat.position=Vector3(.47,0,-.12)
	add_child(cat)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(20,20)
	var mat := StandardMaterial3D.new()
	mat.roughness=.95
	mat.albedo_color=Color("#a99573")
	plane.material=mat
	ground.mesh=plane
	ground.position.y=-.003
	add_child(ground)
	var stage := WorldEnvironment.new()
	var ambient := Environment.new()
	ambient.background_mode=Environment.BG_COLOR
	ambient.background_color=Color("#9cabb0")
	ambient.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	ambient.ambient_light_color=Color("#d9d4bb")
	ambient.ambient_light_energy=.55
	stage.environment=ambient
	add_child(stage)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-48,-35,0)
	sun.light_energy=1.15
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=12
	add_child(sun)
	var cam := Camera3D.new()
	cam.position=Vector3(1.68,1.07,-2.55)
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.size=1.30
	add_child(cam)
	cam.look_at(Vector3(0,.33,0))
	cam.current=true

func _process(delta: float) -> void:
	# Stage-owned animation clock only; companion inputs remain explicit.
	elapsed=fposmod(elapsed+delta,240.0)
	if is_instance_valid(dog):
		dog.call("set_visual_sample",elapsed,.86)
	if is_instance_valid(cat):
		cat.call("set_visual_sample",elapsed+.17,.76)
