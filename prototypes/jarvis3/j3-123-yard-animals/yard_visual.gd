extends Node3D
## Render-only caller-driven visual. Neither pose nor LOD writes root motion.
const Maker:=preload("res://lofts.gd")
const PERIOD:={"horse":{"idle":3000000,"walk":1280000,"feed":3240000},
 "chicken":{"idle":1800000,"walk":720000,"peck":1240000}}
const HORSE_OFFSETS := [.0,.52,.26,.78]
const CHICKEN_OFFSETS := [.0,.5]
var species:=""
var lod:=0
var body: Node3D
var neck: Node3D
var head: Node3D
var tail: Node3D
var action_tip: Marker3D
var wings: Array[Node3D]=[]
var legs: Array=[]
var by_lod: Array=[[],[]]
var cached: Dictionary={}
var material: StandardMaterial3D

static func palette_material() -> StandardMaterial3D:
 var m:=StandardMaterial3D.new()
 m.vertex_color_use_as_albedo=true
 m.vertex_color_is_srgb=true
 m.roughness=.98
 return m

func configure(kind: String, shared: StandardMaterial3D=null) -> bool:
 if species!="" or not PERIOD.has(kind):
  return false
 if shared!=null and (not shared.vertex_color_use_as_albedo or not shared.vertex_color_is_srgb
   or shared.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or shared.albedo_texture!=null):
  return false
 species=kind
 material=shared if shared!=null else palette_material()
 var model:=Maker.new(kind,material)
 body=_pivot(self,"Body",Vector3.ZERO)
 neck=_pivot(self,"Neck",Vector3(0,1.216,-.536) if species=="horse" else Vector3(0,.337,-.105))
 head=_pivot(neck,"Head",Vector3(0,.439,-.414) if species=="horse" else Vector3(0,.134,-.109))
 tail=_pivot(self,"Tail",Vector3(0,1.19,.68) if species=="horse" else Vector3(0,.368,.155))
 _part(body,"body",model)
 _part(neck,"neck",model)
 _part(head,"head",model)
 _part(tail,"tail",model)
 action_tip=Marker3D.new()
 action_tip.name="MuzzleOrBeak"
 action_tip.position=Vector3(0,-.148,-.409) if species=="horse" else Vector3(0,-.027,-.130)
 head.add_child(action_tip)
 if species=="chicken":
  for side in 2:
   var sign_:float=-1.0 if side==0 else 1.0
   var pivot:=_pivot(body,"Wing%d"%side,Vector3(sign_*.104,.325,.022))
   wings.append(pivot)
   _part(pivot,"wing_left" if side==0 else "wing_right",model)
 for i in (4 if species=="horse" else 2):
  var horse := species=="horse"
  var front := not horse or i%2==0
  var left := i<(2 if horse else 1)
  var x := (-1.0 if left else 1.0)*(.164 if horse else .065)
  var hip := Vector3(x,1.042 if horse else .263,(-.48 if front else .509) if horse else .029)
  var upper:=_pivot(self,"Leg%d_Upper"%i,Vector3.ZERO)
  var lower:=_pivot(self,"Leg%d_Lower"%i,Vector3.ZERO)
  var foot:=_pivot(self,"Leg%d_Foot"%i,Vector3.ZERO)
  _part(upper,"upper_front" if front else "upper_rear",model)
  _part(lower,"lower",model)
  _part(foot,"foot",model)
  legs.append({"hip":hip,"upper":upper,"lower":lower,"foot":foot,"front":front})
 swap_lod(0)
 return pose("idle",0)

func _pivot(parent: Node3D,label: String,at: Vector3) -> Node3D:
 var node:=Node3D.new()
 node.name=label
 node.position=at
 parent.add_child(node)
 return node

func _part(node: Node3D,label: String,model: RefCounted) -> void:
 for tier in 2:
  var id:="%s_%d"%[label,tier]
  if not cached.has(id):
   cached[id]=model.make(label,tier)
  var mesh:=MeshInstance3D.new()
  mesh.name="LOD%d"%tier
  mesh.mesh=cached[id]
  mesh.visible=(tier==0)
  mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  node.add_child(mesh)
  by_lod[tier].append(mesh)

func set_visual_lod(tier:int) -> bool:
 return swap_lod(tier)

func swap_lod(tier:int) -> bool:
 if species=="" or tier<0 or tier>1:
  return false
 lod=tier
 for i in 2:
  for mi:MeshInstance3D in by_lod[i]:
   mi.visible=i==tier
 return true

