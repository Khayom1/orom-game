extends RefCounted
## A bounded, genuine MJPEG AVI recorder/player. Frames are supplied from the
## live game camera; no bundled footage and no claimed microphone soundtrack.
const MAX_FRAMES := 120
const MAX_BYTES := 20 * 1024 * 1024
var frames: Array[PackedByteArray] = []
var elapsed := 0.0
var byte_count := 0
var width := 360
var height := 640
var frame_rate := 10.0
var _input: FileAccess
var _index: Array[Vector2i] = []

func append_frame(image: Image, duration: float) -> bool:
	if image == null or image.is_empty() or frames.size() >= MAX_FRAMES: return false
	if frames.is_empty():
		width = image.get_width()
		height = image.get_height()
	if image.get_width() != width or image.get_height() != height: return false
	var jpeg := image.save_jpg_to_buffer(0.80)
	if jpeg.is_empty() or byte_count + jpeg.size() > MAX_BYTES: return false
	frames.append(jpeg)
	byte_count += jpeg.size()
	elapsed += maxf(duration, 0.001)
	return true

func _tag(file: FileAccess, text: String) -> void:
	file.store_buffer(text.to_ascii_buffer())

func save(path: String) -> Error:
	if frames.is_empty(): return ERR_INVALID_DATA
	frame_rate = clampf(float(frames.size()) / maxf(elapsed, 0.1), 1.0, 30.0)
	var rate := maxi(1000, roundi(frame_rate * 1000.0))
	var microseconds := roundi(1000000.0 / frame_rate)
	var out := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if out == null: return FileAccess.get_open_error()
	_tag(out, "RIFF"); out.store_32(0); _tag(out, "AVI ")
	_tag(out, "LIST"); out.store_32(192); _tag(out, "hdrl")
	_tag(out, "avih"); out.store_32(56)
	for value in [microseconds, roundi(byte_count / maxf(elapsed, 0.1)), 0, 0x10, frames.size(), 0, 1, width*height*3, width, height, 0, 0, 0, 0]: out.store_32(value)
	_tag(out, "LIST"); out.store_32(116); _tag(out, "strl")
	_tag(out, "strh"); out.store_32(56); _tag(out, "vids"); _tag(out, "MJPG")
	out.store_32(0); out.store_16(0); out.store_16(0)
	for value in [0, 1000, rate, 0, frames.size(), width*height*3, 10000, 0]: out.store_32(value)
	out.store_16(0); out.store_16(0); out.store_16(width); out.store_16(height)
	_tag(out, "strf"); out.store_32(40)
	out.store_32(40); out.store_32(width); out.store_32(height); out.store_16(1); out.store_16(24)
	_tag(out, "MJPG")
	for value in [width*height*3, 0, 0, 0, 0]: out.store_32(value)
	_tag(out, "LIST")
	var movi_size_offset := out.get_position()
	out.store_32(0)
	var movi_start := out.get_position()
	_tag(out, "movi")
	var entries: Array[Vector2i] = []
	for jpeg in frames:
		entries.append(Vector2i(out.get_position() - movi_start, jpeg.size()))
		_tag(out, "00dc"); out.store_32(jpeg.size()); out.store_buffer(jpeg)
		if jpeg.size() % 2: out.store_8(0)
	var movi_end := out.get_position()
	_tag(out, "idx1"); out.store_32(entries.size()*16)
	for entry in entries:
		_tag(out, "00dc"); out.store_32(0x10); out.store_32(entry.x); out.store_32(entry.y)
	var end := out.get_position()
	out.seek(4); out.store_32(end-8)
	out.seek(movi_size_offset); out.store_32(movi_end-movi_start)
	out.flush()
	var result := out.get_error()
	out.close()
	if result != OK: return result
	return DirAccess.rename_absolute(path+".tmp", path)

func open(path: String) -> Error:
	_index.clear()
	_input = FileAccess.open(path, FileAccess.READ)
	if _input == null: return FileAccess.get_open_error()
	if _input.get_length() > MAX_BYTES + 65536: return ERR_OUT_OF_MEMORY
	if _input.get_buffer(4).get_string_from_ascii() != "RIFF": return ERR_INVALID_DATA
	_input.seek(8)
	if _input.get_buffer(4).get_string_from_ascii() != "AVI ": return ERR_INVALID_DATA
	_input.seek(32)
	var micros := _input.get_32()
	frame_rate = 1000000.0 / maxi(1, micros)
	_input.seek(64); width = _input.get_32(); height = _input.get_32()
	if width < 1 or width > 1920 or height < 1 or height > 1920: return ERR_INVALID_DATA
	# Traverse RIFF headers instead of treating compressed image bytes as tags.
	_input.seek(12)
	while _input.get_position()+8 < _input.get_length():
		var tag := _input.get_buffer(4).get_string_from_ascii()
		var length := _input.get_32()
		var next := _input.get_position()+length+(length%2)
		if next > _input.get_length(): return ERR_INVALID_DATA
		if tag == "LIST" and length >= 4:
			if _input.get_buffer(4).get_string_from_ascii() == "movi":
				while _input.get_position()+8 <= next:
					var frame_tag := _input.get_buffer(4).get_string_from_ascii()
					var frame_size := _input.get_32()
					var frame_at := _input.get_position()
					if frame_at+frame_size > next or frame_size > MAX_BYTES: return ERR_INVALID_DATA
					if frame_tag == "00dc": _index.append(Vector2i(frame_at, frame_size))
					if _index.size() > MAX_FRAMES: return ERR_INVALID_DATA
					_input.seek(frame_at+frame_size+(frame_size%2))
		_input.seek(next)
	return OK if not _index.is_empty() else ERR_INVALID_DATA

func frame_count() -> int:
	return _index.size()

func frame(index: int) -> Image:
	if _input == null or index < 0 or index >= _index.size(): return null
	var entry := _index[index]
	_input.seek(entry.x)
	var picture := Image.new()
	if picture.load_jpg_from_buffer(_input.get_buffer(entry.y)) != OK: return null
	return picture
