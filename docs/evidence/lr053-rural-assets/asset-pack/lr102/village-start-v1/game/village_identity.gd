extends RefCounted
## LR-098 presentation only. Save keys, home IDs, map IDs and LAN indices are
## deliberately not translated. The first display name is owner-exact.
const SARBAND := "Ёҳғанд"
const BOGISTON := "Чикал"
const CHASHMASOR := "Дебланд"
const SARBAND_SERVICE := "Чойхонаи " + SARBAND
const BOGISTON_SERVICE := "Нонвойхона ва дӯкони " + BOGISTON
const CHASHMASOR_SERVICE := "Устохона ва чойхонаи " + CHASHMASOR
const BOGISTON_FARM := "Хоҷагии " + BOGISTON

static func display_name(site_id: String) -> String:
	if site_id == "sarband":
		return SARBAND
	if site_id == "bogiston":
		return BOGISTON
	if site_id == "chashmasor":
		return CHASHMASOR
	return ""

static func service_sign(site_id: String, fallback: String) -> String:
	if site_id == "sarband":
		return SARBAND + "\nЧойхона"
	if site_id == "bogiston":
		return BOGISTON + "\nНонвойхона ва дӯкон"
	if site_id == "chashmasor":
		return CHASHMASOR + "\nУстохона ва чойхона"
	return fallback
