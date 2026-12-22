extends SceneTree
const Weather:=preload("res://game/yozgand/room_weather.gd")
var n:=0
var bad:=0
func check(v:bool,t:String)->void:
	n+=1
	if not v:bad+=1;printerr("FAIL ",t)
func _initialize()->void:
	var a:=Weather.new();var b:=Weather.new()
	check(a.amounts(-1)==Vector2.ZERO and b.amounts(NAN)==Vector2.ZERO,"invalid clock dry")
	var distinct:={};var periods:=0;var safe_ticks:=0;var peak_rain:=0.;var peak_wet:=0.
	for k in 18:
		var base:float=a.START+float(k)*a.CYCLE
		b.amounts(base+421.);a.amounts(base)
		var start:float=a.begins;var length:float=a._span
		check(start>=210. and start<=400. and b.begins==start,"bounded deterministic start "+str(k))
		check(length>=38. and length<=64. and b._drying==a._drying,"same shower and dry length")
		distinct[roundi(start)]=true
		for j in range(0,int(a.CYCLE),2):
			var t:=base+float(j);var v:=a.amounts(t)
			if v!=b.amounts(t) or v.x<0. or v.x>1. or v.y<0. or v.y>1.:bad+=1;break
			safe_ticks+=1
			peak_wet=maxf(v.y,peak_wet);peak_rain=maxf(v.x,peak_rain)
		check(a.amounts(base+start-1.)==Vector2.ZERO and a.amounts(base+start+length+12.).x==0. and a.amounts(base+start+length+12.).y>.4 and a.amounts(base+a.CYCLE-.01)==Vector2.ZERO,"dry → rain → drying → dry")
		periods+=1
	check(distinct.size()>10 and periods==18 and safe_ticks==7470 and peak_wet>.82 and peak_rain>.82,"18 varying windows, 7,470 pairs including late visitors")
	a.free();b.free()
	print("ROOM_WEATHER_CALENDAR ",n-bad,"/",n," matched=",safe_ticks);quit(1 if bad else 0)
