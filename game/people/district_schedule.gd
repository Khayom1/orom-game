extends RefCounted
## No invented resident outside the two named game villages. World-independent,
## day-periodic schedule shared by residents travelling into the district.
const PEOPLE:=preload("res://game/people/roster.json")
const PANJ_SCHOOL:="panj_town_existing"
const RECEPTION := {"id":"panj_public_desk","name":"Навбатдори қабулгоҳи милитсия","address":0,"village":"","age":36,"role":"public_reception","rank":0,"category":"adult","art":"F01M01","own_art":false,"school":"","shift":"","seat":-1}
# Stable assignments to authored facilities; one row = one actual adult, not
# a new NPC. Site/lane denotes a physical station, with successive shifts using
# the same station at DIFFERENT times. Roster "role" is biographical, not a
# license to create a worker at an arbitrary house, water tap or empty field.
# [site, duty family, start inclusive, finish exclusive, station]
const POSTS := {
	"gulnora":["panj_school","teacher",450,744,0],
	"p017_n02":["panj_school","teacher",744,1025,0],
	"p012_n01":["y_school","teacher",465,726,0],
	"p027_n01":["y_school","teacher",465,726,1],
	"shirin":["panj_hospital","doctor",420,810,0],
	"p029_n03":["panj_hospital","doctor",810,1140,0],
	"p015_n02":["panj_hospital","doctor",1140,420,0],
	"p039_n02":["panj_hospital","doctor",510,1000,1],
	"p010_n01":["y_clinic","doctor",445,775,0],
	"p026_n02":["y_clinic","doctor",775,1070,0],
	"p016_n02":["panj_pharmacy","pharmacist",490,790,0],
	"p037_n03":["panj_pharmacy","pharmacist",790,1090,0],
	"mehrona":["y_shop","shopkeeper",438,766,0],
	"p014_n02":["y_shop","shopkeeper",766,1095,0],
	"bog_mavluda":["panj_shop","shopkeeper",490,815,0],
	"p024_n02":["panj_shop","shopkeeper",815,1100,0],
	"bog_rustam":["panj_bazaar","vendor",490,857,0],
	"p019_n01":["panj_bazaar","vendor",515,920,1],
	"p025_n01":["panj_bazaar","vendor",857,1045,0],
	"cha_nigina":["panj_bazaar","vendor",920,1045,1],
	"panj_public_desk":["panj_reception","police",435,900,0],
	"p031_n02":["panj_reception","police",900,1370,0],
	"p014_n01":["panj_reception","police",1370,435,0],
	"p036_n02":["panj_reception","police",545,1020,1],
}
static func assigned(p:Dictionary, m:int)->Dictionary:
	var post:Array=POSTS.get(p.id,[])
	if post.is_empty():return {}
	var begin:int=post[2];var end:int=post[3]
	if not ((m>=begin and m<end) if begin<end else (m>=begin or m<end)):return {}
	var station:int=post[4];var task:String
	var restock:=posmod(m-begin+station*9,31)<8
	match String(post[1]):
		"teacher":
			var start:=480 if post[0]=="y_school" else (465 if begin<700 else 750)
			var end_of_class:=720 if post[0]=="y_school" else (730 if begin<700 else 1015)
			if m<start or m>=end_of_class:task="school_gate"
			else:task="teach" if posmod(m-start,50 if post[0]=="y_school" else 48)<(41 if post[0]=="y_school" else 39) else "school_break"
		"doctor":task="night_round" if begin>end else "health_service"
		"shopkeeper":task="stock_shelf" if restock else "shop_counter"
		"pharmacist":task="pharmacy_stock" if restock else "pharmacy_counter"
		"vendor":task="stock_stall" if restock else "sell_produce"
		"police":task="reception" if station==0 else "police_round"
	var r:=result(post[0],task,station)
	r["profession"]=post[1];return r
const KNOWN_ONLY := [&"study_elsewhere",&"sleep",&"indoors",&"journey"]
static func result(site:String, activity:String, lane:int)->Dictionary:
	return {"site":site,"activity":activity,"lane":lane}
