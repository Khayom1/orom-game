extends SceneTree
## Native headless writer regression. Inputs are retained real captures supplied
## explicitly by CLI; no large fixtures are committed and no main scene runs.
## Combined data is serialization evidence, never a reconstructed capture pass.
const Writer=preload("res://qa/fauna_quality_json.gd")
var checks:Array[Dictionary]=[]
var compared_values:=0
var first_difference:=""
var output_dir:=""

func _initialize()->void:_run.call_deferred()
func check(label:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func read_json(path:String)->Variant:
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return null
	var parser:=JSON.new();var parsed:=parser.parse(file.get_as_text());file.close()
	return parser.data if parsed==OK else null
func legacy_normalize(value:Variant)->Variant:
	# Exact existing capture normalization, used only on the small oracle.
	if value is Vector3:return [value.x,value.y,value.z]
	if value is Vector2:return [value.x,value.y]
	if value is Vector2i:return [value.x,value.y]
	if value is float and not is_finite(value):return null
	if value is Dictionary:
		var result:Dictionary={}
		for key in value:result[str(key)]=legacy_normalize(value[key])
		return result
	if value is Array:
		var result:Array=[]
		for item in value:result.append(legacy_normalize(item))
		return result
	return value
func equal_json(expected:Variant,actual:Variant,path:String="$")->bool:
	compared_values+=1
	var same:=true
	if expected is Dictionary and actual is Dictionary:
		same=expected.size()==actual.size()
		if same:
			for key in expected:
				if not actual.has(key) or not equal_json(expected[key],actual.get(key),path+"."+str(key)):
					same=false;break
	elif expected is Array and actual is Array:
		same=expected.size()==actual.size()
		if same:
			for i in expected.size():
				if not equal_json(expected[i],actual[i],path+"["+str(i)+"]"):
					same=false;break
	elif (expected is float or expected is int) and (actual is float or actual is int):
		# Compare the serializer's canonical scalar representation, not a
		# broad approximate coordinate tolerance that could hide data loss.
		same=JSON.stringify(expected)==JSON.stringify(actual)
	else:same=typeof(expected)==typeof(actual) and expected==actual
	if not same and first_difference.is_empty():first_difference=path
	return same
func put_sentinel(path:String,text:String)->bool:
	var file:=FileAccess.open(path,FileAccess.WRITE)
	if file==null:return false
	var okay:=file.store_string(text);file.flush();okay=okay and file.get_error()==OK;file.close()
	return okay

func _run()->void:
	var full_path:="";var progress_path:=""
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-json-full="):full_path=argument.substr("--fauna-json-full=".length())
		if argument.begins_with("--fauna-json-progress="):progress_path=argument.substr("--fauna-json-progress=".length())
		if argument.begins_with("--fauna-json-output="):output_dir=argument.substr("--fauna-json-output=".length())
	if full_path.is_empty() or progress_path.is_empty() or output_dir.is_empty():
		print("FAIL provide --fauna-json-full=, --fauna-json-progress= and a new --fauna-json-output= directory");quit(2);return
	output_dir=ProjectSettings.globalize_path(output_dir)
	if DirAccess.dir_exists_absolute(output_dir) or FileAccess.file_exists(output_dir):
		print("FAIL output directory already exists; preserve it and choose another");quit(2);return
	if DirAccess.make_dir_recursive_absolute(output_dir)!=OK:
		print("FAIL cannot create output directory");quit(2);return
	var unicode:="Хайём — Буз 🐐 \"quote\" \\ slash\nline\ttab\u0001end"
	var collision:Dictionary={};collision[1]="earlier";collision["1"]="last";collision[Vector2i(2,3)]="vector-key"
	var small:={"v3":Vector3(1.25,-2.5,3.75),"v2":Vector2(-.5,4.0),"v2i":Vector2i(-2,7),"bad":[NAN,INF,-INF,null],"bad_vector":Vector3(INF,NAN,-INF),"unicode":unicode,"empty_array":[],"empty_dictionary":{},"keys":collision,"nested":[true,false,{"name":StringName("fauna"),"color":Color(.2,.4,.6,.8),"packed":PackedStringArray(["one","ду"])},[1.0,-.0,.000000001]]}
	var small_status:Dictionary=Writer.write_atomic(output_dir+"/small.json",small)
	var oracle:Variant=JSON.parse_string(JSON.stringify(legacy_normalize(small),"\t"))
	var small_read:Variant=read_json(output_dir+"/small.json")
	check("streamed small values match existing vector/null/key/fallback JSON semantics",small_status.ok and equal_json(oracle,small_read),{"write":small_status,"first_difference":first_difference})
	check("Unicode, escapes and embedded control characters round-trip exactly",small_read is Dictionary and small_read.get("unicode")==unicode)
	var replaced:Dictionary=Writer.write_atomic(output_dir+"/small.json",{"replaced":true})
	check("a completed same-directory rename replaces an earlier file",replaced.ok and read_json(output_dir+"/small.json")=={"replaced":true} and not FileAccess.file_exists(output_dir+"/small.json.part"),replaced)
	var protected_path:=output_dir+"/protected.json"
	var initial:Dictionary=Writer.write_atomic(protected_path,{"retained":true})
	var sentinel_ok:=put_sentinel(protected_path+".part","incomplete evidence retained")
	var stale:Dictionary=Writer.write_atomic(protected_path,{"retained":false})
	check("a pre-existing partial file is reported without replacing either artifact",initial.ok and sentinel_ok and not stale.ok and stale.stage=="part-exists" and read_json(protected_path)=={"retained":true} and FileAccess.get_file_as_string(protected_path+".part")=="incomplete evidence retained",stale)
	var missing:Dictionary=Writer.write_atomic(output_dir+"/absent-parent/report.json",small)
	check("failed file creation is returned explicitly without a final artifact",not missing.ok and missing.stage=="open" and int(missing.error)!=OK and not FileAccess.file_exists(output_dir+"/absent-parent/report.json"),missing)
	var directory_target:=output_dir+"/directory-target"
	var made:=DirAccess.make_dir_recursive_absolute(directory_target)
	var marker_ok:=put_sentinel(directory_target+"/keep.txt","untouched")
	var rename_failed:Dictionary=Writer.write_atomic(directory_target,{"must_not_replace_directory":true})
	check("a failed rename retains the completed partial and original destination",made==OK and marker_ok and not rename_failed.ok and rename_failed.stage=="rename" and FileAccess.get_file_as_string(directory_target+"/keep.txt")=="untouched" and FileAccess.file_exists(directory_target+".part"),rename_failed)
	var full:Variant=read_json(full_path);var progress:Variant=read_json(progress_path)
	var inputs_ok:bool=full is Dictionary and progress is Dictionary and full.get("samples") is Array and progress.get("pictures") is Array
	check("explicit real capture inputs contain all retained samples and pictures",inputs_ok and full.samples.size()==375 and progress.pictures.size()==27 and progress.checks.size()==89,{"full":full_path,"progress":progress_path,"full_sha256":FileAccess.get_sha256(full_path),"progress_sha256":FileAccess.get_sha256(progress_path)})
	var large_status:Dictionary={};var counts:Dictionary={}
	if inputs_ok:
		var payload:={"samples":full.samples,"progress":progress,"test_scope":"Retained candidate03 samples plus candidate04 progress evidence. Serialization regression only; not reconstructed final capture acceptance."}
		full=null
		counts={"samples":payload.samples.size(),"pictures":progress.pictures.size(),"checks":progress.checks.size(),"stages":progress.stages.size(),"waits":progress.waits.size()}
		var memory_before:=Performance.get_monitor(Performance.MEMORY_STATIC)
		var began:=Time.get_ticks_usec()
		large_status=Writer.write_atomic(output_dir+"/combined-retained-evidence.json",payload)
		large_status.observed_write_usec=Time.get_ticks_usec()-began
		large_status.static_memory_before=memory_before;large_status.static_memory_after=Performance.get_monitor(Performance.MEMORY_STATIC)
		check("the complete legitimate retained dataset is written with a bounded text buffer",large_status.ok and large_status.maximum_buffer_chars<=large_status.buffer_limit_chars and large_status.bytes_written>4000000 and not FileAccess.file_exists(output_dir+"/combined-retained-evidence.json.part"),large_status)
		var round_trip:Variant=read_json(output_dir+"/combined-retained-evidence.json")
		compared_values=0;first_difference=""
		check("every retained sample, picture, array and metadata scalar round-trips",round_trip is Dictionary and equal_json(payload,round_trip),{"compared_values":compared_values,"first_difference":first_difference,"counts":counts})
		payload.clear();round_trip=null;progress=null
	var failed:int=checks.filter(func(item):return not item.passed).size()
	var receipt:={"passed":failed==0,"failed":failed,"checks":checks,"engine":Engine.get_version_info(),"source_hashes":{"qa/fauna_quality_json.gd":FileAccess.get_sha256("res://qa/fauna_quality_json.gd"),"qa/fauna_quality_json_test.gd":FileAccess.get_sha256("res://qa/fauna_quality_json_test.gd")},"input_counts":counts,"scope":"Native headless JSON serialization only, no main scene or performance acceptance. Successful round-trip does not establish why the earlier native process received signal9. Input JSON files are external retained evidence, not committed fixtures."}
	var saved:Dictionary=Writer.write_atomic(output_dir+"/receipt.json",receipt)
	print("OROM_FAUNA_QUALITY_JSON_OK checks=",checks.size()," failures=",failed," receipt_saved=",saved.ok)
	quit(0 if failed==0 and saved.ok else 1)
