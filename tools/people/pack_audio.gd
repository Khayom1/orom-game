extends SceneTree
func _initialize()->void:
	for path:String in OS.get_cmdline_user_args():
		var stream:=AudioStreamOggVorbis.load_from_file(path)
		assert(stream!=null and stream.get_length()>1.0)
		var out:="res://game/people/voices/"+path.get_file().get_basename()+".res"
		assert(ResourceSaver.save(stream,out,ResourceSaver.FLAG_COMPRESS)==OK)
		print("TAJIK_LINE ",path.get_file()," ",stream.get_length())
	quit()
