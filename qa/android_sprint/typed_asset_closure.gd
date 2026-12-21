extends SceneTree
## Nonshipping desktop-native acceptance: load the typed selected files FROM
## an exported Android PCK, using the matching source preset only for the list.
## This checks nonempty native scenes / decoded metadata, not rendering or FPS.
const ROLES := {
 "glb":"scene", "tscn":"scene", "scn":"scene", "png":"image", "jpg":"image", "webp":"image",
 "svg":"image", "wav":"audio", "ogg":"audio", "json":"data", "gdshader":"shader",
 "gdshaderinc":"include", "res":"resource", "tres":"resource",
}

func _initialize() -> void:
 call_deferred("probe")

func probe() -> void:
 var args := OS.get_cmdline_user_args()
 if args.is_empty() or not args[0].is_absolute_path():
  printerr("Pass the absolute matching source export_presets.cfg; optional extra res://*.gd follow.")
  quit(2); return
 var config:=ConfigFile.new()
 if config.load(args[0])!=OK:
  printerr("Cannot read export preset"); quit(2); return
 var preset:=""
 for section:String in config.get_sections():
  if config.get_value(section,"platform","")=="Android" and config.get_value(section,"name","")=="Android":
   preset=section; break
 if preset=="" or not config.has_section_key(preset,"export_files"):
  printerr("Missing explicit Android resource list"); quit(2); return
 var selected: Dictionary={}
 for path:String in config.get_value(preset,"export_files"):
  var role:String=ROLES.get(path.get_extension(),"")
  if role!="":
   selected[path]=role
 for i in range(1,args.size()):
  var path:String=args[i]
  if not path.begins_with("res://") or path.get_extension()!="gd":
   printerr("Additional probes must be res:// GDScript paths"); quit(2); return
  selected[path]="extra_script"
 var counts:Dictionary={};var nodes:=0;var faults:Array[String]=[]
 var short_audio:=INF;var n:=0
 for path:String in selected:
  var role:String=selected[path]
  var asset=ResourceLoader.load(path,"",ResourceLoader.CACHE_MODE_REUSE)
  var ok:=is_instance_valid(asset)
  if ok:
   match role:
    "scene":
     ok=asset is PackedScene and asset.can_instantiate() and asset.get_state().get_node_count()>0
     if ok:nodes+=asset.get_state().get_node_count()
    "image":ok=asset is Texture2D and asset.get_width()>0 and asset.get_height()>0
    "audio":
     ok=asset is AudioStream and asset.get_length()>0
     if ok:short_audio=minf(short_audio,asset.get_length())
    "data":ok=asset is JSON and asset.data!=null
    "shader":ok=asset is Shader and not String(asset.code).is_empty()
    "include":ok=asset is ShaderInclude and not String(asset.code).is_empty()
    "resource":ok=asset is Resource
    "extra_script":ok=asset is Script and asset.can_instantiate()
    _:ok=false
  if ok:counts[role]=int(counts.get(role,0))+1
  else:faults.append(path)
  asset=null; n+=1
  if n%16==0:await process_frame
 for role:String in ["scene","image","audio","data","shader","include","resource"]:
  if int(counts.get(role,0))==0:faults.append("No loaded "+role)
 print("NATIVE_CONTENT ", JSON.stringify({"selected":selected.size(),"passed":counts,
   "packed_nodes":nodes,"shortest_audio_seconds":short_audio,"failed":faults,
   "scope":"Native packed resources; no proof of GPU rendering, hardware FPS or every runtime interaction."}))
 quit(0 if faults.is_empty() else 1)
