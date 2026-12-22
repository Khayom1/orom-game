extends SceneTree
func _initialize():
	var im:=Image.load_from_file(OS.get_cmdline_user_args()[0])
	if im==null:quit(2);return
	im.convert(Image.FORMAT_RGB8)
	im.generate_mipmaps()
	# Imported once offline. A texture resource avoids runtime image conversion.
	var tex:=PortableCompressedTexture2D.new()
	tex.keep_compressed_buffer=true
	tex.create_from_image(im,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
	tex.resource_name="Yozgand parked lane, static daylight"
	var error:=ResourceSaver.save(tex,OS.get_cmdline_user_args()[1],ResourceSaver.FLAG_COMPRESS)
	print("RESOURCE ",error," ",tex.get_size()," mips ",im.get_mipmap_count())
	quit(error)
