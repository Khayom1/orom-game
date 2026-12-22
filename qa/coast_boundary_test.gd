extends SceneTree
## Actual old/new native mesh comparison, including physical arrays.
const Stream=preload("res://game/world_stream.gd")
const Old=preload("res://qa/fixtures/world_stream_bdcf3b.gd")
const Rural=preload("res://game/rural_layout.gd")
const SOURCES:=["game/world_stream.gd","qa/fixtures/world_stream_bdcf3b.gd","game/rural_layout.gd","game/shore.gd","game/village_layout.gd","qa/coast_boundary_test.gd"]
var checks:Array[Dictionary]=[]
func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
 checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func edge(data:Dictionary,x:float)->Array[Vector2]:
 var points:Array[Vector2]=[]
 var vertices:PackedVector3Array=data.arrays[Mesh.ARRAY_VERTEX]
 for value in vertices:
  var at:Vector3=value+data.origin
  if absf(at.x-x)>.001 or at.z< -24.001 or at.z>232.001:continue
  if absf(at.y-Stream.MeshBuilder.height_at(Rural.height,at.x,at.z))>.002:continue
  var point:=Vector2(at.z,at.y)
  if not points.has(point):points.append(point)
 points.sort_custom(func(a,b):return a.x<b.x)
 return points
func linear(points:Array[Vector2],along:float)->float:
 for i in range(1,points.size()):
  if points[i].x>=along-.0001:
   var t:float=(along-points[i-1].x)/(points[i].x-points[i-1].x)
   return lerpf(points[i-1].y,points[i].y,t)
 return INF
func source_hashes()->Dictionary:
 var result:Dictionary={}
 for path in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
 return result
func run()->void:
 var source_before:=source_hashes()
 var request:={"cell":Vector2i(-1,-1),"rect":Rural.BOUNDS,"lod":3,"physics":false,"visible":true,"backdrop":true,"serial":1,"height":Rural.height}
 var before:Dictionary=Old.MeshBuilder.build(request)
 var after:Dictionary=Stream.MeshBuilder.build(request)
 var bad_gap:=0.0;var new_gap:=0.0;var samples:=0;var location:=Vector2.ZERO
 for x in [-120.0,120.0]:
  var old_points:=edge(before,x);var points:=edge(after,x)
  for i in 2401:
   var z:float=-24.0+i*.1
   var true_y:=Stream.MeshBuilder.height_at(Rural.height,x,z)
   var old_error:=linear(old_points,z)-true_y
   if old_error>bad_gap:bad_gap=old_error;location=Vector2(x,z)
   new_gap=maxf(new_gap,absf(linear(points,z)-true_y));samples+=1
 check("retained native coarse mesh reproduces false wall above real coastal valley",bad_gap>.25,{"maximum_false_height_m":bad_gap,"position":location})
 check("refined visual horizon follows both original coastal edges within1mm",new_gap<.001,{"samples":samples,"maximum_error_m":new_gap})
 var vertices:PackedVector3Array=after.arrays[Mesh.ARRAY_VERTEX]
 var indices:PackedInt32Array=after.arrays[Mesh.ARRAY_INDEX]
 var colors:PackedColorArray=after.arrays[Mesh.ARRAY_COLOR]
 var bad_triangles:=0;var top_triangles:=0;var wall_triangles:=0;var area:=0.0
 for i in range(0,indices.size(),3):
  var a:int=indices[i];var b:int=indices[i+1];var c:int=indices[i+2]
  var cross:Vector3=(vertices[b]-vertices[a]).cross(vertices[c]-vertices[a])
  if cross.length_squared()<.00000001:bad_triangles+=1
  if absf(cross.y)>.0000001:
   top_triangles+=1;area+=absf(cross.y)*.5
   if cross.y>=-.0000001:bad_triangles+=1
  else:wall_triangles+=1
 check("new top fans have correct winding and no zero-area triangles",bad_triangles==0,{"top":top_triangles,"sides":wall_triangles,"invalid":bad_triangles})
 var expected_area:=Rural.BOUNDS.get_area()-Rural.LEGACY_BOUNDS.get_area()
 check("visual fan topology neither overlaps nor removes any terrain footprint",absf(area-expected_area)<.5,{"projected_area_m2":area,"expected":expected_area})
 check("real top and render-only wall triangles are both retained",wall_triangles>12000 and top_triangles>6000)
 check("horizon stays one bounded resource below12000 vertices and1MiB",after.vertices<12000 and after.bytes<1024*1024,{"vertices":after.vertices,"triangles":after.triangles,"bytes":after.bytes})
 check("coastal repair adds no far collision or heightmap",after.faces.is_empty() and after.heightmap.is_empty())
 for row in [{"rect":Rect2(-128,-24,64,64),"lod":0},{"rect":Rect2(64,168,64,64),"lod":0},{"rect":Rect2(-256,744,64,64),"lod":0},{"rect":Rect2(-320,-24,64,64),"lod":2}]:
  var job:={"cell":Vector2i(-1,-1),"rect":row.rect,"lod":row.lod,"physics":true,"visible":true,"backdrop":false,"serial":1,"height":Rural.height}
  var old:Dictionary=Old.MeshBuilder.build(job)
  var fresh:Dictionary=Stream.MeshBuilder.build(job)
  var equal:bool=old.faces==fresh.faces and old.heightmap==fresh.heightmap and old.arrays[Mesh.ARRAY_VERTEX]==fresh.arrays[Mesh.ARRAY_VERTEX] and old.arrays[Mesh.ARRAY_INDEX]==fresh.arrays[Mesh.ARRAY_INDEX] and old.arrays[Mesh.ARRAY_NORMAL]==fresh.arrays[Mesh.ARRAY_NORMAL]
  check("real physical/detail positions indices normals and shapes unchanged "+str(row.rect),equal)
 var source_unchanged:=source_before==source_hashes()
 var passed:=checks.all(func(row):return row.passed) and source_unchanged
 FileAccess.open("res://build/coast-boundary-native.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"source_hashes":source_before,"source_unchanged":source_unchanged,"engine":Engine.get_version_info().string,"scope":"Native retained/current mesh arrays; actual before/after renderer separately validates appearance."},"\t"))
 print("OROM_COAST_BOUNDARY_OK" if passed else "OROM_COAST_BOUNDARY_FAILED");quit(0 if passed else 1)
