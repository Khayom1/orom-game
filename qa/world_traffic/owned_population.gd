extends "res://qa/yozgand_world_physics_stress.gd"
## Black-box Solo acceptance. Source-of-truth identities are the shipped census
## and physical family/facade home records, NOT the generated owner catalogue.
## Run with --zone=yozgand|dehbaland|panj to also witness a native road encounter.
const OP_OWN=preload("res://game/people/private_car_owners.gd")
const OP_CIV=preload("res://game/people/roster.json")
const OP_HOMES=preload("res://game/people/facade_homes.json")
const OP_FAMILY=preload("res://world/yozgand/family_sites.json")
const OP_DH=preload("res://world/dehbaland/house_sites.json")
const OP_TAXI=preload("res://game/yozgand/school_taxi_register.gd")
var who:Dictionary={}
var by_zone:Dictionary={"yozgand":[],"dehbaland":[],"panj":[]}
var registered:Dictionary={}
var results:Dictionary={}

func catalogue(d:Node)->void:
	var known:Dictionary={};var addresses:Dictionary={};var valid:=true
	for h:Dictionary in OP_FAMILY.data.placements:known["yozgand-"+str(int(h.address))]=true
	for h:Dictionary in OP_DH.data.sites:known["dehbaland-"+str(int(h.address))]=true
	for p:Dictionary in OP_CIV.data:
		var z:String="dehbaland" if p.village=="debland" else p.village
		var addr:String=z+"-"+str(int(p.address))
		registered[p.id]=true
		if OP_OWN.owns_car(p.id):
			valid=valid and known.has(addr) and not addresses.has(addr) and int(p.age)>=18
			addresses[addr]=true;who[p.id]=addr;by_zone[z].append(p.id)
	for h:Dictionary in OP_HOMES.data:
		var id:String=h.resident_id
		valid=valid and not registered.has(id);registered[id]=true
		if not OP_OWN.owns_car(id):continue
		var p:Dictionary=d.home_life.person(h)
		valid=valid and not addresses.has(h.id) and p.id==id and p.home_id==h.id and int(p.age)>=18
		valid=valid and d.home_life.by_resident.get(id,{}).get("id","")==h.id and h.zone in by_zone
		addresses[h.id]=true;who[id]=h.id;by_zone[h.zone].append(id)
	check(valid and registered.size()==459,"owners resolve to existing adult citizens and mapped distinct homes (459 home occupants)")
	check(who.size()==100 and addresses.size()==100,"exactly 100 private owners at 100 different homes")
	check(not OP_OWN.owns_car("panj_public_desk") and not OP_OWN.owns_car("not-a-resident"),"separate desk role and invalid ID are not owners")
	check(who.has("navruz") and who.has("p040_n02"),"both existing owners retained")
	for z:String in by_zone:check(not by_zone[z].is_empty(),"existing homeowner group in "+z)
	var stable:=true
	for id:String in registered:
		if OP_OWN.owns_car(id)!=who.has(id):stable=false
	check(stable,"owner assignment stable when queried again in same session")
	var ordered:=who.keys();ordered.sort();var pairs:=PackedStringArray()
	for id:String in ordered:pairs.append(id+":"+str(who[id]))
	var counts:Dictionary={}
	for z:String in by_zone:counts[z]=by_zone[z].size()
	print("OWNER_HOME_CENSUS ",JSON.stringify({"owners":who.size(),"nonowners":registered.size()-who.size(),"households":addresses.size(),"zones":counts,"identity_fingerprint":"|".join(pairs).sha256_text()}))

func inspect_routes(mgr:Node,civil:Node)->Dictionary:
	var legs:Dictionary={};var valid:=true
	for key in mgr.registry:
		var entry:Dictionary=mgr.registry[key]
		if not entry.has("owner"):continue
		var id:String=entry.owner
		if not legs.has(id):legs[id]=[]
		legs[id].append(key)
		var t:RefCounted=entry.track
		if not who.has(id) or t.limit_m<24.0 or t.seconds<=0.0 or not t.flat(0.0).is_finite() or not t.flat(t.limit_m).is_finite():valid=false
		if mgr._virtual(key,float(entry.departure)+1.0)<0.0:valid=false
	var route_owners:=0
	for id:String in who:
		var out_count:=0;var ret_count:=0
		for key in legs.get(id,[]):
			var e:Dictionary=mgr.registry[key]
			if e.returning:ret_count+=1
			else:out_count+=1
		if out_count==1 and ret_count==1:route_owners+=1
	check(valid and legs.size()==100 and route_owners==100,"100 distinct owners each have an outbound and a return trip on production roads")
	var taxi_safe:=true
	for id:String in who:
		if civil._eligible(id) or id in OP_TAXI.DRIVERS:taxi_safe=false
	for day:int in range(14):
		for passengers:Array in OP_TAXI.manifest(civil.d.rows,day):
			for id in passengers:
				if who.has(id):taxi_safe=false
	var can_board:=0
	for id:String in registered:
		if civil._eligible(id):can_board+=1
	check(taxi_safe and can_board>0,"no private owner offered a taxi seat, nonowners still eligible")
	check(civil.units.size()==10 and OP_TAXI.SEATS.size()==4,"ten shared taxis, four passenger seats remain")
	check(mgr.visit.fleet.original_roster_intact(),"four original playable identities remain; optional Panj BMW distinct")
	check(mgr.live.size()<=3 and mgr.parent_road.live.size()<=2 and mgr.parent_road.peak_detail<=1,"local/corridor traffic and premium rig remain capped")
	return legs

