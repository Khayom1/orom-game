extends SceneTree
## Offline: derive compact *roughness*, not replacement colour. The source
## albedos and their UV placement are embedded in the credited shipping assets.
## Run: godot --headless --path . -s tools/traffic_art/bake_surface_responses.gd
const DIR := "res://assets/traffic_fleet/"
const SIDE := 256

func _initialize() -> void:
	for model:String in ["daewoo_nexia","mercedes_sprinter"]:
		if not _bake(model):
			push_error("Traffic response bake failed: "+model)
			quit(1)
			return
	quit()

func _bake(model:String) -> bool:
	var root:Node = (load(DIR+model+"_near.scn") as PackedScene).instantiate()
	var atlas:Image
	for mesh:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			var mat:=mesh.get_active_material(i) as StandardMaterial3D
			if mat!=null and mat.resource_name=="TrafficExterior":
				atlas=mat.albedo_texture.get_image()
				break
		if atlas!=null:break
	root.free()
	if atlas==null or atlas.get_size()!=Vector2i(1024,1024):return false
	if atlas.is_compressed() and atlas.decompress()!=OK:return false
	# Average the original 4x4 texels into one roughness pixel. Imported paint,
	# dust and rust stay in register; lower mips retain the area mean in motion.
	var pixels:=PackedByteArray()
	pixels.resize(SIDE*SIDE)
	for y in SIDE:
		for x in SIDE:
			var sum:=0.
			for dy in 4:
				for dx in 4:
					var px:=4*x+dx
					var py:=4*y+dy
					var c:=atlas.get_pixel(px,py)
					sum+=_nexia(c,px,py) if model=="daewoo_nexia" else _sprinter(c,px,py)
			pixels[y*SIDE+x]=roundi(clampf(sum/16.,0.,1.)*255.)
	var out:=Image.create_from_data(SIDE,SIDE,false,Image.FORMAT_L8,pixels)
	if out.generate_mipmaps()!=OK:return false
	var tex:=ImageTexture.create_from_image(out)
	tex.resource_name=model+" • dry surface response"
	return ResourceSaver.save(tex,DIR+model+"_rough.res",ResourceSaver.FLAG_COMPRESS)==OK

func _nexia(c:Color,x:int,y:int) -> float:
	# The donor's blue-grey panels, brown exposed damage, neutral rubber and
	# cabin share ONE albedo. Never put a global gloss on this worn vehicle.
	if x>=768 or y>=768:return .66
	var cool:=smoothstep(.022,.1,c.b-c.r)*smoothstep(.18,.43,c.g)
	var rust:=smoothstep(.04,.15,c.r-c.b)*smoothstep(.19,.38,c.r)
	var dry_neutral:=lerpf(.71,.54,smoothstep(.10,.45,maxf(c.r,maxf(c.g,c.b))))
	return lerpf(lerpf(dry_neutral,.36,cool),.81,rust)

func _sprinter(c:Color,x:int,y:int) -> float:
	# Distinct tiles in the shipping 1024 atlas: tread, brushed hub, radiator,
	# grille. Keep the rest (including unused padding) neutral by default.
	if y<256:
		if x<256:return lerpf(.82,.91,c.r)
		if x<512:return lerpf(.39,.27,c.r)
		if x<768:return .72
		return lerpf(.67,.25,smoothstep(.25,.78,c.r))
	if x<256 and y<512:return .76
	if y>=512 and y<640:
		# Small flat swatches: amber/red lamps and bright body paint sit
		# alongside rubber and dark trim, not a single chrome material.
		if c.r>.58 and c.g<.58 and c.b<.17:return .23
		return lerpf(.70,.37,smoothstep(.20,.78,minf(c.r,minf(c.g,c.b))))
	return .56
