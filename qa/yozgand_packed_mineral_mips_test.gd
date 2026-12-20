extends SceneTree
## Run this from a clean Android-preset PCK as well as an imported tree.
const MineralTexture = preload("res://assets/yozgand_real/materials/packed_ground.webp")
func _initialize()->void:
	var img:=MineralTexture.get_image()
	if img==null or img.is_empty():
		printerr("PACKED_MINERAL_MIPS missing image")
		quit(1)
		return
	var full:=img.get_data().size()
	var mips:=img.get_mipmap_count()
	var base:=img.duplicate() as Image
	base.clear_mipmaps()
	var ok:=img.get_size()==Vector2i(512,512) and mips==9 and base.get_data().size()==1_048_576 and full-base.get_data().size()==349_524
	print("PACKED_MINERAL_MIPS ",ok," size=",img.get_size()," levels_after_base=",mips," bytes_after_base=",full-base.get_data().size())
	quit(0 if ok else 1)
