extends SceneTree
## Real engine probe lifecycle, not a handset colorimetry or thermal test.
const Bank=preload("res://game/yozgand/district_reflection_bank.gd")
class TestLand extends Node3D:
 var panj:Node3D
 func arrival_marker()->Vector3:return Vector3.ZERO
var n:=0
var failures:=0
func _initialize():run.call_deferred()
func ck(ok:bool,label:String):
 n+=1
 if not ok:failures+=1
 print("PASS " if ok else "FAIL ",label)
func tick(bank:Node3D,p:Vector3,period:int,wet:=0.,speed:=0.,dt:=1./60.):
 bank.tick(p,period,wet,dt,speed)
func build(bank:Node3D)->void:
 for i in 20:
  tick(bank,Vector3.ZERO,0)
  if is_instance_valid(bank.probe):return
func warm(bank:Node3D)->void:
 for i in Bank.CAPTURE_SETTLE_FRAMES+2:await process_frame
 for i in 70:tick(bank,Vector3.ZERO,0)
func run():
 var land:=TestLand.new();root.add_child(land)
 var scene:=Node3D.new();scene.name="RoadsFieldsAndRills";land.add_child(scene)
 for i in 12:
  var mesh:=MeshInstance3D.new();mesh.mesh=BoxMesh.new();mesh.position=Vector3(i+2,0,2);scene.add_child(mesh)
 var env:=Environment.new()
 env.tonemap_mode=Environment.TONE_MAPPER_REINHARDT
 env.tonemap_exposure=1.13;env.tonemap_white=2.
 env.ambient_light_color=Color("#c0cedb");env.ambient_light_energy=.64
 var world_env:=WorldEnvironment.new();world_env.environment=env;root.add_child(world_env)
 var sun:=DirectionalLight3D.new();sun.light_energy=1.01;sun.light_color=Color("#ffebcc");root.add_child(sun)
 var bank:=Bank.new();land.add_child(bank);bank.setup(land)
 build(bank)
 if not is_instance_valid(bank.probe):ck(false,"actual local probe mounts");quit(1);return
 ck(bank.probe.intensity==0 and bank.probe.ambient_mode==ReflectionProbe.AMBIENT_DISABLED,"local cube cannot replace global diffuse lighting")
 ck(bank.probe.update_mode==ReflectionProbe.UPDATE_ONCE,"one capture no repeated updates")
 await warm(bank)
 ck(bank.probe.intensity>.999,"stationary cube gradually reaches intended intensity")
 var captures:int=bank.captures
 var previous:=float(bank.probe.intensity)
 var smooth:=true
 var before_edge:=0.
 var after_edge:=0.
 for i in 180:
  var d:=float(i)*25./60.
  var pos:=Vector3(d/sqrt(2.),0,d/sqrt(2.))
  tick(bank,pos,0,0.,25.)
  var weight:=float(bank.probe.intensity) if is_instance_valid(bank.probe) else 0.
  smooth=smooth and weight<=previous+.0001 and absf(weight-previous)<=1./(60.*Bank.FADE_SECONDS)+.0001
  if d>=70. and d<71.:before_edge=weight
  if d>=71. and d<72.:after_edge=weight
  previous=weight
 ck(smooth,"90 km/h diagonal: no discontinuity at probe release")
 print("REFLECTION_EDGE ",before_edge," -> ",after_edge)
 for i in 80:tick(bank,Vector3(60.,0,60.),0,0.,25.)
 ck(not is_instance_valid(bank.probe) and bank.captures==captures,"probe retires only after reaching zero; moving car never recaptures")
 for i in 120:tick(bank,Vector3.ZERO,0,0.,25.)
 ck(bank.captures==captures,"no capture during continued driving even through hub")
 for i in 90:tick(bank,Vector3.ZERO,0)
 ck(is_instance_valid(bank.probe) and bank.captures==captures+1,"one capture only once stationary")
 await warm(bank)
 var prior:=float(bank.probe.intensity)
 tick(bank,Vector3.ZERO,0,.9)
 ck(is_instance_valid(bank.probe) and bank.probe.intensity<prior and bank.probe.intensity>0.,"wet-state replacement fades the existing cube")
 for i in 60:tick(bank,Vector3.ZERO,0,.9)
 ck(is_instance_valid(bank.probe) and bank.captures==captures+2 and bank.probe.intensity==0.,"one stationary wet capture with zero initial blend")
 ck(env.tonemap_mode==Environment.TONE_MAPPER_REINHARDT and is_equal_approx(env.tonemap_exposure,1.13) and is_equal_approx(env.tonemap_white,2.) and env.ambient_light_color==Color("#c0cedb") and is_equal_approx(env.ambient_light_energy,.64) and sun.light_color==Color("#ffebcc") and is_equal_approx(sun.light_energy,1.01),"sun, fixed warm grade, exposure unchanged across lifecycle")
 print("CODE38_REFLECTION_STABILITY ",n-failures,"/",n)
 quit(int(failures>0))
