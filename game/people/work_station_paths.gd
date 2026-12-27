extends RefCounted
## Canonical authored stations and counter/desk facing, shared by the Solo
## resident simulation and passive clock-driven Friends views.
static func route(owner:Node3D,p:Dictionary,d:Dictionary)->PackedVector3Array:
	var site:String=d.site
	if site=="y_school" and owner.village_school.bound and d.activity=="teach":return owner.village_school.teacher_path(owner,int(p.rank))
	var marker:Array=owner.landmarks[site]
	var a:Vector3=marker[0];var b:Vector3=marker[1];var forward:=b-a;forward.y=0
	forward=forward.normalized()
	var side:=Vector3(-forward.z,0,forward.x)
	var points:Array[Vector3]=[];var lane:=int(d.lane)
	if site=="panj_school" and is_instance_valid(owner.classroom):
		var school:Node3D=owner.classroom.school
		if d.activity=="teach":
			for local:Vector3 in [Vector3(5.3,0,.75),Vector3(5.65,0,.05),Vector3(5.85,0,.95)]:
				points.append(school.to_global(local))
		elif d.activity in ["school_break","school_gate"]:
			points.assign([school.to_global(Vector3(-2.5-float(lane%2)*1.6,0,7.2)),school.to_global(Vector3(-2.5-float(lane%2)*1.6,0,10.35))])
		else:
			var dx:=(-1. if lane%2==0 else 1.)*(2.7+float(lane%3)*1.55)
			var dz:=7.1+float(floori(float(lane)/6.))*1.8
			# Schoolyard side rather than the through road or the door center.
			points.assign([school.to_global(Vector3(dx,0,dz)),school.to_global(Vector3(dx+(.7 if dx>0 else -.7),0,dz+1.25)),school.to_global(Vector3(dx,0,dz+2.1))])
	elif site in ["y_clinic","y_shop"] and d.has("profession"):
		var node:Node3D=owner.land.get_node_or_null("CivicDestinations/"+site.trim_prefix("y_"))
		if not node:return PackedVector3Array()
		# Existing consultation and checkout aisles, inside the destination;
		# no staged paperwork on the public approach.
		var inside:Array=[Vector3(-1.96,0,-11.42),Vector3(-1.38,0,-11.36),Vector3(-.96,0,-11.03)] if site=="y_clinic" else [Vector3(-2.65,0,-2.08),Vector3(-1.83,0,-2.08),Vector3(-.98,0,-2.08)]
		for local:Vector3 in inside:points.append(node.to_global(local))
	elif site in ["panj_shop","panj_pharmacy"] and d.has("profession") and is_instance_valid(owner.land.panj):
		var store:Node3D=owner.land.panj.art.get(site.trim_prefix("panj_"))
		if not store:return PackedVector3Array()
		# Side opening between the authored checkout and the right wall.
		# .57 m strip directly behind a counter would pinch an adult capsule.
		for local:Vector3 in [Vector3(2.55,0,-1.64),Vector3(2.61,0,-.91),Vector3(2.57,0,-.23)]:points.append(store.to_global(local))
	elif site in ["panj_hospital","panj_reception","panj_bazaar"] and is_instance_valid(owner.land.panj):
		var key:="public_reception" if site=="panj_reception" else site.trim_prefix("panj_")
		var building:Node3D=owner.land.panj.art.get(key)
		if not building:return PackedVector3Array()
		var local_points:Array[Vector3]=[]
		match site:
			"panj_reception":
				if d.activity=="police_round":
					# Public foot patrol beside the porch, NOT on the access ramp.
					local_points.assign([Vector3(-3.7,0,5.55),Vector3(-3.73,0,7.08),Vector3(-3.55,0,8.61)])
				elif d.activity=="paperwork":
					local_points.assign([Vector3(1.13,0,2.31),Vector3(.9,0,1.22),Vector3(.58,0,-.03)])
				else:
					# Behind the actual reception counter, not in its writing desk.
					local_points.assign([Vector3(-1.5,0,-1.95),Vector3(-.8,0,-1.99),Vector3(.18,0,-1.96)])
			"panj_hospital":
				if d.activity=="waiting":
					# Between two native sets of waiting seats and outside aisles/door.
					local_points.assign([Vector3(3.55,0,2.05),Vector3(4.40,0,2.25),Vector3(5.2,0,2.22)])
				elif d.activity=="clinic_admin":
					local_points.assign([Vector3(-4.05,0,1.14),Vector3(-3.58,0,1.13),Vector3(-3.09,0,1.18)])
				elif d.activity=="night_round" or lane%2==0:
					# Corridor at the foot of three wards, never on a mattress or bedrail.
					local_points.assign([Vector3(1.88,0,-.78),Vector3(3.34,0,-1.04),Vector3(5.97,0,-.94)])
				else:
					local_points.assign([Vector3(-1.95,0,-.92),Vector3(-2.15,0,-2.28),Vector3(-2.16,0,-2.95)])
			"panj_bazaar":
				# Preserve seller + queue in the central spine. These two side
				# aisles run beside the outer counter, not through the produce.
				var sx:float=-1. if lane%2==0 else 1.
				var z:float=6.65 if lane%3 else .86
				local_points.assign([Vector3(3.10*sx,0,z),Vector3(4.10*sx,0,z),Vector3(5.20*sx,0,z)])
		for local:Vector3 in local_points:points.append(building.to_global(local))
	elif site.begins_with("home_"):
		var band:=float(posmod(String(p.id).hash(),5)-2)*.67
		var gate:=a+forward*.40+side*band
		points.assign([gate,gate+side*(1.15 if band>=0 else -1.15),gate+forward*.38])
	else:
		var signed_lane:=(1. if lane%2==0 else -1.)*(.58+float(lane%3)*.34)
		var gate:=a+side*signed_lane+forward*.44
		points.assign([gate,gate+forward*1.65,gate+forward*3.1])
	var path:=PackedVector3Array()
	for raw:Vector3 in points:
		var legal:Vector3=owner.foot(raw)
		if legal.is_finite():path.append(legal)
	return path
