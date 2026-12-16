extends SceneTree
## Create original art-only snapshots before distribution, not during play.
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const Templates=preload("res://game/fleet_art_templates.gd")
const CompactBody=preload("res://game/rural_compact_body.gd")
const MinibusArt=preload("res://game/minibus_art.gd")
const TruckArt=preload("res://game/light_truck_art.gd")
const SOURCES:=["game/model.gd","game/fleet_parking_catalog.gd","game/fleet_art_templates.gd",
	"game/minibus_art.gd","game/light_truck_art.gd","game/rural_compact.gd","game/rural_compact_body.gd",
	"tools/bake_fleet_parking_art.gd"]

func _initialize()->void:_run.call_deferred()

class Original:
	const Catalog=preload("res://game/fleet_parking_catalog.gd")
	const Templates=preload("res://game/fleet_art_templates.gd")
	const CompactBody=preload("res://game/rural_compact_body.gd")
	const MinibusArt=preload("res://game/minibus_art.gd")
	const TruckArt=preload("res://game/light_truck_art.gd")
	static func _set_owner(node:Node3D,container:Node3D)->bool:
		for child in node.get_children():
			if not (child.get_class() in ["Node3D","MeshInstance3D"]) or child.get_script()!=null:return false
			child.owner=container
			if not _set_owner(child as Node3D,container):return false
		return true

	static func capture(bay:Dictionary)->Node3D:
		var variant:String=bay.kind
		var script:=load(Catalog.TYPES[variant].model) as Script
		if script==null:return null
		var host:RigidBody3D=script.new()
		var source_color:Color=Catalog.STYLES[bay.paint]
		host.configure_owned({"id":bay.id,"owner":Catalog.OWNER,"home":"parking_"+bay.site,
			"kind":variant,"at":bay.at,"yaw":bay.yaw,"color":source_color},func(_x,_z):return 0.0)
		# The temporary factory host never enters SceneTree. Nothing runs _ready,
		# adds live physics/hinges/lights, polls audio, or reads a world checkpoint.
		match variant:
			"minibus": MinibusArt.new().build_original(host,host.paint_color)
			"light_truck": TruckArt.new().build_original(host,host.paint_color)
			"sedan","hatchback":
				var art:=Node3D.new()
				art.name="CompactArt"
				host.add_child(art)
				CompactBody.new().build_original(art,host._small,host.paint_color,host._axles,
					host._radius,host._pivots,host._front,host._rear,host._roof,host._span)
		var packet:=Node3D.new()
		packet.name="FleetArtTemplate"
		packet.set_meta("template_schema",Templates.TEMPLATE_VERSION)
		packet.set_meta("recipe",Templates.key(variant,bay.paint))
		packet.set_meta("vehicle_kind",variant)
		var paint_color:Color=host.paint_color
		packet.set_meta("source_palette",paint_color.to_html(false))
		for piece in host.get_children():
			host.remove_child(piece);packet.add_child(piece)
		host.free()
		if packet.get_child_count()==0 or not _set_owner(packet,packet):
			packet.free()
			return null
		return packet

func _stable_ids(packet:Node3D,packed:PackedScene)->bool:
	# Godot assigns random Resource and packed editor-node IDs by default.
	# This data template has no connections or ID paths: preserve topology
	# and give its local resources deterministic serialization names.
	var seen:Dictionary={}
	for node in packet.find_children("*","MeshInstance3D",true,false):
		var mesh:Mesh=node.mesh
		if mesh==null:return false
		if seen.has(mesh):continue
		mesh.resource_scene_unique_id="fleet_mesh_%03d"%seen.size()
		seen[mesh]=true
		for surface in mesh.get_surface_count():
			var mat:=mesh.surface_get_material(surface)
			if mat==null or seen.has(mat):continue
			mat.resource_scene_unique_id="fleet_mat_%03d"%seen.size()
			seen[mat]=true
	packed.resource_scene_unique_id="fleet_art_template"
	var data:Dictionary=packed.get("_bundled")
	if data.get("conn_count",-1)!=0 or not data.get("id_paths",[]).is_empty():return false
	var ids:Variant=data.get("node_ids")
	if not (ids is PackedInt32Array or ids is PackedInt64Array) or ids.size()!=data.get("node_count"):return false
	for k in ids.size():ids[k]=k+1
	data["node_ids"]=ids
	packed.set("_bundled",data)
	return true

func _run()->void:
	var out:=Templates.DIRECTORY
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=").trim_suffix("/")+"/"
	if not out.begins_with("res://") or not out in [Templates.DIRECTORY,"res://build/fleet_art_rebake/"]:
		push_error("Use the authorized generated fleet-art or build/fleet_art_rebake directory")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(out)!=OK:
		quit(2)
		return
	var chosen:Dictionary={}
	for bay in Catalog.BAYS:
		var recipe:=Templates.key(bay.kind,bay.paint)
		if not recipe.is_empty():chosen[recipe]=bay
	var records:Array[Dictionary]=[]
	var names:=chosen.keys()
	names.sort()
	for recipe:String in names:
		var packet:=Original.capture(chosen[recipe])
		if packet==null:
			push_error("Cannot build "+recipe);quit(1);return
		var packed:=PackedScene.new()
		var path:=out+recipe+".scn"
		if packed.pack(packet)!=OK or not _stable_ids(packet,packed) or ResourceSaver.save(packed,path,ResourceSaver.FLAG_COMPRESS)!=OK:
			packet.free();push_error("Cannot save "+recipe);quit(1);return
		var record:={"recipe":recipe,"bytes":FileAccess.get_file_as_bytes(path).size(),
			"sha256":FileAccess.get_sha256(path),"source_palette":packet.get_meta("source_palette")}
		packet.free()
		records.append(record)
		print("wrote ",recipe," bytes=",record.bytes)
	var manifest:={"schema":Templates.TEMPLATE_VERSION,"engine":Engine.get_version_info().string,
		"purpose":"Original OROM factory palette geometry only, no electronics or game state",
		"source_hashes":{},"recipes":records}
	for source in SOURCES:manifest.source_hashes[source]=FileAccess.get_sha256("res://"+source)
	var f:=FileAccess.open(out+"manifest.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(manifest,"  ",true)+"\n");f.close()
	print("OROM_FLEET_ART_BAKE_OK recipes=",records.size())
	quit(0)
