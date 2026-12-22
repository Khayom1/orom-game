extends SceneTree
## Hash every numeric/native surface output, not only vertex counts.
const Current=preload("res://game/world_stream.gd")
const Unoptimized=preload("res://qa/fixtures/world_stream_fan_unoptimized.gd")
const Rural=preload("res://game/rural_layout.gd")
const SOURCES:=["game/world_stream.gd","qa/fixtures/world_stream_fan_unoptimized.gd","game/rural_layout.gd","game/shore.gd","game/village_layout.gd","qa/coast_boundary_equivalence_test.gd"]
var checks:Array[Dictionary]=[]
func _initialize()->void:run.call_deferred()
func sources()->Dictionary:
 var result:Dictionary={}
 for name in SOURCES:result[name]=FileAccess.get_sha256("res://"+name)
 return result
func geometry_hash(data:Dictionary)->String:
 var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256)
 hash.update(var_to_bytes([data.origin,data.arrays,data.faces,data.heightmap,data.vertices,data.triangles,data.bytes,data.coverage_skirt_quads]))
 return hash.finish().hex_encode()
func run()->void:
 var before:=sources()
 for row in [{"rect":Rural.BOUNDS,"lod":3,"backdrop":true,"physics":false},
  {"rect":Rect2(-128,-24,64,64),"lod":3,"backdrop":true,"physics":false},
  {"rect":Rect2(120,40,64,64),"lod":3,"backdrop":true,"physics":false},
  {"rect":Rect2(-64,216,64,64),"lod":3,"backdrop":true,"physics":false},
  {"rect":Rect2(-128,-24,64,64),"lod":0,"backdrop":false,"physics":true},
  {"rect":Rect2(64,168,64,64),"lod":0,"backdrop":false,"physics":true},
  {"rect":Rect2(-256,744,64,64),"lod":0,"backdrop":false,"physics":true},
  {"rect":Rect2(-320,-24,64,64),"lod":2,"backdrop":false,"physics":false}]:
  var job:Dictionary=row.duplicate();job.cell=Vector2i(-1,-1);job.visible=true;job.serial=1;job.height=Rural.height
  var original:Dictionary=Unoptimized.MeshBuilder.build(job)
  var optimized:Dictionary=Current.MeshBuilder.build(job)
  var a:=geometry_hash(original);var b:=geometry_hash(optimized)
  var result:={"test":"exact native arrays, indices, attributes and physical shapes "+str(row.rect)+" lod"+str(row.lod),"passed":a==b,"before_sha256":a,"after_sha256":b,"vertices":optimized.vertices,"triangles":optimized.triangles,"array_bytes":optimized.bytes}
  checks.append(result);print(("PASS " if result.passed else "FAIL ")+result.test+" "+a+" / "+b)
 var unchanged:=before==sources()
 var passed:=checks.all(func(row):return row.passed) and unchanged
 FileAccess.open("res://build/coast-boundary-equivalence.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"source_hashes":before,"source_unchanged":unchanged,"engine":Engine.get_version_info().string},"\t"))
 print("OROM_COAST_BOUNDARY_EQUIVALENCE_OK" if passed else "OROM_COAST_BOUNDARY_EQUIVALENCE_FAILED");quit(0 if passed else 1)
