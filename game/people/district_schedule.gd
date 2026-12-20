extends RefCounted
## No invented resident outside the two named game villages. World-independent,
## day-periodic schedule shared by residents travelling into the district.
const PEOPLE:=preload("res://game/people/roster.json")
const PANJ_SCHOOL:="panj_town_existing"
const RECEPTION := {"id":"panj_public_desk","name":"Навбатдори қабулгоҳ","address":0,"village":"","age":36,"role":"public_reception","rank":0,"category":"adult","art":"F01M01","own_art":false,"school":"","shift":"","seat":-1}
const WORK := {"teaching":["panj_school","y_school"],"health_service":["panj_hospital","y_clinic"],"clinic_admin":["panj_hospital","y_clinic"],"shop_work":["y_shop","panj_shop"],"baker":["panj_bazaar","y_shop"],"food_processing":["panj_bazaar","y_shop"],"water_service":["y_water"],"minibus_service":["y_bus"],"transport":["y_bus"],"tea_service":["panj_bazaar"],"public_reception":["panj_reception"]}
const KNOWN_ONLY := [&"study_elsewhere",&"sleep",&"indoors",&"journey"]
static func result(site:String, activity:String, lane:int)->Dictionary:
	return {"site":site,"activity":activity,"lane":lane}
static func at(p:Dictionary, stamp:int)->Dictionary:
	var m:=posmod(stamp,1440)
	var rank:=int(p.rank)
	var day:=floori(float(stamp)/1440.)
	var phase:=posmod(rank,5)
	var yard:="home_%d"%int(p.address) if p.village=="yozgand" else ""
	var v:Dictionary=result(yard,"family",phase)
	# Farhod has his own pre-existing canonical native representation next to #122.
	if p.id=="farhod":return result("","existing_verge",0)
	if p.role=="public_reception":
		return result("panj_reception","reception",0) if m>=435 and m<1090 else result("","off_shift",0)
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
			return result("panj_school",activity,lane)
		if m>=end+14+stagger and m<end+37+stagger:return result("","journey",0)
		return v
	if m<440+phase or m>=1090+phase:return v
	var sites:Array=WORK.get(p.role,[])
	if sites.size()>0 and m<1020+phase:
		var site:String=sites[rank%sites.size()]
		if p.role=="teaching":
			return result(site,"teach" if posmod(m-465,48)<39 else "school_break",rank)
		return result(site,String(p.role),rank)
	if m>=1020 and m<1080 and not yard.is_empty() and posmod(rank+day,4)==0:return result("y_shop","errand",phase)
	if p.role in ["gardening","orchard_work","retired","tailoring","mechanic","woodwork","phone_repair","cold_storage"]:
		return result(yard,String(p.role),phase)
	return v
