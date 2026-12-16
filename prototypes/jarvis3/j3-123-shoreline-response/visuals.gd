extends Node3D
## Fixed-order instanced rendering. No new meshes/materials/nodes per cue.
const Pool = preload("res://cue_pool.gd")
const Profile = preload("res://profile.gd")
const BankShader = preload("res://bank.gdshader")
const WaterShader = preload("res://water.gdshader")
const CueShader = preload("res://cue.gdshader")
const WATER_SOURCE := "res://assets/jarvis3/j3-004-water-surface-details/preview_1.tres"
const GROUND_SOURCE := "res://assets/jarvis3/j3-012-wet-dry-ground/"
const CIRCLE_SIDES := 24
var lanes: Array[MultiMesh] = []
var triangles: Array[int] = []
var water: ShaderMaterial
var stone: MeshInstance3D
var error := ""

func _finish(st: SurfaceTool) -> ArrayMesh:
 st.generate_normals()
 return st.commit()

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
 st.add_vertex(a)
 st.add_vertex(b)
 st.add_vertex(c)

func _polygon(st: SurfaceTool, outline: Array[Vector2]) -> void:
 var origin := Vector3(outline[0].x,0.0,outline[0].y)
 for i in range(1,outline.size()-1):
  _triangle(st,origin,Vector3(outline[i].x,0,outline[i].y),Vector3(outline[i+1].x,0,outline[i+1].y))

func _print_mesh() -> ArrayMesh:
 var st := SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 # Contoured toe and separated heel plus one bridge. No decal or texture.
 _polygon(st,[Vector2(-0.055,-0.114),Vector2(-0.028,-0.148),Vector2(0.030,-0.149),
  Vector2(0.061,-0.120),Vector2(0.066,-0.083),Vector2(0.056,-0.036),
  Vector2(0.027,-0.005),Vector2(-0.046,-0.008),Vector2(-0.061,-0.049)])
 _polygon(st,[Vector2(-0.041,0.025),Vector2(0.029,0.023),Vector2(0.041,0.042),
  Vector2(0.036,0.108),Vector2(0.020,0.132),Vector2(-0.029,0.132),Vector2(-0.048,0.107)])
 _polygon(st,[Vector2(0.032,-0.010),Vector2(0.047,-0.014),Vector2(0.040,0.036),Vector2(0.024,0.029)])
 return _finish(st)

func _ring_mesh() -> ArrayMesh:
 var st := SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for belt in [Vector2(0.90,1.0),Vector2(0.59,0.66)]:
  for i in CIRCLE_SIDES:
   var a := Vector3(cos(TAU*i/CIRCLE_SIDES),0,sin(TAU*i/CIRCLE_SIDES))
   var b := Vector3(cos(TAU*(i+1)/CIRCLE_SIDES),0,sin(TAU*(i+1)/CIRCLE_SIDES))
   _triangle(st,a*belt.x,a*belt.y,b*belt.y)
   _triangle(st,a*belt.x,b*belt.y,b*belt.x)
 return _finish(st)

func _splash_mesh() -> ArrayMesh:
 var st := SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for i in 7:
  var a := i*TAU/7
  var dir := Vector3(cos(a),0,sin(a))
  var across := Vector3(-dir.z,0,dir.x)
  var height := 0.62+(i%3)*0.14
  var top := dir*(0.45+0.11*(i%2))+Vector3.UP*height
  var middle := dir*0.25+Vector3.UP*(height*0.49)
  _triangle(st,dir*0.09+across*0.04,middle+across*0.075,middle-across*0.070)
  _triangle(st,middle-across*0.070,middle+across*0.075,top)
  _triangle(st,top+Vector3.UP*0.080-across*0.048,top+Vector3.UP*0.080+across*0.048,top+Vector3.UP*0.17)
 return _finish(st)

func _cue_mesh(mesh: ArrayMesh, lane: int, level: float) -> void:
 var multi := MultiMesh.new()
 multi.transform_format = MultiMesh.TRANSFORM_3D
 multi.use_colors = true
 multi.mesh = mesh
 multi.instance_count = Pool.CAPS[lane]
 multi.visible_instance_count = 0
 multi.custom_aabb = AABB(Vector3(-7,-2,-8),Vector3(14,5,14))
 var node := MultiMeshInstance3D.new()
 node.multimesh = multi
 node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 var mat := ShaderMaterial.new()
 mat.shader = CueShader
 mat.set_shader_parameter("water_clip",float(lane > 0))
 mat.set_shader_parameter("level",level)
 node.material_override = mat
 add_child(node)
 lanes.append(multi)
 triangles.append(mesh.surface_get_array_len(0)/3)

