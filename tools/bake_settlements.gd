extends SceneTree
## Deterministic source-authored meshes are baked before export, never generated
## during player travel. Runtime still creates real doors, lights and collisions.
const Settlement=preload("res://game/settlement.gd")
const Rural=preload("res://game/rural_layout.gd")
var records: Array=[]
func _initialize() -> void: run.call_deferred()
func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://assets/rural/baked")
	for definition in [{},Rural.VILLAGES[0],Rural.VILLAGES[1]]:
		var site:=Settlement.new();site.bake_meshes=true
		site.configure(Rural.height)
		if not definition.is_empty(): site.configure_site(definition)
		root.add_child(site)
		for index in site._art_serial:
			var path:="res://assets/rural/baked/%s_%02d.res"%[site.site_id,index]
			if not FileAccess.file_exists(path):push_error("Missing baked mesh "+path);quit(1);return
			records.append({"file":path.trim_prefix("res://"),"sha256":FileAccess.get_sha256(path),"bytes":FileAccess.get_file_as_bytes(path).size()})
		site.queue_free()
		for i in 3: await process_frame
	var manifest:={"engine":Engine.get_version_info().string,"license":"CC0-1.0 geometry; source code retains repository license", "source":"game/settlement.gd and game/model.gd, original OROM mesh generation; existing licensed PBR textures reused", "generators":{}}
	for source in ["game/settlement.gd","game/model.gd","game/rural_layout.gd"]:manifest.generators[source]=FileAccess.get_sha256("res://"+source)
	manifest.files=records
	var file:=FileAccess.open("res://assets/rural/baked/manifest.json",FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest,"\t"));file.close()
	print("OROM_SETTLEMENT_BAKE_OK "+str(records.size()))
	quit()
