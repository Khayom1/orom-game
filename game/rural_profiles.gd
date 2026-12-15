extends RefCounted
## Twelve authored adults, six households. Licensed meshes are reused openly;
## these are distinct simulation identities, not twelve newly recorded voices.
const PEOPLE := [
	{"id":"bog_rustam","name":"Рустам","site":"bogiston","home":"bog_home_01","family":"bog_family_01","relative":"bog_mavluda","relative_name":"Мавлуда","model":2,"voice":"daler","social":.61,"courage":.65,"job":"baker","job_name":"нонпаз"},
	{"id":"bog_mavluda","name":"Мавлуда","site":"bogiston","home":"bog_home_01","family":"bog_family_01","relative":"bog_rustam","relative_name":"Рустам","model":1,"voice":"farzona","social":.85,"courage":.59,"job":"shopkeeper","job_name":"фурӯшандаи дӯкони деҳа"},
	{"id":"bog_said","name":"Саид","site":"bogiston","home":"bog_home_02","family":"bog_family_02","relative":"bog_zebo","relative_name":"Зебо","model":4,"voice":"kamol","social":.48,"courage":.71,"job":"garden","job_name":"боғбон"},
	{"id":"bog_zebo","name":"Зебо","site":"bogiston","home":"bog_home_02","family":"bog_family_02","relative":"bog_said","relative_name":"Саид","model":3,"voice":"manizha","social":.73,"courage":.51,"job":"household","job_name":"нигоҳбони боғчаи хона"},
	{"id":"bog_aziz","name":"Азиз","site":"bogiston","home":"bog_home_03","family":"bog_family_03","relative":"bog_madina","relative_name":"Мадина","model":6,"voice":"firuz","social":.58,"courage":.75,"job":"garden","job_name":"боғбон"},
	{"id":"bog_madina","name":"Мадина","site":"bogiston","home":"bog_home_03","family":"bog_family_03","relative":"bog_aziz","relative_name":"Азиз","model":5,"voice":"nilufar","social":.82,"courage":.63,"job":"household","job_name":"нигоҳбони боғчаи хона"},
	{"id":"cha_somon","name":"Сомон","site":"chashmasor","home":"cha_home_01","family":"cha_family_01","relative":"cha_nigina","relative_name":"Нигина","model":2,"voice":"daler","social":.57,"courage":.76,"job":"mechanic","job_name":"устои деҳа"},
	{"id":"cha_nigina","name":"Нигина","site":"chashmasor","home":"cha_home_01","family":"cha_family_01","relative":"cha_somon","relative_name":"Сомон","model":1,"voice":"farzona","social":.87,"courage":.63,"job":"tea_host","job_name":"мизбони чойхона"},
	{"id":"cha_yusuf","name":"Юсуф","site":"chashmasor","home":"cha_home_02","family":"cha_family_02","relative":"cha_sitora","relative_name":"Ситора","model":4,"voice":"kamol","social":.67,"courage":.68,"job":"garden","job_name":"боғбон"},
	{"id":"cha_sitora","name":"Ситора","site":"chashmasor","home":"cha_home_02","family":"cha_family_02","relative":"cha_yusuf","relative_name":"Юсуф","model":3,"voice":"manizha","social":.79,"courage":.54,"job":"household","job_name":"нигоҳбони боғчаи хона"},
	{"id":"cha_jamshed","name":"Ҷамшед","site":"chashmasor","home":"cha_home_03","family":"cha_family_03","relative":"cha_firuza","relative_name":"Фирӯза","model":6,"voice":"firuz","social":.46,"courage":.72,"job":"garden","job_name":"боғбон"},
	{"id":"cha_firuza","name":"Фирӯза","site":"chashmasor","home":"cha_home_03","family":"cha_family_03","relative":"cha_jamshed","relative_name":"Ҷамшед","model":5,"voice":"nilufar","social":.76,"courage":.56,"job":"household","job_name":"нигоҳбони боғчаи хона"}
]
static func for_site(id: String) -> Array:
	return PEOPLE.filter(func(person): return person.site==id)
