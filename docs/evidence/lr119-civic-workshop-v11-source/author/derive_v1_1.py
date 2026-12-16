#!/usr/bin/env python3
"""Deterministic authored v1.1 delta from known immutable inputs. Writes only an explicit new sibling."""
from difflib import unified_diff
from hashlib import sha256
from pathlib import Path
import sys

old,peer,output=map(Path,sys.argv[1:4])
one="fixture/workshop_availability.gd"
def need(x):
    if not x:raise RuntimeError("unmatched_pinned_transform")
def read(path,pin):
    b=path.read_bytes();need(sha256(b).hexdigest()==pin);return b
read(old/"freeze-manifest.json","a9a580d2f42e7233a0bc44134a469dbea7fd9e748ff03b7902948bd50ee242f4")
read(peer/"freeze-manifest.json","da40ae3b342d14ac2d2939a9daca440b386181d8de353585b1d7e95a178e64c4")
read(peer/"independent-workshop-result.json","44e443594c1130f48b839e3f808c5663d1c5f809764e4a4695f0e66e4a033dcc")
before=read(old/one,"d69be42ef07a319bcc412def41004bebe83b7eacce780d038111aa3843da28e0").decode()
need(output.resolve()!=old.resolve() and output.resolve()!=peer.resolve())
a=before
def change(x,y):
    global a
    need(a.count(x)==1)
    a=a.replace(x,y)
change('## A positive record is a synthetic candidacy only; never an admission/token.',
       '## A positive record is symbolic geometry only; never freshness, admission, a booking, or a handoff.')
change('orom.lr119.workshop-fixture-binding/1','orom.lr119.workshop-fixture-binding/2')
change('orom.lr119.workshop-fixture-observation/1','orom.lr119.workshop-fixture-observation/2')
change('orom.lr119.workshop-availability-source-only/1','orom.lr119.workshop-symbolic-geometry/2')
change('const COUNTER_MASK := 17',
'''const COUNTER_MASK := 17
# Exact stock authored dimensions, not a current-world collision query.
const SLAB_X_MIN := 301.75
const SLAB_X_MAX := 314.45
const SLAB_Z_MIN := 1547.75
const SLAB_Z_MAX := 1560.25
const SLAB_TOP := 92.0
const CEILING_REFERENCE := 94.85
const PLAYER_RADIUS := .29
const PLAYER_HEIGHT := 1.74
const RESIDENT_RADIUS := .30
const RESIDENT_HEIGHT := 1.70
const LINE_Y := 1.2
# Narrow symbolic QA allowances, not physical clearance or owner acceptance.
const FLOOR_BAND := .02
const MAX_SOLE_GAP := .06
const SOLE_XZ_LIMIT := .04
const BODY_PAD := .025
const MIN_LINE_XZ := .10
const REFERENCE_SURFACE := "symbolic_original_shell_slab"
const REFERENCE_VOLUME := "symbolic_empty_aabb"
const SUPPORT_KEYS := ["binding","surface","layer","at","normal"]
const VOLUME_KEYS := ["binding","shape","minimum","maximum"]
const LOS_KEYS := ["binding","start","finish","mask","offset"]''')
change('const OBS_KEYS := ["schema","binding","day","hour","weather","site_built","near_life","staff","access"]',
       'const OBS_KEYS := ["schema","binding","phase","day","hour","weather","site_built","near_life","staff","access"]')
change('"route_points","position","trip_active"]','"route_points","position","trip_active","fixture_body"]')
change('const ACCESS_KEYS := ["observer_position","ground","public_foot_path","counter_los","query_mask","query_height"]',
       'const ACCESS_KEYS := ["observer_position","observer_body","standing","on_floor","ground","public_foot_path","counter_los","support","volume","los"]')
change('\t\treturn row["position"]==null and not row["active_body"] and not row["startup_pending"] \\',
       '\t\treturn row["position"]==null and row["fixture_body"]==null and not row["active_body"] and not row["startup_pending"] \\')
change('\t\treturn not row["active_body"] and not row["startup_pending"]',
       '\t\treturn row["fixture_body"]==null and not row["active_body"] and not row["startup_pending"]')
change('\treturn not (row["active_body"] and row["startup_pending"])',
       '\treturn _token(row["fixture_body"]) and not (row["active_body"] and row["startup_pending"])')
