extends RefCounted
## Existing civic staff take staggered breaks via the authored public walks.
## A shopper row borrows the district worker; it never spawns or owns a body.
const Day := preload("res://game/yozgand/market_day.gd")
const ROLES := [&"panj_grocery_clerk", &"panj_pharmacy_assistant", &"panj_hospital_orderly"]
const STARTS := [545,553,589]
const SERVICE := Vector3(-.04,0,2.55)
const DAY_PARTS := [0,240]
const BREAK_WINDOW := 72
const MAX_CUSTOMERS := 2
const PLAIN_DUTY := &"market_break"
# The original public walk links: the hospital, pharmacy and grocery join
# (280,1483), then the central spine at (280,1495.25). Small opposing lane
# offsets leave clearance for another pedestrian across the junction.
const CONNECTORS := [
	Vector3(295.,0.,1483.90), Vector3(269.75,0.,1482.30), Vector3(255.,0.,1482.95)
]
var shoppers := {}
var fifo: Array[int] = []
var sales := 0
var sold := [0,0,0]
var serving := -1
var _used_slots := [-1,-1,-1]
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

func owns(role: StringName) -> bool:
	return shoppers.has(ROLES.find(role))

func release(role: StringName) -> void:
	var i:=ROLES.find(role)
	if not shoppers.has(i): return
	fifo.erase(i)
	if serving==i: serving=-1
	shoppers.erase(i)

func staff_distance(role: StringName, dist: float, d: Node3D) -> float:
	if role not in ROLES or dist > 51.*51.: return dist
	var panj:Node3D=d.land.panj
	if not is_instance_valid(panj) or not panj.built: return dist
	var site:=panj.art.get("bazaar") as Node3D
	return minf(dist,39.95*39.95) if is_instance_valid(site) and d.player.global_position.distance_squared_to(site.global_position)<34.*34. else dist

func _motion(b: CharacterBody3D, kind: StringName, look: Vector3 = Vector3.INF) -> void:
	if is_instance_valid(b.avatar) and b.avatar.has_method("set_market_activity"):
		b.avatar.set_market_activity(kind,look)
	if not kind.is_empty() and look.is_finite() and b.route.is_empty():
		var offset := look-b.global_position
		if Vector2(offset.x,offset.z).length_squared() > .005:
			b.facing = lerp_angle(b.facing,atan2(-offset.x,-offset.z),.56)

func _show_work_kit(b: CharacterBody3D,show: bool) -> void:
	var kit:=b.get_node_or_null("PanjShiftKit")
	if is_instance_valid(kit) and is_instance_valid(kit.item):
		# Returning to work is not itself a stock check. The worker's
		# next stationary inspection owns visibility, not the commute.
		if not show:kit.working=false;kit.inspection=0.
		kit.item.hide()

func _walk(b: CharacterBody3D,goal: Vector3,phase: StringName) -> void:
	b.set_meta(&"market_phase",phase)
	b.take_post(PLAIN_DUTY,goal)

func _at(b: CharacterBody3D,p: Vector3) -> bool:
	var delta := b.global_position-p
	return b.route.is_empty() and Vector2(delta.x,delta.z).length()<.54 and absf(delta.y)<.6 and b.is_on_floor()

# Transit markers are not desks. A parked vehicle can physically cover one
# indefinitely. Only bypass a nearby marker after the real actor has stopped
# against a blocker, and only when a stationary vehicle occupies that marker.
# The next task still runs through normal capsule/slope/route validation.
func _covered(b: CharacterBody3D, goal: Vector3) -> bool:
	if not b.obstacle_steering.waiting or b.global_position.distance_squared_to(goal)>5.0*5.0:return false
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=b.collision_shape.shape;q.collision_mask=16
	q.transform=Transform3D(Basis.IDENTITY,goal+Vector3.UP*.85)
	for hit in b.get_world_3d().direct_space_state.intersect_shape(q,4):
		var car:=hit.collider as RigidBody3D
		if is_instance_valid(car) and car.linear_velocity.length_squared()<.04:return true
	return false

func _transit_reached(b: CharacterBody3D,goal: Vector3)->bool:
	return _at(b,goal) or _covered(b,goal)

