extends "res://qa/yozgand_world_physics_stress.gd"
func run()->void:
 if not check(await mount_solo(),"title / Solo"):quit(1);return
 var svc=world.find_child("SchoolMarketTaxis",true,false)
 for n in 400:
  if svc.units.size()==10:break
  await physics_frame
 if not check(svc.units.size()==10,"ten stable vehicles in production service"):quit(1);return
 var snap:Dictionary=svc.snapshot();print("OPEN ",snap)
 check(snap.stand==2 and snap.panj_stand==2 and snap.outbound==3 and snap.inbound==3,"two per rank, three heading each way")
 check(snap.drivers.size()==10 and snap.occupied_transit==6 and snap.seated.size()==6,"ten named drivers and six actual different passengers already aboard")
 var real:=true
 for id in snap.seated:real=real and svc.d.rows.has(id) and not svc.Book.Ownership.owns_car(id)
 check(real,"only existing non-owners are riding")
 var speeds=[];for u in svc.units:speeds.append(u.s)
 var far:=Vector3(900.,0.,-800.);world.set_visit_focus(far);place(Vector3(far.x,world.visit_floor_at(far.x,far.z)+.08,far.z))
 var a:=false;var b:=false;var complete:=false;var safe:=true;var progressed:=true;var boards4:=false;var balanced:=0;var longest:=0;var dwell:=0
 var drift:=0;var mid_balanced:=false;var final_balanced:=false
 var distances:={};var moved_counts:={};var last_positions:={};var waiting_times:={};var timed_samples:=0
 var maxlive:=0;var directions:Dictionary={}
 for n in 1600:
  svc._update(.5,480.+n*.5,far,n%2==0)
  var s:Dictionary=svc.snapshot();maxlive=maxi(maxlive,s.live)
  var looks_balanced:bool=s.stand==2 and s.panj_stand==2 and s.outbound==3 and s.inbound==3 and s.occupied_transit==6
  if looks_balanced:balanced+=1;dwell+=1
  else:dwell=0
  longest=maxi(longest,dwell);drift=maxi(drift,absi(int(s.outbound)-int(s.inbound)))
  if looks_balanced and n>500 and n<1100:mid_balanced=true
  if looks_balanced and n>1350:final_balanced=true
  var riders:=0;var moving_now:=0
  for u in svc.units:
   if n==2 and u.n>=4:progressed=progressed and u.s>speeds[u.n]
   if n%8==0:
    if last_positions.has(u.n) and absf(last_positions[u.n]-u.s)>.05 and u.phase in ["outbound","inbound"]:moving_now+=1
    last_positions[u.n]=u.s
   if u.riders.size()>4:safe=false
   for r in u.riders:
    if not svc.d.rows.has(r.id) or svc.Book.Ownership.owns_car(r.id):safe=false
   riders+=u.riders.size()
   if u.n>=4 and u.cycles>0:
    if u.n>=7:b=true
    else:a=true
   if u.riders.size()==4:boards4=true
  if n%8==0 and n>0:
   moved_counts[moving_now]=int(moved_counts.get(moving_now,0))+1;timed_samples+=1
  if riders!=s.seated.size():safe=false
  if not complete and a and b and svc.homecomings>=2 and svc.rank_swaps>=6:complete=true
 check(progressed and a and b,"all six advance and real trips arrive in both directions on the continuous road")
 check(safe and boards4,"up to four non-duplicated passengers, never five; full vehicle exercised")
 check(mid_balanced and final_balanced and drift<=2 and balanced>950,"maintains 3/3 direction balance through entire day, aside from short live docking transitions")
 check(complete and svc.arrivals>4 and svc.boardings>=8,"rank exchange with real new boarding and return-home handoffs")
 var rolling:=0
 for k in moved_counts:
  if k>=4:rolling+=int(moved_counts[k])
 check(rolling==timed_samples and int(moved_counts.get(6,0))>=timed_samples/2,"distance samples detect real rolling taxis throughout the day, not phantom phases at a kerb")
 print("ACTUAL_MOVING_EVERY_FOUR_MINUTES ",moved_counts," samples=",timed_samples)
 for u in svc.units:print("FINAL_POSITION ",u.n," ",u.phase," ",u.s," meters_to_terminal=",((u.track.market if u.phase=="outbound" else u.track.limit_m)-u.s) if u.phase in ["outbound","inbound"] else 0)
 print("TEN_SIM swaps=",svc.rank_swaps," arrivals=",svc.arrivals," boarded=",svc.boardings," gone_home=",svc.homecomings," balanced_frames=",balanced," longest=",longest," final=",svc.snapshot())
 var hull:=BoxShape3D.new();hull.size=Vector3(1.73,1.29,4.14)
 for side in 2:
  var point:Vector3=svc.tracks[0].home_origin if side==0 else svc.tracks[0].town_origin
  world.set_visit_focus(point);var eye:=point+Vector3(5.,0.,8.);place(Vector3(eye.x,world.visit_floor_at(eye.x,eye.z)+.08,eye.z));await ticks(48)
  var pa:Vector3=svc.tracks[0].home_origin if side==0 else svc.tracks[0].town_origin
  var pb:Vector3=svc.tracks[1].home_origin if side==0 else svc.tracks[1].town_origin
  check(pa.distance_to(pb)>7.5,"ordinary taxi length fits physical rank separation at end "+str(side))
  for tr in svc.tracks:
   var h=PhysicsShapeQueryParameters3D.new();h.shape=hull;h.collision_mask=1;h.margin=.055
   var bad:=false;var base:float=0. if side==0 else tr.market
   for k in range(0 if side==0 else -18,38 if side==0 else 18):
    var pose:Transform3D=tr.pose(base+k);h.transform=Transform3D(pose.basis,pose*Vector3(0,.83,0))
    if not world.get_world_3d().direct_space_state.intersect_shape(h,1).is_empty():bad=true
   check(not bad,"static hull clearance through actual rank and exit")
 game.return_to_menu();await ticks(9);quit(int(failures>0))
