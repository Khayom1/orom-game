extends SceneTree
const St=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Work=preload("res://game/yozgand/panj_service_skin.gd")
func _initialize():
 var st=St.new()
 for model:String in ["opel_astra_g","toyota_corolla_s_2012","vaz_2107","lada_niva","mercedes_sprinter","mercedes_c_class_w202","daewoo_nexia","clinic_transport","market_supply"]:
  var car:Node3D
  if model in [St.ASTRA,St.COROLLA]:car=st._source(model,"premium_near")
  elif Work.WORK_SCENES.has(StringName(model)):car=load(Work.WORK_SCENES[StringName(model)][1]).instantiate()
  else:car=load("res://assets/traffic_fleet/"+model+"_near.scn").instantiate()
  var file=FileAccess.open(OS.get_environment("OROM_BAKE_DIR")+"/"+model+".tri",FileAccess.WRITE)
  var full=FileAccess.open(OS.get_environment("OROM_BAKE_DIR")+"/"+model+".full",FileAccess.WRITE)
  var wheels:Array=[]
  for mesh:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
   var t:Transform3D=Transform3D.IDENTITY;var n:Node=mesh;var wheel:Node3D=null
   while n!=car:
    if n is Node3D:
     t=n.transform*t
     if str(n.name) in ["WheelFL","WheelFR","WheelRL","WheelRR"]:wheel=n
    n=n.get_parent()
   if model==St.ASTRA:t.origin.z-=.037
   var faces=t*mesh.mesh.get_faces()
   full.store_buffer(faces.to_byte_array())
   if is_instance_valid(wheel):
    var bb:AABB=t*mesh.get_aabb();var index=["WheelFL","WheelFR","WheelRL","WheelRR"].find(str(wheel.name))
    while wheels.size()<=index:wheels.append(null)
    if wheels[index]==null:wheels[index]=bb
    else:wheels[index]=wheels[index].merge(bb)
   else:file.store_buffer(faces.to_byte_array())
  var ws:Array=[]
  for w:AABB in wheels:ws.append([w.position.x,w.position.y,w.position.z,w.size.x,w.size.y,w.size.z])
  FileAccess.open(OS.get_environment("OROM_BAKE_DIR")+"/"+model+".json",FileAccess.WRITE).store_string(JSON.stringify(ws))
  print("MESHBAKE ",model," ",file.get_position()," ",ws)
  car.free()
 quit()
