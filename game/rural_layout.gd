extends RefCounted
## Shared metre coordinates for terrain, streaming, paths, phone and authority.
## Three settlements, the upper watershed and its seasonal pasture share one continuous district.
## The lakeshore source remains authoritative inside the original graded site.
const Shore = preload("res://game/shore.gd")
const PREVIOUS_DISTRICT := Rect2(-768.0,-24.0,1536.0,2048.0)
const BOUNDS := Rect2(-768.0,-24.0,1536.0,2176.0)
const LEGACY_BOUNDS := Rect2(-120.0,-24.0,240.0,240.0)
const ROAD_HALF_WIDTH := 3.3
const BRIDGE_CENTER := Vector3(-147.7,41.9826086956522,999.791304347826)
const BRIDGE_AXIS := Vector2(0.6919053632356148,0.7219882051154242)
const STREAM_HALF_WIDTH:=1.65
const BRIDGES := [
	{"id":"valley","center":BRIDGE_CENTER,"direction":Vector3(115,10,120),"length":38.0,"label":"ПУЛИ ВОДӢ"},
	{"id":"lower","center":Vector3(-83.2352941176471,14.3455882352941,402.352941176471),"direction":Vector3(-80,7,120),"length":68.0,"label":"ПУЛИ ҶӮЙБОР"},
	{"id":"shore","center":Vector3(-27.5704225352113,9.91549295774648,312.077464788732),"direction":Vector3(-45,2.8,85),"length":38.0,"label":"ПУЛИ СОҲИЛ"}
]
const VILLAGES := [
	{"id":"bogiston","name":"Боғистон","center":Vector2(-250,800),"level":34.0,"region":Rect2i(-306,744,113,122),
	 "homes":[
		{"id":"bog_home_01","name":"Хонаи Рустам ва Мавлуда","center":Vector2(-279,776),"household":"bog_family_01"},
		{"id":"bog_home_02","name":"Хонаи Саид ва Зебо","center":Vector2(-221,776),"household":"bog_family_02"},
		{"id":"bog_home_03","name":"Хонаи Азиз ва Мадина","center":Vector2(-279,824),"household":"bog_family_03"}],
	 "community":Vector2(-221,824),"service":"bakery","service_name":"Нонвойхона ва дӯкони Боғистон"},
	{"id":"chashmasor","name":"Чашмасор","center":Vector2(280,1530),"level":92.0,"region":Rect2i(224,1474,113,122),
	 "homes":[
		{"id":"cha_home_01","name":"Хонаи Сомон ва Нигина","center":Vector2(251,1506),"household":"cha_family_01"},
		{"id":"cha_home_02","name":"Хонаи Юсуф ва Ситора","center":Vector2(309,1506),"household":"cha_family_02"},
		{"id":"cha_home_03","name":"Хонаи Ҷамшед ва Фирӯза","center":Vector2(251,1554),"household":"cha_family_03"}],
	 "community":Vector2(309,1554),"service":"workshop","service_name":"Устохона ва чойхонаи Чашмасор"}
]
# The school sits between the original west plots; access is off the west loop.
# position is the map marker, while entrance is the walkable waypoint.
const CHASHMASOR_SCHOOL := {
	"id":"chashmasor_school", "kind":"school", "name":"Мактаб",
	"position":Vector3(251.0,92.0,1530.0), "yaw":PI/2.0,
	"entrance":Vector3(257.05,92.0,1530.0), "road_link":Vector3(268.0,92.0,1530.0)
}
# The fictional public reception is across the original village loop from
# the school. The phone marker covers the building, not the ramp toe.
const CHASHMASOR_PUBLIC_RECEPTION := {
	"id":"chashmasor_public_reception", "kind":"public_reception", "name":"Милитсия",
	"position":Vector3(309.0,92.0,1530.0), "yaw":-PI/2.0,
	"entrance":Vector3(301.08,92.0,1530.0), "road_link":Vector3(292.0,92.0,1530.0)
}
# Hospital sits off the south entry road, outside existing plots.
# The separate turn keeps a pedestrian clear of the rails before turning north.
const CHASHMASOR_HOSPITAL := {
	"id":"chashmasor_hospital", "kind":"hospital", "name":"Беморхона",
	"position":Vector3(255.0,92.0,1491.5), "yaw":PI,
	"footprint":Vector2(16.0,9.4), "doorway":Vector3(255.0,92.18,1486.80),
	"entrance":Vector3(255.0,92.0,1483.70), "approach_turn":Vector3(255.0,92.0,1483.00),
	"road_link":Vector3(280.0,92.0,1483.00)
}
# The former through-road is a pedestrian spine between the two junctions.
# Its north/south axis remains open through the bazaar; the two carriageways
# are bypasses, not driving directions through the stalls. Half widths in m.
const CHASHMASOR_BAZAAR := {
	"id":"chashmasor_bazaar","kind":"bazaar","name":"Бозорча",
	"position":Vector3(280,92,1519.25),"yaw":0.0,"footprint":Vector2(22,16),
	"entrance":Vector3(280,92,1527.75),"road_link":Vector3(280,92,1530)
}
const CHASHMASOR_PHARMACY := {
	"id":"chashmasor_pharmacy","kind":"pharmacy","name":"Дорухона",
	"position":Vector3(269.75,92,1491.5),"yaw":PI,"footprint":Vector2(9,7),
	"doorway":Vector3(269.75,92,1488.65),"entrance":Vector3(269.75,92,1487.8),
	"approach_turn":Vector3(269.75,92,1483),"road_link":Vector3(280,92,1483)
}
const CHASHMASOR_SHOP := {
	"id":"chashmasor_shop","kind":"shop","name":"Мағоза",
	"position":Vector3(295,92,1491.5),"yaw":PI,"footprint":Vector2(9,7),
	"doorway":Vector3(295,92,1488.65),"entrance":Vector3(295,92,1487.8),
	"approach_turn":Vector3(295,92,1483),"road_link":Vector3(280,92,1483)
}
const CHASHMASOR_GARDEN := Vector3(274.7,92,1541)
const CHASHMASOR_FOUNTAIN := Vector3(285.7,92,1540.4)
const CHASHMASOR_SHELTER := Vector3(298.5,92,1541.25)
const CHASHMASOR_PARKING := Vector3(309.25,92,1491)
const CHASHMASOR_STREETS := [
	{"id":"cha_west","width":2.15,"points":[
		Vector3(280,92,1495.25),Vector3(277.9,92,1497.9),Vector3(272.1,92,1501.5),
		Vector3(268.55,92,1505),Vector3(266.75,92,1508.4),Vector3(266.4,92,1511),
		Vector3(266.4,92,1519.25),Vector3(266.4,92,1526),Vector3(268,92,1530),
		Vector3(268.6,92,1534),Vector3(268.45,92,1539),Vector3(266.7,92,1547),
		Vector3(266.55,92,1553),Vector3(267.8,92,1559),Vector3(271.5,92,1564),
		Vector3(277.9,92,1569.2),Vector3(280,92,1572)]},
	{"id":"cha_east","width":2.15,"points":[
		Vector3(280,92,1495.25),Vector3(282.3,92,1498.15),Vector3(288.6,92,1502.1),
		Vector3(292.1,92,1505.8),Vector3(293.6,92,1510.25),Vector3(293.6,92,1519.25),
		Vector3(293.6,92,1526),Vector3(292,92,1530),Vector3(291.85,92,1535.5),
		Vector3(292.9,92,1542.4),Vector3(293.1,92,1555),Vector3(292.25,92,1561.3),
		Vector3(290,92,1564.8),Vector3(282.35,92,1569.2),Vector3(280,92,1572)]},
	{"id":"cha_visitor","width":1.65,"points":[
		Vector3(280,92,1485.8),Vector3(295,92,1485.8),Vector3(315,92,1485.8),
		Vector3(320.2,92,1485.8),Vector3(322.5,92,1487.3),Vector3(324,92,1490.8),
		Vector3(324,92,1508),Vector3(324,91.91,1512),Vector3(324,91.71,1519),
		Vector3(324,91.78,1525),Vector3(324,92,1530)]}
]
# Shared crosswalk centrelines. The first four mirror RuralAnchors' real
# garden gates, keeping every resident's home -> lane -> workplace path.
const CHASHMASOR_WALKS := [
	[Vector2(262.68,1502.4), Vector2(280,1502.4)],
	[Vector2(297.32,1509.6), Vector2(280,1509.6)],
	[Vector2(262.68,1550.4), Vector2(280,1550.4)],
	[Vector2(297.32,1557.6), Vector2(280,1557.6)],
	[Vector2(257.05,1530), Vector2(301.08,1530)],
	[Vector2(255,1483), Vector2(298.8,1483)],
	[Vector2(269.75,1483), Vector2(269.75,1488)],
	[Vector2(295,1483), Vector2(295,1488)],
	[Vector2(280,1495.25), Vector2(280,1572)]
]
# This is a map plan, not a second world generator. The adopted assets,
# walkways, building points, roads and yard addresses retain their surveyed
# coordinates. The phone can show the following layers independently.
const CHASHMASOR_ZONES := [
	{"id":"south_services","name":"Тандурустӣ ва тиҷорат","zone":"services","bounds":Rect2(244.0,1481.0,75.0,16.0)},
	{"id":"market_center","name":"Майдони бозор","zone":"market","bounds":Rect2(267.0,1509.3,26.0,18.0)},
	{"id":"civic_axis","name":"Меҳвари ҷамъиятӣ","zone":"civic","bounds":Rect2(241.0,1527.3,78.0,6.3)},
	{"id":"green_court","name":"Боғи ҷамъиятӣ","zone":"green","bounds":Rect2(271.0,1533.6,19.1,24.9)},
	{"id":"west_south_houses","name":"Хонаҳои ҷанубу ғарб","zone":"housing","bounds":Rect2(239.3,1497.6,23.4,16.8)},
	{"id":"east_south_houses","name":"Хонаҳои ҷанубу шарқ","zone":"housing","bounds":Rect2(297.3,1497.6,23.4,16.8)},
	{"id":"west_north_houses","name":"Хонаҳои шимолу ғарб","zone":"housing","bounds":Rect2(239.3,1545.6,23.4,16.8)},
	{"id":"east_community","name":"Чойхона ва устохона","zone":"civic","bounds":Rect2(297.3,1545.6,23.4,16.8)}
]
# Empty planning lots are never put in points(), service registration,
# occupancy, the road graph or building streaming. A map can inspect but
# must not offer navigation or describe the suggested use as operational.
const CHASHMASOR_RESERVES := [
	{"id":"reserve_west_community","name":"Қитъаи захиравӣ: маркази маҳалла","zone":"civic",
		"status":"reserved","bounds":Rect2(232.0,1516.8,7.1,9.8),"position":Vector3(235.55,92.0,1521.7)},
	{"id":"reserve_northeast_housing","name":"Қитъаи захиравӣ: манзил","zone":"housing",
		"status":"reserved","bounds":Rect2(299.0,1568.0,9.7,10.0),"position":Vector3(303.85,92.0,1573.0)}
]
# Routes are from the existing nearest main pedestrian junction to a point
# a standing character can actually reach; e.g. a fountain is not its basin
# and the shelter is not a promise of an operating bus service.
const CHASHMASOR_SUPPORT := [
	{"id":"chashmasor_garden","name":"Боғ ва айвон","kind":"garden","position":CHASHMASOR_GARDEN,
		"entrance":Vector3(275.35,92,1541),"walk":[Vector3(280,92,1530),Vector3(280,92,1541),Vector3(275.35,92,1541)]},
	{"id":"chashmasor_fountain","name":"Фаввора","kind":"fountain","position":CHASHMASOR_FOUNTAIN,
		"entrance":Vector3(283.15,92,1540.4),"walk":[Vector3(280,92,1530),Vector3(280,92,1540.4),Vector3(283.15,92,1540.4)]},
	{"id":"chashmasor_shelter","name":"Истгоҳи Чашмасор","kind":"shelter","position":CHASHMASOR_SHELTER,
		"entrance":Vector3(297.2,92,1541.25),"walk":[Vector3(280,92,1530),Vector3(294.78,92,1530),Vector3(294.78,92,1541.25),Vector3(297.2,92,1541.25)]},
	{"id":"chashmasor_parking","name":"Таваққуфгоҳи меҳмонон","kind":"parking","position":CHASHMASOR_PARKING,
		"entrance":Vector3(303.0,92,1485.8),"walk":[Vector3(280,92,1483),Vector3(280,92,1485.8),Vector3(303.0,92,1485.8)]}
]


