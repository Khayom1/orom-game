extends Node3D
## Road furniture: visual by default. Solo streams solid contact on the actual
## sign panel and individual posts, never across the open space below a panel.
const ContactCatalog = preload("world_contact_catalog.gd")
const RECIPE = preload("roadside_props.json")
const ATLAS = preload("roadside_atlas.webp")
const CHUNK_END_M := 190.0
var placements: Array[Dictionary] = []
var _contact_bodies:Dictionary={}
var _contact_shapes:Dictionary={}
var _builder: SurfaceTool
var _material: StandardMaterial3D

static func paint_suppression(station: float) -> float:
	# On trunk only. The optional shader uses 1-COLOR.b; 0 leaves stock unchanged.
	var out := 0.
	for pair in RECIPE.data.marking_clearance_m:
		var d := absf(station - float(pair[0]))
		if d < float(pair[1])+6.:
			out=maxf(out,1.-smoothstep(pair[1],pair[1]+6.,d))
	return out

func setup(route: Node3D) -> bool:
	if not placements.is_empty() or route.frames.size() < 2 or absf(route.length_m - RECIPE.data.road_length_m) > .1:
		return false
	_material=StandardMaterial3D.new()
	_material.albedo_texture=ATLAS
	_material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_material.vertex_color_use_as_albedo=true
	_material.vertex_color_is_srgb=true
	_material.roughness=.73
	_material.metallic_specular=.31
	for s in RECIPE.data.signs:
		_place(route,s)
	return placements.size()==RECIPE.data.signs.size()

func _place(route: Node3D,s: Dictionary) -> void:
	var m:=float(s.station_m)
	var side:=float(s.direction)
	var i:=clampi(route.station.bsearch(m)-1,0,route.frames.size()-2)
	var span:float=route.station[i+1]-route.station[i]
	if span<.01:return
	var along:float=(m-route.station[i])/span
	var a:Vector3=route.frames[i];var b:Vector3=route.frames[i+1]
	var tangent:=Vector3(b.x-a.x,0.,b.z-a.z).normalized()
	var offset:float=s.offset_m
	var j:=5 if side>0 else 1
	var strip:float=(offset-5.)/7.
	var ra:PackedVector3Array=route._ring(i);var rb:PackedVector3Array=route._ring(i+1)
	var place:=ra[j].lerp(rb[j],along).lerp(ra[j+int(side)].lerp(rb[j+int(side)],along),strip)
	# Project onto the exact render triangles. The simple bilinear height above
	# may otherwise float near a terrain weld. Native masked strips use native land.
	if route.visible_interval[i]!=0:
		var h:float
		if side>0:
			h=(ra[j].y*(1.-along-strip)+rb[j].y*along+ra[j+1].y*strip) if along+strip<=1. else (rb[j].y*(1.-strip)+ra[j+1].y*(1.-along)+rb[j+1].y*(along+strip-1.))
		else:
			h=(ra[j-1].y*(strip-along)+rb[j-1].y*along+ra[j].y*(1.-strip)) if along<=strip else (rb[j-1].y*strip+ra[j].y*(1.-along)+rb[j].y*(along-strip))
		place.y=h
	else:
		place.y=route.base_height(Vector2(place.x,place.z))
	var front:Vector3=-tangent*side
	var basis:=Basis(Vector3(front.z,0.,-front.x),Vector3.UP,front)
	var pos:Vector3=route.nearest(Vector2(place.x,place.z))
	if not pos.is_finite() or pos.z<4.9:return
	var mount:=MeshInstance3D.new()
	mount.mesh=_mesh(s)
	mount.transform=Transform3D(basis,place)
	mount.name=String(s.id)
	mount.visibility_range_end=CHUNK_END_M
	mount.visibility_range_end_margin=12.
	mount.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mount)
	placements.append({"spec":s,"local_pos":place,"front":front,"node":mount,"nearest":pos})

## Positions/sizes shared by rendered art and nearby compound collision.
func _solid_parts(s:Dictionary)->Array:
	var w:=float(s.panel_w_m)
	var center:=2.18 if s.style=="blue" else 1.97
	var parts:=[ [Vector3(0.,center,-.026),Vector3(w,w*96./256.,.043)] ]
	var feet:Array=[0.] if w<1.72 else [-w*.30,w*.30]
	for x in feet:
		parts.append([Vector3(x,.07,-.079),Vector3(.183,.27,.18)])
		parts.append([Vector3(x,(center+.30)*.5-.09,-.088),Vector3(.068,center+.48,.071)])
	return parts