# Game days start on Monday, as in the taxi service register. These are in-game
# minutes, not wall-clock minutes. Remote reconstruction never fabricates a cab.
const Drivers:=preload("res://game/yozgand/school_taxi_register.gd")
const Cars:=preload("res://game/people/private_car_owners.gd")
const VillageHouses:=preload("res://world/yozgand/family_sites.json")
const WestHouses:=preload("res://world/dehbaland/house_sites.json")
const CivicPlaces:=preload("res://game/yozgand/civic.json")
static var _points:Dictionary={}
static var _plans:Dictionary={}
static var _provisioners:Dictionary={}
static var _day_id:=-999999
static func school_open(stamp:int)->bool:
	return posmod(floori(float(stamp)/1440.),7)<5
static func home_site(p:Dictionary)->String:
	return "home_%d"%int(p.address) if int(p.address)>0 else ""
static func _coordinates()->void:
	if not _points.is_empty():return
	for h:Dictionary in VillageHouses.data.placements+WestHouses.data.sites:
		_points["home_%d"%int(h.address)]=Vector2(h.gate_xz[0],h.gate_xz[1])
	for h:Dictionary in CivicPlaces.data:
		_points["y_"+String(h.id)]=Vector2(h.gate[0],h.gate[1])
static func minutes_between(from:String,to:String,elder:bool=false)->int:
	_coordinates()
	if _points.has(from) and _points.has(to):
		# Local footways bend around lots; floors/obstacles come from the
		# navigation owner. Game clock advances one minute per simulated second.
		var dist:float=_points[from].distance_to(_points[to])
		if dist>250.:return 68+ceili(dist/8.) # settlement connection, not a 1 km on-foot shortcut
		return maxi(5,ceili(dist*1.22/(.83 if elder else 1.14)))
	# Panj is a different settlement. Budget an offscreen regional trip;
	# only the actual taxi service owns and boards concrete taxi passengers.
	return 66 if from.begins_with("panj_") or to.begins_with("panj_") else 45
static func journey(origin:String,destination:String,purpose:String,phase:String,beg:int,end:int,lane:int)->Dictionary:
	var v:=result("","journey",lane)
	_coordinates()
	var mode:="regional" if (origin.begins_with("panj_")!=destination.begins_with("panj_")) else "walk"
	if _points.has(origin) and _points.has(destination) and _points[origin].distance_to(_points[destination])>250.:mode="local_transit"
	v.merge({"origin_site":origin,"destination_site":destination,"purpose":purpose,"phase":phase,"depart_abs":beg,"arrive_abs":end,"mode":mode})
	return v
static func _add_event(plan:Array,home:String,site:String,purpose:String,beg:int,end:int,travel:int)->void:
	plan.append({"home":home,"site":site,"purpose":purpose,"begin":beg,"end":end,"travel":travel})
