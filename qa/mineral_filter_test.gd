extends SceneTree
## Exact physically source-backed mip chain. Tests independent of software raster FPS.
const SOURCE="res://assets/yozgand_real/materials/lime_plaster.webp"
const FAMILY="res://assets/yozgand_real/materials/native_house_plaster.gdshader"
const SHELL="res://assets/yozgand_real/exterior.gdshader"
var count=0
var bad=0
func check(ok:bool,label:String):
 count+=1
 if not ok:bad+=1;printerr("MINERAL_QA_FAIL ",label)
func _initialize():run.call_deferred()
func run():
 var texture:=load(SOURCE) as Texture2D
 check(texture!=null,"native source texture")
 var imported:=texture.get_image();var original:=Image.load_from_file(SOURCE)
 imported.convert(Image.FORMAT_RGBA8);original.convert(Image.FORMAT_RGBA8)
 var data:=imported.get_data()
 check(imported.has_mipmaps(),"real mip pyramid, not shader declaration only")
 check(imported.get_width()==512 and imported.get_height()==512,"base source 512x512 unchanged")
 check(imported.get_mipmap_count()==9,"1k...1px full mip pyramid from 512px")
 check(original.get_data()==data.slice(0,512*512*4),"all base RGBA pixels match existing source")
 var prior:=0
 for mip in range(1,10):
  var at:=imported.get_mipmap_offset(mip)
  check(at>prior,"mip level ordering")
  var dims:=512>>mip
  check(at+dims*dims*4<=data.size(),"all mip channels present")
  prior=at
 var end:=imported.get_mipmap_offset(9)
 check(data.size()==end+4,"pyramid ends in one complete packed RGBA texel")
 for k in [FAMILY,SHELL]:
  var shader:=load(k) as Shader
  check(shader!=null,"native shader load")
  var material:=ShaderMaterial.new();material.shader=shader
  check(shader.get_shader_uniform_list().any(func(row):return row.name=="architecture_filter_v2"),"runtime A/B uniform")
  check(shader.code.replace(" ","").contains("uniformboolarchitecture_filter_v2=true;"),"default refined without user toggle")
 print("MINERAL_DATA_TEST ",count-bad,"/",count," dims ",imported.get_size()," mipLevels ",imported.get_mipmap_count()," bytes ",data.size())
 quit(0 if bad==0 else 1)
