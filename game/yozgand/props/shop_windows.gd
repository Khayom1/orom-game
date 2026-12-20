extends RefCounted
## Two authored lower lights in the village shop; active in Solo only.
## Upper lights and neighbouring sheets are fixed. Neither is a breakable prop.
## Original shell, furniture and walls are neither regenerated nor moved.

static func install(world:Node3D)->Array[Dictionary]:
	var result:Array[Dictionary]=[]
	var shop:=world.get_node_or_null("CivicDestinations/shop") as Node3D
	if not shop or shop.has_node("WestShopWindow") or shop.has_node("EastShopWindow"):return result
	var west:=shop.get_node_or_null("Collision/Window_glass_12") as CollisionShape3D
	var east:=shop.get_node_or_null("Collision/Window_glass_15") as CollisionShape3D
	if not _matches(west,-3.125,3.15) or not _matches(east,3.50,2.76):return result
	var glass:=StandardMaterial3D.new()
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;glass.cull_mode=BaseMaterial3D.CULL_DISABLED
	glass.albedo_color=Color(.52,.71,.74,.23);glass.roughness=.23;glass.metallic=.15
	var trim:=StandardMaterial3D.new()
	trim.albedo_color=Color("#28554c");trim.roughness=.54
	for row:Array in [["WestShopWindow",west,-3.125,-1.,1.45],["EastShopWindow",east,3.50,1.,1.255]]:
		var rig:=ShopSash.new();rig.name=row[0];shop.add_child(rig)
		result.append(rig.build(row[1],float(row[2]),float(row[3]),float(row[4]),glass,trim))
	return result

static func _matches(col:CollisionShape3D,x:float,width:float)->bool:
	return col!=null and col.shape is BoxShape3D and not col.disabled and col.position.distance_to(Vector3(x,1.61,2.04))<.011 and col.shape.size.distance_to(Vector3(width,1.4,.055))<.011

class ShopSash extends Node3D:
	var sash:AnimatableBody3D
	func _slide(x:float)->void:sash.position.x=x

	func build(stock:CollisionShape3D,middle_x:float,side:float,width:float,glass:Material,trim:Material)->Dictionary:
		# Keep the stock sill, transom bar and outer mullions. The new lower
		# sash runs on the porch-side track, ahead of its fixed neighbour.
		var half:=float(stock.shape.size.x)*.5
		var adjacent:float=-side*(width+.09)
		# Mechanical stop leaves the narrow operating stile/grip exposed on
		# both sides, rather than trapping the inside pull behind fixed glass.
		var travel:=adjacent+side*.30
		var x0:=middle_x+side*(width*.5+.045)
		position=Vector3(x0,1.48,2.116)
		var fixed:=StaticBody3D.new();fixed.name="FixedGlazing";fixed.collision_mask=0;add_child(fixed)
		var mid:=middle_x-x0
		_box(fixed,Vector3(mid,.625,-.076),Vector3(2.*half,.35,.07))
		_box(fixed,Vector3(mid,-.497,-.076),Vector3(2.*half,.105,.10))
		for x:float in [-half+.045,0.,half-.045]:
			_box(fixed,Vector3(mid+x,0.,-.06),Vector3(.09,.93,.15))
		_box(fixed,Vector3(adjacent,0,-.09),Vector3(width,.91,.035))
		var fixed_art:=SurfaceTool.new();fixed_art.begin(Mesh.PRIMITIVE_TRIANGLES)
		_quad(fixed_art,Vector3(adjacent,0,-.09),width,.91)
		_quad(fixed_art,Vector3(mid,.626,-.09),2.*half-.07,.22)
		_visual(fixed,"FixedLights",fixed_art.commit(),glass)
		sash=AnimatableBody3D.new();sash.name="MovingSash";sash.collision_mask=0;sash.sync_to_physics=false;add_child(sash)
		var rail:=SurfaceTool.new();rail.begin(Mesh.PRIMITIVE_TRIANGLES)
		for s:float in [-1.,1.]:
			_bar(rail,Vector3(0,s*.436,0),Vector3(width,.038,.047))
			_bar(rail,Vector3(s*(width*.5-.018),0,0),Vector3(.036,.84,.047))
			_bar(rail,Vector3(side*(width*.5-.065),-.17,s*.030),Vector3(.042,.125,.048))
		_visual(sash,"PaintedRailsAndPulls",rail.commit(),trim)
		var face:=SurfaceTool.new();face.begin(Mesh.PRIMITIVE_TRIANGLES);_quad(face,Vector3.ZERO,width-.071,.835)
		_visual(sash,"Sheet",face.commit(),glass)
		var collider:=_box(sash,Vector3.ZERO,Vector3(width,.91,.049))
		var sweep:=PhysicsShapeQueryParameters3D.new()
		sweep.shape=collider.shape.duplicate();sweep.collision_mask=2|4|8|16;sweep.margin=.025
		stock.set_deferred("disabled",true)
		return {"address":0,"place":&"yozgand_shop","slider":true,"window":true,"body":sash,"shape":collider,"query":sweep,
			"closed":0.,"opened":travel,"goal_open":false,"moving":false,"blocked":false,"stream_paused":false}

	func _bar(st:SurfaceTool,p:Vector3,s:Vector3)->void:
		var b:=BoxMesh.new();b.size=s;st.append_from(b,0,Transform3D(Basis.IDENTITY,p))
	func _box(owner_body:CollisionObject3D,p:Vector3,s:Vector3)->CollisionShape3D:
		var b:=BoxShape3D.new();b.size=s
		var c:=CollisionShape3D.new();c.shape=b;c.position=p;owner_body.add_child(c)
		return c
	func _quad(st:SurfaceTool,p:Vector3,w:float,h:float)->void:
		for xy:Vector2 in [Vector2(-1,-1),Vector2(-1,1),Vector2(1,1),Vector2(-1,-1),Vector2(1,1),Vector2(1,-1)]:
			st.set_normal(Vector3.BACK);st.add_vertex(p+Vector3(xy.x*w*.5,xy.y*h*.5,0.))
	func _visual(node:Node3D,id:String,m:Mesh,mat:Material)->void:
		var v:=MeshInstance3D.new();v.name=id;v.mesh=m;v.material_override=mat
		v.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;v.visibility_range_end=65.;node.add_child(v)