b=a.index('static func _access_shape')
e=a.index('static func _observation',b)
a=a[:b]+sys.stdin.read().rstrip()+"\n\n"+a[e:]
change('not _strict_int(value["day"],0,LIMIT) or not _real(value["hour"],0.0,24.0)',
       'not _label(value["phase"],["before","after"]) or not _strict_int(value["day"],0,LIMIT) or not _real(value["hour"],0.0,24.0)')
change('not _access_shape(value["access"]):','not _access_shape(value["access"],value["binding"]):')
change('static func _shelter(weather: Dictionary) -> bool:', '''
static func _same_cut_except_phase(before: Dictionary, after: Dictionary) -> bool:
	for key: String in OBS_KEYS:
		if key!="phase" and not _same(before[key],after[key]):
			return false
	return true

static func _shelter(weather: Dictionary) -> bool:'''.lstrip())
change('\treturn "at_assigned_work_anchor"\n\nstatic func _access',
       '\tif not _standing_band(row["position"]) or not _in_slab(row["position"],RESIDENT_RADIUS+BODY_PAD) \\\n'
       '\t\t\tor row["position"].y+RESIDENT_HEIGHT+BODY_PAD>CEILING_REFERENCE:\n'
       '\t\treturn "work_origin_outside_symbolic_slab"\n\treturn "at_assigned_work_anchor"\n\nstatic func _access')
change('\treturn "counter_access_in_fixture"',
       '\tif not value["standing"] or not value["on_floor"] or not _observer_grounded(value["observer_position"],value["support"]):\n'
       '\t\treturn "observer_origin_not_supported_in_symbolic_cut"\n'
       '\tif not _observer_volume(value["observer_position"],value["support"],value["volume"]):\n'
       '\t\treturn "standing_footprint_not_contained_in_symbolic_volume"\n'
       '\treturn _line_status(value["observer_position"],value["los"])')
change('"status":"synthetic_inquiry_candidate_only" if candidate else "held","reason":reason, \\',
       '"status":"symbolic_inquiry_geometry_only" if candidate else "held","reason":reason, \\\n'
       '\t\t"producer_authority":"HOLD_NO_INDEPENDENT_PRODUCER","source_authority":"HOLD_NO_LIVE_SOURCE_ATTESTATION", \\\n'
       '\t\t"freshness":"HOLD_NO_OBSERVED_EPOCH","pair_agreement_proves_freshness":false,"handoff_ready":false, \\\n'
       '\t\t"native_architecture_clearance_verified":false,"native_support_verified":false,"native_los_verified":false, \\')
change('\tif not _same(expected,before["binding"]) or not _same(expected,after["binding"]) or not _same(before,after):',
       '\tif before["phase"]!="before" or after["phase"]!="after":\n'
       '\t\treturn _output("distinct_before_after_fixture_roles_required",null,null,"unknown","unknown","unknown",false)\n'
       '\tif not _same(expected,before["binding"]) or not _same(expected,after["binding"]) or not _same_cut_except_phase(before,after):')
change('\tvar access := _access(before["access"])',
       '\tvar access := _access(before["access"])\n'
       '\tvar actors: Dictionary = before["staff"]\n'
       '\tvar request: Dictionary = before["access"]')
change('\tif worker!="at_assigned_work_anchor":',
       '\tif _duplicate_fixture_body(request["observer_body"],actors[MECHANIC],actors[TEA_HOST]):\n'
       '\t\treturn _output("duplicate_fixture_body_label",scheduled,shelter,worker,tea,access,false)\n'
       '\tif _overlapping_bodies(request["observer_position"],actors[MECHANIC],actors[TEA_HOST]):\n'
       '\t\treturn _output("overlapping_symbolic_footprints",scheduled,shelter,worker,tea,access,false)\n'
       '\tif worker!="at_assigned_work_anchor":')
change('\tif access!="counter_access_in_fixture":','\tif access!="symbolic_counter_line":')
change('current_synthetic_workshop_inquiry_candidate','current_symbolic_workshop_geometry_only')
(output/one).write_text(a)
(output/"narrow-delta.patch").write_text("".join(unified_diff(before.splitlines(True),a.splitlines(True),
                                                            "v1/workshop_availability.gd","v1.1/workshop_availability.gd")))