# x,height,z. A road is a surveyed strip with fixed grades, not a floating mesh.
const BASE_ROADS := [
	{"id":"valley","name":"Роҳи водӣ","width":3.3,"points":[
		Vector3(0,6.5,194),Vector3(0,7.2,216),Vector3(0,8.2,260),Vector3(-45,11,345),
		Vector3(-125,18,465),Vector3(-210,26,600),Vector3(-250,33,720),Vector3(-250,34,752),
		Vector3(-250,34,848),Vector3(-205,37,940),Vector3(-90,47,1060),Vector3(55,61,1175),
		Vector3(190,75,1300),Vector3(280,88,1430),Vector3(280,92,1482),Vector3(280,92,1578)]},
	{"id":"orchard","name":"Роҳи боғ","width":2.6,"points":[
		Vector3(-210,26,600),Vector3(-330,27,625),Vector3(-410,29,700),Vector3(-380,31,795),Vector3(-294,34,800)]},
	{"id":"spring","name":"Роҳи чашма","width":2.4,"points":[
		Vector3(280,92,1578),Vector3(355,97,1640),Vector3(450,105,1690),Vector3(500,109,1770)]},
	{"id":"meadow","name":"Роҳи чарогоҳ","width":2.5,"points":[
		Vector3(190,75,1300),Vector3(320,76,1325),Vector3(405,81,1400),Vector3(370,88,1495),Vector3(324,92,1530)]}
]
# The lane leaves the original spring at its existing endpoint, climbing the
# shoulder before following the contour west. The overlook is a foot spur.
const RIDGE_ENTRY_Z := 1792.0
const RIDGE_BOUNDS := Rect2(-188.0,RIDGE_ENTRY_Z,852.0,232.0)
const RIDGE_ROADS := [
	{"id":"upper_watershed","name":"Роҳи пуштаи боло","width":3.0,"points":[
		Vector3(500,109,1770),Vector3(500,111,1792),Vector3(493,113,1812),Vector3(488,119.5,1857),
		Vector3(460,126.7,1899),Vector3(421,133.5,1925),Vector3(373,134,1942),
		Vector3(329,129,1958),Vector3(280,123,1970),Vector3(223,117,1983),
		Vector3(159,112,1982),Vector3(94,105,1972),Vector3(33,102,1960),
		Vector3(-22,103,1938),Vector3(-82,107,1910),Vector3(-136,111,1874)]},
	{"id":"ridge_footpath","name":"Пайроҳаи дидбонгоҳ","width":1.45,"points":[
		Vector3(159,112,1982),Vector3(155,112,1973),Vector3(143,112,1958),Vector3(132,113,1948)]}
]
# Walk up from a stable ridge vertex, keeping the old terrain and only
# adding a narrow waymarked path on its natural surface before z=2024.
const HIGHLAND_ROADS := [
	{"id":"highland_walk","name":"Пайроҳаи чарогоҳ","width":1.65,"points":[
		Vector3(280,123,1970),Vector3(288,121.07,1976),Vector3(294,119.76,1986),
		Vector3(289,120.70,2004),Vector3(282,121.712,2024),Vector3(278,123.724,2046),
		Vector3(274,125.506,2066),Vector3(267,127.080,2090),Vector3(264,129.463,2116)]}
]
const HIGHLAND_PATH_BOUNDS := Rect2(250.0,1966.0,56.0,164.0)
const HIGHLAND_STOPS := [
	{"id":"highland_shepherd_rest","name":"Паноҳи чӯпон","position":Vector3(264,129.463,2116),"kind":"highland_rest"}
]
const HIGHLAND_STOP:Vector3=HIGHLAND_STOPS[0].position
const ROADS := BASE_ROADS + RIDGE_ROADS + HIGHLAND_ROADS
const RIDGE_STOPS := [
	{"id":"ridge_shelter","name":"Айвони чашма","position":Vector3(370,134,1953),"kind":"ridge_shelter"},
	{"id":"ridge_lookout","name":"Дидбонгоҳи қаторкӯҳ","position":Vector3(122,113,1945),"kind":"ridge_lookout"},
	{"id":"ridge_trailhead","name":"Гузаргоҳи боло","position":Vector3(-134,111,1864),"kind":"ridge_trailhead"}
]
const STREAM := [Vector3(510,108.6,1790),Vector3(485,101.6,1680),Vector3(425,90,1530),
	Vector3(415,79,1415),Vector3(385,74.6,1325),Vector3(260,65,1205),Vector3(135,50,1095),
	Vector3(-150,38,1000),Vector3(-95,27,900),Vector3(-140,23,735),Vector3(-155,18,600),
	Vector3(-110,13,460),Vector3(-45,6.5,320),Vector3(65,1.0,270),
	Vector3(190,.95,270),Vector3(230,.8,205),Vector3(250,.6,140),Vector3(250,.25,40),Vector3(240,0,5),Vector3(234,0,-24)]