func setup(response: Node3D) -> bool:
 var swatch := ResourceLoader.load(WATER_SOURCE) as ShaderMaterial
 var dry := ResourceLoader.load(GROUND_SOURCE + "dry.tres") as StandardMaterial3D
 var wet := ResourceLoader.load(GROUND_SOURCE + "wet.tres") as StandardMaterial3D
 if swatch == null or dry == null or wet == null:
  error = "missing pinned resources; use prepare.py"
  return false
 var detail_normal := swatch.get_shader_parameter("detail_a") as Texture2D
 var detail_foam := swatch.get_shader_parameter("detail_b") as Texture2D
 if detail_normal == null or detail_foam == null or detail_normal.get_size() != Vector2(128,128) \
    or detail_foam.get_size() != Vector2(128,128):
  error = "invalid native ripple or foam input"
  return false
 var land := MeshInstance3D.new()
 land.mesh = response.terrain_mesh
 var bank := ShaderMaterial.new()
 bank.shader = BankShader
 bank.set_shader_parameter("dry",dry.albedo_color)
 bank.set_shader_parameter("wet",wet.albedo_color)
 bank.set_shader_parameter("level",response.water_y)
 land.material_override = bank
 add_child(land)
 var plane := MeshInstance3D.new()
 var slab := PlaneMesh.new()
 slab.size = Vector2(Profile.X1-Profile.X0,Profile.Z1-Profile.Z0)
 plane.mesh = slab
 plane.position = Vector3((Profile.X0+Profile.X1)*0.5,response.water_y,(Profile.Z0+Profile.Z1)*0.5)
 water = ShaderMaterial.new()
 water.shader = WaterShader
 water.set_shader_parameter("level",response.water_y)
 water.set_shader_parameter("detail_normal",detail_normal)
 water.set_shader_parameter("detail_foam",detail_foam)
 plane.material_override = water
 add_child(plane)
 _cue_mesh(_print_mesh(),0,response.water_y)
 _cue_mesh(_ring_mesh(),1,response.water_y)
 _cue_mesh(_splash_mesh(),2,response.water_y)
 stone = MeshInstance3D.new()
 var rock := SphereMesh.new()
 rock.radial_segments = 8
 rock.rings = 3
 rock.radius = 0.063
 rock.height = 0.088
 stone.mesh = rock
 var material := StandardMaterial3D.new()
 material.albedo_color = Color(0.36,0.41,0.36)
 material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 stone.material_override = material
 stone.visible = false
 add_child(stone)
 return true

func update(response: Node3D) -> void:
 water.set_shader_parameter("seconds",float(response.tick)/Profile.TICK_HZ)
 stone.visible = response.stone_mode == "flying"
 stone.position = response.stone_p
 for k in lanes.size():
  var mm := lanes[k]
  var count := 0
  for row: Dictionary in response.pool.lanes[k]:
   if row.life <= 0:
    continue
   var age := 1.0-float(row.life)/float(Pool.TTL[k])
   var at: Vector3 = row.p
   var basis := Basis.IDENTITY
   var color := Color.WHITE
   var fade := 1.0-smoothstep(0.43,1.0,age)
   if k == 0:
    var n: Vector3 = row.normal.normalized()
    var heading := Vector3.FORWARD.rotated(Vector3.UP,row.bearing).slide(n).normalized()
    basis = Basis(heading.cross(n)*float(row.side),n,-heading)
    at += n*0.0075
    color = Color(0.17,0.104,0.067,0.35*fade) if row.variant == "dry" else Color(0.085,0.075,0.050,0.68*fade)
   elif k == 1:
    var rad := (0.08+age*0.72)*(0.79+0.42*float(row.strength))
    basis = basis.scaled(Vector3(rad,1.0,rad))
    at.y += 0.006
    color = Color(0.71,0.91,0.84,0.64*fade)
   else:
    var w := (0.067+age*0.30)*float(row.strength)
    var h := (0.11+sin(age*PI)*0.36)*float(row.strength)
    basis = Basis(Vector3.UP,row.birth*0.61).scaled(Vector3(w,h,w))
    at.y += 0.008
    color = Color(0.85,0.97,0.92,0.80*fade)
   mm.set_instance_transform(count,Transform3D(basis,at))
   mm.set_instance_color(count,color)
   count += 1
  mm.visible_instance_count = count
