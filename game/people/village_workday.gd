extends RefCounted
## A social outing is an invitation between existing homes or a visit to the
## public approach. It must fit both people's calendars, including the walk.
const Calendar:=preload("res://game/people/district_schedule.gd")
var neighbors:Dictionary={}
var families:Dictionary={}
var initialized:=false
var day_cache:Dictionary={}
var cache_day:=-2147483647
func index(d:Node3D)->void:
	if initialized:return
	initialized=true
	for row:Dictionary in Calendar.PEOPLE.data:
		var home:=Calendar.home_site(row)
		if not families.has(home):families[home]=[]
		families[home].append(row)
	var homes:Array=[]
	for tag:String in d.landmarks:
		if tag.begins_with("home_") and families.has(tag):homes.append(tag)
	for tag:String in homes:
		var others:=homes.duplicate();others.erase(tag);var at:Vector3=d.landmarks[tag][0]
		others.sort_custom(func(a:String,b:String)->bool:return at.distance_squared_to(d.landmarks[a][0])<at.distance_squared_to(d.landmarks[b][0]))
		if not others.is_empty() and at.distance_squared_to(d.landmarks[others[0]][0])<175.*175.:neighbors[tag]=others[0]
	d.sites_epoch+=1
func _free(p:Dictionary,b:int,e:int)->bool:
	if Calendar.Cars.owns_car(p.id) or p.id in Calendar.Drivers.DRIVERS or p.id=="farhod" or Calendar.POSTS.has(p.id):return false
	for event:Dictionary in Calendar._plan(p,floori(float(b)/1440.)):
		if b<event.end+event.travel and e>event.begin-event.travel:return false
	return true
func _outing(p:Dictionary,day:int)->Dictionary:
	if cache_day!=day:day_cache.clear();cache_day=day
	if day_cache.has(p.id):return day_cache[p.id]
	var no:Dictionary={};day_cache[p.id]=no
	if p.category not in ["adult","elder"] or p.get("template","") not in ["retired","garden","paid_early","paid_day"]:return no
	var here:=Calendar.home_site(p)
	if not families.has(here):return no
	# A single nominated adult from this household, not everyone greeting the
	# same doorstep at the same instant. Rotate the nomination on later days.
	var adults:Array=[]
	for family_member:Dictionary in families[here]:
		if family_member.category in ["adult","elder"] and not Calendar.POSTS.has(family_member.id) and not Calendar.Cars.owns_car(family_member.id) and family_member.id not in Calendar.Drivers.DRIVERS and family_member.id!="farhod":adults.append(family_member.id)
	if adults.is_empty() or adults[posmod(day+int(p.address),adults.size())]!=p.id:return no
	var destination:String;var activity:String
	var round:=posmod(int(p.address)+day,4)
	if round==0 and p.village=="yozgand":
		destination="y_mosque";activity="community_visit"
	elif round==1 and neighbors.has(here):
		destination=neighbors[here];activity="neighbor_visit"
	else:return no
	var one_way:=Calendar.minutes_between(here,destination,p.category=="elder")
	var start:=day*1440+955+posmod(int(p.address)*11+int(p.rank)*3,48)
	var duration:=24+posmod(int(p.address),13);var finish:=start+duration
	if finish+one_way>day*1440+1180 or not _free(p,start-one_way,finish+one_way):return no
	if activity=="neighbor_visit":
		var has_host:=false
		for host:Dictionary in families[destination]:
			if host.category in ["adult","elder"] and _free(host,start,finish):
				# Destination must be on its home rather than travel day.
				if posmod(int(host.address)+day,4)>=2:has_host=true;break
		if not has_host:return no
	var out:={"home":here,"site":destination,"purpose":activity,"begin":start,"end":finish,"travel":one_way}
	day_cache[p.id]=out;return out
func plan(p:Dictionary,base:Dictionary,stamp:int)->Dictionary:
	if not initialized or base.site!="" or base.activity!="indoors":return base
	var e:=_outing(p,floori(float(stamp)/1440.))
	if e.is_empty():return base
	var lane:=int(p.rank)
	if stamp>=e.begin-e.travel and stamp<e.begin:
		return Calendar.journey(e.home,e.site,e.purpose,"outbound",e.begin-e.travel,e.begin,lane)
	if stamp>=e.end and stamp<e.end+e.travel:
		return Calendar.journey(e.site,e.home,e.purpose,"return",e.end,e.end+e.travel,lane)
	if stamp>=e.begin and stamp<e.end:return {"site":e.site,"activity":e.purpose,"lane":lane,"home_site":e.home,"destination_site":e.site,"purpose":e.purpose,"began_abs":e.begin,"ends_abs":e.end}
	return base
