extends RefCounted
## Additive QA receipt admission, never an engine or coordination permission.
## Godot consumes some engine flags, so OS.get_cmdline_args() cannot prove the
## absence of --fixed-fps. The parent controller retains the exact argv it
## actually executes; this helper binds its immutable launch bytes to the QA
## report. The parent independently checks this binding after process release.

static func read_manifest(gate: String, script: String, run_tag: String, source: String,
		manifest_path: String, report_path: String, progress_path: String) -> Dictionary:
	var result: Dictionary = {"ok": false, "error": "", "path": manifest_path, "sha256": ""}
	if source.length() != 40:
		result.error = "An exact lowercase40-character source commit is required"
		return result
	for index in source.length():
		var code: int = source.unicode_at(index)
		if not ((code >= 48 and code <= 57) or (code >= 97 and code <= 102)):
			result.error = "Source commit contains a non-hexadecimal character"
			return result
	if not manifest_path.is_absolute_path() or not FileAccess.file_exists(manifest_path):
		result.error = "A real absolute parent launch manifest is required"
		return result
	var file: FileAccess = FileAccess.open(manifest_path, FileAccess.READ)
	if file == null:
		result.error = "Parent launch manifest cannot be read"
		return result
	if file.get_length() <= 0 or file.get_length() > 262144:
		file.close()
		result.error = "Parent launch manifest exceeds the bounded admission size"
		return result
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		result.error = "Parent launch manifest is not a JSON object"
		return result
	var plan: Dictionary = parsed
	var timing: String = "fixed60" if gate == "herd-spacing" else "ordinary60"
	if not gate in ["herd-spacing", "herd-vehicle"] or str(plan.get("source_commit", "")) != source or str(plan.get("run_tag", "")) != run_tag or str(plan.get("gate", "")) != gate or str(plan.get("fixture_script", "")) != script or str(plan.get("timing_mode", "")) != timing:
		result.error = "Parent launch identity does not match this exact new fixture"
		return result
	if str(plan.get("report_path", "")) != report_path or str(plan.get("progress_path", "")) != progress_path or str(plan.get("output_dir", "")).path_join("launch.json") != manifest_path:
		result.error = "Parent launch report, progress or receipt path differs"
		return result
	if str(plan.get("engine_sha256", "")) != FileAccess.get_sha256(OS.get_executable_path()):
		result.error = "Executed engine does not match the parent launch hash"
		return result
	var raw_argv: Variant = plan.get("native_argv", null)
	if not raw_argv is Array:
		result.error = "Parent launch argv is not an array"
		return result
	var argv: Array = raw_argv
	for item: Variant in argv:
		if not item is String:
			result.error = "Parent launch argv contains a non-string entry"
			return result
	var separator: int = argv.find("--")
	if argv.is_empty() or str(argv[0]).simplify_path() != OS.get_executable_path().simplify_path() or separator < 1 or argv.count("--") != 1:
		result.error = "Parent launch executable or argument boundary is invalid"
		return result
	var options: Dictionary = {}
	var cursor := 1
	while cursor < separator:
		var flag: String = argv[cursor]
		if options.has(flag):
			result.error = "Parent launch duplicates an engine option"
			return result
		if flag == "--headless":
			options[flag] = true
			cursor += 1
		elif flag in ["--path", "--script", "--fixed-fps", "--max-fps"] and cursor + 1 < separator:
			options[flag] = argv[cursor + 1]
			cursor += 2
		else:
			result.error = "Parent launch includes an unreviewed engine option"
			return result
	var project_path: String = ProjectSettings.globalize_path("res://").trim_suffix("/").simplify_path()
	var required_flag: String = "--fixed-fps" if timing == "fixed60" else "--max-fps"
	var forbidden_flag: String = "--max-fps" if timing == "fixed60" else "--fixed-fps"
	if options.size() != 4 or options.get("--headless", false) != true or str(options.get("--path", "")).trim_suffix("/").simplify_path() != project_path or str(options.get("--script", "")) != script or str(options.get(required_flag, "")) != "60" or options.has(forbidden_flag):
		result.error = "Parent launch does not use the exact reviewed path/script/timing mode"
		return result
	var expected: Array[String] = ["--fauna-quality-run=" + run_tag,
		"--fauna-quality-source=" + source, "--fauna-quality-launch=" + manifest_path]
	var user_args: Array = argv.slice(separator + 1)
	if user_args.size() != expected.size():
		result.error = "Parent launch has unexpected or missing fixture arguments"
		return result
	for argument: String in expected:
		if user_args.count(argument) != 1:
			result.error = "Parent launch fixture argument identity differs"
			return result
	result.ok = true
	result.sha256 = FileAccess.get_sha256(manifest_path)
	result.timing_mode = timing
	result.native_argv = argv
	result.source_commit = source
	result.run_tag = run_tag
	result.gate = gate
	result.fixture_script = script
	return result
