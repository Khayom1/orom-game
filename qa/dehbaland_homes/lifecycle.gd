extends "res://qa/yozgand_world_physics_stress.gd"
## One identical itinerary suits frozen Android packs both before and after enabling rural houses.
## Env variable OROM_EXPECT_HOUSES describes the fixture's expected build, never a gameplay switch.
const VISIT:=[Vector2(-205.78,488.72),Vector2(-280.015,489.478),Vector2(-298.013,343.11),Vector2(-391.668,464.247)]
func enter(at:Vector2)->void:
 place(Vector3(at.x,world.visit_floor_at(at.x,at.y)+.16,at.y))
func run()->void:
 var expect:=OS.get_environment("OROM_EXPECT_HOUSES")=="1";var probes:=0;var all_bodies:=0;var guarded:=0;var retired:=0
 for lap in 3:
  if not check(await mount_solo(),"fresh Solo "+str(lap+1)):quit(1);return
  var st:Node3D=world.get_node_or_null("DehbalandHouseholds")
  check(is_instance_valid(st)==expect and world.family_layer.houses.size()==20 and game.session.fleet.cars.size()==4,"matching candidate, original 20 home records and four cars")
  if expect:check(st.active.is_empty() and st.loads==0,"no distant staged art at start")
  for pos:Vector2 in VISIT:
   enter(pos);await ticks(55)
   if expect:
    for i in 650:
     if st.pending.is_empty() and st.requested.is_empty():break
     await physics_frame
    var near_count:=0;var remote_count:=0;var physics_match:=true;var lod_active:=true
    for id:int in st.active:
     var home:Node3D=st.active[id];var found:=false;var dd:=0.
     for row:Dictionary in st.SITES.data.sites:
      if int(row.address)==id:dd=Vector2(row.pad_center_xz[0],row.pad_center_xz[1]).distance_to(pos);found=true;break
     if not found:physics_match=false;continue
     var sleeping:bool=st.dormant.has(id)
     if dd>st.PHYS_OUT_M+2.:physics_match=physics_match and sleeping;remote_count+=1
     if dd<st.PHYS_IN_M-2.:physics_match=physics_match and not sleeping;near_count+=1
     for obj:CollisionObject3D in st.bodies.get(id,{}):
      all_bodies+=1
      physics_match=physics_match and (obj.process_mode==Node.PROCESS_MODE_DISABLED if sleeping else obj.process_mode==int(st.bodies[id][obj]))
     lod_active=lod_active and home.process_mode!=Node.PROCESS_MODE_DISABLED and home.get_node("NativeHome").process_mode!=Node.PROCESS_MODE_DISABLED
    guarded+=remote_count;probes+=1
    check(st.active.size()<=6 and not st.active.is_empty() and physics_match and lod_active and near_count>0,"real nearby collision, remote hulls sleep independent of art "+str(pos))
  enter(Vector2.ZERO);await ticks(160)
  if expect:
   check(st.active.is_empty() and st.pending.is_empty() and st.requested.is_empty() and st.bodies.is_empty() and st.dormant.is_empty() and st.get_child_count()==6 and st.distant.size()==6 and st.find_children("*","CollisionObject3D",true,false).is_empty() and st.loads==st.drops and st.peak<=6 and st.errors.is_empty(),"only six visual-only silhouettes; no detailed lot, collision or pending resources on departure")
   retired+=st.drops
  var sid:int=game.session.get_instance_id();var wid:int=world.get_instance_id();var hid:int=st.get_instance_id() if is_instance_valid(st) else 0
  game.return_to_menu();await ticks(90)
  check(not is_instance_id_valid(sid) and not is_instance_id_valid(wid) and (hid==0 or not is_instance_id_valid(hid)),"old session and world genuinely freed on stock menu return")
  world=null;actor=null
 if expect:check(guarded>0 and all_bodies>0 and retired>=18 and probes==12,"near, far and repeated removal genuinely exercised")
 print("DEHB_CYCLE_RESULT ",JSON.stringify({"expect":expect,"checks":checks,"failed":failures,"remote_samples":guarded,"individual_collision_checks":all_bodies,"retired":retired,"probes":probes}))
 quit(1 if failures else 0)
