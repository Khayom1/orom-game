extends RefCounted
## A bounded pixel workload for automatic mobile presets. UI stays native.
## This is a quality policy, not a GPU benchmark or a hardware FPS guarantee.
const BASE_SCALES:=[0.68,0.85,1.0]
const SHORT_EDGES:=[540.0,720.0]
const LONG_EDGES:=[1200.0,1600.0]

static func limits(framebuffer:Vector2i,quality:int,adaptive:bool)->Dictionary:
	var q:=clampi(quality,0,2)
	var ceiling:float=BASE_SCALES[q]
	var valid:=framebuffer.x>0 and framebuffer.y>0
	var bounded:=adaptive and q<2 and valid
	if bounded:
		var short_edge:=float(mini(framebuffer.x,framebuffer.y))
		var long_edge:=float(maxi(framebuffer.x,framebuffer.y))
		ceiling=minf(ceiling,minf(SHORT_EDGES[q]/short_edge,LONG_EDGES[q]/long_edge))
	# Never push a viewport above its new ceiling through the old0.60 floor.
	# A high-resolution display already at its720/540p budget is not reduced
	# further solely because a slow CPU cannot meet the requested frame cap.
	var floor_scale:=minf(0.60,ceiling)
	return {"ceiling":ceiling,"floor":floor_scale,"bounded":bounded,
		"quality":q,"framebuffer":[framebuffer.x,framebuffer.y],
		"maximum_short_edge":int(SHORT_EDGES[q]) if bounded else 0,
		"maximum_long_edge":int(LONG_EDGES[q]) if bounded else 0,
		"scope":"Automatic preset pixel budget; native UI and manual/High ceilings retained. No measured-FPS claim."}

static func resize_scale(current:float,old_ceiling:float,budget:Dictionary,reset:bool)->float:
	var ceiling:float=budget.ceiling
	if reset:return ceiling
	# Keep the adaptive quality fraction when the output surface changes.
	var fraction:=clampf(current/maxf(old_ceiling,.0001),0.0,1.0)
	return clampf(fraction*ceiling,float(budget.floor),ceiling)

static func estimated_pixels(framebuffer:Vector2i,scale_factor:float)->Vector2i:
	return Vector2i(maxi(1,int(framebuffer.x*scale_factor)),maxi(1,int(framebuffer.y*scale_factor)))
