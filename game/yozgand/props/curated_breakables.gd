extends Node3D
## Three original discarded glaze samples in the fictional salvage yard.
## Props opt in individually. Nothing else in the district can be broken here.
const GROUP := &"orom_curated_breakable"
const SIDES := 20
const CHIPS := 6
const LIFE := 1.20
# Curated yard-local placement away from the gate, bins and loading route.
# Profile entries: radius, height. The return leg models a visible hollow lip.
const WIDE := [Vector2(.18,0),Vector2(.23,.035),Vector2(.26,.13),Vector2(.32,.33),Vector2(.32,.37),Vector2(.30,.40),Vector2(.25,.405),Vector2(.245,.37),Vector2(.22,.21),Vector2(.08,.18)]
const JAR := [Vector2(.14,0),Vector2(.19,.035),Vector2(.23,.15),Vector2(.26,.32),Vector2(.255,.37),Vector2(.19,.46),Vector2(.16,.48),Vector2(.168,.51),Vector2(.135,.515),Vector2(.13,.48),Vector2(.135,.445),Vector2(.06,.42)]
const BOWL := [Vector2(.13,0),Vector2(.15,.04),Vector2(.22,.09),Vector2(.29,.15),Vector2(.31,.20),Vector2(.31,.22),Vector2(.28,.225),Vector2(.27,.19),Vector2(.21,.13),Vector2(.08,.08)]
const CLAY := Color("#ab6945")
var surface:StandardMaterial3D
var chip_mesh:ArrayMesh

class Article extends StaticBody3D:
	var used := false
	var effect:Callable
	func try_break_prop() -> bool:
		if used or is_queued_for_deletion(): return false
		used = true
		remove_from_group(&"orom_curated_breakable")
		visible = false
		collision_layer = 0
		collision_mask = 0
		effect.call()
		queue_free()
		return true

func _ready() -> void:
	var land := get_parent()
	if land.has_signal("initial_build_finished") and not land.get("build_ok"):
		land.connect("initial_build_finished",_install,CONNECT_ONE_SHOT)
	else:
		_install(true)

func _install(ok:bool) -> void:
	if not ok: return
	var yard := get_parent().get_node_or_null("CivicDestinations/waste") as Node3D
	if not is_instance_valid(yard): return
	# Follow the actual civic placement and leveled pad; no fixed world elevation.
	global_transform = yard.global_transform
	surface = StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.vertex_color_is_srgb = true
	surface.roughness = .67
	chip_mesh = _chip()
	preload("res://game/yozgand/props/salvaged_casement.gd").install(yard)
	_article("DiscardedTurquoisePlanter", Vector3(-4.05,.003,3.90), WIDE, Color("#388c88"), 0)
	_article("OchreOilJar", Vector3(-3.17,.003,4.14), JAR, Color("#c09347"), 1)
	_article("IndigoWashBowl", Vector3(-3.45,.003,3.38), BOWL, Color("#506b9b"), 2)

func _article(title:String,p:Vector3,profile:Array,glaze:Color,variant:int) -> void:
	var item := Article.new()
	item.name=title
	item.position=p
	item.collision_layer=1
	item.collision_mask=0
	item.add_to_group(GROUP)
	add_child(item)
	var visual:=MeshInstance3D.new()
	visual.name="GlazedStoneware"
	visual.mesh=_vessel(profile,glaze,variant)
	visual.visibility_range_end=49.
	visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	item.add_child(visual)
	var h:=.0
	for v:Vector2 in profile:
		h=maxf(h,v.y)
	# Single convex hull follows the profile; the wider rim does not enlarge
	# the base or silently block inputs at its edges. Inside is a solid prop.
	var hull:=ConvexPolygonShape3D.new()
	var points:=PackedVector3Array()
	var last_y:=-1.
	for v:Vector2 in profile:
		if v.y<last_y: break
		last_y=v.y
		for j in 12:
			var angle:=TAU*float(j)/12.
			points.append(Vector3(v.x*cos(angle),v.y,v.x*sin(angle)))
	hull.points=points
	var col:=CollisionShape3D.new()
	col.shape=hull
	item.add_child(col)
	item.effect=_scatter.bind(p,h,glaze,variant)

func _vessel(profile:Array,glaze:Color,variant:int) -> ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(surface)
	var level:=0
	for ring in profile.size()-1:
		var a:Vector2=profile[ring]
		var b:Vector2=profile[ring+1]
		if b.y>a.y: level=ring
		for side in SIDES:
			var u:=TAU*float(side)/SIDES
			var v:=TAU*float(side+1)/SIDES
			var face_tint:=1.0+.027*sin(float(side*7+variant*3))
			var c:=CLAY.darkened(.19) if ring<2 else glaze
			if ring==2: c=CLAY.lerp(glaze,.42)
			if ring==4: c=Color("#e4cc9f") if (side+variant)%5!=0 else glaze.lightened(.10)
			if b.y<a.y: c=glaze.darkened(.2 if ring==level+1 else .36)
			var color:=Color(c.r*face_tint,c.g*face_tint,c.b*face_tint)
			var n:=Vector2(b.y-a.y,a.x-b.x).normalized()
			for k in [0,1,2,1,3,2]:
				var phi:float = u if k%2==0 else v
				var q:Vector2 = a if k<2 else b
				st.set_color(color)
				st.set_normal(Vector3(n.x*cos(phi),n.y,n.x*sin(phi)))
				st.add_vertex(Vector3(q.x*cos(phi),q.y,q.x*sin(phi)))
	# The raised false bottom sits inside the vessel, including after a high view.
	var bottom:Vector2=profile.back()
	for j in SIDES:
		var u:=TAU*float(j)/SIDES
		var v:=TAU*float(j+1)/SIDES
		for point:Vector3 in [Vector3.ZERO,Vector3(cos(u),0,sin(u)),Vector3(cos(v),0,sin(v))]:
			st.set_color(glaze.darkened(.38))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(0,bottom.y,0)+point*bottom.x)
	st.index()
	return st.commit()

