extends RefCounted
## Public scene geography, private game fiction: no inferred property owners,
## actual-world family occupations, faith, or number of homes. Workers visit
## already accepted native fruit trees and grape structures, never planned lots.
var orchards:Array[String]=[]
var gardens:Array[String]=[]
var targets:Dictionary={}
var neighbors:Dictionary={}
var initialized:=false
var site_evidence:={}
func _add(d:Node3D,tag:String,origin:Vector3,x:Vector3,mode:String)->void:
	if targets.has(tag):return
	var g:Vector3=d.foot(origin+x)
	if not g.is_finite():return
	var nxt:Vector3=d.foot(origin+x*.98+Vector3(-x.z,0,x.x).normalized()*.80)
	if not nxt.is_finite():return
	targets[tag]=origin;d.landmarks[tag]=[g,nxt];site_evidence[tag]=mode
	if mode=="orchard":orchards.append(tag)
	else:gardens.append(tag)
func index(d:Node3D)->void:
	if initialized:return
	var fruit:Node3D=d.land.get_node_or_null("WesternOrchardAndWindbreak")
	var vines:Node3D=d.land.get_node_or_null("UtilitiesVineyardsAndFarmLife")
	if not is_instance_valid(fruit) or not is_instance_valid(vines) or fruit.placed.is_empty():return
	initialized=true
	for row:Dictionary in fruit.placed:
		if row.form!="orchard":continue
		var pt:Vector2=row.point;var at:=Vector3(pt.x,0,pt.y)
		var tag:="work_orchard_"+String(row.id)
		_add(d,tag,at,Vector3(float(row.radius)*.57,0,.48),"orchard")
	for i in vines.garden_positions.size():
		var row:Array=vines.garden_positions[i];var at:=Vector3(row[0],0,row[1])
		# The side of the existing trellis, clear of the poles. We reuse
		# the accepted center, never a rejected search candidate.
		_add(d,"work_vines_%02d"%i,at,Vector3(2.75,0,.18),"vines")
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
	if base.site!=here:return base # do not displace a doctor, errand, or traveler
	var lane:=int(p.rank)
	if p.role in ["orchard_work","gardening"] and not targets.is_empty():
		var morning:=m>=491+posmod(lane,5)*3 and m<685+posmod(lane,4)*6
		var late:=m>=842+posmod(lane,4)*4 and m<923+posmod(lane,4)*5
		if morning or late:
			var sites:Array=orchards if p.role=="orchard_work" else gardens
			if not sites.is_empty():
				# Fixed home/occupation beat, not an arbitrary unrelated field.
				# Rotate only the work position along the same row, not the plot.
				var pos:=posmod(lane,sites.size())
				return {"site":sites[pos],"activity":"tend_fruit" if p.role=="orchard_work" else "vine_check","lane":lane}
	if (routine in ["retired","garden","paid_early","paid_day"]) and (base.activity not in ["sleep","indoors"]):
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
func work_path(d:Node3D,tag:String,lane:int)->PackedVector3Array:
	var dst:Vector3=targets[tag];var a:Vector3=d.landmarks[tag][0];var b:Vector3=d.landmarks[tag][1]
	var tangent:=Vector3(b.x-a.x,0,b.z-a.z).normalized()
	var factor:=.75 if posmod(lane,2)==0 else -.75
	var path:=PackedVector3Array()
	for raw:Vector3 in [a+tangent*factor,a+tangent*(factor+1.02),a+tangent*(factor+1.65)]:
		var actual:Vector3=d.foot(raw)
		if actual.is_finite():path.append(actual)
	if path.size()<2:path.clear()
	return path
