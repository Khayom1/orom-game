extends Node3D
## Toy rectangular clay slab and horizontal puddle target; no real classifier.
const HALF := Vector2(3.45,2.48)
const PUDDLE_CENTER := Vector2(-0.23,0.16)
const PUDDLE_AXES := Vector2(1.68,1.02)
const DISK_Y := 0.012
const DISK_SEGMENTS := 40
const MASK := 1
var ground: StaticBody3D
var puddle: StaticBody3D
var disk_mesh: ArrayMesh

static func inside(pos: Vector2) -> bool:
 return pos.is_finite() and absf(pos.x) <= HALF.x and absf(pos.y) <= HALF.y

static func puddle_metric(p: Vector2) -> float:
 return ((p-PUDDLE_CENTER)/PUDDLE_AXES).length_squared()

static func disk() -> ArrayMesh:
 var st := SurfaceTool.new()
 st.begin(Mesh.PRIMITIVE_TRIANGLES)
 for i in DISK_SEGMENTS:
  var a := TAU*i/DISK_SEGMENTS
  var b := TAU*(i+1)/DISK_SEGMENTS
  st.add_vertex(Vector3(PUDDLE_CENTER.x,DISK_Y,PUDDLE_CENTER.y))
  st.add_vertex(Vector3(PUDDLE_CENTER.x+cos(a)*PUDDLE_AXES.x,DISK_Y,PUDDLE_CENTER.y+sin(a)*PUDDLE_AXES.y))
  st.add_vertex(Vector3(PUDDLE_CENTER.x+cos(b)*PUDDLE_AXES.x,DISK_Y,PUDDLE_CENTER.y+sin(b)*PUDDLE_AXES.y))
 st.generate_normals()
 return st.commit()

func _ready() -> void:
 ground = StaticBody3D.new()
 ground.collision_layer = MASK
 ground.collision_mask = 0
 var box := BoxShape3D.new()
 box.size = Vector3(HALF.x*2.0,0.08,HALF.y*2.0)
 var shape := CollisionShape3D.new()
 shape.shape = box
 shape.position.y = -0.04
 ground.add_child(shape)
 add_child(ground)
 puddle = StaticBody3D.new()
 puddle.collision_layer = MASK
 puddle.collision_mask = 0
 disk_mesh = disk()
 var disk_shape := CollisionShape3D.new()
 disk_shape.shape = disk_mesh.create_trimesh_shape()
 puddle.add_child(disk_shape)
 add_child(puddle)

func contact(from: Vector3, to: Vector3) -> Dictionary:
 var params := PhysicsRayQueryParameters3D.create(from,to,MASK)
 var hit := get_world_3d().direct_space_state.intersect_ray(params)
 if hit.is_empty():
  return {}
 if hit.collider == puddle:
  hit["kind"] = "puddle"
 elif hit.collider == ground:
  hit["kind"] = "clay"
 else:
  return {}
 return hit
