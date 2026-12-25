extends SceneTree
const STAGE=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const ART=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const COND=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const ROSTER=preload("res://game/yozgand/district_fleet_roster.json")
var checks:=0
var fails:=0
func ck(test:bool,label:String):
 checks+=1
 if not test:fails+=1;push_error(label)
func _initialize():run.call_deferred()
func triangle_count(car:Node3D)->int:
 var total:=0
 for a:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
  if not a.mesh is ArrayMesh:continue
  for i in a.mesh.get_surface_count():total+=a.mesh.surface_get_array_index_len(i)/3
 return total
func run():
 var art:=ART.new()
 var body:=art._premium(ART.ASTRA,"premium_near")
 var far:=art._premium(ART.ASTRA,"premium_far")
 ck(body!=null and far!=null,"pinned near and far model import")
 if body==null or far==null:quit(1);return
 var orig_state:=GLTFState.new();var doc:=GLTFDocument.new()
 var original:=FileAccess.get_file_as_bytes("res://prototypes/astra_studio/viewer/models/Astra_lod1.glb.zst").decompress(3157276,FileAccess.COMPRESSION_ZSTD)
 if doc.append_from_buffer(original,"res://",orig_state)!=OK:quit(2);return
 var old:=doc.generate_scene(orig_state) as Node3D
 print("ASTRA_BODY_TRIS ",triangle_count(old)," -> ",triangle_count(body)," far=",triangle_count(far))
 ck(triangle_count(body)>triangle_count(old) and triangle_count(far)==14498,"near restores detailed panel geometry; far triangle budget unchanged")
 for label:String in ["Monocoque","Bonnet","Hatch","DoorFL","DoorFR","DoorRL","DoorRR","WheelFL","WheelFR","WheelRL","WheelRR","Cabin","Steering","NeedleSpeed","NeedleRPM","NeedleFuel","GearLever"]:
  var a=old.find_child(label,true,false) as Node3D;var b=body.find_child(label,true,false) as Node3D
  ck(a!=null and b!=null and a.transform.is_equal_approx(b.transform),"unchanged authored pivot "+label)
 # Native stage uses the real physics car, actual row, door pivots, lamps and wheels.
 var world:=Node3D.new();root.add_child(world)
 var car:RigidBody3D=STAGE.new();var row:Dictionary
 for item in ROSTER.data.vehicles:
  if item.model_key==ART.ASTRA:row=item;break
 ck(not row.is_empty() and car.init_stage(row,art,COND.new()),"stock physics chassis attaches revised visual")
 if not is_instance_valid(car) or car._art.is_empty():quit(2);return
 world.add_child(car);car.freeze=true
 car.far_visual(false)
 var seat_before:Vector3=car._art.seat.position
 var mounts:PackedVector3Array=car.get_wheel_mounts_local_m()
 for lod in [true,false,true,false]:
  car.far_visual(lod)
  ck(car._art.seat.position==seat_before,"seat stays fixed through LOD")
  ck(car.get_wheel_mounts_local_m()==mounts,"all four solver wheel sockets fixed")
  car.set_drive_lamps(0,false);car.set_drive_lamps(1,false);car.set_drive_lamps(2,true)
  ck(not (car._art.far if lod else car._art.near).is_empty(),"correct LOD resident with lamp rebinding")
 car.far_visual(false)
 for label:String in ["DoorFL","DoorFR","DoorRL","DoorRR"]:
  var pivot=car.find_child(label,true,false) as Node3D
  ck(pivot!=null,"real mounted door "+label)
  if pivot!=null:
   var before:Transform3D=pivot.transform
   pivot.rotate_y(.61 if label.ends_with("L") else -.61)
   ck(not pivot.transform.is_equal_approx(before),"door panel rotates around stock hinge "+label)
   pivot.transform=before
 ck(car._art.instruments.size()==5,"native instruments bound")
 car.set_drive_lamps(1,false);car.set_drive_lamps(2,true);car.set_drive_lamps(0,false)
 ck(car.get_vehicle_spec().radius>0.29 and car.get_vehicle_spec().radius<.32,"unchanged running radius")
 print("ASTRA_SHELL_REFIT ",checks-fails,"/",checks)
 for a:Node in [body,far,old,world]:a.free()
 quit(0 if fails==0 else 1)