func move_to_observer(p:Vector3,away:Vector3)->void:
	place(Vector3(p.x,world.visit_floor_at(p.x,p.z)+.10,p.z))
	actor.yaw=atan2(-away.x,-away.z);actor.pivot.rotation.y=actor.yaw

func witness(zone:String,legs:Dictionary,mgr:Node,civil:Node)->bool:
	var candidates:Array=by_zone[zone].duplicate()
	candidates.sort()
	for id:String in candidates:
		if not id.begins_with("household_"):continue
		for key in legs.get(id,[]):
			var leg:Dictionary=mgr.registry[key];var tr:RefCounted=leg.track
			if leg.returning or tr.limit_m<45.0:continue
			for f:float in [.36,.64]:
				var offset:float=clampf(tr.limit_m*f,16.0,tr.limit_m-20.0)
				var p:Vector3=tr.point(offset)
				var other:Vector3=tr.point(clampf(offset+45.0,0.0,tr.limit_m))
				var direction:=other-p;direction.y=0.
				if direction.length()<.2:continue
				var eye:=p+direction.normalized()*43.+Vector3(1,0,1)
				mgr.clock.elapsed=180.-mgr.clock.START
				move_to_observer(Vector3(1600,0,3300),Vector3.RIGHT);await ticks(42)
				move_to_observer(eye,eye-p);await ticks(16)
				mgr.clock.elapsed=float(leg.departure)+offset/tr.cruise-mgr.clock.START
				for i in 60:
					await physics_frame
					if mgr.live.has(key):break
				if not mgr.live.has(key):continue
				var car:RefCounted=mgr.live[key]
				var body_id:int=car.body.get_instance_id()
				var old:float=car.s
				await ticks(70)
				if not mgr.live.has(key) or not is_instance_valid(car.body):continue
				var metres:float=car.s-old
				if metres<.50:continue
				# The same authoritative body, same ID, original place, assigned
				# model, and no duplicate native walker or coexisting return car.
				var owners_here:=0
				for veh:RefCounted in mgr.live.values():
					if veh.body.get_meta("private_owner","")==id:owners_here+=1
				var clean:bool=not civil.d.walkers.has(id) and not civil.d.home_life.live.has(id) and not civil.assigned.has(id)
				var valid:bool=car.body.get_instance_id()==body_id and car.body.get_meta("private_owner","")==id and car.spec.driver_id==id
				valid=valid and owners_here==1 and clean and not civil._eligible(id)
				check(valid,"same owner drives without a duplicate taxi rider or walker in "+zone)
				check(mgr.live.size()<=3 and mgr.parent_road.live.size()<=2 and mgr.parent_road.peak_detail<=1,"traffic budgets maintained during "+zone+" drive")
				print("PHYSICAL_OWNER ",JSON.stringify({"zone":zone,"id":id,"house":who[id],"model":car.spec.model,"metres":metres,"owner_bodies":owners_here,"local_live":mgr.live.size()}))
				return valid
	return false

func run()->void:
	if not check(await mount_solo(),"actual title to Solo main entry"):quit(1);return
	var mgr:Node=world.find_child("LocalRoadTraffic",true,false)
	var civil:Node=world.find_child("SchoolMarketTaxis",true,false)
	for i in 2200:
		if is_instance_valid(mgr) and mgr.routes_ready() and is_instance_valid(civil) and is_instance_valid(civil.d) and civil.d.home_life.ready and civil.units.size()==10:break
		await physics_frame
	if not check(is_instance_valid(mgr) and mgr.routes_ready() and is_instance_valid(civil) and is_instance_valid(civil.d) and civil.d.home_life.ready,"real home and transport systems ready"):quit(1);return
	catalogue(civil.d)
	var legs:=inspect_routes(mgr,civil)
	for arg:String in OS.get_cmdline_user_args():
		if arg.begins_with("--zone=") and failures==0:
			var z:=arg.trim_prefix("--zone=")
			if check(z in by_zone,"known requested test zone"):check(await witness(z,legs,mgr,civil),"scheduled native owner advances while watched in "+z)
	game.return_to_menu();await ticks(8)
	print("OWNER_ACCEPTANCE ",checks-failures,"/",checks);quit(int(failures>0))
