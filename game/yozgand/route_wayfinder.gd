extends PanelContainer
## Private visit only. Bearing to a nearby mapped point, not GPS, routing
## through yards, or access to phone location. Frees with the visit UI.
const ARROWS:=["↑","↗","→","↘","↓","↙","←","↖"]
const ORIENTATION_DATA: JSON = preload("orientation.json")
const ORIENTATION_GUIDE: Script = preload("region_orientation.gd")
static var _orientation_guide: RefCounted
static var _orientation_checked := false
var corridor:Node3D
var visitor:Node3D
var civic:Node3D
var title:Label
var caption:Label
var wait:=0.
var _screen:=Vector2.ZERO
var _compact:=false

func set_compact(value:bool)->void:
	_compact=value
	caption.visible=not value
	_layout()

func setup(route:Node3D,actor:Node3D,district:Node3D=null)->void:
	corridor=route;visitor=actor;civic=district
	visible=is_instance_valid(corridor) and is_instance_valid(visitor)
	wait=0.

func _ready()->void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	var style:=StyleBoxFlat.new()
	style.bg_color=Color(.07,.095,.10,.86);style.set_corner_radius_all(8)
	style.content_margin_left=13.;style.content_margin_right=13.;style.content_margin_top=6.;style.content_margin_bottom=6.
	add_theme_stylebox_override("panel",style)
	var col:=VBoxContainer.new();col.mouse_filter=Control.MOUSE_FILTER_IGNORE;col.add_theme_constant_override("separation",0);add_child(col)
	title=Label.new();caption=Label.new()
	for l:Label in [title,caption]:
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;l.mouse_filter=Control.MOUSE_FILTER_IGNORE
		l.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;col.add_child(l)
	title.add_theme_font_size_override("font_size",17)
	title.add_theme_color_override("font_color",Color("#fff3cd"))
	caption.add_theme_font_size_override("font_size",13)
	caption.add_theme_color_override("font_color",Color("#e2e7de"))
	_layout()

func _layout()->void:
	_screen=get_viewport_rect().size
	var w:=minf(maxf(120.,_screen.x-18.),280.)
	anchor_left=.5;anchor_right=.5;anchor_top=0.;anchor_bottom=0.
	offset_left=-w*.5;offset_right=w*.5
	offset_top=17. if _compact and _screen.x>=420. else (70. if _screen.x<780. else 17.)
	offset_bottom=offset_top+(34. if _compact else 52.)

func _process(dt:float)->void:
	if not is_instance_valid(visitor) or not is_instance_valid(corridor):
		hide();return
	if not is_visible_in_tree():return
	wait-=dt
	if wait>0.:return
	wait=.25
	if _screen!=get_viewport_rect().size:_layout()
	var f:Vector3=-visitor.global_basis.z
	var cam:=visitor.get_viewport().get_camera_3d()
	if is_instance_valid(cam):f=-cam.global_basis.z
	var p:=visitor.global_position
	var in_civic:=is_instance_valid(civic) and civic.has_method("contains_position") and bool(civic.call("contains_position",p))
	var lines:=labels_for(corridor,p,f,in_civic)
	title.text=lines[0];caption.text=lines[1]

static func _arrow(dir:Vector2,facing:Vector2)->String:
	if dir.length_squared()<.04:return "•"
	var front:=facing.normalized()
	if front.length_squared()<.1:front=Vector2.UP
	var right:=Vector2(-front.y,front.x)
	return ARROWS[posmod(roundi(atan2(dir.dot(right),dir.dot(front))/(PI*.25)),8)]

static func _distance(m:float)->String:
	if m>=1000.:return ("%.1f км"%(m/1000.)).replace(".",",")
	return "%d м"%maxi(0,roundi(m))

static func _mapped_title(s: float, fallback: String) -> String:
	if not _orientation_checked:
		_orientation_checked = true
		var guide: RefCounted = ORIENTATION_GUIDE.new()
		if ORIENTATION_DATA.data is Dictionary and guide.setup(ORIENTATION_DATA.data):
			_orientation_guide = guide
	if is_instance_valid(_orientation_guide):
		var mapped: String = _orientation_guide.road_title_at(s)
		if not mapped.is_empty():
			return mapped
	return fallback

static func labels_for(route:Node3D,p:Vector3,forward:Vector3,in_civic:bool=false)->PackedStringArray:
	var xz:=Vector2(p.x,p.z);var face:=Vector2(forward.x,forward.z)
	var pos:Vector3=route.nearest(xz)
	var city:Vector3=route.point_at(route.length_m)
	var city_d:=xz.distance_to(Vector2(city.x,city.z))
	if in_civic or (pos.is_finite() and city_d<=12. and pos.x>route.length_m-15.):
		return ["Шаҳраки Панҷ · расидед","Ҷойҳои ҷамъиятӣ · тарҳи OROM"]
	if not pos.is_finite() or pos.z>120.:
		var start:Vector3=route.point_at(0.);var d:=Vector2(start.x,start.z)-xz
		return ["%s  Оғози роҳ · %s"%[_arrow(d,face),_distance(d.length())],"Назди масҷиди Ёзғанд · бо хатти рост"]
	if pos.z>10.:
		var join:Vector3=route.point_at(pos.x);var d:=Vector2(join.x,join.z)-xz
		return ["%s  Ба роҳи Панҷ · %s"%[_arrow(d,face),_distance(d.length())],"То нуқтаи роҳ бо хатти рост"]
	var target:Vector3=route.point_at(minf(route.length_m,pos.x+24.));var d:=Vector2(target.x,target.z)-xz
	var label:="Кӯчаи деҳа"
	if pos.x>=route.highway_stations.x and pos.x<=route.highway_stations.y:label="РБ08"
	elif pos.x>route.highway_stations.y:label="Кӯчаҳои Панҷ"
	return ["%s  Панҷ · %s"%[_arrow(d,face),_distance(route.length_m-pos.x)],_mapped_title(pos.x,label)+" · аз рӯи роҳ"]