static func _plan(p:Dictionary,day:int)->Array:
	if day!=_day_id:_plans.clear();_day_id=day
	var pid:=String(p.id)
	if _plans.has(pid):return _plans[pid]
	var plan:Array=[];_plans[pid]=plan
	var home:=home_site(p)
	if home.is_empty() or pid=="farhod" or p.category=="pre_school" or pid in Drivers.DRIVERS:return plan
	var day_abs:=day*1440
	var lane:=int(p.seat) if p.category=="student" else int(p.rank)
	var seed:=posmod(pid.hash(),101111)
	if POSTS.has(pid):
		var post:Array=POSTS[pid];var begin:=int(post[2]);var finish:=int(post[3]);var site:=String(post[0])
		var travel:=minutes_between(home,site)
		# Include adjacent shifts for travel spanning midnight and for a night
		# shift begun yesterday. Monday morning must never inherit Sunday class.
		for offset in [-1,0,1]:
			var b:=day_abs+int(offset)*1440+begin
			if post[1]=="teacher" and not school_open(b):continue
			var e:=day_abs+int(offset)*1440+finish+(1440 if begin>finish else 0)
			if b-travel<day_abs+1440 and e+travel>day_abs:
				_add_event(plan,home,site,"work",b,e,travel)
		# Don't insert an unrelated errand during a night worker's rest or commute.
		return plan
	if p.category=="student":
		if not school_open(day_abs):return plan
		var stagger:=posmod(lane,6)
		if p.school==PANJ_SCHOOL:
			var begin:=465 if p.shift=="morning" else 750
			var end:=730 if p.shift=="morning" else 1015
			_add_event(plan,home,"panj_school","school",day_abs+begin-13+stagger,day_abs+end+14+stagger,minutes_between(home,"panj_school"))
		elif p.school=="debland_new_proposed":
			_add_event(plan,home,"y_school","school",day_abs+462+stagger,day_abs+737+stagger,mini(220,minutes_between(home,"y_school")))
		return plan
	if Cars.owns_car(pid):return plan # their existing driver's trip includes the actual shop
	var elder:bool=p.category=="elder";var address:=int(p.address)
	var site:String;var purpose:String
	if elder:
		# Personal appointments, not every pensioner lining up every morning.
		if posmod(day+seed,21)!=0:return plan
		site="y_clinic" if posmod(floori(float(day+seed)/21.)+address,4)!=0 else "panj_hospital";purpose="waiting"
	else:
		# Restocking the home is one shared obligation; rotate the adult who
		# undertakes it instead of sending several relatives to the same shop.
		if _provisioners.is_empty():
			for member:Dictionary in PEOPLE.data:
				if member.category!="adult" or POSTS.has(member.id) or Cars.owns_car(member.id) or member.id in Drivers.DRIVERS or member.id=="farhod":continue
				var a:=int(member.address)
				if not _provisioners.has(a):_provisioners[a]=[]
				_provisioners[a].append(member.id)
		var helpers:Array=_provisioners.get(address,[])
		if helpers.is_empty() or helpers[posmod(day+address,helpers.size())]!=pid:return plan
		if posmod(day+address,28)==0:site="panj_reception";purpose="paperwork"
		else:
			match posmod(day+address,7):
				0:site="panj_bazaar";purpose="shopping"
				2,5:site="y_shop";purpose="errand"
				4:
					if posmod(day+address,14)!=4:return plan
					site="panj_shop";purpose="shopping"
				_:return plan
	var travel:=minutes_between(home,site,elder);var stay:=24+posmod(seed,16)
	# Local groceries during actual staffed hours, including the return before
	# night. Give outlying homes a wider travel window instead of teleporting.
	var earliest:=maxi(525,397+travel);var latest:=mini(978,1185-travel-stay)
	if elder and site=="y_clinic":latest=mini(latest,1034-stay)
	if latest>=earliest:
		var b:=day_abs+earliest+posmod(seed+day*23,latest-earliest+1)
		_add_event(plan,home,site,purpose,b,b+stay,travel)
	return plan
static func at(p:Dictionary,stamp:int)->Dictionary:
	var pid:=String(p.id);var m:=posmod(stamp,1440);var day:=floori(float(stamp)/1440.)
	var lane:=int(p.seat) if p.category=="student" else int(p.rank)
	var v:=result("","sleep" if m<385 or m>=1210 else "indoors",lane)
	if pid=="farhod":return result("","existing_verge",0)
	if pid in Drivers.DRIVERS:return result("","taxi_service",0) if Drivers.service_window(float(stamp)) else v
	var private_duty:=Cars.scheduled_duty(pid,stamp)
	if not private_duty.is_empty():return private_duty
	if pid==RECEPTION.id:
		var shift:=assigned(p,m)
		return result("","off_shift",0) if shift.is_empty() else shift
	for e:Dictionary in _plan(p,day):
		var begin:=int(e.begin);var end:=int(e.end);var travel:=int(e.travel)
		if stamp>=begin-travel and stamp<begin:
			return journey(e.home,e.site,e.purpose,"outbound",begin-travel,begin,lane)
		if stamp>=end and stamp<end+travel:
			return journey(e.site,e.home,e.purpose,"return",end,end+travel,lane)
		if stamp<begin or stamp>=end:continue
		if e.purpose=="work":v=assigned(p,m)
		elif e.purpose=="school":
			if e.site=="y_school":return result("","study_elsewhere",lane) # existing campus binds real chairs
			var bell:=465 if p.shift=="morning" else 750;var dismiss:=730 if p.shift=="morning" else 1015
			var t:=m-bell;var activity:="arrival" if t<0 else "dismissal" if m>=dismiss else "recess" if posmod(t,48)>=39 else "class"
			if activity=="recess" and posmod(lane,4)!=posmod(floori(float(t)/48.),4):activity="class_break"
			v=result(e.site,activity,lane)
		else:v=result(e.site,e.purpose,posmod(lane,5))
		if not v.is_empty():v.merge({"home_site":e.home,"destination_site":e.site,"purpose":e.purpose,"began_abs":begin,"ends_abs":end})
		return v
	return v
