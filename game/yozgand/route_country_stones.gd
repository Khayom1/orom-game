extends RefCounted
## Irregular low mineral groups along the unsealed shoulder, not road obstacles.
## One shared mesh; one optional MultiMesh per resident ground tile.
static func build()->ArrayMesh:
 # One preprocessed photo-scanned PBR surface with two smaller native index LODs.
 # The geometry is visual only; the terrain is still the source of ground contact.
 return preload("res://assets/shoulder_stones/quartz.res")

static func mount(parent:Node3D,mesh:ArrayMesh,records:Array,sample:Callable)->void:
 if records.is_empty() or mesh==null:return
 var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
 mm.use_colors=true;mm.mesh=mesh;mm.instance_count=records.size()
 for i in records.size():
  var row:Array=records[i];var p:=Vector2(row[0],row[1])
  var yaw:=float(row[3])*.01;var sz:=float(row[2])
  var y:=float(sample.call(p))
  var b:=Basis(Vector3.UP,yaw).scaled_local(Vector3(sz,sz*.85,sz))
  mm.set_instance_transform(i,Transform3D(b,Vector3(p.x,y,p.y)))
  mm.set_instance_color(i,Color(.86,.87,.83).lerp(Color.WHITE,float(row[4])*.5))
 var visual:=MultiMeshInstance3D.new()
 visual.name="CountryMineralGroups";visual.multimesh=mm
 visual.visibility_range_end=110.;visual.visibility_range_end_margin=12.
 visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 parent.add_child(visual)
