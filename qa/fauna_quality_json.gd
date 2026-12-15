extends RefCounted
## QA evidence only. Walk the retained values directly, never build a second
## normalized report tree or one report-sized JSON string. Same-directory
## .part rename publishes only a completed, flushed file. A failed .part is
## retained, and an existing one is never overwritten implicitly.
## Godot4.6 FileAccess.store_string returns bool; flush returns void, so its
## error is checked with get_error(). This is not a power-loss/fsync guarantee.
## https://docs.godotengine.org/en/4.6/classes/class_fileaccess.html
## https://docs.godotengine.org/en/4.6/classes/class_diraccess.html

class Sink:
	extends RefCounted
	const BUFFER_CHARS:=8192
	const MAX_DEPTH:=128
	var file:FileAccess
	var error:int=OK
	var stage:="write"
	var pending:=""
	var bytes_written:=0
	var store_calls:=0
	var maximum_buffer_chars:=0
	var maximum_scalar_chars:=0
	var maximum_depth:=0

	func failure(code:int,where:String)->void:
		if error==OK:
			error=code if code!=OK else ERR_FILE_CANT_WRITE
			stage=where

	func store(text:String)->void:
		if error!=OK or text.is_empty():return
		store_calls+=1
		if not file.store_string(text):
			failure(file.get_error(),"write");return
		if file.get_error()!=OK:
			failure(file.get_error(),"write");return
		bytes_written=file.get_position()

	func drain()->void:
		if not pending.is_empty():
			store(pending);pending=""

	func put(text:String)->void:
		if error!=OK:return
		if text.length()>=BUFFER_CHARS:
			drain();store(text);return
		if pending.length()+text.length()>BUFFER_CHARS:drain()
		if error!=OK:return
		pending+=text
		maximum_buffer_chars=maxi(maximum_buffer_chars,pending.length())

	func scalar(value:Variant)->void:
		var encoded:=JSON.stringify(value)
		maximum_scalar_chars=maxi(maximum_scalar_chars,encoded.length())
		put(encoded)

	func line(indent:String,depth:int)->void:
		if not indent.is_empty():put("\n"+indent.repeat(depth))

	func value(item:Variant,indent:String,depth:int)->void:
		if error!=OK:return
		maximum_depth=maxi(maximum_depth,depth)
		if depth>MAX_DEPTH:
			failure(ERR_INVALID_DATA,"depth");return
		if item is Vector3:
			# The legacy normalizer returns a vector's component array without
			# recursively normalizing it. Keep that scalar JSON behavior exactly.
			scalar([item.x,item.y,item.z]);return
		if item is Vector2 or item is Vector2i:
			scalar([item.x,item.y]);return
		if item is float and not is_finite(item):put("null");return
		if item is Dictionary:
			# Keep only this dictionary's key map. Normalized key collisions
			# retain the last original entry, exactly like json_value().
			var original:Dictionary={}
			for key in item:original[str(key)]=key
			var keys:Array=original.keys();keys.sort()
			put("{")
			for i in keys.size():
				if error!=OK:return
				if i>0:put(",")
				line(indent,depth+1);scalar(keys[i]);put(":" if indent.is_empty() else ": ")
				value(item[original[keys[i]]],indent,depth+1)
			if not keys.is_empty():line(indent,depth)
			put("}");return
		if item is Array:
			array(item,indent,depth);return
		# Match the existing normalizer's fallback, including packed arrays,
		# StringName and other Godot values handled by JSON.stringify.
		scalar(item)

	func array(items:Array,indent:String,depth:int)->void:
		put("[")
		for i in items.size():
			if error!=OK:return
			if i>0:put(",")
			line(indent,depth+1);value(items[i],indent,depth+1)
		if not items.is_empty():line(indent,depth)
		put("]")

static func write_atomic(path:String,report:Variant,indent:String="\t")->Dictionary:
	var destination:=ProjectSettings.globalize_path(path)
	var part:=destination+".part"
	var sink:=Sink.new()
	var result:={"ok":false,"error":OK,"stage":"open","path":destination,"part_path":part}
	if not destination.is_absolute_path() or indent.replace(" ","").replace("\t","")!="":
		sink.failure(ERR_INVALID_PARAMETER,"arguments")
	elif FileAccess.file_exists(part) or DirAccess.dir_exists_absolute(part):
		sink.failure(ERR_ALREADY_EXISTS,"part-exists")
	else:
		sink.file=FileAccess.open(part,FileAccess.WRITE)
		if sink.file==null:sink.failure(FileAccess.get_open_error(),"open")
		else:
			sink.value(report,indent,0);sink.drain()
			if sink.error==OK:
				sink.file.flush()
				if sink.file.get_error()!=OK:sink.failure(sink.file.get_error(),"flush")
				elif sink.file.get_length()!=sink.bytes_written:sink.failure(ERR_FILE_CANT_WRITE,"length")
			sink.file.close();sink.file=null
			if sink.error==OK:
				var verify:=FileAccess.open(part,FileAccess.READ)
				if verify==null:sink.failure(FileAccess.get_open_error(),"verify-open")
				else:
					if verify.get_length()!=sink.bytes_written:sink.failure(ERR_FILE_CANT_WRITE,"verify-length")
					verify.close()
			if sink.error==OK:
				var renamed:=DirAccess.rename_absolute(part,destination)
				if renamed!=OK:sink.failure(renamed,"rename")
				else:sink.stage="complete"
	result.ok=sink.error==OK;result.error=sink.error;result.error_name=error_string(sink.error);result.stage=sink.stage
	result.bytes_written=sink.bytes_written;result.store_calls=sink.store_calls
	result.maximum_buffer_chars=sink.maximum_buffer_chars;result.buffer_limit_chars=Sink.BUFFER_CHARS
	result.maximum_scalar_chars=sink.maximum_scalar_chars;result.maximum_depth=sink.maximum_depth
	result.limit="Auxiliary text buffer is bounded; per-dictionary keys and one JSON.stringify fallback scalar are retained. Existing report ownership, largest scalar and container width are not eliminated."
	return result
