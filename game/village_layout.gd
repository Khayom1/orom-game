extends RefCounted
## One world-space layout for grading, buildings, paths, households and the map.
## All values are metres; no existing beach/cabin anchor moves.
const LEVEL := 6.5
const NAV_REGION := Rect2i(-46, 108, 93, 94)
const CENTER := Vector2(0.0, 154.0)
const ROAD_RADIUS := 10.0
const ROAD_END := 28.0
const ROAD_HALF_WIDTH := 2.8
const HOMES := [
    {"id":"home_01", "name":"Хонаи Наврӯз ва Меҳрона", "center":Vector2(-26,132), "household":"family_01"},
    {"id":"home_02", "name":"Хонаи Фарҳод ва Ширин", "center":Vector2(26,132), "household":"family_02"},
    {"id":"home_03", "name":"Хонаи Баҳром ва Гулнора", "center":Vector2(-26,174), "household":"family_03"}
]
const COMMUNITY := Vector2(26,174)
const PARKING := [
    {"id":"family_01_car", "owner":"navruz", "home":"home_01", "at":Vector2(-17,132), "yaw":-PI/2, "color":Color(0.74,0.81,0.83)},
    {"id":"family_03_car", "owner":"bahrom", "home":"home_03", "at":Vector2(-17,174), "yaw":-PI/2, "color":Color(0.12,0.22,0.28)}
]

static func road_distance(x: float, z: float) -> float:
    var loop := absf(Vector2(x, maxf(absf(z-CENTER.y)-ROAD_END,0.0)).length()-ROAD_RADIUS)
    var approach := Vector2(x, z-clampf(z,76.0,116.0)).length()
    return minf(loop,approach)

static func points() -> Array[Dictionary]:
    var result: Array[Dictionary] = [
        {"id":"village", "name":"Деҳаи Сарбанд", "position":Vector3(0,LEVEL,154)},
        {"id":"teahouse", "name":"Чойхонаи деҳа", "position":Vector3(COMMUNITY.x,LEVEL,COMMUNITY.y)}
    ]
    for home in HOMES:
        result.append({"id":home.id, "name":home.name, "position":Vector3(home.center.x,LEVEL,home.center.y)})
    return result
