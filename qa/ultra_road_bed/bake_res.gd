extends SceneTree
## Godot --headless --script bake_res.gd -- /in.png /out.res
func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=2:quit(2);return
	var data:=Image.load_from_file(args[0])
	if data==null or data.is_empty():quit(2);return
	data.generate_mipmaps()
	var tex:=PortableCompressedTexture2D.new()
	tex.keep_compressed_buffer=true
	tex.create_from_image(data,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	tex.resource_name="OROM: dry alluvial chips and fractured silt"
	var err:=ResourceSaver.save(tex,args[1],ResourceSaver.FLAG_COMPRESS)
	print("ALLUVIAL_ATLAS ", data.get_size()," mipmaps=",data.get_mipmap_count()," err=",err)
	quit(err)
