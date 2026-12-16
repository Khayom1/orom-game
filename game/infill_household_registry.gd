extends RefCounted
## Compiled, auditable projection of the two linked pilot families. Android
## does not need the whole reference roster JSON in the export.
const HOUSEHOLDS := [
	{
		"id":"household_p021", "home_id":"bog_infill_01",
		"members": [
			{"id":"p021_n01","name":"Умеда","age_years":31,"life_stage":"adult","day_role":"orchard_work","routine":"paid_early"},
			{"id":"p021_n02","name":"Акрам","age_years":33,"life_stage":"adult","day_role":"gardening","routine":"garden"},
			{"id":"p021_n03","name":"Ҳамза","age_years":9,"life_stage":"child","day_role":"study","routine":"school_am"},
			{"id":"p021_n04","name":"Моҳинур","age_years":6,"life_stage":"child","day_role":"study","routine":"school_am"}
		]
	},
	{
		"id":"household_p022", "home_id":"bog_infill_02",
		"members": [
			{"id":"p022_n01","name":"Мавзунаи","age_years":45,"life_stage":"adult","day_role":"food_processing","routine":"paid_early"},
			{"id":"p022_n02","name":"Абдулазиз","age_years":47,"life_stage":"adult","day_role":"orchard_work","routine":"paid_early"},
			{"id":"p022_n03","name":"Ҳалим","age_years":73,"life_stage":"elder","day_role":"retired","routine":"retired"},
			{"id":"p022_n04","name":"Анвар","age_years":17,"life_stage":"adolescent","day_role":"study","routine":"school_pm"},
			{"id":"p022_n05","name":"Гесу","age_years":12,"life_stage":"adolescent","day_role":"study","routine":"school_am"},
			{"id":"p022_n06","name":"Нозима","age_years":7,"life_stage":"child","day_role":"study","routine":"school_am"}
		]
	}
]
