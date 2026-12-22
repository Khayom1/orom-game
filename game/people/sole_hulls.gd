extends RefCounted
## Precomputed heel, ball and toe skin vertices on the two shipped player
## models and the six LOD0 civil rigs. Bind-space anchors, not world metres;
## child scaling and foot rotation are applied by the real skeleton.
const SHOES={
	"F01M01":[[Vector3(0.1294,0.1596,-0.0032),Vector3(0.1302,0.1594,0.023),Vector3(0.13,0.1572,0.033),Vector3(0.1276,0.1538,-0.0216),Vector3(0.1026,0.0774,-0.0558),Vector3(0.1064,0.0768,0.0518),Vector3(0.0212,-0.084,-0.0274),Vector3(0.0244,-0.0836,0.0262),Vector3(0.0202,-0.087,-0.0136),Vector3(0.022,-0.0866,0.0152)],[Vector3(0.1302,0.1594,-0.023),Vector3(0.1294,0.1596,0.0032),Vector3(0.13,0.1572,-0.033),Vector3(0.1276,0.1538,0.0216),Vector3(0.1064,0.0768,-0.0518),Vector3(0.1026,0.0774,0.0558),Vector3(0.0244,-0.0836,-0.0262),Vector3(0.0212,-0.084,0.0274),Vector3(0.022,-0.0866,-0.0152),Vector3(0.0202,-0.087,0.0136)]],
	"F01M02":[[Vector3(0.1268,0.137,0.0022),Vector3(0.1278,0.1362,0.0238),Vector3(0.1254,0.1356,-0.01),Vector3(0.1268,0.1318,0.0308),Vector3(0.1004,0.0762,-0.0554),Vector3(0.1094,0.0838,0.0432),Vector3(0.0106,-0.0654,-0.0352),Vector3(0.0178,-0.0602,0.0296),Vector3(0.0082,-0.0686,-0.0264),Vector3(0.011,-0.0678,0.0136)],[Vector3(0.1278,0.1362,-0.0238),Vector3(0.1268,0.137,-0.0022),Vector3(0.1254,0.1356,0.01),Vector3(0.1268,0.1318,-0.0308),Vector3(0.1094,0.0838,-0.0432),Vector3(0.1004,0.0762,0.0554),Vector3(0.0178,-0.0602,-0.0296),Vector3(0.0106,-0.0654,0.0352),Vector3(0.011,-0.0678,-0.0136),Vector3(0.0082,-0.0686,0.0264)]],
	"F01M03":[[Vector3(0.0536,0.1568,-0.0146),Vector3(0.0496,0.1598,0.003),Vector3(0.0556,0.1544,0.0126),Vector3(0.06,0.143,0.0224),Vector3(0.0636,0.094,-0.0212),Vector3(0.0678,0.0916,0.0266),Vector3(0.0568,-0.0476,-0.001),Vector3(0.0598,-0.0428,0.0174),Vector3(0.0588,-0.0456,0.0118),Vector3(0.0502,-0.054,0.0002),Vector3(0.0514,-0.0534,0.008)],[Vector3(0.0496,0.1598,-0.003),Vector3(0.0536,0.1568,0.0146),Vector3(0.0556,0.1544,-0.0126),Vector3(0.06,0.143,-0.0224),Vector3(0.0678,0.0916,-0.0266),Vector3(0.0636,0.094,0.0212),Vector3(0.0598,-0.0428,-0.0174),Vector3(0.0568,-0.0476,0.001),Vector3(0.0588,-0.0456,-0.0118),Vector3(0.0514,-0.0534,-0.008),Vector3(0.0502,-0.054,-0.0002)]],
	"F01M04":[[Vector3(0.049,0.1288,-0.004),Vector3(0.05,0.1286,0.0122),Vector3(0.0532,0.1262,-0.0048),Vector3(0.054,0.1242,0.0186),Vector3(0.0548,0.095,-0.0252),Vector3(0.0576,0.0878,0.0238),Vector3(0.031,-0.0388,-0.0206),Vector3(0.0356,-0.033,0.0116),Vector3(0.0344,-0.036,0.0066),Vector3(0.025,-0.0434,-0.0198),Vector3(0.0276,-0.0426,0.0032)],[Vector3(0.0538,0.126,-0.0122),Vector3(0.049,0.1288,0.004),Vector3(0.0528,0.1248,0.0114),Vector3(0.054,0.1242,-0.0186),Vector3(0.0576,0.0878,-0.0238),Vector3(0.0548,0.095,0.0252),Vector3(0.0356,-0.033,-0.0116),Vector3(0.031,-0.0388,0.0206),Vector3(0.0344,-0.036,-0.0066),Vector3(0.0276,-0.0426,-0.0032),Vector3(0.025,-0.0434,0.0198)]],
	"F02M03":[[Vector3(0.1252,0.167,-0.0064),Vector3(0.126,0.1664,0.0052),Vector3(0.1292,0.1608,-0.0074),Vector3(0.13,0.158,0.0168),Vector3(0.128,0.1598,-0.017),Vector3(0.1292,0.1544,0.0264),Vector3(0.1042,0.0848,-0.0262),Vector3(0.1094,0.0834,0.0336),Vector3(0.0206,-0.0666,-0.015),Vector3(0.0286,-0.0626,0.02),Vector3(0.0136,-0.0712,0.0082),Vector3(0.0116,-0.0718,-0.0014)],[Vector3(0.126,0.1664,-0.0052),Vector3(0.1252,0.167,0.0064),Vector3(0.13,0.158,-0.0168),Vector3(0.1292,0.1608,0.0074),Vector3(0.1292,0.1544,-0.0264),Vector3(0.128,0.1598,0.017),Vector3(0.1094,0.0834,-0.0336),Vector3(0.1042,0.0848,0.0262),Vector3(0.0286,-0.0626,-0.02),Vector3(0.0206,-0.0666,0.015),Vector3(0.0136,-0.0712,-0.0082),Vector3(0.0116,-0.0718,0.0014)]],
	"F02M04":[[Vector3(0.1188,0.132,-0.0078),Vector3(0.1232,0.126,0.0132),Vector3(0.1226,0.1266,-0.0088),Vector3(0.1224,0.1238,0.0218),Vector3(0.1094,0.0894,-0.0236),Vector3(0.107,0.0784,0.029),Vector3(0.0074,-0.0584,-0.0256),Vector3(0.0162,-0.0536,0.016),Vector3(0.011,-0.0584,0.0032),Vector3(-0.0018,-0.0616,-0.0142),Vector3(0.0014,-0.0608,0.0054)],[Vector3(0.1232,0.126,-0.0132),Vector3(0.1188,0.132,0.0078),Vector3(0.1226,0.1266,0.0088),Vector3(0.1224,0.1238,-0.0218),Vector3(0.107,0.0784,-0.029),Vector3(0.1094,0.0894,0.0236),Vector3(0.0162,-0.0536,-0.016),Vector3(0.0074,-0.0584,0.0256),Vector3(0.011,-0.0584,-0.0032),Vector3(0.0014,-0.0608,-0.0054),Vector3(-0.0018,-0.0616,0.0142)]],
	"kamol":[[Vector3(0.1026,0.0896,0.037),Vector3(0.103,0.0958,-0.0618),Vector3(0.1012,-0.0484,0.0356),Vector3(0.1008,-0.0722,-0.0272),Vector3(0.0996,-0.0764,-0.0024)],[Vector3(0.1026,0.0894,-0.0376),Vector3(0.103,0.0932,0.0132),Vector3(0.103,0.0954,0.0616),Vector3(0.1012,-0.048,-0.0344),Vector3(0.0996,-0.0764,0.0024),Vector3(0.1008,-0.0722,0.0272)]],
	"player":[[Vector3(0.1012,0.0642,0.026),Vector3(0.103,0.0486,-0.059),Vector3(0.1014,-0.042,0.025),Vector3(0.0994,-0.0486,-0.0438),Vector3(0.0966,-0.067,-0.001),Vector3(0.0964,-0.065,-0.0252),Vector3(0.0718,-0.0912,-0.0102)],[Vector3(0.1012,0.0642,-0.026),Vector3(0.1014,-0.042,-0.025),Vector3(0.103,0.0486,0.059),Vector3(0.0966,-0.067,0.001),Vector3(0.0994,-0.0486,0.0438),Vector3(0.0718,-0.0912,0.0102),Vector3(0.0964,-0.065,0.0252)]],
}
static func markers(key:String,side:String)->Array:
	if not SHOES.has(key):return []
	return SHOES[key][0 if side=="L" else 1]
