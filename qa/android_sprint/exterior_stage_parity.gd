extends "res://qa/yozgand_world_physics_stress.gd"
## Test only. Stock title -> Solo and all original Android-profile gameplay assets;
## hash the actual committed mesh arrays, materials and native collision faces.
var survey_start:=0
var stage_start:=-1
var stage_end:=-1
var prior_frame:=-1
var frame_periods:Array[int]=[]
var build_frames:=0
var first_stage_edge_us:=-1
var final_stage_edge_us:=-1
var max_commits_per_frame:=0
var last_published:=0
var no_new_cell_ticks:=0
var ready_early:=false
var seen_world_id:=0
var quality:=2
func _measure()->void:
 if not is_instance_valid(game) or not is_instance_valid(game.session) or not is_instance_valid(game.session.world):return
 var w:Node=game.session.world
 if seen_world_id!=int(w.get_instance_id()):
  seen_world_id=int(w.get_instance_id())
  w.initial_build_stage.connect(_stage)
 var now:=Time.get_ticks_usec()
 if w.build_stage=="exteriors":
  if stage_start<0:stage_start=now
  if prior_frame>=0:frame_periods.append(now-prior_frame)
  elif stage_start>=0:first_stage_edge_us=now-stage_start
  var shell:=w.get_node_or_null("ExteriorOnlyBuildings")
  var published:=shell.get_child_count() if shell else 0
  max_commits_per_frame=maxi(max_commits_per_frame,published-last_published)
  if published==last_published:no_new_cell_ticks+=1
  last_published=published
  prior_frame=now;build_frames+=1
  if not game._loading or game.session.active() or game.lan._mounted:ready_early=true
func _stage(label:String)->void:
 if label=="exteriors":stage_start=Time.get_ticks_usec();prior_frame=-1
 elif stage_start>=0 and stage_end<0:
  stage_end=Time.get_ticks_usec()
  final_stage_edge_us=(stage_end-prior_frame) if prior_frame>=0 else -1
func _sum()->HashingContext:
 var x:=HashingContext.new();x.start(HashingContext.HASH_SHA256);return x
func _add(h:HashingContext,v:Variant)->void:h.update(var_to_bytes(v))
func _pct(fracs:Array[int],q:float)->float:
 if fracs.is_empty():return -1
 return float(fracs[roundi(q*(fracs.size()-1))])/1000.
func _appearance()->void:
 var zone:Node=world.get_node("ExteriorOnlyBuildings")
 var visual:=_sum();var physical:=_sum();var schemas:=_sum();var shader_hashes:={}
 var meshes:=0;var surfaces:=0;var raw_verts:=0;var tris:=0;var solid:=0;var faces:=0
 var names:Array=[];var has_arrays:=true
 for cell:Node3D in zone.get_children():
  names.append(String(cell.name))
  var address:=[String(cell.name),cell.transform]
  _add(visual,address);_add(physical,address);_add(schemas,address)
  for item:Node3D in cell.get_children():
   if item is MeshInstance3D:
    var render:=item as MeshInstance3D
    var mesh:Mesh=render.mesh
    meshes+=1
    _add(schemas,[String(render.name),render.transform,render.visibility_range_begin,render.visibility_range_end,render.visibility_range_end_margin,render.cast_shadow,mesh.get_surface_count()])
    for si in mesh.get_surface_count():
     var ar:Array=mesh.surface_get_arrays(si)
     if ar.size()!=Mesh.ARRAY_MAX or ar[Mesh.ARRAY_VERTEX]==null or ar[Mesh.ARRAY_VERTEX].size()==0:
      has_arrays=false;continue
     var mat:ShaderMaterial=mesh.surface_get_material(si) as ShaderMaterial
     if not mat or not mat.shader:has_arrays=false;continue
     var shader_path:=mat.shader.resource_path
     if not shader_hashes.has(shader_path):shader_hashes[shader_path]=mat.shader.code.sha256_text()
     _add(schemas,[shader_path,shader_hashes[shader_path],str(mat.get_shader_parameter("surface_relief").resource_path),str(mat.get_shader_parameter("plaster_study").resource_path)])
     _add(visual,[String(render.name),si,ar]);surfaces+=1
     raw_verts+=ar[Mesh.ARRAY_VERTEX].size();tris+=ar[Mesh.ARRAY_INDEX].size()/3
   elif item is StaticBody3D:
    for child:Node in item.get_children():
     if not (child is CollisionShape3D and child.shape is ConcavePolygonShape3D):continue
     var verts:PackedVector3Array=child.shape.get_faces()
     _add(physical,[String(item.name),item.transform,item.collision_layer,item.collision_mask,String(child.name),child.transform,child.shape.backface_collision,verts])
     solid+=1;faces+=verts.size()/3
 check(has_arrays and meshes>100 and raw_verts>0 and surfaces==int(zone._stats.surfaces),"every live mesh surface and bound material readable")
 check(solid>100 and faces==int(zone._stats.collision_triangles) and faces>0,"all building collision faces accounted")
 check(names.size()==128 and int(zone._stats.buildings)==279,"all 279 exterior buildings and 128 complete cells present")
 check(world.stagger_initial_build and game.quality==quality and not ready_early,"real selected profile and full loading barrier preserved")
 check(game.session.fleet.cars.size()==4 and not game._loading and game.mount_stage=="ready","stock Solo culminates in actual ready, four native cars")
 var vp:SubViewport=game.session.viewport
 check(is_equal_approx(vp.scaling_3d_scale,1.) and vp.size.x>0 and vp.size.y>0,"native viewport scale and nonzero rendering dimensions retained")
 frame_periods.sort()
 var fidelity:={"viewport_px":[vp.size.x,vp.size.y],"viewport_3d_scale":vp.scaling_3d_scale,"viewport_msaa":int(vp.msaa_3d),"anisotropic_filter":int(vp.anisotropic_filtering_level),"cells":names.size(),"shells":int(zone._stats.buildings),"meshes":meshes,"surfaces":surfaces,"vertices":raw_verts,"triangles":tris,"physics_shapes":solid,"physics_triangles":faces,"render_sha256":visual.finish().hex_encode(),"physics_sha256":physical.finish().hex_encode(),"geometry_material_contract_sha256":schemas.finish().hex_encode(),"stats":zone._stats}
 print("SHELL_EQUALITY ",JSON.stringify(fidelity))
 print("SHELL_TIMING ",JSON.stringify({"quality":quality,"stage_ms":float(stage_end-stage_start)/1000.,"frames":build_frames,"head_edge_ms":first_stage_edge_us/1000.,"tail_edge_ms":final_stage_edge_us/1000.,"peak_complete_cells_per_tick":max_commits_per_frame,"ticks_with_no_new_complete_cell":no_new_cell_ticks,"p50_ms":_pct(frame_periods,.50),"p95_ms":_pct(frame_periods,.95),"max_ms":_pct(frame_periods,1.)}))
func run()->void:
 if FileAccess.file_exists("user://district-start.cfg"):printerr("Use an isolated empty user profile");quit(2);return
 for arg in OS.get_cmdline_user_args():
  if arg=="--ultra":quality=3
 var cfg:=ConfigFile.new();cfg.set_value("menu","quality",quality);cfg.set_value("menu","mobile_quality_version",2)
 if cfg.save("user://district-start.cfg")!=OK:quit(2);return
 process_frame.connect(_measure)
 var ok:=await mount_solo()
 if check(ok,"real stock title launched district by touch"):_appearance()
 if is_instance_valid(game):game.return_to_menu()
 await ticks(12);print("SHELL_GATE ",checks-failures,"/",checks);quit(1 if failures else 0)
