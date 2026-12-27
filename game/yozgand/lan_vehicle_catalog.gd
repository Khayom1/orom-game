extends RefCounted
## Wire numbers are append-only, never derived from a UI or Dictionary order.
const MODELS:=["opel_astra_g","toyota_corolla_s_2012","bmw_m5_cs","porsche_911_gt3_rs","daewoo_nexia","vaz_2107","lada_niva_4x4","mercedes_c_class_w202","mercedes_sprinter","uaz_452","izh_2715"]
const MAX_SERIAL:=65535
static func baseline(slot:int)->int:
	return 1 if slot==2 else 0
static func valid(tag:int)->bool:
	return tag>=0 and tag<=((MAX_SERIAL<<4)|15) and (tag&15)<MODELS.size()
static func next(previous:int,model:String)->int:
	var index:=MODELS.find(model)
	return -1 if index<0 else (((((previous>>4)+1)&MAX_SERIAL)<<4)|index)
