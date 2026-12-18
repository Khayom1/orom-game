extends Control
## Map shows the actual simulation route, not the old coast or handset GPS.
var land:Node3D
var player:Node3D
var route_points:=PackedVector2Array()
var bounds:=Rect2()

func setup(world:Node3D,walker:Node3D)->void:
	land=world;player=walker
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	if not is_instance_valid(land.corridor):return
	for i in range(0,land.corridor.frames.size(),4):
		var f:Vector3=land.corridor.frames[i]
		route_points.append(Vector2(f.x,f.z))
	var end:Vector3=land.corridor.point_at(land.corridor.length_m)
	route_points.append(Vector2(end.x,end.z))
	bounds=Rect2(route_points[0],Vector2.ZERO)
	for p in route_points:bounds=bounds.expand(p)
	bounds=bounds.grow(250.)
	queue_redraw()

func _pixel(p:Vector2)->Vector2:
	var scale:=minf((size.x-58.)/maxf(bounds.size.x,1.),(size.y-88.)/maxf(bounds.size.y,1.))
	return (p-bounds.get_center())*scale+size*.5

func _draw()->void:
	draw_rect(Rect2(Vector2.ZERO,size),Color("e9efe4"))
	if route_points.size()<2 or not is_instance_valid(player):return
	var line:=PackedVector2Array()
	for p in route_points:line.append(_pixel(p))
	draw_polyline(line,Color("a9bcab"),13.,true)
	draw_polyline(line,Color("33766d"),5.,true)
	var font:=get_theme_default_font()
	for id in [0,line.size()-1]:
		draw_circle(line[id],8.,Color("295951"),true,-1.,true)
		draw_string(font,line[id]+Vector2(13.,2.),"Ёзғанд" if id==0 else "Панҷ",HORIZONTAL_ALIGNMENT_LEFT,-1,21,Color("243240"))
	var dot:=_pixel(Vector2(player.global_position.x,player.global_position.z))
	draw_circle(dot,12.,Color.WHITE,true,-1.,true)
	draw_circle(dot,8.,Color("237cd9"),true,-1.,true)

func distance_text()->String:
	if not is_instance_valid(land.corridor):return "Роҳ ҳанӯз дастрас нест."
	var p:=Vector2(player.global_position.x,player.global_position.z)
	var near:Vector3=land.corridor.nearest(p)
	if not near.is_finite() or near.z>120.:return "Панҷ · Ба роҳи асосӣ наздик шавед."
	return "То Панҷ аз рӯи роҳ: %.2f км" % (maxf(0.,land.corridor.length_m-near.x)/1000.)