static func lowest(points:Array,frame:Transform3D,normal:Vector3)->Vector3:
	var local_normal:=frame.basis.transposed()*normal
	var best:=Vector3.ZERO;var depth:=INF
	for p:Vector3 in points:
		var h:=local_normal.dot(p)
		if h<depth:depth=h;best=p
	return frame*best

# A sole can straddle a road edge: even when its lowest vertex is on earth,
# the other end may cross elevated artwork. Sample the low heel/toe extrema;
# capped at two additional mesh-only samples (no extra physics casts).
static func edge_inset(actor:Node3D,road:RefCounted,points:Array,pose:Transform3D,center:Vector3,ground:Vector3,norm:Vector3)->float:
	if points.is_empty() or norm.y<.55 or not road.has_local_skin():return -INF
	var forward:=pose.basis.y.slide(norm).normalized()
	if forward.length_squared()<.5:return -INF
	var amount:=-INF
	for sign_:float in [-1.,1.]:
		var p:=lowest(points,pose,norm+forward*(sign_*.84))
		if Vector2(p.x-center.x,p.z-center.z).length_squared()<.0004:continue
		var base:=ground.y-(norm.x*(p.x-ground.x)+norm.z*(p.z-ground.z))/norm.y
		var top:float=road.skin_y(actor,Vector3(p.x,base,p.z))
		amount=maxf(amount,top-p.y)
	return amount