## Invoked only from the Solo world's existing movement-driven focus update.
## Nine authored signs total on the entire corridor. Distance hysteresis avoids
## chatter while visibility is still well inside the art's 190-m cull range.
func update_solo_contacts(at:Vector3)->void:
	if not at.is_finite():return
	for row:Dictionary in placements:
		var target:MeshInstance3D=row.node
		var d:=target.global_position.distance_squared_to(at)
		if _contact_bodies.has(target):
			if d>72.*72.:
				var old:StaticBody3D=_contact_bodies[target]
				target.remove_child(old);old.queue_free()
				_contact_bodies.erase(target)
		elif d<55.*55.:
			var body:=StaticBody3D.new()
			body.name="SteelSignContact"
			body.set_meta("impact_material",&"metal")
			ContactCatalog.tag_sign(body,StringName(row.spec.id))
			body.collision_layer=1;body.collision_mask=0
			for part:Array in _solid_parts(row.spec):
				var size:Vector3=part[1]
				if not _contact_shapes.has(size):
					var box:=BoxShape3D.new();box.size=size
					_contact_shapes[size]=box
				var id:=body.create_shape_owner(body)
				body.shape_owner_set_transform(id,Transform3D(Basis.IDENTITY,part[0]))
				body.shape_owner_add_shape(id,_contact_shapes[size])
			target.add_child(body)
			_contact_bodies[target]=body

func _mesh(s:Dictionary)->ArrayMesh:
	var w:=float(s.panel_w_m);var h:=w*96./256.
	var center:=2.18 if s.style=="blue" else 1.97
	var sample:=int(s.cell)
	var base_tint:=Color("#666259");var steel:=Color("#9c9e93")
	_builder=SurfaceTool.new();_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	_builder.set_material(_material)
	# The solid galvanized board has a muted back and narrow edge returns.
	var solid:=_solid_parts(s)
	_box(solid[0][0],solid[0][1],steel)
	_front(w,h,center,sample)
	_box(Vector3(0.,center-.20,-.059),Vector3(w*.93,.047,.037),base_tint)
	_box(Vector3(0.,center+.20,-.059),Vector3(w*.93,.047,.037),steel)
	var feet: Array = [0.] if w<1.72 else [-w*.30,w*.30]
	for i in feet.size():
		var x:float=feet[i]
		# A short collar, shaded groove and unpainted post. Slight base burial
		# accommodates sub-centimetre changes along the verge.
		_box(solid[1+i*2][0],solid[1+i*2][1],Color("#a19880"))
		_box(solid[2+i*2][0],solid[2+i*2][1],steel)
		_box(Vector3(x,.22,-.090),Vector3(.070,.14,.075),base_tint)
		for y in [-.21,.21]:
			_box(Vector3(x,center+y,.002),Vector3(.024,.024,.014),Color("#56554d"))
	_builder.index()
	return _builder.commit()

func _front(w:float,h:float,y:float,k:int)->void:
	var pm:=Vector2(float(k%4)*256.,floorf(float(k)/4.)*128.+16.)
	var a:=(pm+Vector2(3.,2.))/Vector2(1024.,384.)
	var b:=(pm+Vector2(253.,94.))/Vector2(1024.,384.)
	var v:=PackedVector3Array([Vector3(-w*.5,y-h*.5,-.003),Vector3(w*.5,y-h*.5,-.003),Vector3(w*.5,y+h*.5,-.003),Vector3(-w*.5,y+h*.5,-.003)])
	_quad(v,Vector3.BACK,Color.WHITE,PackedVector2Array([Vector2(a.x,b.y),b,Vector2(b.x,a.y),a]))

func _box(c:Vector3,sz:Vector3,tint:Color)->void:
	for side:int in 6:
		var n:Vector3=[Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD][side]
		var u:=Vector3.BACK if side<2 else Vector3.RIGHT
		var v:=n.cross(u)
		var cen:=c+n*sz*.5
		var su:=u*sz*.5;var sv:=v*sz*.5
		var col:=tint.darkened(.11 if side==1 or side==5 else (.18 if side==3 else 0.))
		_quad(PackedVector3Array([cen-su-sv,cen+su-sv,cen+su+sv,cen-su+sv]),n,col)

func _quad(v: PackedVector3Array,n:Vector3,tint:Color,uv:PackedVector2Array=PackedVector2Array())->void:
	for i in [0,2,1,0,3,2]:
		_builder.set_normal(n)
		_builder.set_color(tint)
		_builder.set_uv(uv[i] if uv.size()==4 else Vector2(.877,.846))
		_builder.add_vertex(v[i])
