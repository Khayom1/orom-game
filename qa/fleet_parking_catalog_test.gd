extends SceneTree
const Catalog=preload("res://game/fleet_parking_catalog.gd")
const Rural=preload("res://game/rural_layout.gd")
const Legacy=preload("res://game/village_layout.gd")
var ok:=true

func _initialize()->void:_run.call_deferred()

func check(name:String,passed:bool,info:Variant=null)->void:
	ok=ok and passed
	print(("PASS " if passed else "FAIL ")+name+" "+str(info))

func _run()->void:
	var allow_pending:bool="--allow-pending-truck" in OS.get_cmdline_user_args()
	var ids:Dictionary={"beach":true,"family_01_car":true,"family_03_car":true,"bogiston_pickup":true}
	var available:Dictionary={"suv":true,"pass_wagon":true,"utility_pickup":true}
	var areas:Dictionary={}
	var colors:Dictionary={}
	var failed:Array[Dictionary]=[]
	var radial: Array[Vector2]=[]
	var closest:=INF
	var road_margin:=INF
	var slope_range:=0.0
	for row in Catalog.BAYS:
		var survey:=Catalog.parking_metrics(row)
		var place:Vector2=row.at
		var clean:bool=survey.inside and not survey.wet and survey.spread<.57 and survey.setback>=1.1
		if not clean:failed.append({"id":row.id,"metrics":survey})
		road_margin=minf(road_margin,survey.setback)
		slope_range=maxf(slope_range,survey.spread)
		check("valid stable placement identity "+row.id,not ids.has(row.id) and Catalog.STYLES.has(row.paint)
			and Catalog.AREAS.has(row.site) and Catalog.TYPES.has(row.kind))
		for old in radial:closest=minf(closest,place.distance_to(old))
		radial.append(place)
		ids[row.id]=true
		areas[row.site]=true;colors[row.paint]=true
		if Catalog.available(row):available[row.kind]=true
	check("seventeen dry authored bays clear old roadside footprint",
		failed.is_empty() and Catalog.BAYS.size()==17 and closest>=14.0,
		{"bad":failed,"min_pair_gap_m":closest,"worst_spread_m":slope_range,"min_road_clear_m":road_margin})
	check("seven real neighborhoods and standard non-branded colors",areas.size()==7 and colors.size()==6)
	var def:Dictionary=Catalog.specs()
	check("original village parking owners, positions and IDs preserved",
		Legacy.PARKING.size()==2 and Legacy.PARKING[0].id=="family_01_car" and Legacy.PARKING[0].owner=="navruz"
		and Legacy.PARKING[1].id=="family_03_car" and Legacy.PARKING[1].owner=="bahrom")
	if allow_pending:
		check("intermediate only: all available classes except the missing truck, no fake registrations",
			def.definitions.size()==15 and def.revision==1 and available.size()==6 and not available.has("light_truck"),
			{"registered":def.definitions.size(),"types":available.keys()})
	else:
		check("strict minimum 21 nonduplicate identities and all seven models available",
			ids.size()>=21 and def.definitions.size()+Catalog.BASE_COUNT>=21 and available.size()>=7
			and def.revision==Catalog.REVISION,{"registered":def.definitions.size(),"types":available.keys()})
	print("OROM_PARKED_FLEET_LAYOUT_",("OK" if ok else "FAIL")," staged_only=",allow_pending)
	quit(0 if ok else 1)
