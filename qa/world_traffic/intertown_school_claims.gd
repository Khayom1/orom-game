extends "res://qa/world_traffic/intertown_taxi_service_regression.gd"
## Real stock Solo title, both production dispatchers and actual resident roster.
## Timeline advances the existing game clock at ordinary game-time tick sizes;
## only the observer is placed away from the service routes to test the same
## offscreen trip cursors, not synthetic actors or fabricated passengers.
var bus:Node
var collisions:Array=[]
var samples:=0
var reserved_checked:=0
func unique_claims(minute:float)->void:
 samples+=1
 for id:String in bus.riders:
  if svc.assigned.has(id) and collisions.size()<20:collisions.append([minute,id,"dual rider"])
 for id:String in bus.claimed:
  if svc.assigned.has(id) and collisions.size()<20:collisions.append([minute,id,"dual lease"])
  if id in svc.Book.DRIVERS and collisions.size()<20:collisions.append([minute,id,"duplicate driver"])
 for unit:Dictionary in svc.units:
  if unit.riders.size()>4 and collisions.size()<20:collisions.append([minute,unit.n,"sedan overcapacity"])
 if bus.boarded.size()>6 and collisions.size()<20:collisions.append([minute,"bus overcapacity"])
func advance_both(minute:float,dt:float)->void:
 svc.reg.clock.elapsed=minute-svc.reg.clock.START
 bus.tick(dt,minute,actor.global_position)
 svc._update(dt,minute,actor.global_position,true)
 unique_claims(minute)
func claimant_state(minute:float)->void:
 var ledger:Dictionary={}
 var all:Array=bus.PUPILS.duplicate();all.append(bus.DRIVER)
 for id:String in all:
  var d:Node3D=svc.d
  ledger[id]={"bus_available":bus._available(id),"bus_reserves":bus.claims_resident(id),"general_assigned":svc.assigned.has(id),"taxi_lease":d.taxi_claims.has(id),"room":is_instance_valid(d.room_for(id)),"passage":d.passage.trip.has(id),"local_trip":d.village_motion.trips.has(id),"local_seat":d.village_motion.seated.has(id),"home_live":d.home_life.live.has(id),"street_live":d.street.live.has(id),"general_eligible":svc._eligible(id)}
 print("DUAL_CLAIMS_AT ",minute," ",JSON.stringify({"bus_phase":bus.phase,"bus_day":bus.day,"people":ledger}))
func run()->void:
 if not check(await mount_solo(),"stock title and compiled combined runtime mounted"):quit(2);return
 svc=world.find_child("SchoolMarketTaxis",true,false)
 bus=world.find_child("SchoolMinibusService",true,false)
 if not check(is_instance_valid(svc) and is_instance_valid(bus),"both real dispatchers installed"):quit(2);return
 for i in 360:
  if svc.ranks_ready and bus.track!=null and is_instance_valid(bus.d):break
  await physics_frame
 if not check(svc.ranks_ready and svc.units.size()==10 and bus.track!=null and bus.d==svc.d,"ten general taxis and independent school Sprinter share actual residents"):quit(2);return
 svc.set_physics_process(false);bus.set_physics_process(false);svc.reg.set_physics_process(false)
 var local:Node=svc.reg.get_node_or_null("LocalRoadTraffic")
 if is_instance_valid(local):local.set_physics_process(false)
 place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z));await ticks(5)
 var original:float=float(svc.reg.clock.START)+svc.reg.clock.elapsed
 var day:=floori(original/1440.)
 # Complete any actual startup-recovered school shift and ordinary return
 # journeys before tomorrow. Preserve the production taxi identity tables.
 for t in range(ceili(original),day*1440+1439):
  advance_both(float(t),1.)
  if t%40==0:await physics_frame
 day+=1
 for i in 7:
  if bus.Calendar.school_open(day*1440+345):break
  day+=1
 var baseline:Dictionary=bus.snapshot()
 var general_start: int=svc.dispatches
 for step in 1040:
  var minute:=float(day*1440+185+step)
  advance_both(minute,1.)
  if int(minute)%1440 in [339,345,379,380,410,430,465,746,820]:claimant_state(minute)
  if minute>=day*1440+345 and minute<day*1440+380:
   for id:String in bus.PUPILS:
    if bus.claims_resident(id):
     reserved_checked+=1
     if svc._eligible(id) or svc.assigned.has(id):
      if collisions.size()<20:collisions.append([minute,id,"reserved pupil entered ordinary taxi queue"])
  if step%25==0:await physics_frame
 var final:Dictionary=bus.snapshot()
 var report:Dictionary={"clock_day":day,"samples":samples,"reservation_samples":reserved_checked,"duplicate_claims":collisions,"school_arrivals":int(final.school_arrivals)-int(baseline.school_arrivals),"school_homecomings":int(final.returned)-int(baseline.returned),"school_boardings":int(final.actual_boardings)-int(baseline.actual_boardings),"before_bell":int(final.before_bell)-int(baseline.before_bell),"general_dispatches":svc.dispatches-general_start,"final_bus":final,"taxi_snapshot":svc.snapshot()}
 print("COMBINED_TRANSIT_RECEIPT ",JSON.stringify(report))
 check(collisions.is_empty() and reserved_checked>0,"real minibus reservation and ordinary taxi demands never duplicate a pupil, driver or seat")
 check(report.school_arrivals==6 and report.school_homecomings==6 and report.school_boardings==12 and report.before_bell==6,"actual six-person school cohort completes morning and return journeys")
 check(report.general_dispatches>=8 and svc.units.size()==10,"ten independent general taxis continue dispatch while school bus serves pupils")
 check(bus.phase=="idle" and bus.claimed.is_empty() and bus.boarded.is_empty(),"school shift ends with all leases and rear seats released")
 var output:=OS.get_environment("TAXI_RESULT")
 if not output.is_empty():
  var f:=FileAccess.open(output,FileAccess.WRITE);f.store_string(JSON.stringify(report));f.close()
 game.return_to_menu();await ticks(8)
 print("COMBINED_TRANSIT_FINAL ",checks-failures,"/",checks);quit(int(failures>0))
