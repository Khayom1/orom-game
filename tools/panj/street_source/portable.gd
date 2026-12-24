extends SceneTree
func _initialize()->void:
 var a:String=OS.get_cmdline_user_args()[0]
 for key in ["diff","nor_gl","arm"]:
  var im:=Image.load_from_file(a.path_join(key+".webp"))
  if im==null or im.is_empty():printerr("IMAGE_MISSING");quit(1);return
  im.generate_mipmaps(key=="nor_gl")
  var tex:=PortableCompressedTexture2D.new()
  tex.keep_compressed_buffer=true;tex.set_basisu_compressor_params(1,0.)
  tex.create_from_image(im,PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL,key=="nor_gl",.98)
  tex.resource_name="Poly Haven source atlas "+key
  var e:=ResourceSaver.save(tex,a.path_join(key+".res"),ResourceSaver.FLAG_COMPRESS)
  print("PORTABLE ",key," size=",tex.get_size()," save=",e)
  if e!=OK:quit(1);return
 quit()