const BASE_LANDMARKS := [
	{"id":"orchard","name":"Боғи зардолу","position":Vector3(-405,29,720),"kind":"orchard"},
	{"id":"farm","name":"Хоҷагии Боғистон","position":Vector3(-350,29,690),"kind":"farm"},
	{"id":"meadow","name":"Чарогоҳи боло","position":Vector3(380,79,1380),"kind":"pasture"},
	{"id":"spring","name":"Чашмаи Сафо","position":Vector3(505,109,1770),"kind":"spring"},
	{"id":"bridge","name":"Пули сангини водӣ","position":BRIDGE_CENTER,"kind":"bridge"},
	{"id":"bridge_lower","name":"Пули ҷӯйбор","position":BRIDGES[1].center,"kind":"bridge"},
	{"id":"bridge_shore","name":"Пули соҳил","position":BRIDGES[2].center,"kind":"bridge"},
	{"id":"rest_valley","name":"Сояи бед","position":Vector3(-36,11,360),"kind":"rest"}
]
const LANDMARKS := BASE_LANDMARKS + RIDGE_STOPS + HIGHLAND_STOPS

static func contains_position(at: Vector3, margin := 0.0) -> bool:
	return at.is_finite() and BOUNDS.grow(margin).has_point(Vector2(at.x,at.z)) and at.y>-20.0 and at.y<500.0

