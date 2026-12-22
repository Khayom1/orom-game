extends RefCounted
## Stream-local traffic appearances only. Does not add entries to the playable
## fleet, change departures, or send model paths over the network. Both peers
## derive the same vehicle from the authoritative trip ID + direction.
const ROSTER:=preload("res://assets/traffic_fleet/roster.json")
const STOCK:=["opel_astra_g","toyota_corolla_s_2012"]

static func spec_for(base:Dictionary,id:int,direction:int,zone:String)->Dictionary:
	var spec:=base.duplicate()
	# These existing local drivers share the documented west taxi pull-out.
	# Its known constrained geometry remains available to one small car.
	if zone!="corridor" and id in [1000010,1010013]:return spec
	var options:Array=STOCK.duplicate()
	var profiles:Dictionary={}
	for profile:Dictionary in ROSTER.data.models:
		if not zone in profile.zones:continue
		var key:String=profile.model
		options.append(key);profiles[key]=profile
	if options.size()==STOCK.size():return spec
	# No global random generator, viewer position, admission time, or render
	# state. Rematerializing a trip never changes its body, size, or brakes.
	var model:String=options[posmod(id+direction*2,options.size())]
	spec.model=model
	if profiles.has(model):
		spec.traffic_profile=profiles[model]
		# These civilian models have no authored courier sign socket.
		spec.role=&"regional_civilian";spec.label=""
	return spec

static func vector(values:Array)->Vector3:
	return Vector3(float(values[0]),float(values[1]),float(values[2]))
