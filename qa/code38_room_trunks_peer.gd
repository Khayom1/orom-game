extends "res://qa/yozgand_lan_replica_capsule_peer.gd"
## Actual stock LAN Host/Guest test; both build the same tree-only registry,
## check safe native spawn and probe real authored trunks in Yozgand and Panj.
const Wood=preload("res://game/yozgand/solid_landscape.gd")
func contact_ray(at:Vector3,d:Vector3)->bool:
	var q:=PhysicsRayQueryParameters3D.create(at-d,at+d,1,[actor.get_rid()])
	var h:=actor.get_world_3d().direct_space_state.intersect_ray(q)
	var node:=h.get("collider") as StaticBody3D
	return is_instance_valid(node) and str(node.name).begins_with("Timber_")
func registry_hash(wood:Node3D)->String:
	var keys:Array=wood.cells.keys()
	keys.sort_custom(func(a:Vector2i,b:Vector2i)->bool:return a.x<b.x if a.x!=b.x else a.y<b.y)
	var bytes:=PackedByteArray()
	for k:Vector2i in keys:
		bytes.append_array(var_to_bytes(k))
		for row:Array in wood.cells[k]:bytes.append_array(var_to_bytes(row))
	var h:=HashingContext.new();h.start(HashingContext.HASH_SHA256);h.update(bytes)
	return h.finish().hex_encode()
func pilot()->void:await compare_trunks()
func observe_guest()->void:await compare_trunks()
func compare_trunks()->void:
	var wood:Node3D=map.solid_landscape
	if not check(is_instance_valid(wood) and wood.stem_count>0,"shared lower-stem tree contact index installed before spawn"):return
	check(is_instance_valid(map.route_context.get_node_or_null("NearRoadTreeCores")),"route tree index installed in room")
	await phys(8)
	var at:=actor.global_position
	check(actor.is_on_floor() and capsule_fit(at),"actual native room player spawn clear after installing trunk contacts")
	var hash:=registry_hash(wood)
	var foliage:=map.get_node("OrchardsCourtyardsAndTreeLines")
	var neighborhood:Node3D=map.settlement_plants
	var samples:=[]
	for key in foliage._records:
		for k in 3:
			if foliage._records[key][k].is_empty():continue
			samples.append([foliage._records[key][k][0][0],k,"yozgand"])
			if samples.size()>=8:break
		if samples.size()>=8:break
	for key in neighborhood.all:
		if neighborhood.region_names[key]!="panj":continue
		for k in 3:
			if neighborhood.all[key][k].is_empty():continue
			samples.append([neighborhood.all[key][k][0][0],k,"panj"])
			if samples.size()>=16:break
		if samples.size()>=16:break
	var hits:=0;var air:=0;var branches:=0
	for f:Array in samples:
		var pose:Transform3D=f[0];var k:int=f[1]
		var a:=Vector3(.07,0.,.08);var b:=Vector3(.11,Wood.TREE_FORK_Y[k],-.05)
		var stem:=pose*a.lerp(b,.72/b.y)
		var above:=pose*a.lerp(b,(float(Wood.TREE_CORE_TOP[k])+.30)/b.y)
		# Only diagnostic focus, not arbitrary player teleport or extra bodies.
		wood.update_focus(stem);await phys(2)
		if contact_ray(stem,Vector3.RIGHT*.40):hits+=1
		if not contact_ray(stem+Vector3.BACK*.55,Vector3.RIGHT*.40):air+=1
		if not contact_ray(above,Vector3.RIGHT*.40):branches+=1
	check(samples.size()==16 and hits==16 and air==16 and branches==16,"actual village and Panj tree rays: lower bark solid, side/upper air passable")
	wood.update_focus(actor.global_position);await phys(3)
	var result:={"hash":hash,"stems":wood.stem_count,"tested":samples.size(),"solid":hits,"side_air":air,"branch_air":branches,"spawn":[at.x,at.y,at.z]}
	mark(role+"-tree38.json",result)
	var other:="guest" if role=="host" else "host"
	if not check(await wait_for(func()->bool:return seen(other+"-tree38.json"),25.),"other actual room peer completed native contact probes"):return
	var remote:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(other+"-tree38.json")))
	check(remote.hash==hash and int(remote.stems)==wood.stem_count,"exact tree registry hash identical on both actual peers")
	check(int(remote.solid)==16 and int(remote.side_air)==16 and int(remote.branch_air)==16 and game.lan.received_snapshots>2,"both room peers contact agreement while native ENet snapshot relay active")
	print("TREE38_ROOM ",role," ",JSON.stringify(result))