func _slot(i: int,shift: Dictionary) -> int:
	var minute:=int(shift.get("minute",0))
	for j in DAY_PARTS.size():
		var start:=int(STARTS[i])+int(DAY_PARTS[j])
		if minute>=start and minute<start+BREAK_WINDOW: return int(shift.day)*DAY_PARTS.size()+j
	return -1

func _lane(i: int) -> float: return 1.0 if i==0 else (-1.05 if i==1 else -.85)
func _browse(i: int) -> Vector3: return Vector3(3.82 if i==0 else -3.58,0,.89)

func _path(d: Node3D,panj: Node3D,site: Node3D,i: int) -> PackedVector3Array:
	var result:=PackedVector3Array()
	var sx:=280.+_lane(i)
	var first: Vector3=CONNECTORS[i]
	# No target in the carriageway. Between the two sides of the fork a
	# pedestrian may wait/detour naturally without trying to enter a taxi.
	for legacy:Vector3 in [first,Vector3(sx,0.,first.z),Vector3(sx,0.,1491.8),Vector3(sx,0.,1503.8)]:
		var p:=panj.to_global(legacy-Vector3(280.,0.,1572.))
		p.y=d.ground(p.x,p.z)
		result.append(p)
	result.append(site.to_global(Vector3(_lane(i),0,-8.24)))
	return result

func _begin_return(i: int,row: Dictionary,inside: bool) -> void:
	fifo.erase(i)
	if serving==i: serving=-1
	if inside:
		row.phase=&"leave_aisle"
	else:
		row.phase=&"commute_home"
		# If closing caught this person in the street, reverse from the
		# last waypoint actually reached, not from the far market gate.
		row.waypoint=maxi(0,int(row.waypoint)-1)

func _shopper_at_work(b:CharacterBody3D,posts:PackedVector3Array) -> bool:
	for p:Vector3 in posts:
		if _at(b,p): return true
	return false

# A real morning commuter can still be in a taxi at the printed shift time.
# Do not send the only available pharmacy worker to market until relieved.
# A nearby observer gets an actual present colleague, not just a timetable.
func pharmacy_needs_cover(d:Node3D)->bool:
	var staff:=d.get_node_or_null("DistrictResidents")
	if not is_instance_valid(staff):return true
	var counter:Node3D=d.land.panj.art.get("pharmacy") if is_instance_valid(d.land.panj) else null
	var watched_area:bool=is_instance_valid(counter) and d.player.global_position.distance_squared_to(counter.global_position)<34.*34.
	for id:String in ["p016_n02","p037_n03"]:
		var duty:Dictionary=staff.duties.get(id,{})
		if duty.get("site","")!="panj_pharmacy" or duty.get("profession","")!="pharmacist" or staff.taxi_claims.has(id):continue
		if not watched_area:return false
		var body:CharacterBody3D=staff.walkers.get(id)
		if is_instance_valid(body) and not body.retiring and body.site=="panj_pharmacy" and body.is_on_floor():return false
	return true

