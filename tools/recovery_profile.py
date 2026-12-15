#!/usr/bin/env python3
"""Fresh, source-bound 0.4/source16 coast reproduction; no historical-proof reuse.

Run on one Linux host with an actual X11 display, after the ORIGINAL source16
workflow succeeds. Local and GitHub Actions invocations have separate identities.
This controller never edits a product checkout's tracked
files, exports an APK, starts a soak, or claims Android/device performance.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import time
from zipfile import ZipFile, BadZipFile

BASELINE = "200f89d7a3a46e84c674d93ce3d2e8aedd45a401"
CURRENT = "1cefb799ad4b6519b02ead0aded31d546c5cdf31"
ORIGINAL_RUN = 49544759209
ORIGINAL_ATTEMPT = 1
WORKFLOW_ID = 453799921
REPOSITORY_ID = 1496545339
ENGINE_SHA256 = "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ENGINE_BUILD = "7d41c59c457bd5a245092b4e7eb2d833e3b3f8c3"
PREPARED_NAME = "orom-prepared-assets"
PREPARED_ROOTS = {"visual", "audio", "characters", "wildlife"}
MAX_ZIP_BYTES = 512 * 1024 * 1024
MAX_MEMBER_BYTES = 512 * 1024 * 1024
MAX_EXPANDED_BYTES = 2 * 1024 * 1024 * 1024
MAX_MEMBERS = 10000
PREVIEW_BYTES = 12 * 1024 * 1024
COMMON_VIEW = {"viewport": [1280, 720], "first_person": False,
               "yaw": 0.0, "pitch": -.18, "near": .075, "far": 240.0, "fov": 65.0,
               "projection": 0, "keep_aspect": 1, "h_offset": 0.0, "v_offset": 0.0}
VIEW_POSITION_TOLERANCE_METRES = .05
VIEW_AXIS_TOLERANCE_DEGREES = .5
PHYSICS_CLASSES = {"space_state_class": "GodotPhysicsDirectSpaceState3D",
                   "body_state_class": "GodotPhysicsDirectBodyState3D"}
ERRORS = re.compile(r"SCRIPT ERROR|Parse Error|Shader compilation failed|\bERROR:|ObjectDB instances leaked|resources still in use|Segmentation fault|Fatal signal", re.I)
CONTROLLER_FILES = ("tools/recovery_profile.py", "tests/test_recovery_profile.py", "docs/RECOVERY_PROFILE_16.md")
SCOPE = ("Fresh exact 0.4/source16 code with contemporary source16 prepared raw resources and fresh 4.6.3 imports. "
         "One-host sequential software Mobile inspection samples with EXTERNAL-ONLY common240m camera far plane "
         "(tracked baseline240m/current640m retained); Dummy audio, autosave and ambient/vehicle audio excluded. "
         "The original source16 CI profile remains its ordinary640m view. "
         "Not historical 0.4 APK/cache reconstruction, ordinary full-shipping CPU/audio cost, physical Android FPS, "
         "causal optimization attribution, battery, temperature, or an artistic approval.")


class Refusal(RuntimeError):
    pass


def require(condition, message):
    if not condition:
        raise Refusal(message)


def finite(value):
    return type(value) in (int, float) and math.isfinite(value)


def sha256(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def sha_bytes(value):
    return hashlib.sha256(value).hexdigest()


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def write_json(path, value):
    path = Path(path)
    temporary = path.with_name(path.name + ".tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2, allow_nan=False) + "\n", encoding="utf-8")
    temporary.replace(path)


def command(argv, timeout=120, *, env=None):
    completed = subprocess.run([str(x) for x in argv], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               timeout=timeout, env=env)
    require(completed.returncode == 0, "Command failed: " + str(argv[0]) + "\n" + completed.stderr.decode(errors="replace")[-3000:])
    return completed.stdout


def git(repo, *args):
    return command(["git", "-C", str(repo), *args])


def safe_path(name):
    require(isinstance(name, str), "Archive path is not text")
    clean = name[:-1] if name.endswith("/") else name
    require(clean and not clean.startswith("/") and "\\" not in clean and "\x00" not in clean
            and not re.match(r"^[A-Za-z]:", clean)
            and all(part not in ("", ".", "..") for part in clean.split("/")), "Unsafe path: " + repr(name))
    return PurePosixPath(clean)


def resource_path(name):
    parts = safe_path(name).parts
    if parts[0] == "assets":
        parts = parts[1:]
    require(parts and parts[0] in PREPARED_ROOTS, "Prepared archive contains an unexpected resource root: " + name)
    require(all(part.lower() not in (".git", ".godot", ".ssh", ".ci-test-signing", ".env") and not part.lower().startswith(".env.") for part in parts), "Private/cache input in prepared resources")
    require(PurePosixPath(*parts).suffix.lower() not in (".jks", ".keystore", ".key", ".p12", ".pfx"), "Private signing input")
    return PurePosixPath("assets", *parts)


def validate_origin(value):
    require(isinstance(value, dict) and value.get("id") == ORIGINAL_RUN
            and value.get("head_sha") == CURRENT and value.get("status") == "completed"
            and value.get("conclusion") == "success" and type(value.get("run_attempt")) is int
            and value["run_attempt"] == ORIGINAL_ATTEMPT and value.get("workflow_id") == WORKFLOW_ID
            and value.get("path") == ".github/workflows/android.yml" and value.get("event") == "push"
            and value.get("head_branch") == "feature/orom-sarband"
            and value.get("repository", {}).get("id") == REPOSITORY_ID
            and value.get("repository", {}).get("full_name") == "Khayom1/orom-game"
            and value.get("repository", {}).get("private") is False
            and value.get("head_repository", {}).get("id") == REPOSITORY_ID,
            "Original source16 workflow is not the exact completed successful attempt")
    return {"id": ORIGINAL_RUN, "head_sha": CURRENT, "run_attempt": ORIGINAL_ATTEMPT,
            "workflow_id": WORKFLOW_ID, "repository_id": REPOSITORY_ID}


def prepared_inventory(archive, receipt):
    archive = Path(archive)
    require(archive.is_file() and not archive.is_symlink() and 0 < archive.stat().st_size <= MAX_ZIP_BYTES,
            "Missing, linked or oversized prepared ZIP")
    actual_sha, actual_bytes = sha256(archive), archive.stat().st_size
    workflow = receipt.get("workflow_run", {})
    require(receipt.get("name") == PREPARED_NAME and type(receipt.get("id")) is int and receipt["id"] > 0
            and receipt.get("source_commit") == CURRENT and receipt.get("crc_verified") is True
            and receipt.get("expired") is not True
            and workflow.get("id") == ORIGINAL_RUN and workflow.get("head_sha") == CURRENT,
            "Prepared receipt lacks exact original run/source identity")
    require(receipt.get("digest") == "sha256:" + actual_sha
            and receipt.get("downloaded_zip_sha256") == actual_sha
            and receipt.get("downloaded_zip_bytes") == actual_bytes,
            "Prepared download differs from its provider/hash receipt")
    if "size_in_bytes" in receipt:
        require(receipt["size_in_bytes"] == actual_bytes, "Provider ZIP length mismatch")
    inventory, canonical, expanded, seen = {}, set(), 0, set()
    with ZipFile(archive) as bundle:
        infos = bundle.infolist()
        require(0 < len(infos) <= MAX_MEMBERS, "Prepared ZIP member count exceeds bound")
        for item in infos:
            name = str(safe_path(item.filename))
            require(name.casefold() not in seen, "Duplicate prepared archive member")
            seen.add(name.casefold())
            mode = item.external_attr >> 16
            require(stat.S_IFMT(mode) in (0, stat.S_IFREG, stat.S_IFDIR) and not (item.flag_bits & 1),
                    "Linked, special or encrypted prepared member")
            if item.is_dir():
                require(item.file_size == 0, "Nonempty prepared directory")
                if name != "assets":
                    resource_path(item.filename)
                continue
            target = str(resource_path(item.filename))
            require(target.casefold() not in canonical, "Two prepared entries target the same resource")
            canonical.add(target.casefold())
            expanded += item.file_size
            require(0 <= item.file_size <= MAX_MEMBER_BYTES and expanded <= MAX_EXPANDED_BYTES,
                    "Prepared expansion exceeds bound")
        for target in canonical:
            require(all(str(parent) not in canonical for parent in PurePosixPath(target).parents
                        if str(parent) != "."), "Prepared file shadows a directory")
        # Bounds and path/link checks precede decompression and all disk writes.
        require(bundle.testzip() is None, "Prepared ZIP CRC failure")
        for item in infos:
            if item.is_dir():
                continue
            with bundle.open(item) as stream:
                value = hashlib.file_digest(stream, "sha256").hexdigest()
            inventory[item.filename] = {"resource": str(resource_path(item.filename)),
                                        "bytes": item.file_size, "sha256": value}
    require(receipt.get("files") == len(inventory), "Prepared receipt member count differs")
    if "expanded_bytes" in receipt:
        require(receipt["expanded_bytes"] == expanded, "Prepared expanded-byte count differs")
    if "members_sha256" in receipt:
        raw_members = {name: {"bytes": row["bytes"], "sha256": row["sha256"]} for name, row in inventory.items()}
        canonical_json = json.dumps(raw_members, sort_keys=True, separators=(",", ":")).encode()
        require(receipt["members_sha256"] == sha_bytes(canonical_json), "Prepared member inventory receipt differs")
    return inventory


def tree_entries(repo, commit):
    require(git(repo, "rev-parse", commit + "^{commit}").decode().strip() == commit, "Missing exact source commit")
    result = {}
    for row in git(repo, "ls-tree", "-rz", "--full-tree", commit).split(b"\0"):
        if not row:
            continue
        metadata, raw_path = row.split(b"\t", 1)
        mode, kind, blob = metadata.decode().split()
        path = str(safe_path(raw_path.decode()))
        require(kind == "blob" and mode in ("100644", "100755"), "Unsupported source link/submodule: " + path)
        result[path] = {"mode": mode, "blob": blob}
    require(result and "game/main.tscn" in result and "project.godot" in result, "Incomplete product tree")
    return result


def export_source(repo, commit, destination):
    destination = Path(destination)
    require(not destination.exists(), "Refusing to reuse a product project")
    destination.mkdir(parents=True)
    tree = tree_entries(repo, commit)
    for relative, meta in tree.items():
        path = destination / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        payload = git(repo, "cat-file", "blob", meta["blob"])
        actual = hashlib.sha1(b"blob " + str(len(payload)).encode() + b"\0" + payload).hexdigest()
        require(actual == meta["blob"], "Git blob changed during extraction")
        path.write_bytes(payload)
        path.chmod(0o755 if meta["mode"] == "100755" else 0o644)
    return tree


def tracked_snapshot(project, tree):
    project = Path(project).resolve()
    result = {}
    for relative, expected in tree.items():
        path = project / relative
        require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(project),
                "Tracked source missing or linked: " + relative)
        data = path.read_bytes()
        blob = hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()
        require(blob == expected["blob"], "Tracked product source was modified: " + relative)
        result[relative] = {"git_blob": blob, "bytes": len(data), "sha256": sha_bytes(data)}
    return result


def restore_missing_assets(project, tree, archive, inventory):
    project = Path(project).resolve()
    added, preserved = {}, {}
    with ZipFile(archive) as bundle:
        for member, row in inventory.items():
            relative = row["resource"]
            path = project / relative
            require(path.resolve().is_relative_to(project) and not path.is_symlink(), "Unsafe restoration target")
            if relative in tree:
                data = path.read_bytes()
                preserved[relative] = {"git_blob": tree[relative]["blob"], "existing_sha256": sha_bytes(data),
                                       "prepared_sha256": row["sha256"],
                                       "different_bytes_preserved": sha_bytes(data) != row["sha256"]}
                continue
            require(not path.exists(), "Unexpected untracked resource already exists: " + relative)
            path.parent.mkdir(parents=True, exist_ok=True)
            with bundle.open(member) as source, path.open("xb") as target:
                shutil.copyfileobj(source, target, length=1024 * 1024)
            require(path.stat().st_size == row["bytes"] and sha256(path) == row["sha256"], "Restored resource differs")
            added[relative] = dict(row, archive_member=member)
    return {"added_only_untracked_assets": added, "tracked_resources_preserved": preserved,
            "tracked_overwrites": [], "scope": "Contemporary source16 resources; not original0.4 binary/cache reconstruction."}


def raw_inputs(project, tree):
    project = Path(project)
    assets, auxiliary = {}, {}
    for path in sorted(project.rglob("*")):
        if not path.is_file():
            continue
        relative = path.relative_to(project).as_posix()
        require(not path.is_symlink(), "Linked project input: " + relative)
        if relative.startswith(".godot/"):
            continue
        if relative.startswith("assets/"):
            assets[relative] = {"bytes": path.stat().st_size, "sha256": sha256(path)}
        elif relative not in tree:
            # Godot may add script UID metadata during a fresh import.
            require(path.suffix == ".uid", "Unaccounted executable/product input: " + relative)
            auxiliary[relative] = {"bytes": path.stat().st_size, "sha256": sha256(path)}
    require(assets and any(name.lower().endswith(".hdr") for name in assets), "Prepared HDR/raw asset inventory is incomplete")
    return {"tracked": tracked_snapshot(project, tree), "assets": assets, "generated_uid_metadata": auxiliary}


def engine_identity(engine):
    engine = Path(engine).resolve()
    require(engine.is_file() and sha256(engine) == ENGINE_SHA256, "Official4.6.3 binary pin differs")
    version = command([engine, "--version"], timeout=15).decode().strip()
    require(version == "4.6.3.stable.official.7d41c59c4" and sha256(engine) == ENGINE_SHA256,
            "Engine version or binary changed")
    return {"sha256": ENGINE_SHA256, "version_output": version, "bytes": engine.stat().st_size}


def backend_inventory(icd):
    path = Path(icd).resolve()
    require(path.is_file(), "An explicit Vulkan ICD JSON is required")
    data = read_json(path)
    library = Path(data.get("ICD", {}).get("library_path", ""))
    if not library.is_absolute():
        library = path.parent / library
    library = library.resolve()
    require(library.is_file() and library != path, "ICD must resolve to an existing driver library")
    return {str(item): {"bytes": item.stat().st_size, "sha256": sha256(item)} for item in (path, library)}


def source_function(text, name, following):
    start = text.find("func " + name)
    end = text.find("func " + following, start + 1)
    require(start >= 0 and end > start, "Source16 profiler function layout changed")
    return text[start:end].rstrip() + "\n"


def measured_block(source):
    start = source.find("\tvar started:=Time.get_ticks_usec()\n")
    finish = source.find("\tvar elapsed:=", start)
    require(start >= 0 and finish >= start, "Original60-draw timed sampler missing")
    finish = source.find("\n", finish)
    require(finish > start, "Sampler elapsed-time boundary missing")
    return source[start:finish + 1]


def external_harness(original, output, pass_id, commit):
    """Same source16 timed block; view read precedes start, raw copies follow end."""
    draw = source_function(original, "draw_frames(", "sample(")
    sample = source_function(original, "sample(", "_run(")
    block = measured_block(sample)
    require(sample.count("\tawait draw_frames(18)\n") == 1
            and sample.index("\tawait draw_frames(18)\n") < sample.index("\tvar started:="),
            "Original18-draw warmup differs")
    sample = sample.replace("\tvar started:=Time.get_ticks_usec()\n",
                            "\tmeasured_view=observe_view()\n\tvar started:=Time.get_ticks_usec()\n", 1)
    require("for frame in 60:" in block and "await RenderingServer.frame_post_draw" in block,
            "Original actual-render sampler contract differs")
    anchor = "\tintervals.sort();calls.sort();tris.sort()\n"
    require(sample.count(anchor) == 1, "Sampler sorting boundary differs")
    sample = sample.replace(anchor,
        "\tvar raw_intervals:=intervals.duplicate()\n\tvar raw_calls:=calls.duplicate()\n"
        "\tvar raw_primitives:=tris.duplicate()\n" + anchor, 1)
    image = str(Path(output) / (pass_id + "-coast.png"))
    old_save = 'root.get_texture().get_image().save_png("res://build/profile-"+title+".png")'
    require(sample.count(old_save) == 1, "Source screenshot contract differs")
    sample = sample.replace(old_save, "root.get_texture().get_image().save_png(" + json.dumps(image) + ")", 1)
    anchor = "\tresults.append(row);print("
    require(sample.count(anchor) == 1, "Source sample-report boundary differs")
    sample = sample.replace(anchor,
        '\trow["raw_frame_intervals_ms"]=raw_intervals\n\trow["raw_draw_calls"]=raw_calls\n'
        '\trow["raw_primitives"]=raw_primitives\n' + anchor, 1)
    require(measured_block(sample) == block, "External harness altered timed operations")
    template = r'''extends SceneTree
const Scene=preload("res://game/main.tscn")
var game:Node3D
var results:Array[Dictionary]=[]
var measured_view:Dictionary={}
var original_camera_far:=0.0
var label:=@@PASS@@
func _initialize()->void:_run.call_deferred()
@@DRAW@@
@@SAMPLE@@
func observed(object:Object,key:String,fallback:Variant=null)->Variant:
	if object==null:return fallback
	for item in object.get_property_list():
		if str(item.name)==key:return object.get(key)
	return fallback
func rejected(message:String)->void:
	push_error(message)
	quit(2)
func vector_row(value:Vector3)->Array:
	return [value.x,value.y,value.z]
func observe_view()->Dictionary:
	var camera:Camera3D=game.player.camera
	var transform:Transform3D=camera.global_transform
	return {"viewport":[root.size.x,root.size.y],"first_person":bool(game.player.first_person),
		"yaw":float(game.player.yaw),"pitch":float(game.player.pitch),
		"near":camera.near,"far":camera.far,"fov":camera.fov,
		"projection":camera.projection,"keep_aspect":camera.keep_aspect,
		"h_offset":camera.h_offset,"v_offset":camera.v_offset,
		"camera_origin":vector_row(transform.origin),
		"camera_basis":[vector_row(transform.basis.x),vector_row(transform.basis.y),vector_row(transform.basis.z)],
		"player_feet":vector_row(game.player.global_position),
		"observed_after_warmup_draws":18,"original_camera_far":original_camera_far,
		"external_only_common_view":true}
func _run()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile":
		rejected("Fresh coast requires actual Mobile rendering");return
	root.size=Vector2i(1280,720)
	var setup_started:=Time.get_ticks_usec()
	game=Scene.instantiate();game.inspection=true;root.add_child(game)
	var setup_seconds:=float(Time.get_ticks_usec()-setup_started)/1000000.0
	game.settings.quality=1;game.settings.adaptive=false;game.settings.fps=0;game._apply_settings()
	game.controls.hud_visible=false
	var place:=Vector3(0,game._shore_height(0,7)+.05,7)
	game.player.global_position=place
	game.player.first_person=false;game.player.yaw=0;game.player.pitch=-.18
	original_camera_far=game.player.camera.far
	game.player.camera.near=.075;game.player.camera.far=240.0;game.player.camera.fov=65.0
	var loading_started:=Time.get_ticks_usec()
	var loading_draws:=0
	var ready:=false
	var streamer:Node=observed(game,"world_stream")
	while Time.get_ticks_usec()-loading_started<90000000:
		var supported:bool=game.player.is_on_floor()
		var streamed:bool=streamer==null or streamer.is_area_ready(place,8.0)
		if supported and streamed:
			ready=true;break
		await draw_frames(1);loading_draws+=1
	if not ready:rejected("Coast support did not become ready within90seconds");return
	var readiness:={"ready":ready,"elapsed_seconds":float(Time.get_ticks_usec()-loading_started)/1000000.0,
		"draws":loading_draws,"scene_construction_seconds":setup_seconds,"player_on_floor":game.player.is_on_floor(),
		"stream_area_ready":streamer==null or streamer.is_area_ready(place,8.0),
		"full_background_streaming_quiescence_required":false}
	if streamer!=null:readiness["streaming"]=streamer.diagnostics()
	game.climate.elapsed_seconds=0
	var climate_start:float=float(game.climate.elapsed_seconds)
	await sample("coast")
	var body:=PhysicsServer3D.body_get_direct_state(game.player.get_rid())
	if body==null:rejected("Actual player physics state unavailable");return
	var vehicle_audio:Array=[]
	for vehicle in get_nodes_in_group("orom_vehicle"):
		vehicle_audio.append(observed(vehicle,"audio_enabled"))
	var world_save:Node=observed(game,"world_save")
	var scope:={"inspection_mode":game.inspection,
		"soundscape_enabled":observed(game.soundscape,"enabled"),
		"guest_saving_enabled":observed(game.life,"save_enabled"),
		"world_saving_enabled":observed(world_save,"enabled"),
		"vehicle_audio_enabled":vehicle_audio,
		"excludes":["persistence_autosave","ambient_soundscape","vehicle_audio"],
		"full_shipping_cpu_audio_benchmark":false}
	var result:={"passed":true,"source_commit":@@COMMIT@@,"pass_id":label,
		"engine":Engine.get_version_info().string,"engine_build_hash":Engine.get_version_info().hash,
		"renderer":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),
		"display_server":DisplayServer.get_name(),"platform":OS.get_name(),"resolution":[1280,720],
		"audio_driver":AudioServer.get_driver_name(),"auditory_assessment":false,
		"quality":"balanced, adaptive disabled, 30FPS cap","actual_cap":Engine.max_fps,
		"adaptive":bool(game.settings.adaptive),"inspection_scope":scope,
		"physics_backend_setting":ProjectSettings.get_setting("physics/3d/physics_engine","unspecified"),
		"physics_backend_observed":{"space_state_class":game.get_world_3d().direct_space_state.get_class(),
			"body_state_class":body.get_class()},
		"physics_threaded":ProjectSettings.get_setting("physics/3d/run_on_separate_thread",false),
		"physics_ticks":Engine.physics_ticks_per_second,"time_scale":Engine.time_scale,
		"readiness":readiness,"samples":results,"warmup_draws":18,"sample_draws":60,
		"measured_view":measured_view,"climate_seconds_start":climate_start,
		"climate_seconds_end":game.climate.elapsed_seconds,"physical_A35":false,
		"scope":@@SCOPE@@}
	var file:=FileAccess.open(@@REPORT@@,FileAccess.WRITE)
	if file==null:rejected("Unable to write fresh profile report");return
	file.store_string(JSON.stringify(result,"\t"));file.close()
	print("OROM_FRESH_COAST_PASS ",label)
	game.queue_free()
	await process_frame;await process_frame
	quit(0)
'''
    replacements = {"@@PASS@@": json.dumps(pass_id), "@@DRAW@@": draw, "@@SAMPLE@@": sample,
                    "@@COMMIT@@": json.dumps(commit), "@@SCOPE@@": json.dumps(SCOPE),
                    "@@REPORT@@": json.dumps(str(Path(output) / (pass_id + ".json")))}
    for key, value in replacements.items():
        template = template.replace(key, value)
    require("@@" not in template and measured_block(template) == block, "External harness replacement failed")
    return template


def validate_metrics(row):
    require(isinstance(row, dict) and row.get("scenario") == "coast" and row.get("sample_frames") == 60,
            "Wrong coast sample identity/count")
    arrays = [row.get(key) for key in ("raw_frame_intervals_ms", "raw_draw_calls", "raw_primitives")]
    for index, values in enumerate(arrays):
        require(isinstance(values, list) and len(values) == 60
                and all(finite(value) and (value > 0 if index == 0 else value >= 0) for value in values),
                "Invalid actual raw frame/renderer samples")
    intervals, calls, primitives = arrays
    elapsed = row.get("elapsed_seconds")
    require(finite(elapsed) and elapsed > 0 and finite(row.get("mean_fps")), "Invalid measured elapsed time")
    tail_ms = elapsed * 1000 - sum(intervals)
    require(-.002 <= tail_ms <= 50.0, "Elapsed duration differs from actual60intervals beyond bounded post-loop overhead")
    require(abs(row["mean_fps"] - 60.0 / elapsed) <= 1e-5, "Mean FPS does not come from actual elapsed time")
    expected = {"frame_p50_ms": sorted(intervals)[30], "frame_p95_ms": sorted(intervals)[57],
                "median_draw_calls": sorted(calls)[30], "median_primitives": sorted(primitives)[30]}
    require(all(finite(row.get(key)) and abs(row[key] - value) <= 1e-5 for key, value in expected.items()),
            "Reported sampler statistics differ from raw values")
    require(all(finite(row.get(key)) and row[key] >= 0 for key in ("engine_static_mib", "reported_video_mib"))
            and finite(row.get("render_scale")) and 0 < row["render_scale"] <= 1.0, "Invalid memory/render-scale metadata")
    return {"sampling_tail_overhead_ms": tail_ms,
            "definition": "Unchanged source16 sampler: sorted[30] and sorted[57] from60;60/elapsed. Not1%low/p99."}


def validate_view(view, commit):
    require(commit in (BASELINE, CURRENT) and isinstance(view, dict), "Missing source-bound measured view")
    for key, expected in COMMON_VIEW.items():
        actual = view.get(key)
        if type(expected) in (int, float):
            require(finite(actual) and abs(actual - expected) <= 1e-4, "Different measured camera setting: " + key)
        elif isinstance(expected, bool):
            require(actual is expected, "Different measured camera intent: " + key)
        else:
            require(actual == expected, "Different measured camera viewport: " + key)
    require(view.get("observed_after_warmup_draws") == 18 and view.get("external_only_common_view") is True
            and finite(view.get("original_camera_far"))
            and abs(view["original_camera_far"] - (240.0 if commit == BASELINE else 640.0)) <= 1e-4,
            "Missing actual original far plane or post-warmup view evidence")
    vectors = [view.get("camera_origin"), view.get("player_feet")]
    basis = view.get("camera_basis")
    require(isinstance(basis, list) and len(basis) == 3, "Missing numeric camera basis")
    vectors += basis
    require(all(isinstance(row, list) and len(row) == 3 and all(finite(x) for x in row) for row in vectors),
            "Nonfinite or malformed numeric camera transform")
    require(all(abs(sum(x*x for x in axis) - 1.0) <= 1e-4 for axis in basis)
            and all(abs(sum(x*y for x, y in zip(basis[a], basis[b]))) <= 1e-4
                    for a, b in ((0, 1), (0, 2), (1, 2))), "Camera basis is not orthonormal")
    x, y, z = basis
    determinant = x[0]*(y[1]*z[2]-y[2]*z[1]) - y[0]*(x[1]*z[2]-x[2]*z[1]) + z[0]*(x[1]*y[2]-x[2]*y[1])
    require(abs(determinant - 1.0) <= 1e-4, "Camera transform reflection is not comparable")
    return view


def compare_views(reports):
    require(len(reports) in (2, 4), "Expected bounded AB or ABBA view evidence")
    views = [validate_view(report.get("measured_view"), report.get("source_commit")) for report in reports]
    reference = views[0]
    differences = []
    for report, view in zip(reports, views):
        origin_gap = math.dist(reference["camera_origin"], view["camera_origin"])
        feet_gap = math.dist(reference["player_feet"], view["player_feet"])
        axis_degrees = []
        for first, second in zip(reference["camera_basis"], view["camera_basis"]):
            cosine = sum(a*b for a, b in zip(first, second))
            cosine /= math.sqrt(sum(a*a for a in first)*sum(b*b for b in second))
            axis_degrees.append(math.degrees(math.acos(max(-1.0, min(1.0, cosine)))))
        require(origin_gap <= VIEW_POSITION_TOLERANCE_METRES and feet_gap <= VIEW_POSITION_TOLERANCE_METRES
                and max(axis_degrees) <= VIEW_AXIS_TOLERANCE_DEGREES,
                "Post-warmup measured coast camera/player poses materially differ")
        differences.append({"pass_id": report["pass_id"], "camera_origin_delta_metres": origin_gap,
                            "player_feet_delta_metres": feet_gap, "camera_axis_delta_degrees": axis_degrees})
    return {"common_view": COMMON_VIEW, "original_far_metres": {"baseline04": 240.0, "source16": 640.0},
            "external_only_override": True, "position_tolerance_metres": VIEW_POSITION_TOLERANCE_METRES,
            "axis_tolerance_degrees": VIEW_AXIS_TOLERANCE_DEGREES, "observed_differences": differences,
            "basis": "Same stationary coastal feet position and authored camera rig; at most5cm positional and0.5degree axis variation after18draw smoothing. Full numeric transforms retained; these bounds do not make images identical.",
            "restriction": "Controlled common240m view; does not measure source16's normal640m camera workload."}


def validate_pass(report, expected_commit):
    require(isinstance(report, dict) and report.get("passed") is True and report.get("source_commit") == expected_commit,
            "Wrong-source or failed fresh profile")
    require(report.get("engine") == "4.6.3-stable (official)" and report.get("engine_build_hash") == ENGINE_BUILD
            and report.get("renderer") == "mobile" and report.get("display_server") not in (None, "headless")
            and report.get("resolution") == [1280, 720] and report.get("actual_cap") == 30
            and report.get("adaptive") is False and report.get("physical_A35") is False
            and report.get("audio_driver") == "Dummy" and report.get("auditory_assessment") is False
            and report.get("time_scale") == 1.0 and report.get("physics_ticks") == 60,
            "Mismatched engine/render/ordinary-time profile conditions")
    require(report.get("physics_backend_setting") in ("DEFAULT", "GodotPhysics3D")
            and report.get("physics_backend_observed") == PHYSICS_CLASSES and report.get("physics_threaded") is False,
            "Unproven effective physics implementation")
    scope = report.get("inspection_scope", {})
    require(scope.get("inspection_mode") is True and scope.get("soundscape_enabled") is False
            and scope.get("guest_saving_enabled") is False and scope.get("full_shipping_cpu_audio_benchmark") is False
            and (scope.get("world_saving_enabled") is None or scope.get("world_saving_enabled") is False)
            and isinstance(scope.get("vehicle_audio_enabled"), list)
            and all(value is False for value in scope["vehicle_audio_enabled"]),
            "Inspection/audio/autosave exclusions are not observed")
    readiness = report.get("readiness", {})
    require(readiness.get("ready") is True and readiness.get("player_on_floor") is True
            and readiness.get("stream_area_ready") is True and finite(readiness.get("elapsed_seconds"))
            and 0 <= readiness["elapsed_seconds"] < 90 and report.get("warmup_draws") == 18
            and report.get("sample_draws") == 60, "Actual finite coast readiness is absent")
    require(report.get("climate_seconds_start") == 0 and finite(report.get("climate_seconds_end"))
            and report["climate_seconds_end"] >= 0, "Coast climate starting state differs")
    require(isinstance(report.get("samples"), list) and len(report["samples"]) == 1, "Expected only the matched coast")
    validate_view(report.get("measured_view"), expected_commit)
    return validate_metrics(report["samples"][0])


def logged_run(argv, path, env, timeout, engine):
    require(sha256(engine) == ENGINE_SHA256, "Engine changed before subprocess")
    with Path(path).open("wb") as log:
        result = subprocess.run([str(x) for x in argv], stdout=log, stderr=subprocess.STDOUT,
                                env=env, timeout=timeout)
    text = Path(path).read_text(errors="replace")
    require(result.returncode == 0 and not ERRORS.search(text), "Native execution rejected; preserve " + str(path))
    require(sha256(engine) == ENGINE_SHA256, "Engine changed after subprocess")
    return text


def preparation_commands(project, commit, engine):
    project = Path(project)
    require(commit in (BASELINE, CURRENT), "Unknown preparation source")
    imported = [str(engine), "--headless", "--audio-driver", "Dummy", "--path", str(project),
                "--editor", "--import", "--rendering-method", "mobile"]
    commands = [("initial-import", imported)]
    configure = project / "tools/configure_imports.py"
    if configure.is_file():
        commands += [("configure-imports", [sys.executable, str(configure)]),
                     ("configured-import", list(imported))]
    if commit == CURRENT:
        require((project / "tools/bake_settlements.gd").is_file(), "Exact source16 settlement baker is missing")
        commands.append(("settlement-bake", [str(engine), "--headless", "--audio-driver", "Dummy",
                         "--path", str(project), "--script", "res://tools/bake_settlements.gd"]))
    return commands


def baked_inventory(project):
    project = Path(project)
    manifest = read_json(project / "assets/rural/baked/manifest.json")
    rows = manifest.get("files")
    require(isinstance(rows, list) and len(rows) == 48, "Exact source16 bake must produce48 mesh files")
    result = {}
    for row in rows:
        require(isinstance(row, dict) and isinstance(row.get("file"), str), "Invalid baked member")
        name = str(safe_path(row["file"]))
        require(name.startswith("assets/rural/baked/") and name.endswith(".res") and name not in result,
                "Unexpected or duplicate baked resource")
        path = project / name
        require(path.is_file() and not path.is_symlink() and row.get("bytes") == path.stat().st_size
                and row.get("sha256") == sha256(path), "Generated bake differs from its actual manifest")
        result[name] = {"bytes": path.stat().st_size, "sha256": sha256(path)}
    for name in ("game/settlement.gd", "game/model.gd", "game/rural_layout.gd"):
        require(manifest.get("generators", {}).get(name) == sha256(project / name),
                "Baked generator fingerprint differs: " + name)
    actual = {path.relative_to(project).as_posix() for path in (project / "assets/rural/baked").glob("*.res")}
    require(actual == set(result), "Unlisted baked resource")
    return result


def prepare_project(project, tree, exported, commit, letter, output, env, args, engine):
    stages = []
    for label, argv in preparation_commands(project, commit, engine):
        require(tracked_snapshot(project, tree) == exported, "Tracked source differs before preparation " + label)
        started = time.monotonic()
        log_name = "prepare-" + letter + "-" + label + ".log"
        raw = logged_run(argv, Path(output) / log_name, env, args.import_timeout, engine)
        require(tracked_snapshot(project, tree) == exported, "Preparation changed a tracked Git blob: " + label)
        record = {"stage": label, "argv": argv, "log": log_name, "elapsed_seconds": time.monotonic() - started,
                  "tracked_source_unchanged": True}
        if label == "settlement-bake":
            require(re.search(r"(?m)^OROM_SETTLEMENT_BAKE_OK 48\s*$", raw), "Actual settlement bake marker absent")
            record["baked_resources"] = baked_inventory(project)
        stages.append(record)
    return stages


def image_proof(path):
    from PIL import Image
    with Image.open(path) as image:
        image.load()
        require(image.size == (1280, 720) and max(hi - lo for lo, hi in image.convert("RGB").getextrema()) >= 20,
                "Coast image is absent, blank or the wrong size")
    return {"bytes": Path(path).stat().st_size, "sha256": sha256(path), "dimensions": [1280, 720]}


def validate_invocation_identity(value):
    """Keep an original CI run, a recovery workflow, and a local label distinct."""
    fields = ("execution_kind", "recovery_workflow_run_id", "local_invocation_id")
    require(isinstance(value, dict) and all(key in value for key in fields),
            "Incomplete recovery invocation identity")
    kind, workflow, local = (value[key] for key in fields)
    if kind == "local":
        require(workflow is None and isinstance(local, str)
                and re.fullmatch(r"local-[A-Za-z0-9][A-Za-z0-9._-]{0,89}", local) is not None,
                "Local recovery requires a bounded local- identifier and a null workflow ID")
    else:
        require(kind == "github-actions" and type(workflow) is int and workflow > 0 and local is None,
                "GitHub recovery requires a positive workflow ID and a null local identifier")
    return {key: value[key] for key in fields}


def invocation_identity(args, environ=None):
    environ = os.environ if environ is None else environ
    local = getattr(args, "local_invocation_id", None)
    requested = getattr(args, "recovery_run", None)
    actual_run = environ.get("GITHUB_RUN_ID")
    actions = environ.get("GITHUB_ACTIONS")
    if local is not None:
        require(requested is None and not actual_run and actions in (None, "", "false"),
                "Local recovery cannot also claim or run inside a GitHub Actions invocation")
        return validate_invocation_identity({"execution_kind": "local",
                                            "recovery_workflow_run_id": None,
                                            "local_invocation_id": local})
    require(actions == "true" and isinstance(actual_run, str)
            and re.fullmatch(r"[1-9][0-9]*", actual_run) is not None,
            "Use --local-invocation-id outside GitHub Actions; do not invent a workflow ID")
    observed = int(actual_run)
    require(requested is None or (type(requested) is int and requested == observed),
            "Requested recovery workflow differs from actual GITHUB_RUN_ID")
    return validate_invocation_identity({"execution_kind": "github-actions",
                                        "recovery_workflow_run_id": observed,
                                        "local_invocation_id": None})


def controller_identity():
    root = Path(__file__).resolve().parents[1]
    commit = git(root, "rev-parse", "HEAD").decode().strip()
    require(re.fullmatch(r"[0-9a-f]{40}", commit), "Unbound controller commit")
    paths = {}
    for name in CONTROLLER_FILES:
        actual = (root / name).read_bytes()
        expected = git(root, "show", commit + ":" + name)
        require(actual == expected, "Controller working source differs from its Git commit: " + name)
        paths[name] = {"sha256": sha_bytes(actual), "bytes": len(actual)}
    return {"commit": commit, "files": paths}


def publish_preview(output, proof, reports):
    invocation = validate_invocation_identity(proof)
    output = Path(output)
    preview = output / "preview"
    preview.mkdir()
    image_sources = {row["pass_id"] + "-coast.png": row["source_commit"] for row in reports}
    chosen = ["summary.json"] + list(image_sources) + ["source-proof.json"]
    files, omitted, used = [], [], 0
    for name in chosen:
        path = output / name
        size = path.stat().st_size
        if used + size > PREVIEW_BYTES - 256 * 1024:
            require(name == "source-proof.json", "Required original coast images/summary exceed preview budget")
            omitted.append({"path": name, "bytes": size, "sha256": sha256(path), "reason": "Full proof retained in profile artifact"})
            continue
        shutil.copyfile(path, preview / name)
        require(sha256(preview / name) == sha256(path), "Preview changed original evidence bytes")
        used += size
        files.append({"path": name, "bytes": size, "sha256": sha256(path), "kind": "profile_supplement",
                      "source_commit": CURRENT, "run_id": ORIGINAL_RUN,
                      "provenance": "Fresh recovery-profile run; NOT rendered by the original source16 workflow"})
        if name in image_sources:
            files[-1]["rendered_source_commit"] = image_sources[name]
    manifest = {"source_commit": CURRENT, "baseline_commit": BASELINE, "run_id": ORIGINAL_RUN,
                "controller_commit": proof["controller"]["commit"],
                **invocation,
                "review_status": "pending", "maximum_bytes": PREVIEW_BYTES, "files": files, "omitted": omitted,
                "scope": SCOPE}
    write_json(preview / "PREVIEW_MANIFEST.json", manifest)
    require(sum(path.stat().st_size for path in preview.iterdir() if path.is_file()) <= PREVIEW_BYTES,
            "Preview including its manifest exceeds12MiB")
    return manifest


def execute(args):
    invocation = invocation_identity(args)
    args._invocation = invocation
    require(os.environ.get("DISPLAY"), "Use an actual local or GitHub-hosted X11 display; no headless profile")
    require(30 <= args.timeout <= 300 and 30 <= args.import_timeout <= 600, "Invalid bounded native deadline")
    require(args.passes in ("AB", "ABBA"), "Only bounded AB or counterbalanced ABBA is supported")
    repo, work, output = args.repo.resolve(), args.work.resolve(), args.output.resolve()
    require(not work.exists() and not output.exists(), "Use fresh work and proof directories; never overwrite prior evidence")
    input_paths = [repo, args.prepared_zip.resolve(), args.prepared_receipt.resolve(), args.run_proof.resolve(), args.godot.resolve(), args.vulkan_icd.resolve()]
    for parent in (work, output):
        require(all(not parent.is_relative_to(path if path.is_dir() else path.parent) for path in input_paths),
                "Output/work must be outside immutable inputs")
    require(not work.is_relative_to(output) and not output.is_relative_to(work), "Work and proof directories must be separate")
    origin = validate_origin(read_json(args.run_proof))
    receipt = read_json(args.prepared_receipt)
    inventory = prepared_inventory(args.prepared_zip, receipt)
    engine = args.godot.resolve()
    engine_before = engine_identity(engine)
    backend_before = backend_inventory(args.vulkan_icd)
    controller = controller_identity()
    original = git(repo, "show", CURRENT + ":qa/profile_route.gd").decode()
    sampler_sha = sha_bytes(measured_block(source_function(original, "sample(", "_run(")).encode())
    work.mkdir(parents=True)
    output.mkdir(parents=True)
    args._created_output = True
    shutil.copyfile(args.run_proof, output / "origin-run.json")
    shutil.copyfile(args.prepared_receipt, output / "prepared-receipt.json")
    prepared_sha = sha256(args.prepared_zip)
    write_json(output / "prepared-members.json", inventory)
    proof = {"schema": "orom-fresh-matched-coast-v1", "passed": False, "baseline_commit": BASELINE,
             "source_commit": CURRENT, "original_run": origin, "controller": controller,
             **invocation, "scope": SCOPE,
             "historical_baseline_receipt_used": False, "historical_apk_or_cache_reconstruction": False,
             "prepared_source": {"artifact_id": receipt["id"], "name": PREPARED_NAME,
                                 "sha256": prepared_sha, "bytes": args.prepared_zip.stat().st_size,
                                 "receipt_sha256": sha256(args.prepared_receipt)},
             "engine_before": engine_before, "backend_before": backend_before,
             "sampler": {"source_commit": CURRENT, "source_path": "qa/profile_route.gd",
                         "source_sha256": sha_bytes(original.encode()), "measured_block_sha256": sampler_sha,
                         "warmup_draws": 18, "sample_draws": 60,
                         "changes": ["External coast-only route/output paths and read-only provenance",
                                     "Finite support readiness before original18draw warmup",
                                      "External-only common240m far/near.075/FOV65 view; original240/640 recorded",
                                      "Numeric view observation after18warmup draws, before timed block",
                                     "Raw array copies only after original elapsed-time capture"]},
             "order": list(args.passes), "projects": {}, "passes": []}
    write_json(output / "before.json", proof)
    projects, trees, initial = {}, {}, {}
    env_base = os.environ.copy()
    env_base["VK_ICD_FILENAMES"] = str(args.vulkan_icd.resolve())
    for letter, commit in (("A", BASELINE), ("B", CURRENT)):
        project = work / letter
        trees[letter] = export_source(repo, commit, project)
        exported = tracked_snapshot(project, trees[letter])
        restoration = restore_missing_assets(project, trees[letter], args.prepared_zip, inventory)
        require(tracked_snapshot(project, trees[letter]) == exported, "Raw asset restoration altered tracked source")
        env = env_base.copy()
        for key in ("XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME"):
            env[key] = str(work / "userdata" / ("import-" + letter) / key.lower())
        started = time.monotonic()
        preparation = prepare_project(project, trees[letter], exported, commit, letter, output, env, args, engine)
        initial[letter] = raw_inputs(project, trees[letter])
        require(initial[letter]["tracked"] == exported, "Preparation changed exact product source")
        projects[letter] = project
        proof["projects"][letter] = {"source_commit": commit, "exported_tracked": exported,
                                     "restoration": restoration, "inputs_before": initial[letter],
                                     "preparation": preparation, "preparation_seconds": time.monotonic() - started,
                                     "import_cache_policy": "Each exact source's initial import, own configure_imports.py when present, reimport; current's original48-mesh settlement bake. Generated import settings/bakes inventoried. New isolated .godot cache per project, reused only within its ABBA passes; runtime shader cache may evolve, raw inputs must not."}
        write_json(output / "before.json", proof)
    reports = []
    for index, letter in enumerate(args.passes):
        commit = BASELINE if letter == "A" else CURRENT
        pass_id = str(index + 1) + "-" + ("baseline04" if letter == "A" else "source16")
        require(raw_inputs(projects[letter], trees[letter]) == initial[letter], "A previous pass changed raw project inputs")
        harness = output / (pass_id + "-harness.gd")
        harness.write_text(external_harness(original, output, pass_id, commit), encoding="utf-8")
        harness_sha = sha256(harness)
        env = env_base.copy()
        for key in ("XDG_CONFIG_HOME", "XDG_DATA_HOME", "XDG_CACHE_HOME"):
            env[key] = str(work / "userdata" / pass_id / key.lower())
        started = time.monotonic()
        raw = logged_run([engine, "--path", projects[letter], "--rendering-method", "mobile",
                          "--rendering-driver", "vulkan", "--audio-driver", "Dummy", "--resolution", "1280x720",
                          "--display-driver", "x11", "--script", harness],
                         output / (pass_id + ".log"), env, args.timeout, engine)
        require("OROM_FRESH_COAST_PASS " + pass_id in raw, "Native coast completion marker absent")
        report = read_json(output / (pass_id + ".json"))
        metric_proof = validate_pass(report, commit)
        require(report.get("pass_id") == pass_id and sha256(harness) == harness_sha, "Harness/pass identity changed")
        require(raw_inputs(projects[letter], trees[letter]) == initial[letter], "Native pass changed product/raw assets")
        picture = image_proof(output / (pass_id + "-coast.png"))
        row = {"pass_id": pass_id, "variant": letter, "source_commit": commit, "report": report,
               "harness_sha256": harness_sha, "image": picture, "native_wall_seconds": time.monotonic() - started,
               "metrics_validation": metric_proof}
        reports.append(report)
        proof["passes"].append(row)
        write_json(output / "progress.json", proof)
    common = ("engine", "engine_build_hash", "renderer", "adapter", "resolution", "quality",
              "actual_cap", "adaptive", "audio_driver", "physics_backend_observed", "physics_threaded", "physics_ticks", "time_scale")
    for report in reports[1:]:
        require(all(report[key] == reports[0][key] for key in common), "Matched passes used different observed configurations")
        require(report["samples"][0]["render_scale"] == reports[0]["samples"][0]["render_scale"],
                "Matched actual rendering scale differs")
    proof["view_comparison"] = compare_views(reports)
    for letter in ("A", "B"):
        after = raw_inputs(projects[letter], trees[letter])
        require(after == initial[letter], "Project inputs changed after comparison")
        proof["projects"][letter]["inputs_after"] = after
    proof["engine_after"] = engine_identity(engine)
    proof["backend_after"] = backend_inventory(args.vulkan_icd)
    require(proof["engine_after"] == engine_before and proof["backend_after"] == backend_before
            and sha256(args.prepared_zip) == prepared_sha and controller_identity() == controller,
            "Controller, engine, backend or original prepared ZIP changed")
    summary = {"schema": proof["schema"], "source_commit": CURRENT, "baseline_commit": BASELINE,
               "run_id": ORIGINAL_RUN, **invocation,
               "controller_commit": controller["commit"], "passed": True, "scope": SCOPE,
               "order": list(args.passes), "review_status": "pending", "view_comparison": proof["view_comparison"],
               "samples": [{"pass_id": report["pass_id"], "source_commit": report["source_commit"],
                            "readiness": report["readiness"], "measured_view": report["measured_view"],
                             "sample": report["samples"][0]} for report in reports],
               "comparison_policy": "Per-pass raw values shown without causal speedup/Android claim. A and B are different products; contemporary resources and import/cache differences are disclosed."}
    write_json(output / "summary.json", summary)
    proof["passed"] = True
    proof["source_unchanged"] = True
    proof["outputs"] = {path.name: {"bytes": path.stat().st_size, "sha256": sha256(path)}
                        for path in sorted(output.iterdir()) if path.is_file()}
    write_json(output / "source-proof.json", proof)
    publish_preview(output, proof, reports)
    print("OROM_RECOVERY_PROFILE_OK " + str(output))
    return 0


def parser():
    p = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    p.add_argument("--repo", type=Path, required=True, help="Read-only Git database containing both exact commits")
    p.add_argument("--prepared-zip", type=Path, required=True)
    p.add_argument("--prepared-receipt", type=Path, required=True)
    p.add_argument("--run-proof", type=Path, required=True, help="Untouched provider-run-after.json, not a reconstructed historical receipt")
    p.add_argument("--godot", type=Path, required=True)
    p.add_argument("--vulkan-icd", type=Path, required=True)
    p.add_argument("--work", type=Path, required=True)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--passes", choices=("AB", "ABBA"), default="ABBA")
    p.add_argument("--timeout", type=int, default=240)
    p.add_argument("--import-timeout", type=int, default=300)
    identity = p.add_mutually_exclusive_group()
    identity.add_argument("--recovery-run", type=int, default=None,
                          help="Actual GitHub Actions run ID; must match GITHUB_RUN_ID (auto-detected there)")
    identity.add_argument("--local-invocation-id", default=None,
                          help="Explicit local- identifier outside GitHub Actions; records a null workflow ID")
    return p


def main(argv=None):
    args = parser().parse_args(argv)
    try:
        return execute(args)
    except (Refusal, OSError, ValueError, KeyError, TypeError, BadZipFile, subprocess.SubprocessError) as error:
        if getattr(args, "_created_output", False) and args.output.is_dir():
            write_json(args.output / "recovery-profile-failure.json",
                       {"passed": False, "source_commit": CURRENT, "baseline_commit": BASELINE,
                        "original_run_id": ORIGINAL_RUN, **getattr(args, "_invocation", {}),
                        "reason": str(error),
                        "scope": "Partial fresh reproduction only; no accepted comparison/APK claim"})
        print("OROM_RECOVERY_PROFILE_REFUSED: " + str(error), file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
