extends RefCounted
## Solo-only, bounded street-level transactions; no wallet writes, no path warps.
const IDS := [&"panj_shopper_1", &"panj_shopper_2"]
const SERVICE := Vector3(-.04,0,2.55)
const IN_RADIUS := 35.
const OUT_RADIUS := 50.
var shoppers := {}
var fifo: Array[int] = []
var sales := 0
var sold := [0,0]
var rest := [0.,2.2]
var serving := -1
var _parcel_mesh: ArrayMesh

# The hand owns the handle position, while gravity keeps the purchase below
# it as the wrist rolls. Only rigs that actually carry a parcel run this.
class HeldParcel extends BoneAttachment3D:
	var paper: MeshInstance3D
	var rig: Skeleton3D
	var bone: int
	func hang() -> void:
		if not is_instance_valid(paper) or not is_inside_tree(): return
		var hand: Vector3=rig.global_transform * rig.get_bone_global_pose(bone).origin
		paper.global_transform=Transform3D(Basis(Vector3.UP,rig.global_rotation.y),hand)

func pause() -> void:
	for row: Dictionary in shoppers.values():
		var b: CharacterBody3D = row.body
		if is_instance_valid(b): b.set_physics_process(false)

func _motion(b: CharacterBody3D, kind: StringName, look: Vector3 = Vector3.INF) -> void:
	if is_instance_valid(b.avatar) and b.avatar.has_method("set_market_activity"):
		b.avatar.set_market_activity(kind,look)
	if not kind.is_empty() and look.is_finite() and b.route.is_empty():
		var offset := look-b.global_position
		if Vector2(offset.x,offset.z).length_squared() > .005:
			b.facing = lerp_angle(b.facing,atan2(-offset.x,-offset.z),.56)

func _walk(b: CharacterBody3D,site: Node3D,at: Vector3,phase: StringName) -> void:
	b.set_meta(&"market_phase",phase)
	b.take_post(phase,site.to_global(at))

func _at(b: CharacterBody3D,site: Node3D,p: Vector3) -> bool:
	var delta := site.to_local(b.global_position)-p
	return b.route.is_empty() and Vector2(delta.x,delta.z).length()<.46 and absf(delta.y)<.6 and b.is_on_floor()

func _entry(i: int) -> Vector3: return Vector3(-.80 if i==0 else .82,0,-8.24)
func _front(i: int) -> Vector3: return Vector3(-1.0 if i==0 else .72,0,8.65)
func _browse(i: int) -> Vector3: return Vector3(-3.58 if i==0 else 3.82,0,.89)

func _leave(i: int,row: Dictionary) -> void:
	fifo.erase(i)
	if serving==i: serving=-1
	row.dwell=0.
	# First regain the clear cross aisle if leaving directly from a stall.
	row.phase=&"exit_aisle" if row.phase in [&"study",&"to_goods"] else &"exit_front"

func _clear(i: int,row: Dictionary) -> void:
	fifo.erase(i)
	if serving==i: serving=-1
	if is_instance_valid(row.body): row.body.queue_free()
	shoppers.erase(i)