func step(d: Node3D, dt: float) -> void:
	var panj: Node3D=d.land.panj
	if not is_instance_valid(panj) or not panj.built or not panj.art.has("bazaar"): return
	var site: Node3D=panj.art["bazaar"]
	var near:float=d.player.global_position.distance_squared_to(site.global_position)
	var seller: CharacterBody3D=d.workers.get(&"seller") as CharacterBody3D
	var open:bool=d.state.get("stall_open",false)
	if is_instance_valid(seller) and serving<0 and seller.get_meta(&"market_phase",&"")==&"serve":
		seller.set_meta(&"market_phase",&"")
		_motion(seller,&"")
	for i in ROLES.size():
		var role: StringName=ROLES[i]
		var b:CharacterBody3D=d.workers.get(role) as CharacterBody3D
		if not is_instance_valid(b):
			release(role)
			continue
		var covering:bool=role==&"panj_pharmacy_assistant" and pharmacy_needs_cover(d)
		if not shoppers.has(i):
			if covering:continue
			var slot:=_slot(i,d.state)
			if slot<0 or _used_slots[i]>=slot or not open or not is_instance_valid(seller) or near>46.*46. or shoppers.size()>=MAX_CUSTOMERS: continue
			if d.state[role] in [&"off_shift",&"handover"] or not _shopper_at_work(b,d.anchors[role]): continue
			_used_slots[i]=slot
			_show_work_kit(b,false)
			shoppers[i]={"body":b,"phase":&"to_market","dwell":0.,"parcel":null,"bought":false,
				"path":_path(d,panj,site,i),"waypoint":0,"work_post":b.destination}
		var row:Dictionary=shoppers[i]
		if row.body!=b:
			# A released/evicted actor cannot sell through its former body.
			release(role)
			continue
		var walk:PackedVector3Array=row.path
		var aisle:=site.to_global(Vector3(_lane(i),0,.30))
		var browse:=site.to_global(_browse(i))
		if (covering or not open or d.state[role] in [&"off_shift",&"handover"]) and row.phase in [&"to_market",&"enter",&"to_goods",&"study",&"line",&"exchange"]:
			_begin_return(i,row,row.phase!=&"to_market")
		match row.phase:
			&"to_market":
				_motion(b,&"")
				var target:=walk[row.waypoint]
				_walk(b,target,&"to_market")
				if _transit_reached(b,target):
					row.waypoint+=1
					if row.waypoint>=walk.size():row.phase=&"enter"
			&"enter":
				_walk(b,aisle,&"enter")
				if _at(b,aisle): row.phase=&"to_goods"
			&"to_goods":
				_walk(b,browse,&"browse")
				if _at(b,browse):
					row.phase=&"study"; row.dwell=2.4 if i==0 else 3.1
			&"study":
				_motion(b,&"browse",site.to_global(_browse(i)+Vector3(0,1.,1.5)))
				row.dwell-=dt
				if row.dwell<=0.:
					fifo.append(i);row.phase=&"line"
					_motion(b,&"")
			&"line":
				var idx:=fifo.find(i)
				var queue_point:=site.to_global(SERVICE if idx==0 else SERVICE-Vector3(.82,0,1.49))
				_walk(b,queue_point,&"queue")
				if _at(b,queue_point) and is_instance_valid(seller):
					_motion(b,&"wait",seller.global_position+Vector3.UP*1.36)
					# Only the actual clerk at the actual staffed counter
					# can begin a sale; the player's invoice is independent.
					var seller_at:Vector3=d.anchors[&"seller"][2]
					var gap:=b.global_position.distance_to(seller.global_position)
					if idx==0 and serving<0 and gap<1.54 and seller.route.is_empty() and seller.global_position.distance_to(seller_at)<.48:
						serving=i;row.phase=&"exchange";row.dwell=1.9
			&"exchange":
				if not is_instance_valid(seller) or seller.global_position.distance_to(b.global_position)>1.60 or not seller.route.is_empty():
					row.phase=&"line";serving=-1;_motion(b,&"");continue
				var meet:=b.global_position.lerp(seller.global_position,.50)+Vector3.UP*1.03
				b.set_meta(&"market_phase",&"exchange")
				seller.set_meta(&"market_phase",&"serve")
				_motion(seller,&"offer",meet);_motion(b,&"receive",meet)
				row.dwell-=dt
				if row.dwell<=0.:
					sales+=1;sold[i]+=1;row.bought=true
					_add_parcel(row,b);_motion(seller,&"")
					_begin_return(i,row,true)
			&"leave_aisle":
				_motion(b,&"carry_bag" if row.bought else &"")
				_walk(b,aisle,&"depart")
				if _at(b,aisle):row.phase=&"commute_home";row.waypoint=walk.size()-1
			&"commute_home":
				_walk(b,walk[row.waypoint],&"return_to_work")
				if _transit_reached(b,walk[row.waypoint]):
					row.waypoint-=1
					if row.waypoint<0:row.phase=&"stash_purchase"
			&"stash_purchase":
				var post:Vector3=row.work_post
				if _covered(b,post):
					# A covered *workplace* cannot be skipped like a transit marker.
					# Choose one of this same employee's real duty posts, never a
					# point on a road or a different site. Wait if all are covered.
					for other:Vector3 in d.anchors[role]:
						if other.distance_squared_to(post)>.25 and d._would_fit(other):
							post=other;row.work_post=post;break
				_walk(b,post,&"return_to_work")
				if _at(b,post):
					# Bag disappears at the existing workplace only, after transit.
					if is_instance_valid(row.parcel): row.parcel.queue_free()
					_motion(b,&"")
					_show_work_kit(b,true)
					b.remove_meta(&"market_phase")
					release(role)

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
