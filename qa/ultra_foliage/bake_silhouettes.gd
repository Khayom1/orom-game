extends SceneTree
## Offline bake. Render two perpendicular, unlit orthographic portraits of each
## actual near tree from this game. Nothing from the GTA reference is sampled.
const SIZES=[12.2,9.5,7.5]
func _initialize()->void:run.call_deferred()
func run()->void:
	var out:=OS.get_environment("OROM_CAPTURE")
	if out.is_empty():quit(2);return
	var foliage=load("res://assets/yozgand_real/foliage.gd").new()
	foliage._make_meshes()
	var v:=SubViewport.new()
	v.size=Vector2i(256,256);v.own_world_3d=true;v.transparent_bg=true
	v.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(v)
	var node:=MeshInstance3D.new();v.add_child(node)
	var cam:=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.far=50.;cam.near=.1;v.add_child(cam);cam.make_current()
	var atlas:=Image.create(512,256,false,Image.FORMAT_RGBA8)
	atlas.fill(Color(0,0,0,0))
	for k in 3:
		node.mesh=foliage._near[k]
		var unlit:StandardMaterial3D=node.mesh.surface_get_material(0).duplicate()
		unlit.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		node.material_override=unlit
		cam.size=SIZES[k]
		for axis in 2:
			var center=Vector3.UP*(SIZES[k]*.5-.2)
			var dir=Vector3.BACK if axis==0 else Vector3.RIGHT
			cam.position=center+dir*18.;cam.look_at(center)
			for i in 3:
				v.render_target_update_mode=SubViewport.UPDATE_ONCE
				await process_frame
				RenderingServer.force_draw(false)
				await process_frame
			var frame:=v.get_texture().get_image()
			frame.convert(Image.FORMAT_RGBA8)
			frame.resize(128,128,Image.INTERPOLATE_LANCZOS)
			atlas.blit_rect(frame,Rect2i(0,0,128,128),Vector2i(k*128,axis*128))
	atlas.fix_alpha_edges()
	atlas.save_png(out.path_join("canopies.png"))
	atlas.generate_mipmaps()
	var tex:=PortableCompressedTexture2D.new()
	tex.keep_compressed_buffer=true
	tex.create_from_image(atlas,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	tex.resource_name="OROM — three Yozgand tree silhouettes"
	var err:=ResourceSaver.save(tex,out.path_join("ultra_tree_silhouettes.res"),ResourceSaver.FLAG_COMPRESS)
	print("TREE_PORTRAITS ",err," atlas ",tex.get_size()," mipmaps ",atlas.get_mipmap_count())
	foliage.free();v.queue_free();await process_frame;await process_frame
	quit(err)
