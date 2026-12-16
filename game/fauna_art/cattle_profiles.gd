extends RefCounted
## Role-neutral procedural conformation. Values in metres, −Z forward.
## These are plausible fictional morphs, not certified breeds or birth ages.
const ADULTS := [
	{"id":"amber_dun","frame":Vector3(.714,1.107,1.380),"chest":.55,"loin":.89,"hip":.92,"hump":.085,"dewlap":.205,"neck":.655,"head":.304,"ear":.225,"poll":.151,"horn":1,"horn_span":.286,"leg":.103,"tail":.75,
		"coat":Color("a46f47"),"light":Color("d9b98e"),"dark":Color("644331"),"pattern":0},
	{"id":"tall_pied","frame":Vector3(.778,1.306,1.558),"chest":.64,"loin":.80,"hip":1.05,"hump":.005,"dewlap":.084,"neck":.636,"head":.359,"ear":.180,"poll":.148,"horn":0,"horn_span":0.0,"leg":.117,"tail":.91,
		"coat":Color("dfdcd0"),"light":Color("eee7d8"),"dark":Color("3b3733"),"pattern":1},
	{"id":"chestnut_blaze","frame":Vector3(.852,1.223,1.578),"chest":.66,"loin":.99,"hip":.96,"hump":.029,"dewlap":.121,"neck":.699,"head":.363,"ear":.191,"poll":.176,"horn":2,"horn_span":.322,"leg":.134,"tail":.82,
		"coat":Color("88503b"),"light":Color("ead7bc"),"dark":Color("593a30"),"pattern":2},
	{"id":"dark_dorsal","frame":Vector3(.700,1.167,1.429),"chest":.62,"loin":.80,"hip":1.09,"hump":.051,"dewlap":.167,"neck":.642,"head":.323,"ear":.248,"poll":.144,"horn":3,"horn_span":.257,"leg":.111,"tail":.80,
		"coat":Color("565149"),"light":Color("b5a894"),"dark":Color("302b28"),"pattern":3}]
const CALVES := [
	{"id":"slim_grey","frame":Vector3(.348,.832,.850),"chest":.36,"loin":.84,"hip":.89,"hump":.008,"dewlap":.042,"neck":.588,"head":.215,"ear":.188,"poll":.103,"horn":0,"horn_span":0.0,"leg":.076,"tail":.489,
		"coat":Color("99968a"),"light":Color("bdb3a3"),"dark":Color("493e36"),"pattern":4},
	{"id":"ivory_cap","frame":Vector3(.446,.906,.982),"chest":.46,"loin":.94,"hip":.98,"hump":.000,"dewlap":.025,"neck":.574,"head":.250,"ear":.142,"poll":.126,"horn":4,"horn_span":.116,"leg":.082,"tail":.556,
		"coat":Color("ddc8aa"),"light":Color("efe1c9"),"dark":Color("87533c"),"pattern":5},
	{"id":"charcoal_socks","frame":Vector3(.375,.930,.940),"chest":.40,"loin":.78,"hip":.87,"hump":.016,"dewlap":.038,"neck":.630,"head":.247,"ear":.125,"poll":.111,"horn":0,"horn_span":0.0,"leg":.078,"tail":.585,
		"coat":Color("49443f"),"light":Color("ded7c9"),"dark":Color("322d29"),"pattern":6},
	{"id":"honey_patch","frame":Vector3(.470,.996,1.077),"chest":.54,"loin":.91,"hip":1.03,"hump":.018,"dewlap":.061,"neck":.602,"head":.289,"ear":.139,"poll":.135,"horn":4,"horn_span":.127,"leg":.093,"tail":.620,
		"coat":Color("b2754a"),"light":Color("ecd1a7"),"dark":Color("654738"),"pattern":7}]
const NAMES := [
	"body","back","chest","neck","head","jaw","tail_root","tail_mid","tail_tip","ear_l","ear_r",
	"fl_shoulder","fl_carpus","fl_fetlock","fl_hoof","fr_shoulder","fr_carpus","fr_fetlock","fr_hoof",
	"rl_hip","rl_stifle","rl_hock","rl_hoof","rr_hip","rr_stifle","rr_hock","rr_hoof"]
const PARENTS := [-1,0,1,2,3,4,1,6,7,4,4,2,11,12,13,2,15,16,17,1,19,20,21,1,23,24,25]
const ANKLES := [14,18,22,26]

static func get_profile(age: StringName, choice: int) -> Dictionary:
	if choice < 0 or choice >= 4 or age not in [&"adult",&"calf"]: return {}
	var p: Dictionary = (ADULTS if age==&"adult" else CALVES)[choice].duplicate(true)
	p.age = age
	return p

static func landmarks(p: Dictionary) -> Array[Vector3]:
	var dimensions: Vector3 = p.frame
	var w := dimensions.x
	var h := dimensions.y
	var l := dimensions.z
	var n: float = p.neck
	var head := Vector3(0,h*1.045,-l*n)
	var values: Array[Vector3] = [
		Vector3.ZERO,Vector3(0,h*.89,l*.102),Vector3(0,h*.82,-l*.348),
		Vector3(0,h*.967,-l*.441),head,head+Vector3(0,-h*.091,-.047),
		Vector3(0,h*.958,l*.502),Vector3(0,h*.958-float(p.tail)*.40,l*.572),
		Vector3(0,h*.958-float(p.tail)*.80,l*.605),
		head+Vector3(-float(p.poll)*.8,.021,.033),head+Vector3(float(p.poll)*.8,.021,.033)]
	for side: float in [-1,1]:
		var x := side*w*.276
		values.append_array([Vector3(x,h*.73,-l*.365),Vector3(x*1.032,h*.354,-l*.395),
			Vector3(x*1.045,h*.116,-l*.380),Vector3(x*1.052,h*.044,-l*.397)])
	for side: float in [-1,1]:
		var x := side*w*.294
		values.append_array([Vector3(x,h*.795,l*.357),Vector3(x*1.023,h*.601,l*.295),
			Vector3(x*1.058,h*.291,l*.505),Vector3(x*1.053,h*.044,l*.432)])
	return values

static func envelope(p: Dictionary) -> Dictionary:
	var d: Vector3 = p.frame
	# Planning dimensions only. A gameplay owner must validate actor capsules,
	# walls and pens separately; the art library never instantiates shapes.
	return {"body_center":Vector3(0,d.y*.66,d.z*.035),
		"body_half":Vector3(d.x*.5,d.y*.35,d.z*.52),
		"withers_m":d.y,"nominal_barrel_m":d.z,
		"hoof_anchors_y":0.0}
