extends Node3D
## Render-only, root stays where caller puts it. No actor, AI, collision or behavior.
const Meshes := preload("res://animal_meshes.gd")
const SPECIES := {"cattle":1.0,"goat":.66}
const PERIOD := {"idle":2400000,"walk":1200000,"feed":3000000,"drink":3600000}
const LEG_H := .660
const HOOF_HALF := .078
const SUPPORT := .68
const ORDER := ["front_left","rear_left","front_right","rear_right"]
const PHASES := [0.0,.55,.25,.80]

var species := ""
var lod := 0
var body: Node3D
var head: Node3D
var tail: Node3D
var nose: Marker3D
var legs: Array[Node3D] = []
var pivots: Array[Vector3] = []
var meshes_by_lod: Array = [[],[]]
var part_meshes := {}
var size_scale := 1.0
var shared_material: StandardMaterial3D

func configure(kind: String, material_override_for_fixture: StandardMaterial3D = null) -> bool:
 if species != "" or not SPECIES.has(kind):
  return false
 if material_override_for_fixture!=null and (
  not material_override_for_fixture.vertex_color_use_as_albedo or
  not material_override_for_fixture.vertex_color_is_srgb or
  material_override_for_fixture.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or
  material_override_for_fixture.albedo_texture!=null):
  return false
 species = kind
 size_scale = SPECIES[kind]
 shared_material=material_override_for_fixture
 if shared_material==null:
  shared_material=make_material()
 var maker := Meshes.new(kind,shared_material)
 body=_pivot("Body",Vector3.ZERO)
 head=_pivot("Head",Vector3(0,.970,-.390))
 tail=_pivot("Tail",Vector3(0,.911,.563))
 _part(body,"body",maker)
 _part(head,"head",maker)
 _part(tail,"tail",maker)
 nose=Marker3D.new()
 nose.name="Nose"
 nose.position=Vector3(0,-.105,-.686)*size_scale
 head.add_child(nose)
 for i in 4:
  var rest := Vector3(-.172 if i<2 else .172,LEG_H,.443 if i%2 else -.365)*size_scale
  pivots.append(rest)
  var hip := _pivot(ORDER[i],rest / size_scale)
  legs.append(hip)
  _part(hip,"leg",maker,i%2==1)
 set_visual_lod(0)
 return pose("idle",0)

static func make_material() -> StandardMaterial3D:
 var m := StandardMaterial3D.new()
 m.vertex_color_use_as_albedo=true
 m.vertex_color_is_srgb=true
 m.roughness=.98
 return m

func _pivot(label: String,location: Vector3) -> Node3D:
 var n := Node3D.new()
 n.name=label
 n.position=location*size_scale
 add_child(n)
 return n

func _part(pivot: Node3D,role: String,maker: RefCounted,hind := false) -> void:
 for n in 2:
  var mi := MeshInstance3D.new()
  mi.name="LOD%d" % n
  var key := "%s/%d/%d" % [role,n,int(hind)]
  if not part_meshes.has(key):
   part_meshes[key]=maker.make(role,n,hind)
  mi.mesh=part_meshes[key]
  mi.scale=Vector3.ONE*size_scale
  mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  mi.visible=n==0
  pivot.add_child(mi)
  meshes_by_lod[n].append(mi)

func set_visual_lod(level: int) -> bool:
 if not (level==0 or level==1) or species == "":
  return false
 lod=level
 for n in 2:
  for m: MeshInstance3D in meshes_by_lod[n]:
   m.visible=n==level
 return true

func _parameters(clip: String,time_us: int) -> Dictionary:
 var t := float(posmod(time_us,PERIOD[clip])) / float(PERIOD[clip])
 var a := TAU*t
 var degrees := 0.0
 var yaw := 0.0
 var dip := 0.0
 var bob := .005*sin(a)
 var walk := 0.0
 var tail_yaw := deg_to_rad(10.0)*sin(a+.5)
 match clip:
  "idle":
   degrees=4.0*sin(a-.4)
   yaw=deg_to_rad(8.0)*sin(a+.35)
  "walk":
   walk=1.0
   bob=.015*sin(2.0*a)
   degrees=3.5*sin(2.0*a-.6)
   tail_yaw=deg_to_rad(12.0)*sin(a-.8)
  "feed":
   degrees=-72.0+3.0*sin(3.0*a)+1.8*cos(a)
   dip=-.124
   yaw=deg_to_rad(7.5)*sin(a)
  "drink":
   degrees=-56.0+2.8*sin(3.0*a)
   dip=-.083
   yaw=deg_to_rad(2.5)*sin(a)
 var positions: Array[Vector2] = []
 for i in 4:
  var local_phase := fposmod(t+PHASES[i],1.0)
  var fly := clampf((local_phase-SUPPORT)/(1.0-SUPPORT),0.0,1.0)
  var reach := 1.0-2.0*smoothstep(0.0,SUPPORT,local_phase)+2.0*smoothstep(0.0,1.0,fly)
  positions.append(Vector2(deg_to_rad(14.0)*walk*reach,.069*walk*pow(sin(PI*fly),2.0)))
 return {"bob":bob,"dip":dip,"head_pitch":deg_to_rad(degrees),"head_yaw":yaw,
     "tail_yaw":tail_yaw,"legs":positions}

func pose(clip: String,time_us: int) -> bool:
 return blend_pose(clip,time_us,clip,time_us,0.0)

func blend_pose(a: String,ta: int,b: String,tb: int,weight: float) -> bool:
 if species=="" or not PERIOD.has(a) or not PERIOD.has(b) or not is_finite(weight) or weight<0 or weight>1:
  return false
 var left := _parameters(a,ta)
 var right := _parameters(b,tb)
 var bob := lerpf(left.bob,right.bob,weight)
 body.position.y=bob*size_scale
 head.position=Vector3(0,.970+bob+lerpf(left.dip,right.dip,weight),-.390)*size_scale
 head.rotation=Vector3(lerpf(left.head_pitch,right.head_pitch,weight),
                        lerpf(left.head_yaw,right.head_yaw,weight),0)
 tail.position=Vector3(0,.911+bob,.563)*size_scale
 tail.rotation.y=lerpf(left.tail_yaw,right.tail_yaw,weight)
 for i in 4:
  var l: Vector2 = left.legs[i]
  var angle := l.lerp(right.legs[i],weight)
  # Match the lowest heel/toe corner of BOTH budgets, not the leg centre.
  var reach := LEG_H*cos(angle.x)+HOOF_HALF*absf(sin(angle.x))
  legs[i].position=Vector3(pivots[i].x,(reach+angle.y)*size_scale,pivots[i].z)
  legs[i].rotation.x=angle.x
 return true
