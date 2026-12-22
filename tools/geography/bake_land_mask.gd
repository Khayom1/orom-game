extends SceneTree
## Store an original classified map as a small native resource with mipmaps;
## never import satellite photos or maps imagery. Standalone offline baker.
func _initialize()->void:
 var args:=OS.get_cmdline_user_args()
 if args.size()!=2:quit(2);return
 var image:=Image.load_from_file(args[0]);if image==null or image.is_empty():quit(3);return
 image.convert(Image.FORMAT_RGB8);image.generate_mipmaps()
 var tex:=PortableCompressedTexture2D.new();tex.set_keep_compressed_buffer(true)
 tex.create_from_image(image,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
 var ret:=ResourceSaver.save(tex,args[1],ResourceSaver.FLAG_COMPRESS)
 print("LANDSCAPE_MASK ",ret," ",image.get_size()," ",image.get_mipmap_count())
 quit(ret)
