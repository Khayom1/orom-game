extends RefCounted
## The first native witness for an authored roster family. These are the
## established source IDs and furniture, not a second roster or new NPCs.
const PORCH_BY_ACTOR := {"bog_said":"bog_home_02_porch_a", "bog_zebo":"bog_home_02_porch_b"}

static func preferred_seat(person:Dictionary,activity:String,hour:float,needs_shelter:bool)->String:
	if activity!="family_time" or needs_shelter or hour<12.1 or hour>=13.4:return ""
	if person.get("site")!="bogiston" or person.get("family")!="bog_family_02" or person.get("home")!="bog_home_02":return ""
	return str(PORCH_BY_ACTOR.get(person.get("id"),""))

static func pair_on_porch(first:Dictionary,second:Dictionary,hour:float,needs_shelter:bool)->bool:
	var a:=preferred_seat(first,str(first.get("activity")),hour,needs_shelter)
	var b:=preferred_seat(second,str(second.get("activity")),hour,needs_shelter)
	return not a.is_empty() and not b.is_empty() and a!=b and first.get("goal")==a and second.get("goal")==b \
		and first.get("seated",false)==true and second.get("seated",false)==true
