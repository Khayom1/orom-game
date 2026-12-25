extends SceneTree
## Native geometry and actual texture proof, not a mobile GPU benchmark.
const BANK=preload("res://assets/yozgand_real/foliage.gd")
const PHOTO=preload("res://assets/yozgand_real/orchard_photo_sprays.png")
const BARK=preload("res://assets/yozgand_real/bark_photo_strip.webp")
const BASELINE="res://qa/_detail_baseline.gd"
var checks:=0
var errors:=0
func check(ok:bool,msg:String)->void:
 checks+=1
 if not ok:
  errors+=1
  push_error(msg)
func _initialize()->void:run.call_deferred()
func run()->void:
 var bank:=BANK.new()
 bank._make_meshes()
 check(PHOTO.get_width()==2048 and PHOTO.get_height()==1024,"native 2K photo canopy atlas retained")
 check(BARK.get_width()==512 and BARK.get_height()==1024,"native 512x1024 photo bark")
 check(PHOTO.get_image().has_mipmaps() and BARK.get_image().has_mipmaps(),"both authentic photos have full mip chain")
 var baseline:Node3D=null
 if ResourceLoader.exists(BASELINE):
  baseline=(load(BASELINE) as Script).new()
  baseline._make_meshes()
 var counts:=[]
 # Broadleaf trees are deliberately replaced and verified by the anatomy QA.
 # The new scanned shrub uses real flower clusters and a distinct photo atlas.
 # Its geometry and both index LODs are covered by flowering_shrub_source.gd.
 var shrub:Mesh=bank._near[4]
 check(shrub==preload("res://assets/flowering_shrub/shrub.res"),"new scanned flowering species selected")
 check(shrub.get_surface_count()==1,"one instanced shrub surface")
 for k in [3]:
  var m:Mesh=bank._near[k];var a=m.surface_get_arrays(0);var tags:PackedVector2Array=a[Mesh.ARRAY_TEX_UV2]
  var photo:=0;var variant0:=0;var variant1:=0;var blossoms:=0
  for i in range(0,tags.size(),3):
   if tags[i].x==1. and tags[i].y>=2.:
    photo+=1
    if tags[i].y<2.5:variant0+=1
    else:variant1+=1
    check(tags[i+1]==tags[i] and tags[i+2]==tags[i],"photo atlas variant matches entire triangle")
   if tags[i].x==6.:blossoms+=1
  check(m.get_surface_count()==1,"one instanced surface, species "+str(k))
  if k!=3:
   var mat:=m.surface_get_material(0) as ShaderMaterial
   check(mat.get_shader_parameter("orchard_photo_sprays")==PHOTO and mat.get_shader_parameter("bark_photo_strip")==BARK,"actual photo resources assigned")
  if k==2 or k==4:
   check(photo>10 and variant0>0 and variant1>0,"two authentic foliage variants on orchard or shrub")
  else:
   check(photo==0,"other botanical card shape preserved")
  if k==4:check(blossoms>=60,"physical petals and centers, not an overlay")
  else:check(blossoms==0,"flowers only on shrub species")
  var n:int=a[Mesh.ARRAY_VERTEX].size()
  if baseline!=null:
   var old:Mesh=baseline._near[k];var b=old.surface_get_arrays(0);var old_n:int=b[Mesh.ARRAY_VERTEX].size()
   check(n>=old_n,"no source triangle removed")
   for attr:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
    check(a[attr].slice(0,old_n)==b[attr],"exact source attribute prefix "+str(k)+":"+str(attr))
   check(n==old_n if k not in [2,4] else n>old_n,"only orchard and shrub receive new geometry")
   check(m.get_aabb().grow(.01).encloses(old.get_aabb()),"source extent retained")
   if k<3:
    check(bank._far[k].surface_get_arrays(0)==baseline._far[k].surface_get_arrays(0),"far original geometry untouched")
   counts.append({"species":k,"old_triangles":old_n/3,"new_triangles":n/3,"photo_triangles":photo,"flower_triangles":blossoms})
  else:counts.append({"species":k,"triangles":n/3,"photo_triangles":photo,"flower_triangles":blossoms})
 bank.free()
 if baseline!=null:baseline.free()
 print("NATIVE_PHOTO_FOLIAGE ",JSON.stringify(counts)," checks=",checks-errors,"/",checks)
 quit(1 if errors else 0)
