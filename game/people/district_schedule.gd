extends RefCounted
## No invented resident outside the two named game villages. World-independent,
## day-periodic schedule shared by residents travelling into the district.
const PEOPLE:=preload("res://game/people/roster.json")
const PANJ_SCHOOL:="panj_town_existing"
const VILLAGE_LESSON_START:=480
const VILLAGE_LESSON_END:=720

static func village_period_teaching(minute:int)->bool:
	return posmod(minute-VILLAGE_LESSON_START,50)<41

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
			var at_village:bool=post[0]=="y_school"
			if at_village and m>=VILLAGE_LESSON_START and m<VILLAGE_LESSON_END:
				# Teachers and students share the same village bell.
				task="teach" if village_period_teaching(m) else "school_break"
			else:
				var start:=VILLAGE_LESSON_START if at_village else (465 if begin<700 else 750)
				task="teach" if posmod(m-start,48)<39 else "school_break"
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
static func at(p:Dictionary, stamp:int)->Dictionary:
	var private_duty:=preload("res://game/people/private_car_owners.gd").scheduled_duty(String(p.id),stamp)
	if not private_duty.is_empty():return private_duty
	var m:=posmod(stamp,1440)
	var rank:=int(p.rank)
	var day:=floori(float(stamp)/1440.)
	var phase:=posmod(rank,5)
	var v:Dictionary=result("","indoors",phase)
	if p.id=="farhod":return result("","existing_verge",0)
	var shift:=assigned(p,m)
	if not shift.is_empty():return shift
	if p.id=="panj_public_desk":return result("","off_shift",0)
	if m<385 or m>=1210:return result("","sleep",0)
	if p.category=="pre_school":return result("","indoors",0) # never stage solitary toddlers on roads
	if p.category=="student":
		var am:bool=p.shift=="morning"
		var begin:=465 if am else 750
		var end:=730 if am else 1015
		if p.school!=PANJ_SCHOOL:
			if m>=440 and m<1020:return result("","study_elsewhere",int(p.seat))
			return v
		# Families have a time budget to reach town; no offscreen teleport
		# from a village gate straight into school on the same drawn frame.
		var stagger:=int(p.seat)%6
		if m>=begin-32+stagger and m<begin-13+stagger:return result("","journey",0)
		if m>=begin-13+stagger and m<end+14+stagger:
			var t:=m-begin
			var lane:=int(p.seat)
			var part:=posmod(t,48)
			var activity:="arrival" if t<0 else "dismissal" if m>=end else "recess" if part>=39 else "class"
			# Only one quarter of the class takes the outdoor break this
			# period. Others talk/read at their real desks; rotate each period.
			if activity=="recess" and posmod(lane,4)!=posmod(floori(float(t)/48.),4):activity="class_break"
			return result("panj_school",activity,lane)
		if m>=end+14+stagger and m<end+37+stagger:return result("","journey",0)
		return v
	if m<440+phase or m>=1090+phase:return v
	# A planned half-hour daytime errand links a home's existing resident to
	# shops/reception without synthesizing an extra generic "customer". The
	# household's visit day is stable; staggered times avoid stage crowds.
	var addr:=int(p.address)
	if p.category=="elder" and posmod(addr+day,5)==0:
		var appointment:=575+posmod(addr*3,105)
		if m>=appointment and m<appointment+33:return result("panj_hospital","waiting",phase)
	if p.category=="adult" and posmod(addr+day,3)!=0:
		# Rotate errand days and start times across the open day. A whole
		# household must not flood the same counter at the same minute.
		var seed:=String(p.id).hash()
		var visit_time:=525+posmod(seed+day*23,465)
		if m>=visit_time and m<visit_time+19+posmod(seed,10):
			match posmod(addr+day,4):
				0:return result("panj_bazaar","shopping",phase)
				1:return result("panj_shop","shopping",phase)
				2:return result("panj_reception","paperwork",phase)
				_:return result("y_shop","errand",phase)
	# Unassigned residents go out with a household errand/visit, not to pretend
	# to work. Most of their day is spent in the offscreen household.
	if m>=1020 and m<1080 and p.village=="yozgand" and posmod(addr+rank+day,11)==0:return result("y_shop","errand",phase)
	return v
