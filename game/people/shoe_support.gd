extends RefCounted
## Mesh-only support for road ribbons which deliberately do not have colliders.
## Neither actors nor vehicles collide with this index. Keep the unshifted
## physics origin for navigation, networking, chairs and jumping.
const GROUP:=&"orom_shoe_skins"
const TREE_GEN:=&"orom_shoe_skin_generation"
const INDEX:=&"orom_shoe_triangles"
const LIMIT:=.30
var _near:Array[WeakRef]=[]
var _generation:=-1
var _origin:=Vector3.INF
var _wait:=0.
var _wanted:=0.
var lift:=0.

static func install(node:MeshInstance3D,faces:=PackedVector3Array())->void:
	if not node or not node.mesh:return
	if not faces.is_empty():
		var triangles:=TriangleMesh.new()
		if not triangles.create_from_faces(faces):return
		node.set_meta(INDEX,triangles)
	node.add_to_group(GROUP)
	if node.is_inside_tree():_bump(node.get_tree())
	else:node.tree_entered.connect(func():_bump(node.get_tree()),CONNECT_ONE_SHOT)
static func _bump(tree:SceneTree)->void:
	tree.set_meta(TREE_GEN,1+int(tree.get_meta(TREE_GEN,0)))

func _refresh(actor:Node3D,where:Vector3)->void:
	var tree:=actor.get_tree()
	var epoch:=int(tree.get_meta(TREE_GEN,0))
	if epoch==_generation and where.distance_squared_to(_origin)<16.:return
	_generation=epoch;_origin=where;_near.clear()
	for item:Node in tree.get_nodes_in_group(GROUP):
		var m:=item as MeshInstance3D
		if not m or not m.is_inside_tree() or m.get_world_3d()!=actor.get_world_3d():continue
		if m.get_aabb().grow(6.).has_point(m.to_local(where)):_near.append(weakref(m))

func has_local_skin()->bool:
	return not _near.is_empty()

func skin_y(actor:Node3D,support:Vector3)->float:
	_refresh(actor,support)
	var answer:=support.y
	for ref:WeakRef in _near:
		var m:=ref.get_ref() as MeshInstance3D
		if not is_instance_valid(m) or not m.is_inside_tree() or not m.is_visible_in_tree():continue
		var p:=m.to_local(support)
		if not m.get_aabb().grow(LIMIT).has_point(p):continue
		var idx:=m.get_meta(INDEX,null) as TriangleMesh if m.has_meta(INDEX) else null
		if not idx:
			idx=m.mesh.generate_triangle_mesh()
			if not idx:continue
			m.set_meta(INDEX,idx)
		var hit:=idx.intersect_segment(m.to_local(support+Vector3.UP*LIMIT),m.to_local(support-Vector3.UP*.015))
		if not hit.is_empty():answer=maxf(answer,m.to_global(hit.position).y)
	return answer

func root_lift(actor:Node3D,dt:float,enabled:bool,hard_reset:=false)->float:
	if not enabled:
		_wait=0.;_wanted=0.;lift=0. if hard_reset else move_toward(lift,0.,dt*1.65);return lift
	_wait-=dt
	if _wait<=0.:
		_wait=.083
		_wanted=clampf(skin_y(actor,actor.global_position)-actor.global_position.y,0.,LIMIT)
	lift=move_toward(lift,_wanted,dt*1.65)
	return lift
