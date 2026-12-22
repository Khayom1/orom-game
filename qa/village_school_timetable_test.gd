extends SceneTree
## Named teachers and students use the actual village schedule on successive days.
const Schedule := preload("res://game/people/district_schedule.gd")
const Campus := preload("res://game/people/village_classroom.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var campus := Campus.new()
	root.add_child(campus)
	var pupil: Dictionary = {}
	var teachers: Array[Dictionary] = []
	for person: Dictionary in Schedule.PEOPLE.data:
		if person.id in ["p012_n01", "p027_n01"]:
			teachers.append(person)
		if pupil.is_empty() and person.school == campus.TARGET:
			pupil = person
	if pupil.is_empty() or teachers.size() != 2:
		printerr("Missing one of the canonical school residents.")
		quit(1)
		return
	campus.bound = true
	campus.presentation[pupil.id] = {"seat": 0}
	var matching := 0
	var pupils_matching := 0
	var boundary := 0
	for day in [-1, 0, 1]:
		for minute in range(480, 720):
			var stamp: int = day * 1440 + minute
			var student: Dictionary = campus.duty(pupil, {}, stamp)
			var want_lesson := (minute - 480) % 50 < 41
			pupils_matching += int(student.site == "y_school" and student.activity == ("village_lesson" if want_lesson else "village_study_break"))
			for teacher in teachers:
				var active: Dictionary = Schedule.at(teacher, stamp)
				matching += int(active.get("site") == "y_school" and active.get("activity") == ("teach" if want_lesson else "school_break"))
		for minute in [479, 720]:
			var stamp: int = day * 1440 + minute
			var student: Dictionary = campus.duty(pupil, {}, stamp)
			boundary += int(student.activity == ("village_gate" if minute == 479 else "village_dismissal"))
	print("VILLAGE_TEACHERS_SYNC ", matching, "/1440; PUPIL_LESSONS ", pupils_matching, "/720; PUPIL_BOUNDARIES ", boundary, "/6")
	campus.queue_free()
	await process_frame
	quit(0 if matching == 1440 and pupils_matching == 720 and boundary == 6 else 1)