static func _segment(p: Vector2, a: Vector3, b: Vector3) -> Vector2:
	var start := Vector2(a.x,a.z)
	var span := Vector2(b.x-a.x,b.z-a.z)
	var t := clampf((p-start).dot(span)/maxf(span.length_squared(),0.001),0.0,1.0)
	return Vector2(p.distance_to(start+span*t),t)

# A segment's nearest distance can change by at most the distance travelled.
# In a square of radius r, a segment more than 2r behind the winner at the
# centre cannot win anywhere in the square. Add 25 cm for float roundoff at
# district scale. This only prunes work: no interpolated heights or distances.
const _CELL := 128.0
const _COLS := ceili(BOUNDS.size.x / _CELL)
const _ROWS := ceili(BOUNDS.size.y / _CELL)
static var _road_cells := _index_segments(BASE_ROADS)
# A farther strip can control a bank by its elevation. The 32 m range
# of surveyed heights / .72 gradient + width slack fits an extra 52 m.
static var _ridge_cells := _index_segments(RIDGE_ROADS,52.0)
static var _stream_cells := _index_segments([{"points": STREAM, "width": 0.0}])

static func _index_segments(routes: Array, grade_slack:=0.0) -> Array:
	# Construct once during script loading. Foreground and mesh workers
	# subsequently share these immutable lists without lazy writes or locks.
	var all := []
	for route in routes:
		var points: Array = route.points
		for i in range(points.size() - 1):
			var segment := [points[i], points[i + 1], float(route.width)]
			segment.make_read_only()
			all.append(segment)
	all.make_read_only()
	var cells := []
	var slack := _CELL * sqrt(2.0) + 0.25 + grade_slack
	var distances := PackedFloat32Array()
	distances.resize(all.size())
	for row in _ROWS:
		for column in _COLS:
			var center := BOUNDS.position + Vector2(column + 0.5, row + 0.5) * _CELL
			var nearest := INF
			for i in all.size():
				distances[i] = _segment(center, all[i][0], all[i][1]).x
				nearest = minf(nearest, distances[i])
			var candidates := []
			# Keep authored order, including shared endpoints with unequal widths.
			for i in all.size():
				if distances[i] <= nearest + slack:
					candidates.append(all[i])
			candidates.make_read_only()
			cells.append(candidates)
	cells.append(all) # Exact fallback for skirts, normals and off-map probes.
	cells.make_read_only()
	return cells

