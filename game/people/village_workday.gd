extends RefCounted
## Stable neighbor visits use the actual home gates. No occupations are
## inferred from visible fruit trees or unused buildings.
var neighbors:Dictionary={}
var initialized:=false
func index(d:Node3D)->void:
	if initialized:return
	initialized=true
	var homes:Array=[]
	for tag:String in d.landmarks:
		if tag.begins_with("home_"):homes.append(tag)
	for tag:String in homes:
		var others:=homes.duplicate();others.erase(tag);var at:Vector3=d.landmarks[tag][0]
		others.sort_custom(func(a:String,b:String)->bool:return at.distance_squared_to(d.landmarks[a][0])<at.distance_squared_to(d.landmarks[b][0]))
		if not others.is_empty() and at.distance_squared_to(d.landmarks[others[0]][0])<175.*175.:neighbors[tag]=others[0]
	d.sites_epoch+=1
func plan(p:Dictionary,base:Dictionary,stamp:int)->Dictionary:
	if not initialized or p.village!="yozgand" or p.id=="farhod":return base
	var m:=posmod(stamp,1440);var day:=floori(float(stamp)/1440.)
	var routine:String=String(p.get("template",""))
	if p.category in ["student","pre_school"]:return base
	var here:="home_%d"%int(p.address)
	if base.site!="" or base.activity!="indoors":return base # never displace a real shift or journey
	var lane:=int(p.rank)
	if routine in ["retired","garden","paid_early","paid_day"]:
		var visit_start:=955+posmod(int(p.address)*11+lane*3,48)
		if m>=visit_start and m<visit_start+34:
			# The original register has a community/social routine. This is
			# an outdoor, secular greeting at a real neighbor's gate or the
			# public mosque approach, NOT assignment to religious practice.
			if posmod(int(p.address)+day,4)==0:
				return {"site":"y_mosque","activity":"community_visit","lane":lane}
			if neighbors.has(here) and posmod(int(p.address)+day,4)==1:
				return {"site":neighbors[here],"activity":"neighbor_visit","lane":lane}
	return base
