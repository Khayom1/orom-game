extends SceneTree
func _initialize()->void:
	var svc:=preload("res://game/people/facade_home_life.gd").new()
	svc.setup();var active:=0;var missing:=0;var nums:={};var first:=1440;var last:=-1
	for h:Dictionary in svc.all_sites():
		var row:=svc.person(h);var mate:Dictionary=svc.homes[h.neighbor]
		var good:bool=not nums.has(row.address) and row.id==h.resident_id and row.home_id==h.id and row.name.split(" ").size()==2
		nums[row.address]=true
		for day in 14:
			if int(h.visit_day)!=day%2:continue
			var t:=svc.timing(h,day*1440+500)
			good=good and int(mate.visit_day)!=day%2 and t.x>=420 and t.y>0 and t.z>t.x+t.y and t.z+t.y<=1145
			first=mini(t.x,first);last=maxi(t.z+t.y,last);active+=1
		if not good:missing+=1
	print("FACADE_TWO_WEEK_CALENDAR: ",300-missing,"/300 permanent, unique display addresses; ",active," user-independent scheduled round trips; earliest leave minute=",first," last planned return=",last)
	quit(0 if missing==0 and nums.size()==300 and active==2100 else 1)