static func _nearby(cells: Array, p: Vector2) -> Array:
	if not BOUNDS.has_point(p):
		return cells.back()
	# Scalar subtraction avoids rounding a just-inside point onto the far edge.
	var column := floori((p.x - BOUNDS.position.x) / _CELL)
	var row := floori((p.y - BOUNDS.position.y) / _CELL)
	return cells[row * _COLS + column]

static func _base_road_sample(x: float, z: float) -> Vector3:
	var p := Vector2(x,z)
	var sample := Vector3(100000.0,0.0,ROAD_HALF_WIDTH)
	for segment in _nearby(_road_cells, p):
		var hit := _segment(p, segment[0], segment[1])
		if hit.x < sample.x:
			sample = Vector3(hit.x, lerpf(segment[0].y, segment[1].y, hit.y), segment[2])
	for site in VILLAGES:
		var c: Vector2=site.center
		var loop:=absf(Vector2(x-c.x,maxf(absf(z-c.y)-26.0,0.0)).length()-12.0)
		if loop<sample.x: sample=Vector3(loop,float(site.level),3.0)
	return sample

static func _ridge_road_sample(p: Vector2) -> Vector3:
	var sample := Vector3(100000.0,0.0,ROAD_HALF_WIDTH)
	for segment in _nearby(_ridge_cells,p):
		var hit := _segment(p,segment[0],segment[1])
		if hit.x<sample.x:
			sample=Vector3(hit.x,lerpf(segment[0].y,segment[1].y,hit.y),segment[2])
	return sample

static func _highland_road_sample(p: Vector2) -> Vector3:
	var found:=Vector3(INF,0.0,1.65)
	var lane:Dictionary=HIGHLAND_ROADS[0]
	var points:Array=lane.points
	for i in range(points.size()-1):
		var a:Vector3=points[i]
		var b:Vector3=points[i+1]
		var hit:=_segment(p,a,b)
		if hit.x<found.x:
			found=Vector3(hit.x,lerpf(a.y,b.y,hit.y),lane.width)
	return found

static func prior_road_sample(x: float,z: float) -> Vector3:
	var old:=_base_road_sample(x,z)
	if z<=RIDGE_ENTRY_Z:return old
	var p:=Vector2(x,z)
	if not RIDGE_BOUNDS.has_point(p):return old
	var ridge:=_ridge_road_sample(p)
	return ridge if ridge.x<minf(old.x,8.0) else old

static func road_sample(x: float,z: float) -> Vector3:
	var old:=prior_road_sample(x,z)
	var p:=Vector2(x,z)
	if HIGHLAND_PATH_BOUNDS.has_point(p):
		var path:=_highland_road_sample(p)
		# Published standing routes win on their gravel. The narrow walking
		# spur must not move or reclassify established vehicle centres.
		if old.x>=old.z and path.x<minf(old.x,4.5):return path
	return old

# The original indexed survey still defines all earthworks and permanent
# road grades (including the former valley alignment). Only the finished
# pavement, tyre/footstep surfaces and render masks change on the flat site.
static func street_sample(x: float,z: float) -> Vector3:
	if x<258.0 or x>328.0 or z<1482.0 or z>1576.0:
		return road_sample(x,z)
	var p:=Vector2(x,z)
	var best:=Vector3(INF,92.0,2.15)
	for street:Dictionary in CHASHMASOR_STREETS:
		var vertices:Array=street.points
		for i in vertices.size()-1:
			var hit:=_segment(p,vertices[i],vertices[i+1])
			if hit.x<best.x:best=Vector3(hit.x,lerpf(vertices[i].y,vertices[i+1].y,hit.y),street.width)
	# Blend into the real graded upper pasture lane, not a cul-de-sac.
	if x>312.0 and z>1500.0:
		var meadow:=road_sample(x,z)
		if meadow.x<best.x:best=meadow
	var trunk:=Vector2(x-280.0,maxf(0.0,minf(z-1495.25,1572.0-z))).length()
	if trunk<best.x:best=Vector3(trunk,92.0,ROAD_HALF_WIDTH)
	return best

