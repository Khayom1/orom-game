extends SceneTree
## Portable Linux fixtures only: no UIKit, actual hotspot, microphone or hardware claims.
const LAN=preload("res://game/yozgand/district_lan.gd")
const Shell=preload("res://game/yozgand/district_main.gd")
const Safe=preload("res://game/yozgand/handset_safe_area.gd")
const Controls=preload("res://game/yozgand/visit_controls.gd")
var passed:=0
var total:=0
func check(ok:bool,reason:String)->void:
	total+=1
	if ok:passed+=1
	else:printerr("IOS_PORTABILITY_FAIL ",reason)

func _initialize()->void:run.call_deferred()
func run()->void:
	var apple:Array=[{"name":"en2","addresses":["10.1.1.2"]},{"name":"en0","addresses":["192.168.1.4"]},{"name":"pdp_ip0","addresses":["10.0.0.51"]},{"name":"awdl0","addresses":["169.254.4.5"]}]
	check(LAN._choose_lan_address(apple,"iOS")=="192.168.1.4","Wi-Fi preferred")
	apple[1].addresses=["169.254.4.5"];apple.append({"name":"bridge100","addresses":["172.20.10.1"]})
	check(LAN._choose_lan_address(apple,"iOS")=="172.20.10.1","hotspot bridge over self-assigned Wi-Fi")
	check(LAN._choose_lan_address([{"name":"awdl0","addresses":["169.254.4.1"]},{"name":"pdp_ip0","addresses":["10.0.0.12"]}],"iOS")=="","no eligible host interface")
	check(LAN._choose_lan_address([{"name":"wlan0","addresses":["192.168.4.2"]},{"name":"eth0","addresses":["10.0.0.4"]}],"Android")=="192.168.4.2","Android baseline")
	check(Shell.is_handset_os("Android") and Shell.is_handset_os("iOS") and not Shell.is_handset_os("Linux"),"shared mobile performance profile")
	check(LAN.VERSION=="orom-panj-yozgand/11" and LAN.PORT==27842,"unchanged wire and UDP port")
	var screen:=Rect2i(0,0,2340,1080)
	var logical:=Vector2(1560,720)
	check(Safe.project(logical,screen,screen)==Rect2(Vector2.ZERO,logical),"unobstructed display")
	check(Safe.project(logical,screen,Rect2i())==Rect2(Vector2.ZERO,logical),"unavailable on headless")
	var safe:=Safe.project(logical,screen,Rect2i(120,0,2100,1020))
	check(safe==Rect2(80,0,1400,680),"physical to logical cutout and home inset")
	var c:=Controls.new();root.add_child(c);c.has_handset=true
	var full:=c.viewport_size();c._safe=Rect2(Vector2(80,0),full-Vector2(160,40))
	var base:Dictionary
	for driving in [false,true]:
		c.vehicle_mode=driving;c.driver_controls=driving
		base=c.action_centers()
		for key in base:
			var v:Vector2=base[key];var r:float=(38. if key in [&"phone",&"camera"] else 45.)*c.control_scale()
			check(c._safe.encloses(Rect2(v-Vector2.ONE*r,Vector2.ONE*r*2)),"touch hit circle "+str(key))
	c.free()
	print("IOS_PORTABILITY_FIXTURES ",passed,"/",total)
	quit(0 if passed==total else 1)