func _chip() -> ArrayMesh:
	# Single tiny chipped wedge shared by all transient instances. No physics bodies.
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(surface)
	var geom:=[Vector3(-.045,0,-.025),Vector3(.035,0,-.019),Vector3(.013,-.008,.044),Vector3(-.017,.019,.006)]
	for ids:Array in [[0,2,1],[0,1,3],[1,2,3],[2,0,3]]:
		var a:Vector3=geom[ids[0]];var b:Vector3=geom[ids[1]];var c:Vector3=geom[ids[2]]
		for p:Vector3 in [a,b,c]:
			st.set_normal((c-a).cross(b-a).normalized())
			st.set_color(Color.WHITE)
			st.add_vertex(p)
	return st.commit()

# Six visual instances share one batch; no shard has a physics body, collider,
# impulse, or gameplay state. Only the three authored articles can spawn these.
class LooseChips extends MultiMeshInstance3D:
	const WORLD_MASK := 1 # Authored ground/buildings; excludes people, cars and cargo.
	const CLEARANCE := .044
	const REST_GAP := .009
	var centers := PackedVector3Array()
	var speeds := PackedVector3Array()
	var settled := PackedByteArray()
	var frames_3d:Array[Basis] = []
	var query := PhysicsRayQueryParameters3D.new()
	var gravity:Vector3
	var age := 0.0

	func start(height:float, variant:int) -> void:
		query.collision_mask=WORLD_MASK
		query.collide_with_areas=false
		gravity=Vector3(ProjectSettings.get_setting("physics/3d/default_gravity_vector"))*float(ProjectSettings.get_setting("physics/3d/default_gravity"))
		var world_frame:=global_basis.orthonormalized()
		for i in CHIPS:
			var angle:=TAU*(float(i)+.31*variant)/CHIPS
			var out:=world_frame*Vector3(cos(angle),0,sin(angle))
			centers.append(global_position+out*.115+world_frame.y*height*(.47+.12*(i%3)))
			speeds.append(out*(.53+.12*(i%3))+world_frame.y*(.74+.11*(i%2)))
			frames_3d.append(world_frame*Basis(Vector3.UP,angle).rotated(Vector3.RIGHT,.16*(i+1)))
			settled.append(0)
		_paint()

	func _physics_process(dt:float) -> void:
		age+=dt
		if age>=LIFE:
			set_physics_process(false)
			queue_free()
			return
		var space:=get_world_3d().direct_space_state
		for i in centers.size():
			if settled[i]:continue
			var v:=speeds[i]+gravity*dt
			var before:=centers[i]
			var travel:=v*dt
			if travel.length_squared()<1e-12:continue
			query.from=before
			# Look a chip radius ahead to catch thin vertical and angled surfaces.
			query.to=before+travel+travel.normalized()*CLEARANCE
			var hit:=space.intersect_ray(query)
			var point:=before+travel
			if not hit.is_empty() and hit.collider is StaticBody3D:
				var n:Vector3=hit.normal
				var normal_speed:=v.dot(n)
				if n.length_squared()>.9 and normal_speed<0.0:
					var plane:Vector3=hit.position
					point+=n*maxf(0.,CLEARANCE-(point-plane).dot(n))
					var along:=v.slide(n)*.55
					if n.y>.62 and -normal_speed<1.10 and along.length_squared()<.15:
						settled[i]=1
						point-=n*((point-plane).dot(n)-REST_GAP)
						v=Vector3.ZERO
						frames_3d[i]=Basis(Quaternion(Vector3.UP,n))*Basis(Vector3.UP,float(i)*1.03)
					else:
						v=along-n*normal_speed*.29
			speeds[i]=v
			centers[i]=point
			if not settled[i]:
				frames_3d[i]=frames_3d[i].rotated(Vector3.RIGHT,(2.5+.35*i)*dt)
		_paint()

	func _paint() -> void:
		var to_batch:=global_transform.affine_inverse()
		var fade:=1.-smoothstep(LIFE-.20,LIFE,age)
		for i in centers.size():
			var scale_factor:=fade*(1.+.12*(i%3))
			var pose:=Transform3D(frames_3d[i].scaled(Vector3.ONE*scale_factor),centers[i])
			multimesh.set_instance_transform(i,to_batch*pose)

func _scatter(p:Vector3,h:float,tint:Color,variant:int) -> void:
	var cluster:=LooseChips.new()
	cluster.name="LooseGlazeChips"
	cluster.position=p
	cluster.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cluster.visibility_range_end=49.
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_colors=true
	batch.mesh=chip_mesh
	batch.instance_count=CHIPS
	cluster.multimesh=batch
	for i in CHIPS: batch.set_instance_color(i,CLAY if i%3==0 else tint)
	add_child(cluster)
	cluster.start(h,variant)
