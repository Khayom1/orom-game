extends Node3D
## Bound native render bridge; effects allocate no nodes while playing.
const Weather = preload("res://weather.gd")
const Yard = preload("res://yard.gd")
const Phase = preload("res://pinned/phase.gd")
const Sway = preload("res://pinned/sway.gdshader")
const Effect = preload("res://effect.gdshader")
const Puddle = preload("res://puddle.gdshader")
const WATER_PACKAGE := "res://assets/jarvis3/j3-004-water-surface-details/preview_1.tres"
const PLANT_PACKAGE := "res://pinned/sage_scrub_far.gltf"
const SHADE := Color(0.35,0.29,0.22)
const RING_RADII := [0.066,0.132,0.216] # Discrete art frames, not wave propagation.
const RING_ALPHA := [0.73,0.51,0.25]
const RING_SEGMENTS := 18
var renders: Array[MultiMesh] = []
var readout := {}
var puddle_surface: ShaderMaterial
var bush: ShaderMaterial
var plant_triangles := 0
var error := ""

func _band() -> ArrayMesh:
 var st := SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for i in RING_SEGMENTS:
  var a := Vector3(cos(TAU*i/RING_SEGMENTS),0,sin(TAU*i/RING_SEGMENTS))
  var b := Vector3(cos(TAU*(i+1)/RING_SEGMENTS),0,sin(TAU*(i+1)/RING_SEGMENTS))
  for v in [a*0.86,a,b,b,a*0.86,b*0.86]:
   st.add_vertex(v)
 st.generate_normals()
 return st.commit()

func _film() -> QuadMesh:
 var plane := QuadMesh.new()
 plane.size = Vector2(0.023,0.20)
 plane.center_offset.y = 0.10
 return plane

func _lane(mesh: Mesh, amount: int, ring: bool) -> void:
 var mm := MultiMesh.new()
 mm.transform_format = MultiMesh.TRANSFORM_3D
 mm.use_colors = true
 mm.mesh = mesh
 mm.instance_count = amount
 mm.visible_instance_count = 0
 mm.custom_aabb = AABB(Vector3(-4,-0.11,-3),Vector3(8,2.5,6))
 var node := MultiMeshInstance3D.new()
 node.multimesh = mm
 node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var mat := ShaderMaterial.new()
 mat.shader = Effect
 mat.set_shader_parameter("clip_ring",float(ring))
 mat.set_shader_parameter("center",Yard.PUDDLE_CENTER)
 mat.set_shader_parameter("axes",Yard.PUDDLE_AXES)
 node.material_override = mat
 add_child(node)
 renders.append(mm)

func setup(weather: Node3D) -> bool:
 var source := ResourceLoader.load(WATER_PACKAGE) as ShaderMaterial
 var plant := ResourceLoader.load(PLANT_PACKAGE) as PackedScene
 if source == null or plant == null:
  error = "pinned files unavailable; prepare the isolated project"
  return false
 var n := source.get_shader_parameter("detail_a") as Texture2D
 var f := source.get_shader_parameter("detail_b") as Texture2D
 if n == null or f == null or n.get_size() != Vector2(128,128) or f.get_size() != Vector2(128,128):
  error = "pinned water tile dimensions"
  return false
 var field := MeshInstance3D.new()
 var pad := BoxMesh.new()
 pad.size = Vector3(Yard.HALF.x*2,0.08,Yard.HALF.y*2)
 field.mesh = pad
 field.position.y = -0.04
 var clay := StandardMaterial3D.new()
 clay.albedo_color = SHADE
 clay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 field.material_override = clay
 add_child(field)
 var wet := MeshInstance3D.new()
 wet.mesh = weather.yard.disk_mesh
 puddle_surface = ShaderMaterial.new()
 puddle_surface.shader = Puddle
 puddle_surface.set_shader_parameter("ripple_tile",n)
 puddle_surface.set_shader_parameter("foam_tile",f)
 puddle_surface.set_shader_parameter("center",Yard.PUDDLE_CENTER)
 puddle_surface.set_shader_parameter("axes",Yard.PUDDLE_AXES)
 puddle_surface.set_shader_parameter("dry_clay",SHADE)
 wet.material_override = puddle_surface
 add_child(wet)
 _lane(_film(),Weather.DROP_CAP,false)
 _lane(_band(),Weather.PULSE_CAP,true)
 var profile: Dictionary = Phase.PROFILE["sage_scrub"]
 bush = ShaderMaterial.new()
 bush.shader = Sway
 bush.set_shader_parameter("species_offset_cycles",profile.offset)
 bush.set_shader_parameter("inverse_height_m",1.0/float(profile.height))
 for i in 3:
  var model := plant.instantiate() as Node3D
  model.position = Vector3(1.30+i*0.66,0,-1.75+(i%2)*0.45)
  add_child(model)
  var found := model.find_children("*","MeshInstance3D",true,false)
  if model is MeshInstance3D:
   found.push_front(model)
  if found.size() != 1:
   error = "pinned shrub must have one authored mesh"
   return false
  var scrub: MeshInstance3D = found[0]
  scrub.material_override = bush
  scrub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  scrub.extra_cull_margin = Phase.MAX_AMPLITUDE_M+0.01
  plant_triangles += scrub.mesh.surface_get_array_index_len(0)/3
 return true

func update(w: Node3D) -> void:
 var strength := float(w.wind_bp)/10000
 var wetness := float(w.wet_bp)/10000
 var phase := Phase.phase_at(w.tick)
 var max_sway: float = Phase.PROFILE["sage_scrub"].amplitude
 var amplitude := strength*max_sway
 bush.set_shader_parameter("phase_cycles",phase)
 bush.set_shader_parameter("amplitude_m",amplitude)
 puddle_surface.set_shader_parameter("wetness",wetness)
 puddle_surface.set_shader_parameter("gust",strength)
 puddle_surface.set_shader_parameter("clock_s",float(w.tick)/60.0)
 var drop_n := 0
 var pulse_n := 0
 var frames := [0,0,0]
 for slot: Dictionary in w.drops:
  if not slot.active:
   continue
  var up := Vector3(-Weather.DIRECTION.x*strength*Weather.MAX_DRIFT_M_S,float(slot.v),
   -Weather.DIRECTION.y*strength*Weather.MAX_DRIFT_M_S).normalized()
  var right := Vector3.RIGHT.slide(up).normalized()
  var basis := Basis(right,up,right.cross(up)).scaled(Vector3(1.0,0.68+float(slot.id%5)*0.12,1.0))
  renders[0].set_instance_transform(drop_n,Transform3D(basis,slot.p))
  renders[0].set_instance_color(drop_n,Color(0.66,0.83,0.82,0.56))
  drop_n += 1
 for slot: Dictionary in w.pulses:
  if not slot.active:
   continue
  var pulse_frame: int = w.phase_index(slot.birth)
  frames[pulse_frame] += 1
  var rad: float = RING_RADII[pulse_frame]
  var basis := Basis.IDENTITY.scaled(Vector3(rad,1,rad))
  renders[1].set_instance_transform(pulse_n,Transform3D(basis,slot.p+Vector3.UP*0.005))
  renders[1].set_instance_color(pulse_n,Color(0.73,0.95,0.86,RING_ALPHA[pulse_frame]))
  pulse_n += 1
 renders[0].visible_instance_count = drop_n
 renders[1].visible_instance_count = pulse_n
 readout = {"phase":phase,"gust":strength,"wet":wetness,"amplitude":amplitude,
  "drop_count":drop_n,"pulse_count":pulse_n,"frames":frames}
