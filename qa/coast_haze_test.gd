extends SceneTree
## Actual Environment/Light resources against the retained published code.
const Current=preload("res://game/atmosphere.gd")
const Previous=preload("res://qa/fixtures/atmosphere_bdcf3b.gd")
const Climate=preload("res://game/climate.gd")
const SOURCES:=["game/atmosphere.gd","qa/fixtures/atmosphere_bdcf3b.gd","game/climate.gd","qa/coast_haze_test.gd"]
var checks:Array[Dictionary]=[]
func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
 checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func rig(script:GDScript)->Dictionary:
 var holder:=Node3D.new();root.add_child(holder)
 var env:=Environment.new();env.sky=Sky.new()
 var sun:=DirectionalLight3D.new();holder.add_child(sun)
 var sky:=ShaderMaterial.new();sky.shader=preload("res://shaders/panorama.gdshader");env.sky.sky_material=sky
 var water:=ShaderMaterial.new();water.shader=preload("res://shaders/water.gdshader")
 var earth:=ShaderMaterial.new();earth.shader=preload("res://shaders/terrain.gdshader")
 var node:Node3D=script.new();holder.add_child(node);node.setup(env,sun,sky,water,earth)
 return {"root":holder,"env":env,"sun":sun,"node":node,"sky":sky,"water":water,"earth":earth}
func source_hashes()->Dictionary:
 var result:Dictionary={}
 for path in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
 return result
func run()->void:
 var source_before:=source_hashes()
 var before:=rig(Previous);var after:=rig(Current)
 var optical_equal:=true;var light_equal:=true;var weather_equal:=true;var night_equal:=true
 var alphas:Array=[];var maximum_clear_delta:=0.0;var compared:=0
 for hour in [8.5,12.5,14.5,16.5,18.0,23.0,53.5]:
  var state:=Climate.sample(hour)
  for z in [0.0,216.0,217.0,1500.0]:
   var eye:=Vector3(-1.2,1.7,z)
   before.node.apply(state,eye,0.0,false);after.node.apply(state,eye,0.0,false)
   for key in ["fog_enabled","fog_mode","fog_density","fog_height","fog_height_density","fog_aerial_perspective","fog_sun_scatter","fog_sky_affect","fog_light_energy"]:
    optical_equal=optical_equal and before.env.get(key)==after.env.get(key)
   for key in ["tonemap_mode","tonemap_exposure","ambient_light_source","ambient_light_color","ambient_light_energy","reflected_light_source"]:
    light_equal=light_equal and before.env.get(key)==after.env.get(key)
   light_equal=light_equal and before.sun.global_transform==after.sun.global_transform and before.sun.light_color==after.sun.light_color and before.sun.light_energy==after.sun.light_energy and before.sun.shadow_enabled==after.sun.shadow_enabled
   var delta:Color=before.env.fog_light_color-after.env.fog_light_color
   var difference:=maxf(absf(delta.r),maxf(absf(delta.g),absf(delta.b)))
   if state.rain>=.025 or state.fog>=.025:weather_equal=weather_equal and difference<.000001
   if state.daylight==0.0:night_equal=night_equal and difference<.000001
   if hour==8.5:maximum_clear_delta=maxf(maximum_clear_delta,difference)
   if z==0.0:
    var row:={"hour":hour,"rain":state.rain,"fog":state.fog,"density":after.env.fog_density,"old_color":str(before.env.fog_light_color),"new_color":str(after.env.fog_light_color)}
    for metres in [10,50,300,700]:row["opacity_%dm"%metres]=1.0-exp(-float(after.env.fog_density)*metres)
    alphas.append(row)
   compared+=1
 check("actual clear-air tint changes while the original source remains reproducible",maximum_clear_delta>.2,maximum_clear_delta)
 check("all fog density height mode and opacity inputs remain exact in28states",optical_equal,compared)
 check("sun shadows exposure ambient and reflection inputs remain exact",light_equal)
 check("actual rain and fog retain their exact published tint and visibility",weather_equal)
 check("actual night retains the exact published tint and light",night_equal)
 check("clear300m still retains depth instead of disabling fog",alphas[0].opacity_300m>.3 and alphas[0].opacity_300m<.5,alphas[0])
 var heavy:Dictionary=alphas[1];var mist:Dictionary=alphas[6]
 check("rain continues obscuring distant300m terrain",heavy.rain>.6 and heavy.opacity_300m>.95,heavy)
 check("heavy morning fog still obscures50m terrain",mist.fog>.8 and mist.opacity_50m>.95,mist)
 before.root.queue_free();after.root.queue_free()
 for i in 3:await process_frame
 var source_unchanged:=source_before==source_hashes()
 var passed:=checks.all(func(row):return row.passed) and source_unchanged
 FileAccess.open("res://build/coast-haze-native.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"source_hashes":source_before,"source_unchanged":source_unchanged,"optical_depth_rows":alphas,"engine":Engine.get_version_info().string,"scope":"Real Environment/Light properties; opacity rows are exponential density calculations, not measured pixel or A35 performance claims."},"\t"))
 print("OROM_COAST_HAZE_OK" if passed else "OROM_COAST_HAZE_FAILED");quit(0 if passed else 1)