func step(d: Node3D, dt: float, prefer_staff: bool) -> void:
	var panj: Node3D=d.land.panj
	if not is_instance_valid(panj) or not panj.built or not panj.art.has("bazaar"): return
	var site: Node3D=panj.art["bazaar"]
	var near:float=d.player.global_position.distance_squared_to(site.global_position)
	var seller: CharacterBody3D=d.workers.get(&"seller") as CharacterBody3D
	if near>OUT_RADIUS*OUT_RADIUS:
		for i:int in shoppers.keys():_clear(i,shoppers[i])
		rest=[0.,2.2]
		return
	var open:bool=d.state.get("stall_open",false)
	var spawned:=false
	if is_instance_valid(seller) and serving<0 and seller.get_meta(&"market_phase",&"")==&"serve":
		seller.set_meta(&"market_phase",&"")
		_motion(seller,&"")
	for i in 2:
		var entry:=_entry(i)
		var front:=_front(i)
		var browse:=_browse(i)
		if not shoppers.has(i):
			rest[i]=maxf(0.,rest[i]-dt)
			if not open or not is_instance_valid(seller) or near>IN_RADIUS*IN_RADIUS or rest[i]>0. or spawned or prefer_staff: continue
			var b: CharacterBody3D=d._near_worker(IDS[i],site.to_global(entry))
			if not is_instance_valid(b): continue
			shoppers[i]={"body":b,"phase":&"enter","dwell":0.,"parcel":null,"bought":false}
			spawned=true
		var row:Dictionary=shoppers[i]
		var b:CharacterBody3D=row.body
		b.set_physics_process(true)
		if (not open or not is_instance_valid(seller)) and row.phase not in [&"exit_aisle",&"exit_front",&"gone"]:
			_leave(i,row)
		var aisle:=Vector3(-.77 if i==0 else .77,0,.30)
		match row.phase:
			&"enter":
				_walk(b,site,aisle,&"enter")
				if _at(b,site,aisle): row.phase=&"to_goods"
			&"to_goods":
				_walk(b,site,browse,&"browse")
				if _at(b,site,browse):
					row.phase=&"study"; row.dwell=2.4 if i==0 else 3.1
			&"study":
				_motion(b,&"browse",site.to_global(browse+Vector3(0,1.,1.5)))
				row.dwell-=dt
				if row.dwell<=0.:
					fifo.append(i);row.phase=&"line"
					_motion(b,&"")
			&"line":
				var idx:=fifo.find(i)
				var queue_point:=SERVICE if idx==0 else SERVICE-Vector3(.82,0,1.49)
				_walk(b,site,queue_point,&"queue")
				if _at(b,site,queue_point):
					var eye:=seller.global_position+Vector3.UP*1.36
					_motion(b,&"wait",eye)
					# Only the actual clerk, at the actual staffed counter,
					# can begin a sale. An occupied lane leaves the queue intact.
					var seller_at:Vector3=d.anchors[&"seller"][2]
					var gap:=b.global_position.distance_to(seller.global_position)
					if idx==0 and serving<0 and gap<1.54 and seller.route.is_empty() and seller.global_position.distance_to(seller_at)<.48:
						serving=i;row.phase=&"exchange";row.dwell=1.9
			&"exchange":
				if seller.global_position.distance_to(b.global_position)>1.60 or not seller.route.is_empty():
					row.phase=&"line";serving=-1;_motion(b,&"");continue
				var meet:=b.global_position.lerp(seller.global_position,.50)+Vector3.UP*1.03
				b.set_meta(&"market_phase",&"exchange")
				seller.set_meta(&"market_phase",&"serve")
				_motion(seller,&"offer",meet);_motion(b,&"receive",meet)
				row.dwell-=dt
				if row.dwell<=0.:
					sales+=1;sold[i]+=1;row.bought=true
					_add_parcel(row,b);_motion(b,&"");_motion(seller,&"")
					_leave(i,row)
			&"exit_aisle":
				_motion(b,&"");_walk(b,site,aisle,&"depart")
				if _at(b,site,aisle):row.phase=&"exit_front"
			&"exit_front":
				_motion(b,&"carry_bag" if row.bought else &"");_walk(b,site,front,&"depart")
				if _at(b,site,front):
					row.phase=&"gone"; row.dwell=16.+i*5.
			&"gone":
				# Walk beyond the pedestrian entrance before leaving simulation;
				# never delete an actor beside the observer or during a visible sale.
				var outside:=Vector3(-3. if i==0 else 3.,0,12.)
				_walk(b,site,outside,&"depart")
				row.dwell-=dt
				if row.dwell<=0. and _at(b,site,outside):
					if not d._watched(b.global_position) and b.global_position.distance_squared_to(d.player.global_position)>9.0:
						_clear(i,row); rest[i]=9.+i*4.
					elif open and is_instance_valid(seller):
						# Watched pedestrians return along the existing walkway,
						# not a teleport to the opposite side of the market.
						# Keep the existing bag in view on the next visit; a second
						# purchase adds to it rather than replacing it in midair.
						row.bought=false;row.phase=&"return_front";_motion(b,&"carry_bag" if is_instance_valid(row.parcel) else &"")
			&"return_front":
				_walk(b,site,front,&"enter")
				if _at(b,site,front):row.phase=&"enter"

func _add_parcel(row: Dictionary,b: CharacterBody3D) -> void:
	if is_instance_valid(row.parcel) or not is_instance_valid(b.avatar): return
	var rig:Skeleton3D=b.avatar.skeleton
	if not is_instance_valid(rig) or rig.find_bone("Bip01 L Hand")<0:return
	if not _parcel_mesh:
		var st:=SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Closed tapered paper bag with two raised handles, a single tiny
		# shared draw surface. A bone marker supplies its world attachment.
		var shell:=[Vector3(-.076,-.22,-.05),Vector3(.076,-.22,-.05),Vector3(.076,-.22,.05),Vector3(-.076,-.22,.05),
			Vector3(-.094,-.041,-.058),Vector3(.094,-.041,-.058),Vector3(.094,-.041,.058),Vector3(-.094,-.041,.058)]
		for f:Array in [[0,1,5,4],[1,2,6,5],[2,3,7,6],[3,0,4,7],[3,2,1,0],[4,5,6,7]]:
			for j:int in [0,2,1,0,3,2]:st.add_vertex(shell[f[j]])
		for z:float in [-.032,.032]:
			var strip:Array[Vector3]=[]
			for j in 7:
				var a:=PI*float(j)/6.
				strip.append(Vector3(.040*cos(a),-.043+.046*sin(a),z))
				strip.append(Vector3(.032*cos(a),-.043+.038*sin(a),z))
			for j in 6:
				for k:int in [0,1,2,2,1,3]:st.add_vertex(strip[2*j+k])
		st.generate_normals()
		var mat:=StandardMaterial3D.new();mat.albedo_color=Color("#ad7440");mat.roughness=.94
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		st.set_material(mat);_parcel_mesh=st.commit()
	var marker:=HeldParcel.new();marker.name="PurchasedProduce";marker.bone_name="Bip01 L Hand";rig.add_child(marker)
	marker.rig=rig;marker.bone=rig.find_bone("Bip01 L Hand")
	var bag:=MeshInstance3D.new();bag.name="PaperBag";bag.mesh=_parcel_mesh
	bag.top_level=true;bag.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.add_child(bag);marker.paper=bag
	rig.skeleton_updated.connect(marker.hang);marker.hang()
	row.parcel=marker
