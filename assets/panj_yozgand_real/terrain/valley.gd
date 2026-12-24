extends Node3D
## Render-only outskirts for the private Yozgand district; never a support collider.
const HEIGHTS = preload("valley_heights.gd")
const SHADER = preload("valley.gdshader")
const VALLEY_COLOR = preload("valley_color.webp")
const INNER_COLOR = preload("fields.webp")
const MICRO = preload("micro.webp")
const RADII := [960.,990.,1050.,1140.,1320.,1560.,1920.,2400.,3000.,3840.,4800.]
const PER_SIDE := 64
const TILE := 240.
const GRID := 40
var _bytes := Marshalls.base64_to_raw(HEIGHTS.OFFSETS_B64)
var _mask_image:Image
var _mask_texture:ImageTexture
var _active:Array[Vector2i]=[]
var _native:Callable

func _sample(ix:int,iz:int)->float:
	return float(_bytes.decode_s16(2*(iz*161+ix)))*.1

func regional_height(at:Vector2)->float:
	var q:Vector2=(at+Vector2(4800.,4800.))/60.
	q=q.clamp(Vector2.ZERO,Vector2(160.,160.))
	var ix:=mini(floori(q.x),159)
	var iz:=mini(floori(q.y),159)
	var f:=q-Vector2(ix,iz)
	return lerpf(lerpf(_sample(ix,iz),_sample(ix+1,iz),f.x),
		lerpf(_sample(ix,iz+1),_sample(ix+1,iz+1),f.x),f.y)

func stitched_height(p:Vector2)->float:
	var edge:=maxf(absf(p.x),absf(p.y))-960.
	# Outside the 340 m seam the native correction is exactly zero. Do not
	# query the in-town elevation/pad index or repeatedly decode its boundary.
	if edge>=340.:return regional_height(p)
	var c:=p.clamp(Vector2(-960.,-960.),Vector2(960.,960.))
	if edge<=.01:return float(_native.call(c.x,c.y))
	return regional_height(p)+(float(_native.call(c.x,c.y))-regional_height(c))*(1.-smoothstep(0.,340.,edge))

func _around(i:int,r:float)->Vector2:
	var t:float=float(i%PER_SIDE)*2./float(PER_SIDE)-1.
	match floori(float(i)/float(PER_SIDE)):
		0:return Vector2(t,-1.)*r
		1:return Vector2(1.,t)*r
		2:return Vector2(-t,1.)*r
		_:return Vector2(-1.,-t)*r

func build(elevation:Callable)->bool:
	if not elevation.is_valid() or _bytes.size()!=161*161*2:return false
	_native=elevation
	var verts:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var triangles:=PackedInt32Array()
	var ring:=4*PER_SIDE
	for n in RADII.size():
		var r:float=RADII[n]
		for i in ring:
			var p:=_around(i,r)
			var h:=stitched_height(p)
			var delta:=20.0
			var dx:=stitched_height(p-Vector2(delta,0.))-stitched_height(p+Vector2(delta,0.))
			var dz:=stitched_height(p-Vector2(0.,delta))-stitched_height(p+Vector2(0.,delta))
			verts.append(Vector3(p.x,h,p.y))
			normals.append(Vector3(dx,2.*delta,dz).normalized())
			if n>0:
				var a:=(n-1)*ring+i
				var b:=(n-1)*ring+((i+1)%ring)
				triangles.append_array(PackedInt32Array([a,b,b+ring,a,b+ring,a+ring]))
	var arrays:Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=triangles
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat:=ShaderMaterial.new()
	mat.shader=SHADER
	mat.set_shader_parameter("valley_color",VALLEY_COLOR)
	mat.set_shader_parameter("native_color",INNER_COLOR)
	mat.set_shader_parameter("loam_grain",MICRO)
	_mask_image=Image.create_empty(GRID,GRID,false,Image.FORMAT_R8)
	_mask_texture=ImageTexture.create_from_image(_mask_image)
	mat.set_shader_parameter("owned_tiles",_mask_texture)
	mesh.surface_set_material(0,mat)
	var distant:=MeshInstance3D.new()
	distant.name="VisualValleyRing"
	distant.mesh=mesh
	distant.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(distant)
	return true

func sync_native_ground(fields:Dictionary)->void:
	if _mask_texture==null:return
	var current:Array[Vector2i]=[]
	for key:Vector2i in fields:
		if key.x>=-20 and key.x<20 and key.y>=-20 and key.y<20:
			current.append(key)
	if current==_active:return
	_active=current
	_mask_image.fill(Color.BLACK)
	for key in _active:_mask_image.set_pixel(key.x+20,key.y+20,Color.RED)
	_mask_texture.update(_mask_image)