static func road_distance(x: float, z: float) -> float:
	return street_sample(x,z).x

static func stream_sample(x: float, z: float) -> Vector2:
	var p:=Vector2(x,z)
	var sample:=Vector2(100000.0,0.0)
	for segment in _nearby(_stream_cells, p):
		var hit := _segment(p, segment[0], segment[1])
		if hit.x < sample.x:
			sample = Vector2(hit.x, lerpf(segment[0].y, segment[1].y, hit.y))
	return sample

static func water_height(x:float,z:float) -> float:
	# A deck does not erase the water beneath it. Callers compare actual support.
	if not is_finite(x) or not is_finite(z):return -INF
	if x>=-280.0 and x<=280.0 and z>=-280.0 and z<=5.0:return 0.0
	var channel:=stream_sample(x,z)
	return channel.y if channel.x<=STREAM_HALF_WIDTH else -INF

static func _landform(x: float,z: float,stream:Vector2) -> float:
	var rise:=maxf(z-180.0,0.0)*0.050
	var valley:=sin(z*.0037)*95.0-70.0
	var ridge:=pow(clampf(absf(x-valley)/680.0,0.0,1.4),2.0)*(38.0+z*.055)
	var hills:=sin(x*.009+z*.005)*7.0+cos(x*.018-z*.011)*3.6+sin(x*.041+z*.019)*.75
	var ground:=7.0+rise+ridge+hills
	for site in VILLAGES:
		var d: Vector2=Vector2(x,z)-site.center
		var blend:=1.0-smoothstep(48.0,76.0,maxf(absf(d.x),absf(d.y)))
		ground=lerpf(ground,float(site.level),blend)
	var orchard:=1.0-smoothstep(49.0,82.0,Vector2(x+380,z-718).length())
	ground=lerpf(ground,29.0+sin(z*.027)*.45,orchard)
	var bank_width:=clampf(absf(ground-stream.y)*2.4+9.0,15.0,85.0)
	ground=lerpf(ground,stream.y-.30,1.0-smoothstep(1.7,bank_width,stream.x))
	var road:=_base_road_sample(x,z)
	var shoulder_width:=clampf(absf(ground-road.y)*2.8+11.0,15.0,95.0)
	ground=lerpf(ground,road.y,1.0-smoothstep(road.z,road.z+shoulder_width,road.x))
	# Keep an open stream bed below a separate physical bridge deck.
	var local:=bridge_coordinates(x,z)
	var cut:=(1.0-smoothstep(13.0,19.0,absf(local.y)))*(1.0-smoothstep(4.3,8.0,absf(local.x)))
	ground=lerpf(ground,minf(ground,stream.y-.35),cut)
	return ground

static func height(x: float,z: float) -> float:
	if x>=LEGACY_BOUNDS.position.x and x<=LEGACY_BOUNDS.end.x and z>=LEGACY_BOUNDS.position.y and z<=LEGACY_BOUNDS.end.y:
		return Shore.height(x,z)
	var channel:=stream_sample(x,z)
	var value:=_landform(x,z,channel)
	# Exact source height at the old rectangle edge and a C1 transition outside.
	var edge:=Vector2(clampf(x,-120,120),clampf(z,-24,216))
	var distance:=Vector2(x,z).distance_to(edge)
	if distance<48.0:
		value=lerpf(Shore.height(edge.x,edge.y),value,smoothstep(0.0,48.0,distance))
	# The north exit is continuous with the newly graded final22m of the old site.
	if z>216 and z<280 and absf(x)<12:
		var road:=road_sample(x,z)
		var target:=lerpf(Shore.height(x,216),road.y,smoothstep(0.0,12.0,z-216.0))
		value=lerpf(value,target,1.0-smoothstep(road.z,road.z+7.0,road.x))
	# Incise after road/legacy blending; retain every original coast vertex.
	var incision:=(1.0-smoothstep(1.8,4.5,channel.x))*smoothstep(0.0,3.0,distance)
	value=lerpf(value,minf(value,channel.y-.42),incision)
	if z<=RIDGE_ENTRY_Z:return value
	var p:=Vector2(x,z)
	if z>PREVIOUS_DISTRICT.end.y and HIGHLAND_PATH_BOUNDS.has_point(p):
		# The two additional rows use the same continuous landform. Only the
		# new footway and shelter pad need finishing, with zero displacement
		# and zero blend derivative at the former boundary. No saved old
		# position sees an altered floor, including at the exact old edge.
		var path:=_highland_road_sample(p)
		var entry:=smoothstep(PREVIOUS_DISTRICT.end.y,PREVIOUS_DISTRICT.end.y+12.0,z)
		var dressed:=lerpf(value,path.y,entry*(1.0-smoothstep(path.z,path.z+4.6,path.x)))
		var rest_distance:=p.distance_to(Vector2(HIGHLAND_STOP.x,HIGHLAND_STOP.z))
		return lerpf(dressed,HIGHLAND_STOP.y,1.0-smoothstep(8.0,13.0,rest_distance))
	if not RIDGE_BOUNDS.has_point(p) or channel.x<=5.0:return value
	return _ridge_grade(p,value,channel.x)

