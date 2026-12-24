extends Node3D
## Contiguous ground around the mapped Panj endpoint; no duplicate terrain or
## road collider. Actual OSM centerlines; gameplay widths/art and roof types are
## illustrative. Source area is bounded well inside the existing DSM, not all Panj.
const DATA:JSON=preload("res://game/yozgand/panj-quarter.json")
const MANIFEST:JSON=preload("res://assets/panj_quarter/cells.json")
const PAGES:Script=preload("res://game/yozgand/district_shell_pages.gd")
const DIR:="res://assets/panj_quarter/"
const BASE_PATH:=DIR+"base.scn"
const WAKE_M:=900.
const RELEASE_M:=1100.
var cells:Node3D
var access:Node3D
var corridor:Node3D
var town:Node3D
var center:Vector2
var radius:float
var last:=Vector3.INF
var pending:=false
var serial_reads:=false
var failed:=false
var shell:Material
var street:Material
var loads:=0
var unloads:=0

func setup(shell_material:Material,street_material:Material,district:Node3D,road:Node3D)->void:
 serial_reads=DisplayServer.get_name()=="headless"
 town=district;corridor=road
 # A dedicated instance retains the existing shared shader/textures and cost
 # outside Panj. Only this quarter receives the architectural PBR treatment.
 shell=shell_material
 if shell_material is ShaderMaterial:
  var panj_skin:=shell_material.duplicate(false) as ShaderMaterial
  panj_skin.set_shader_parameter("panj_architecture_pbr",true)
  panj_skin.set_shader_parameter("panj_surface_finish",true)
  shell=panj_skin
 street=street_material
 var a:Array=DATA.data.center;center=Vector2(a[0],a[1]);radius=float(DATA.data.radius_m)
 set_process(false)
func contains(at:Vector3)->bool:
 return at.is_finite() and center.distance_squared_to(Vector2(at.x,at.z))<=radius*radius
func update_focus(at:Vector3)->void:
 if not at.is_finite():return
 last=at
 var d:=center.distance_squared_to(Vector2(at.x,at.z))
 if is_instance_valid(cells):
  if d>RELEASE_M*RELEASE_M:
   cells.retire();cells=null;access=null;unloads+=1
  else:cells.update_focus(at)
 elif not pending and not failed and d<WAKE_M*WAKE_M:
  if serial_reads or ResourceLoader.load_threaded_request(BASE_PATH,"PackedScene",false,ResourceLoader.CACHE_MODE_REUSE)==OK:
   pending=true;set_process(true)
  else:
   failed=true;push_warning("Panj quarter runtime envelope not included")
func _exit_tree()->void:
 if pending and not serial_reads and ResourceLoader.load_threaded_get_status(BASE_PATH)!=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
  ResourceLoader.load_threaded_get(BASE_PATH)
 pending=false
func _process(_delta:float)->void:
 if not pending:set_process(false);return
 var packed:PackedScene
 if serial_reads:
  if center.distance_squared_to(Vector2(last.x,last.z))>RELEASE_M*RELEASE_M:
   pending=false;set_process(false);return
  packed=ResourceLoader.load(BASE_PATH,"PackedScene",ResourceLoader.CACHE_MODE_REUSE) as PackedScene
 else:
  var status:=ResourceLoader.load_threaded_get_status(BASE_PATH)
  if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
  if status==ResourceLoader.THREAD_LOAD_LOADED:packed=ResourceLoader.load_threaded_get(BASE_PATH) as PackedScene
 pending=false;set_process(false)
 if packed==null:
  failed=true;push_warning("Panj quarter envelope failed to load");return
 if packed==null or center.distance_squared_to(Vector2(last.x,last.z))>RELEASE_M*RELEASE_M:return
 cells=PAGES.new();cells.name="SourceBoundTownShells";add_child(cells)
 cells.configure(packed,MANIFEST.data.cells,DIR,shell,street);cells.update_focus(last);loads+=1
 if is_instance_valid(town) and is_instance_valid(corridor):
  access=preload("res://game/yozgand/panj_access_decks.gd").new();access.name="AuthoredStreetTransitions"
  cells.add_child(access);access.setup(town,corridor,street,DATA.data.game_access)
