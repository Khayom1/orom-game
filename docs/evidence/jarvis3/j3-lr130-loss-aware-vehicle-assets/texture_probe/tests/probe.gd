extends SceneTree

const CONFIG := "res://cases.json"
const OUTPUT := "res://native-probe.json"
const DUMP := "res://decoded/"
const FORMATS := {
	Image.FORMAT_RGB8: "RGB8",
	Image.FORMAT_RGBA8: "RGBA8",
	Image.FORMAT_DXT1: "DXT1_RGB8",
	Image.FORMAT_DXT5: "DXT5_RGBA8",
	Image.FORMAT_BPTC_RGBA: "BPTC_RGBA",
	Image.FORMAT_ETC2_RGB8: "ETC2_RGB8",
	Image.FORMAT_ETC2_RGBA8: "ETC2_RGBA8",
	Image.FORMAT_ASTC_4x4: "ASTC_4x4",
}

var faults: Array[String] = []

func store_buffer(path: String, buffer: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		faults.append("cannot write " + path)
		return
	f.store_buffer(buffer)
	f.close()

func describe(source: Image, key: String) -> Dictionary:
	if source == null or source.is_empty():
		faults.append("empty image " + key)
		return {}
	var format := source.get_format()
	var fmt_name: String = FORMATS.get(format, "UNKNOWN")
	if fmt_name == "UNKNOWN":
		faults.append("unexpected format %s in %s" % [format, key])
	var packed := source.get_data()
	var n := source.get_mipmap_count()
	var offsets: Array[int] = []
	for k in range(n + 1):
		offsets.append(source.get_mipmap_offset(k))
	offsets.append(packed.size())
	var decode := source.duplicate() as Image
	var decode_error := decode.decompress() if decode.is_compressed() else OK
	if decode_error != OK or decode.is_compressed():
		faults.append("cannot CPU decode " + key)
		return {}
	decode.convert(Image.FORMAT_RGBA8)
	var rgba := decode.get_data()
	store_buffer(DUMP + key + ".rgba", rgba)
	store_buffer(DUMP + key + ".payload", packed)
	return {
		"width": source.get_width(), "height": source.get_height(),
		"format": fmt_name, "format_enum": format, "compressed": source.is_compressed(),
		"native_payload_bytes": packed.size(), "rgba_decode_bytes": rgba.size(),
		"mipmaps_after_base": n, "native_mip_offsets_with_end": offsets,
	}

func _initialize() -> void:
	var config: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG))
	if not config is Array:
		push_error("missing case manifest")
		quit(2)
		return
	var rows: Dictionary = {}
	for c in config:
		var key: String = c["id"]
		var path: String = c["path"]
		var file := "res://" + path
		if c["source"] == "ctex":
			var texture := ResourceLoader.load(file, "CompressedTexture2D", ResourceLoader.CACHE_MODE_IGNORE) as CompressedTexture2D
			if texture == null:
				faults.append("failed to load editor-produced ctex " + key)
				continue
			rows[key] = describe(texture.get_image(), key)
			rows[key]["native_entry"] = "ResourceLoader/CompressedTexture2D"
		elif c["source"] == "ktx2":
			var image := Image.new()
			var err := image.load_ktx_from_buffer(FileAccess.get_file_as_bytes(file))
			if c["malformed"]:
				rows[key] = {
					"native_error": err, "empty": image.is_empty(),
					"native_entry": "Image.load_ktx_from_buffer",
				}
				if err == OK or not image.is_empty():
					faults.append("invalid KTX2 accepted " + key)
				continue
			if err != OK:
				faults.append("valid 2D KTX2 decode error " + key + " code " + str(err))
				continue
			rows[key] = describe(image, key)
			rows[key]["native_entry"] = "Image.load_ktx_from_buffer"
			var t := ResourceLoader.load(file, "Texture2D", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
			if t == null or t.get_image().get_data() != image.get_data():
				faults.append("KTX2 ResourceLoader parity fail " + key)
			else:
				rows[key]["resource_loader_same_native_data"] = true
		else:
			faults.append("unexpected case " + key)
	var receipt := {
		"schema": "orom.lr130.texture.native/1",
		"godot_version": Engine.get_version_info()["string"],
		"display_driver": DisplayServer.get_name(),
		"recognized_ktx2_texture_extension": "ktx2" in ResourceLoader.get_recognized_extensions_for_type("Texture2D"),
		"rows": rows, "faults": faults,
	}
	store_buffer(OUTPUT, (JSON.stringify(receipt) + "\n").to_utf8_buffer())
	quit(0 if faults.is_empty() else 2)
