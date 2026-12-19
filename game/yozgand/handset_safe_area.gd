extends RefCounted
## Fullscreen district uses canvas_items/expand. iOS reports a physical-pixel
## screen rectangle; the root HUD and its full-screen subviewport use logical units.
static func project(canvas:Vector2,screen:Rect2i,clear:Rect2i)->Rect2:
	var full:=Rect2(Vector2.ZERO,canvas)
	if not screen.has_area() or canvas.x<=0 or canvas.y<=0:return full
	var cut:=screen.intersection(clear)
	if not cut.has_area():return full
	var ratio:=canvas/Vector2(screen.size)
	return Rect2(Vector2(cut.position-screen.position)*ratio,Vector2(cut.size)*ratio)

static func bounds(canvas:Vector2)->Rect2:
	if OS.get_name()!="iOS":return Rect2(Vector2.ZERO,canvas)
	var screen:=Rect2i(DisplayServer.screen_get_position(),DisplayServer.screen_get_size())
	return project(canvas,screen,DisplayServer.get_display_safe_area())
