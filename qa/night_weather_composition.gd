extends RefCounted
## QA-only composition of one separately reviewed weather patch into immutable
## night references. No production source or saved reference is rewritten.
const WEATHER_SHA := "50fea1d714e28db26fbfda02896e3aa24ad3e105a55fd49280bf1cdaafabd422"
const C670_SHA := "28c6ce09eef6c934b888df9a6ad7e5668dcc112f295873d889e0b0960901055c"
const STAR_SHA := "1756a035b5ec122578e7ca1a5506cd6f3f2358252c90761f36ee3219ac138ddc"
const REFERENCES := {
	"1fa4396bbf7d20f185cdc663c5e8a7f09539c767d4abac2aadf3e39cff7c91c3": "95b1ab7ec7b3fd1c045b7060bcf1d8f69fae30e0de6d16dbe5e7bf8ab68c07e5",
	STAR_SHA: "b1f79e5831a5b829f03283752764290bdb01aadde4bcae96631a80732019bf01"}
const ANCHOR := "uniform float mist = 0.0;\n"
const UNIFORM := "// Already linear: RGB matches Environment fog scattering; A is weather-only\n// exponential opacity at the authored horizon. Zero preserves every clear ray.\nuniform vec4 weather_haze = vec4(0.0);\n"
const OLD_RETURN := "    return mix(color, horizon * 0.8, mist * (1.0 - smoothstep(0.0, 0.63, y)));"
const NEW_RETURN := "    return mix(color, weather_haze.rgb, weather_haze.a);"
const INCLUDE := "#include \"res://shaders/lake_sky.gdshaderinc\""

const CALLER_SHAS := ["bb735066795321723305d71d3cb85eb342e47c0abbc77a316613858566d074ac",
	"340a569627bf5bfb63c9be8d2d06a0a5700c6253a43375187952b38a50f4e09c",
	"920863e89024aca4b34e1d30e51307053036f5c3849d84540a71889d06149c3b",
	"b41544b21d79e32f93c811703aec39e213bfb0b3e1d0e8c913eea5ad80f150fd"]

static func reject(reason: String) -> Dictionary:
	return {"valid": false, "reason": reason}

static func compose(reference: String, current: String, reference_sha: String) -> Dictionary:
	if not REFERENCES.has(reference_sha) or reference.sha256_text() != reference_sha:
		return reject("Immutable night reference identity is not the authorized original")
	var active := current.contains("weather_haze")
	var current_sha := current.sha256_text()
	if active:
		if current_sha != WEATHER_SHA or current.count(UNIFORM) != 1 or current.count(NEW_RETURN) != 1 or current.count("weather_haze") != 3 or current.contains(OLD_RETURN):
			return reject("Current weather patch is not the exact authorized source")
		if current.replace(UNIFORM, "").replace(NEW_RETURN, OLD_RETURN).sha256_text() != C670_SHA:
			return reject("Weather reversal changed an unrelated night-source byte")
	elif current_sha not in [C670_SHA, STAR_SHA]:
		return reject("Current uncomposed night source is not an authorized identity")
	var composed := reference
	if active:
		if reference.count(ANCHOR) != 1 or reference.count(OLD_RETURN) != 1 or reference.contains("weather_haze"):
			return reject("Reference weather insertion is missing or already duplicated")
		composed = reference.replace(ANCHOR, ANCHOR + UNIFORM).replace(OLD_RETURN, NEW_RETURN)
		if composed.sha256_text() != str(REFERENCES[reference_sha]):
			return reject("Composed reference differs from the two authorized literal changes")
		if composed.replace(UNIFORM, "").replace(NEW_RETURN, OLD_RETURN) != reference:
			return reject("Composed reference cannot recover all original bytes")
	return {"valid": true, "active": active, "reference_sha256": reference_sha,
		"current_sha256": current_sha, "compiled_include_sha256": composed.sha256_text(),
		"include_code": composed,
		"scope": "Same separately validated weather treatment on both night variants; original star/dither deltas are unchanged. This comparison does not approve the weather patch."}

static func metadata(composition: Dictionary) -> Dictionary:
	var result := composition.duplicate()
	result.erase("include_code")
	return result

static func reference_shader(caller: String, composition: Dictionary) -> Shader:
	if not bool(composition.get("valid", false)) or caller.count(INCLUDE) != 1 or caller.sha256_text() not in CALLER_SHAS:
		return null
	var include_code: String = str(composition.get("include_code", ""))
	if include_code.sha256_text() != str(composition.get("compiled_include_sha256", "")):
		return null
	# The exact raw fixture stays on disk. Inline its hash-checked composition
	# at the original include site, preserving the caller and every other byte.
	var shader := Shader.new()
	shader.code = caller.replace(INCLUDE, include_code)
	return shader

static func validate_optics(sky_value: Variant, water_value: Variant, expected: Variant) -> Dictionary:
	if not sky_value is Vector4 or not water_value is Vector4 or not expected is Vector4:
		return reject("Missing or incorrectly typed shared weather uniform")
	for value: Vector4 in [sky_value, water_value, expected]:
		if not is_finite(value.x) or not is_finite(value.y) or not is_finite(value.z) or not is_finite(value.w) or value.x < 0.0 or value.y < 0.0 or value.z < 0.0 or value.w < 0.0 or value.w > 1.0:
			return reject("Nonfinite or invalid shared weather optical value")
	if sky_value != expected or water_value != expected:
		return reject("Sky/water weather value differs from the captured common optical input")
	return {"valid": true, "active": true, "value": expected,
		"rgba": [expected.x, expected.y, expected.z, expected.w]}

static func observe(sky: ShaderMaterial, water: ShaderMaterial, active: bool) -> Dictionary:
	if not active: return {"valid": true, "active": false}
	var sky_value: Variant = sky.get_shader_parameter("weather_haze")
	return validate_optics(sky_value, water.get_shader_parameter("weather_haze"), sky_value)

static func restore(sky: ShaderMaterial, water: ShaderMaterial, contract: Dictionary) -> Dictionary:
	if not bool(contract.get("valid", false)):
		return reject("The climate's common weather input was not valid before switching shaders")
	if not bool(contract.get("active", false)): return {"valid": true, "active": false}
	var expected: Variant = contract.get("value")
	var valid := validate_optics(expected, expected, expected)
	if not valid.valid: return valid
	sky.set_shader_parameter("weather_haze", expected)
	water.set_shader_parameter("weather_haze", expected)
	return validate_optics(sky.get_shader_parameter("weather_haze"), water.get_shader_parameter("weather_haze"), expected)