func _shape(clip:String,us:int) -> Dictionary:
 var length:int=PERIOD[species][clip]
 var phase:=float(posmod(us,length))/float(length)
 var theta:=phase*TAU
 var horse:=species=="horse"
 var walk:=1.0 if clip=="walk" else 0.0
 var bob:=sin(theta)*(.007 if horse else .004)
 if walk>.5:
  bob=sin(2.0*theta)*(.014 if horse else .012)
 var bend:=deg_to_rad(3.8)*sin(theta)
 var tilt:=deg_to_rad(5.0)*sin(theta-.5)
 var yaw:=deg_to_rad(6.0)*cos(theta)*(1.0-walk)
 var dip:=0.0
 if clip=="feed":
  bend=deg_to_rad(-75.0+4.5*sin(theta*2.0))
  tilt=deg_to_rad(-4.0+3.0*sin(theta*3.0))
  dip=-.118
 if clip=="peck":
  # Uneven double-peck with release. No animation event, feed consumption, or ground write.
  var strike:=maxf(pow(maxf(0.,sin(theta)),12.),.87*pow(maxf(0.,sin(theta-.78)),16.))
  bend=deg_to_rad(-19.0-64.0*strike)
  tilt=deg_to_rad(-4.0 - 25.0*strike)
  dip=-.047-.074*strike
  yaw=deg_to_rad(3.0)*cos(theta)
 var phases:=HORSE_OFFSETS if horse else CHICKEN_OFFSETS
 var stance:=.67 if horse else .57
 var foot_points:Array[Vector2]=[]
 for i in phases.size():
  var g:=fposmod(phase+phases[i],1.0)
  var swing:=clampf((g-stance)/(1.0-stance),0.0,1.0)
  var push:=1.0-2.0*smoothstep(0.0,stance,g)+2.0*smoothstep(0.0,1.0,swing)
  foot_points.append(Vector2(walk*push*(-.192 if horse else -.074),
     walk*pow(sin(PI*swing),2.0)*(.091 if horse else .043)))
 return {"body":bob,"neck_pitch":bend,"head_pitch":tilt,"head_yaw":yaw,"dip":dip,
   "tail":deg_to_rad(11.0 if horse else 4.0)*sin(theta-.7),
   "wing":deg_to_rad(2.2)*sin(theta*2.0),"points":foot_points}

func _bone(node:Node3D,start:Vector3,end:Vector3) -> void:
 var d:=end-start
 node.position=start
 node.rotation.x=atan2(d.z,d.y)
 node.scale=Vector3(1,d.length(),1)

func _legs(i:int,bob:float,p:Vector2) -> void:
 var leg:Dictionary=legs[i]
 var horse:=species=="horse"
 var hip:Vector3=leg.hip+Vector3(0,bob,0)
 var foot_thickness:=.103 if horse else .026
 var toe:=Vector3(hip.x,p.y,hip.z+p.x)
 var ankle:=toe+Vector3.UP*foot_thickness
 var axis:Vector3=(ankle-hip).normalized()
 var d:float=(ankle-hip).length()
 var a:=.507 if horse else .120
 var b:=.480 if horse else .146
 var t:float=(a*a+d*d-b*b)/(2.0*d)
 var h:=sqrt(maxf(0.0,a*a-t*t))
 var knee:=hip+axis*t+Vector3(0,-axis.z,axis.y)*h*(1.0 if leg.front else -1.0)
 _bone(leg.upper,hip,knee)
 _bone(leg.lower,knee,ankle)
 leg.foot.position=toe

func pose(clip:String,us:int)->bool:
 return blend_pose(clip,us,clip,us,0.)

func blend_pose(a:String,ta:int,b:String,tb:int,weight:float)->bool:
 if (species=="" or not PERIOD[species].has(a) or not PERIOD[species].has(b) or
  not is_finite(weight) or weight<0 or weight>1):
  return false
 var horse:=species=="horse"
 var x:=_shape(a,ta)
 var y:=_shape(b,tb)
 var bob:=lerpf(x.body,y.body,weight)
 body.position.y=bob
 neck.position=Vector3(0,(1.216 if horse else .337)+bob+lerpf(x.dip,y.dip,weight),-.536 if horse else -.105)
 neck.rotation.x=lerpf(x.neck_pitch,y.neck_pitch,weight)
 head.rotation=Vector3(lerpf(x.head_pitch,y.head_pitch,weight),lerpf(x.head_yaw,y.head_yaw,weight),0)
 tail.position.y=(1.19 if horse else .368)+bob
 tail.rotation.y=lerpf(x.tail,y.tail,weight)
 for i in wings.size():
  wings[i].rotation.z=lerpf(x.wing,y.wing,weight)*(-1.0 if i==0 else 1.0)
 for i in legs.size():
  var left:Vector2=x.points[i]
  _legs(i,bob,left.lerp(y.points[i],weight))
 return true
