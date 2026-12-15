extends "res://qa/terrain_quality_capture.gd"
## Same original settling/readback function; only the output directory differs.
## Large native evidence may use the lead-approved separate evidence volume.
var evidence_directory:="res://build"

func photo(label:String)->Dictionary:
	var begin:=Time.get_ticks_msec();var previous:=PackedByteArray();var stable:=0
	var observations:Array[Dictionary]=[];var picture:Image
	for draw in MAX_DRAWS:
		await frames(1);picture=root.get_texture().get_image()
		var pixels:=picture.get_data();var same:bool=not previous.is_empty() and pixels==previous
		stable=stable+1 if same else 0
		var digest:=HashingContext.new();digest.start(HashingContext.HASH_SHA256);digest.update(pixels)
		observations.append({"draw":draw+1,"sha256_pixels":digest.finish().hex_encode(),"stable_streak":stable,"elapsed_ms":Time.get_ticks_msec()-begin})
		previous=pixels
		if draw+1>=MIN_DRAWS and stable>=STABLE_DRAWS:break
		if Time.get_ticks_msec()-begin>=90000:break
	var ready:bool=observations.size()>=MIN_DRAWS and stable>=STABLE_DRAWS and Time.get_ticks_msec()-begin<=90000
	check(label+" stable actual pixels",ready,{"draws":observations.size(),"stable":stable})
	var path:=evidence_directory.path_join(prefix+"-"+label+".png")
	var saved:=picture.save_png(path)==OK;check(label+" original render saves",saved)
	var row:=stats();row.merge({"path":path,"sha256":FileAccess.get_sha256(path),"ready":ready,"settling":observations,"minimum_draws":MIN_DRAWS,"required_stable_draws":STABLE_DRAWS,"maximum_draws":MAX_DRAWS,"render_scale":root.scaling_3d_scale})
	return row

