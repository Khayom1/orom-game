extends SceneTree
func _initialize():
 var base="res://assets/yozgand_real/anatomical_trees/"
 var im:=Image.load_from_file(ProjectSettings.globalize_path(base+"tree_texture.png"))
 im.generate_mipmaps()
 var tex:=PortableCompressedTexture2D.new()
 tex.keep_compressed_buffer=true
 tex.create_from_image(im,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
 print("REAL_ATLAS ",tex.get_size()," mip=",im.get_mipmap_count()," bytes=",im.get_data().size())
 quit(ResourceSaver.save(tex,base+"tree_texture.res",ResourceSaver.FLAG_COMPRESS))