# When not walking, look at the actual work surface/person-facing side. The
# same clerk changes focus between their checkout counter and stock shelves.
static func focus(owner:Node3D,p:Dictionary,d:Dictionary)->Vector3:
	if not d.has("profession"):return Vector3.INF
	var site:String=d.site
	if site=="y_school" and d.activity=="teach" and owner.village_school.bound:return owner.village_school.teacher_look(int(p.rank))
	if site=="panj_school" and d.activity=="teach" and is_instance_valid(owner.classroom):return owner.classroom.school.to_global(Vector3(-2.,.8,0))
	if site=="y_clinic" or site=="y_shop":
		var civic:Node3D=owner.land.get_node_or_null("CivicDestinations/"+site.trim_prefix("y_"))
		if not civic:return Vector3.INF
		if site=="y_clinic":return civic.to_global(Vector3(-3.38,.89,-12.31))
		return civic.to_global(Vector3(-4.9,.99,-.4) if d.activity=="stock_shelf" else Vector3(-2.23,1.,-1.28))
	if not is_instance_valid(owner.land.panj):return Vector3.INF
	var key:="public_reception" if site=="panj_reception" else site.trim_prefix("panj_")
	var place:Node3D=owner.land.panj.art.get(key)
	if not place:return Vector3.INF
	match site:
		"panj_shop","panj_pharmacy":
			return place.to_global(Vector3(3.50,1.1,-.2) if d.activity in ["pharmacy_stock","stock_shelf"] else Vector3(.8,1.,-1.23))
		"panj_reception":
			return place.to_global(Vector3(-.55,1.,-.75) if d.activity=="reception" else Vector3(-1.7,1.,7.4))
		"panj_bazaar":
			var sx:float=-1.0 if int(d.lane)%2==0 else 1.
			return place.to_global(Vector3(sx*5.,1.,2.485 if d.lane==0 else 5.515))
	return Vector3.INF