# Limit both the cut and the fill. A fixed 34 m blend produced walls where
# the old mountainside differed from the lane by >50 m. Each surveyed strip
# or flat pad constrains the bank; take their envelope rather than switching
# abruptly between two nearest elevations at a bend. Ease the first 2 m.
static func _bank_rise(metres:float) -> float:
	if metres<=0.0:return 0.0
	return 0.72*(metres-1.0 if metres>=2.0 else metres*metres*.25)

static func _ridge_grade(p:Vector2,ground:float,water_distance:float) -> float:
	var top:=INF
	var bottom:=-INF
	var nearest:=INF
	var level:=ground
	var verge:=INF
	for segment in _nearby(_ridge_cells,p):
		var a:Vector3=segment[0]
		var b:Vector3=segment[1]
		var hit:=_segment(p,a,b)
		var y:=lerpf(a.y,b.y,hit.y)
		var margin:=hit.x-float(segment[2])
		var rise:=_bank_rise(margin)
		top=minf(top,y+rise)
		bottom=maxf(bottom,y-rise)
		if hit.x<nearest:
			nearest=hit.x
			level=y
			verge=margin
	for stop in RIDGE_STOPS:
		var center:Vector3=stop.position
		var margin:=p.distance_to(Vector2(center.x,center.z))-6.0
		var rise:=_bank_rise(margin)
		top=minf(top,center.y+rise)
		bottom=maxf(bottom,center.y-rise)
		if margin<verge:
			level=center.y
			verge=margin
	# The natural eastern flank already climbs eastwards. Match that rise
	# progressively to preserve the high crest rather than carve it away.
	top+=.16*maxf(0.0,p.x-520.0)
	var bank:=maxf(bottom,minf(ground,top))
	var graded:=lerpf(level,bank,smoothstep(0.0,1.0,verge))
	# Widen the entry blend away from the spring to avoid a sharp seam on
	# the eastern flank. No grading along the stream or the old approach.
	var end_z:=1810.0+.95*maxf(0.0,p.x-508.0)
	var blend:=smoothstep(RIDGE_ENTRY_Z,end_z,p.y)*smoothstep(5.0,10.0,water_distance)
	return lerpf(ground,graded,blend)

static func bridge_coordinates(x:float,z:float,definition:Dictionary=BRIDGES[0]) -> Vector2:
	var center:Vector3=definition.center
	var direction:Vector3=definition.direction
	var axis:=Vector2(direction.x,direction.z).normalized()
	var d:=Vector2(x-center.x,z-center.z)
	return Vector2(d.dot(Vector2(axis.y,-axis.x)),d.dot(axis))

static func bridge_deck(x:float,z:float) -> float:
	for definition:Dictionary in BRIDGES:
		var local:=bridge_coordinates(x,z,definition)
		var direction:Vector3=definition.direction
		if absf(local.x)<3.8 and absf(local.y)<float(definition.length)*.5:
			return float(definition.center.y)+local.y*direction.y/Vector2(direction.x,direction.z).length()
	return -INF

static func walk_height(x:float,z:float) -> float:
	return maxf(height(x,z),bridge_deck(x,z))

static func normal(x: float,z: float,r := 0.3) -> Vector3:
	return Vector3(height(x-r,z)-height(x+r,z),2.0*r,height(x,z-r)-height(x,z+r)).normalized()

static func biome(x: float,z: float) -> StringName:
	if LEGACY_BOUNDS.has_point(Vector2(x,z)): return &"shore"
	if Vector2(x+380,z-718).length()<100.0: return &"orchard"
	if stream_sample(x,z).x<22.0: return &"riparian"
	if x>250 and z>1250 and z<1510: return &"pasture"
	if z>PREVIOUS_DISTRICT.end.y and Vector2(x,z).distance_squared_to(Vector2(HIGHLAND_STOP.x,HIGHLAND_STOP.z))<72.0*72.0:
		return &"pasture"
	if absf(x)>530 or z>1800: return &"mountain"
	return &"meadow"

