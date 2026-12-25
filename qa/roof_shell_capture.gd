extends SceneTree
# Actual district, 17:00 game solar/environment controller and production shell meshes.
# Identical camera/material instances and same mesh residency for each A/B.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
const LIGHT=preload("res://game/yozgand/visit_lighting.gd")
const PANJ=preload("res://game/yozgand/panj-quarter.json")
const WEST=preload("res://game/yozgand/west-neighborhood.json")
const CENTER=preload("res://game/yozgand/yozgand.json")
class Viewer extends Node3D:
 var camera:=Camera3D.new()
 func _ready():add_child(camera)
func _initialize():work.call_deferred()
func row_of(tab:Array,id:String)->Dictionary:
 for item:Dictionary in tab:
  if item.id==id:return item
 return {}
func work():
 var folder:=OS.get_environment("OROM_ROOF_QA")
 if folder.is_empty():quit(2);return
 RenderingServer.set_render_loop_enabled(false)
 var vp:=SubViewport.new();vp.size=Vector2i(1280,720);vp.own_world_3d=true;vp.scaling_3d_scale=1.;vp.render_target_update_mode=SubViewport.UPDATE_DISABLED
 vp.msaa_3d=Viewport.MSAA_4X;vp.anisotropic_filtering_level=Viewport.ANISOTROPY_4X;root.add_child(vp)
 var area:=AREA.instantiate();vp.add_child(area)
 for i in 1800:
  if area.build_ok:break
  await process_frame
 if not area.build_ok:printerr("District not built");quit(3);return
 var env:=WorldEnvironment.new();var e:=Environment.new();var sky:=Sky.new();sky.sky_material=ProceduralSkyMaterial.new()
 e.sky=sky;e.background_mode=Environment.BG_SKY;env.environment=e;vp.add_child(env)
 var sun:=DirectionalLight3D.new();sun.shadow_enabled=true;sun.directional_shadow_max_distance=72.;vp.add_child(sun)
 var viewer:=Viewer.new();vp.add_child(viewer);viewer.camera.make_current();viewer.camera.fov=53.
 var ui:=Control.new();root.add_child(ui);var light:=LIGHT.new();ui.add_child(light)
 if not light.setup(vp,ui,viewer,null,true):quit(4);return
 var mats:Array=[area.get_node("ExteriorOnlyBuildings")._mat,area.panj_quarter.shell]
 for m:ShaderMaterial in mats:
  if not m.get_shader_parameter("fitted_roof_skin") or m.get_shader_parameter("roof_sheet")==null or m.get_shader_parameter("gable_board")==null:quit(5);return
 var samples:Array=[
  ["panj",PANJ.data.buildings,"pr:1c8200bc84d588",8.,3.3],
  ["yozgand",CENTER.data.buildings,"049f5939745882",8.,2.7],
  ["west",WEST.data.buildings,"wr:00190931a2f85b",9.,4.8]]
 for sam:Array in samples:
  var r:=row_of(sam[1],sam[2]);if r.is_empty():quit(6);return
  var ctr:=Vector3(r.center[0],0,r.center[1]);ctr.y=area.visit_floor_at(ctr.x,ctr.z)
  var best:=-1.;var edge:=Vector2.ZERO;var end:=Vector2.ZERO
  for i in r.footprint.size():
   var a:=Vector2(r.footprint[i][0],r.footprint[i][1]);var j: int=(i+1)%r.footprint.size()
   var b:=Vector2(r.footprint[j][0],r.footprint[j][1])
   if a.distance_to(b)>best:best=a.distance_to(b);edge=a;end=b
  var farv:=(end-edge).normalized()
  var t:=Vector3(farv.x,0,farv.y)
  var mid:=Vector3((end.x+edge.x)*.5,ctr.y,(end.y+edge.y)*.5)
  var n:=(mid-ctr).normalized()
  var camera_pos:=mid+n*float(sam[3])+t*(best*.44)
  if sam[0]=="west":camera_pos=ctr+t*(best*.5+11.0)+n*6.0
  camera_pos.y=area.visit_floor_at(camera_pos.x,camera_pos.z)+float(sam[4])
  viewer.camera.global_position=camera_pos;viewer.camera.look_at(ctr+Vector3.UP*(2.7 if r.floors==1 else 4.3));viewer.camera.force_update_transform()
  area.set_visit_focus(camera_pos)
  for i in 220:
   await process_frame
   if i>36 and (sam[0]!="panj" or is_instance_valid(area.panj_quarter.cells)) and (sam[0]!="west" or not area.west_neighborhood.active.is_empty()):break
  for i in 2:
   for m:ShaderMaterial in mats:m.set_shader_parameter("fitted_roof_skin",bool(i))
   vp.render_target_update_mode=SubViewport.UPDATE_ONCE;RenderingServer.force_draw(false)
   vp.render_target_update_mode=SubViewport.UPDATE_ONCE;RenderingServer.force_draw(false)
   var im:=vp.get_texture().get_image()
   if im==null or im.save_png(folder.path_join(str(sam[0])+"-"+str(i)+".png"))!=OK:quit(7);return
   print("SHELL_VIEW ",sam[0]," version=",i," camera=",camera_pos," focus=",ctr," visible=",vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"/",vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)," shadow=",vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),"/",vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
 quit()