static func surface(at: Vector3) -> StringName:
	if LEGACY_BOUNDS.has_point(Vector2(at.x,at.z)): return Shore.surface(at)
	var water:=water_height(at.x,at.z)
	if is_finite(water) and at.y<water+.12:return &"water"
	if at.x>=CHASHMASOR_SCHOOL.entrance.x-.05 and at.x<=CHASHMASOR_SCHOOL.road_link.x and absf(at.z-CHASHMASOR_SCHOOL.position.z)<1.05:
		return &"gravel"
	if at.x>=CHASHMASOR_PUBLIC_RECEPTION.road_link.x and at.x<=CHASHMASOR_PUBLIC_RECEPTION.entrance.x+.05 and absf(at.z-CHASHMASOR_PUBLIC_RECEPTION.position.z)<.95:
		return &"gravel"
	var hospital_turn: Vector3=CHASHMASOR_HOSPITAL.approach_turn
	var hospital_road: Vector3=CHASHMASOR_HOSPITAL.road_link
	if at.x>=hospital_turn.x-.78 and at.x<=hospital_road.x and absf(at.z-hospital_turn.z)<1.02: return &"gravel"
	if at.x>=255 and at.x<=302 and at.z>=1482 and at.z<=1572:
		var ground:=Vector2(at.x,at.z)
		for walk in CHASHMASOR_WALKS:
			if Geometry2D.get_closest_point_to_segment(ground,walk[0],walk[1]).distance_to(ground)<1.15:
				return &"gravel"
	var road:=street_sample(at.x,at.z)
	if road.x<road.z: return &"gravel"
	return &"ground"

static func points() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for site in VILLAGES:
		result.append({"id":site.id,"name":site.name,"position":Vector3(site.center.x,site.level,site.center.y)})
		result.append({"id":str(site.id)+"_service","name":site.service_name,"position":Vector3(site.community.x,site.level,site.community.y)})
		for home in site.homes: result.append({"id":home.id,"name":home.name,"position":Vector3(home.center.x,site.level,home.center.y)})
	result.append(CHASHMASOR_SCHOOL.duplicate(true))
	result.append(CHASHMASOR_PUBLIC_RECEPTION.duplicate(true))
	result.append(CHASHMASOR_HOSPITAL.duplicate(true))
	result.append(CHASHMASOR_BAZAAR.duplicate(true))
	result.append(CHASHMASOR_PHARMACY.duplicate(true))
	result.append(CHASHMASOR_SHOP.duplicate(true))
	for place in LANDMARKS: result.append(place.duplicate(true))
	return result

static func road_path(from: Vector3,to: Vector3) -> Array[Vector3]:
	# Dijkstra over the actual published road graph, with nearest-segment insertion.
	var vertices: Array[Vector3]=[]
	var edges: Dictionary={}
	# The visitor street closes a former dead-end from the upper meadow.
	# Split only the in-memory walking graph, not the terrain control points.
	var connector:Dictionary=CHASHMASOR_STREETS[2]
	var junction:Vector3=connector.points[0]
	for road in ROADS+[connector]:
		var previous:=-1
		var chain:Array=road.points
		if road.id=="valley":
			chain=chain.duplicate()
			chain.insert(chain.size()-1,junction)
		for point: Vector3 in chain:
			var index:=vertices.find(point)
			if index<0: index=vertices.size();vertices.append(point);edges[index]=[]
			if previous>=0:
				edges[previous].append(index);edges[index].append(previous)
			previous=index
	var anchors: Array[int]=[]
	for endpoint in [from,to]:
		var nearest:=INF
		var segment:=Vector2i(-1,-1)
		var point:=Vector3.ZERO
		for a: int in edges.keys():
			for b: int in edges[a]:
				var hit:=_segment(Vector2(endpoint.x,endpoint.z),vertices[a],vertices[b])
				if hit.x<nearest:
					nearest=hit.x;segment=Vector2i(a,b);point=vertices[a].lerp(vertices[b],hit.y)
		var idx:=vertices.size()
		vertices.append(point);edges[idx]=[segment.x,segment.y]
		edges[segment.x].erase(segment.y);edges[segment.y].erase(segment.x)
		edges[segment.x].append(idx);edges[segment.y].append(idx);anchors.append(idx)
	var costs: Dictionary={anchors[0]:0.0}
	var previous: Dictionary={}
	var queue: Array[int]=[anchors[0]]
	while not queue.is_empty():
		queue.sort_custom(func(a,b):return costs[a]<costs[b])
		var at: int=queue.pop_front()
		if at==anchors[1]: break
		for next: int in edges[at]:
			var cost: float=costs[at]+vertices[at].distance_to(vertices[next])
			if not costs.has(next) or cost<costs[next]:
				costs[next]=cost;previous[next]=at
				if next not in queue: queue.append(next)
	var path: Array[Vector3]=[to]
	var cursor:=anchors[1]
	while cursor!=anchors[0] and previous.has(cursor):
		path.push_front(vertices[cursor]);cursor=previous[cursor]
	path.push_front(vertices[anchors[0]])
	path.push_front(from)
	# Do not introduce a new instruction on a straight-through old itinerary.
	var split:=path.find(junction)
	if split>0 and split<path.size()-1 and path[split-1].x==junction.x and path[split+1].x==junction.x:
		path.remove_at(split)
	return path
