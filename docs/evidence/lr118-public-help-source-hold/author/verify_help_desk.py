#!/usr/bin/env python3
"""Read-only exact input audit and independent offline fixture oracle."""
from collections import Counter
from hashlib import sha1, sha256
from itertools import product
import json
from math import dist
import os
from pathlib import Path
import re
import subprocess
import sys

HERE = Path(__file__).resolve().parent
SHARED = HERE.parent
sys.path.insert(0, str(HERE))
import help_desk as H

TREE = "c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER = "581417ae9a2ee74cf9ee2a1ce651c755d609f1cd"
OWNER_BLOB = "07055a69bb9c6cb1a373de87093db454b3e4b159"
ACK = "98699d0f50f181c8180e4357a6b0b254af33b0be"
ARC_OWNER = "7b36ad06126304417e9453978838509971eb0a41"
ROSTER_HEAD = "a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e"
ROSTER_BLOB = "7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0"
ROSTER_SHA = "5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298"
STATION = SHARED/"orom-lr106-civic-safety-station"
STATION_SHA = "dcbf7853e49db61c34f2fbf4defd7f1e2b33ce948dc27830a852f134db034eb7"
ARC_POLICY_SHA = "ed0221fb3e604ea032f0b8bccd07cdec826a98e9a83e5449eef99b84f928297f"
ARC_RESULT_SHA = "f9cb762bd275df6ebbaf1d4f4f7de505505ff5dc1e6c34e3a17b07479dec0d44"
GIT = SHARED/"orom-lr102-inventory-peer/work/orom.bare"
LOCAL = SHARED/"orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project"
STOCK = {
 "game/climate.gd": ("28babaa56050cd980c0193b3f90814d1a31a1b64","6c177549d3e2004066764ea86ede50e613f72d62ec7f8024168d9dd80e46adb0"),
 "game/main.gd": ("19cb08a8cc8efce90be8ea46e725f059da5745bc","214dbdb57b1ee9d20f75eaf98da8b532790ecbe9179381c11b075fcf7f7dac28"),
 "game/main.tscn": ("4676d2643b5b667f8dfc82d6882ecb3563c3f86c","13f463450f5408db93899835898418533a2cd17bf8df976a8098c4fce02fed21"),
 "game/resident_activity.gd": ("d409af507ffba4e229272fea55e552b4f14e45c8","a46ff44f379db7409684460160973738d18639513c85f1c83cb1be1a539d2066"),
 "game/rural_layout.gd": ("9365c7a890a4db64a0b497e1300f4cdf64c15c48","f74c2ddae4e480614f88a3774c5a2d31e30690ff4f1923f171ec010f278680e9"),
 "game/rural_life.gd": ("cc3825b8d62d5815b484ffdf8ab3e0f6f71df3e5","db4b21f3fa30a595bd844ccef97797b79bf56ee74dbabb67159888ce0c681fea"),
 "game/rural_profiles.gd": ("8b47994b494d00da86306b1e89550546bb50d8bc","e70f8d558968cde63727e885c5276b914553271f35dc08fdde4c4b195d47715d"),
 "game/rural_service.gd": ("a47828647551395be26659ea60fdd0af38dcab80","38d56711811531ed49442eeabd4ee1a825da56873d300848e31bdf5cdc1fb98c"),
 "game/rural_world.gd": ("6dc6f21990b3c9e2a0fe49745487c31dc82390ba","658e9e269c67af5609816e1ea7d176612109f9740927d8b5dd035edf35d9b746"),
 "game/settlement.gd": ("003078c16e148d8c7c7b2734e6f79cf93f2d4276","faeb661ac85296ef1e3f7035eb840c26ceb6009da3b09bfffae92ce59e6c5f03"),
 "game/shore.gd": ("a3f31b3894e33cc4dcda07df1443c02481444b8b","56ba88eaa2a106af18b1810e0207807dc58512fa4ebf579ca6c022f8f117b1bb"),
 "game/village_layout.gd": ("51d23fb132b98c6f70a0fb399bcb321d4ed03a45","6ab63f5cab3e97c5d0ad65170df61a9e381199af2a40173bec331cde3f1085ce"),
 "game/village_residents.gd": ("ea66f577fcf5b2c1a9b21f68c43986a7bd81bbe6","101834a48c531c18b87f187f695059cbb1d9a1e758e7a0acb7298fed1f84a9f8"),
 "game/world_save.gd": ("18066e9479863defd7d6a8700a25ba9ec8f45153","4bccf272b1a3bea2b40e0cee00a00019d6815b88b7610f69716a004f2aafabeb"),
}
SIBLINGS = {
 "orom-lr118-school-staffing-v1":"f26f9904d20fbc36b12b08a4a811964baa5a5015256d33b3d5c54ec6c84c1826",
 "orom-lr118-bakery-service-pilot":"565bf395046a45f50968191a0f6d7181d2717a564e6932f8ad39186c2af54002",
 "orom-lr118-clinic-staffing-source":"b576d007ba0c7e630d173649e3bf7e75f5aacf7d0e32b3e4f2dbb4b2ff500a15",
 "orom-lr113-road-v3.3":"a71c9280134a7619e840e0641524068fcecf72e6e788d285e5800061d6e3ba92",
}
checks = []


def require(ok, label):
    if not ok:
        raise ValueError(label)


def check(label, ok):
    require(ok, label)
    checks.append(label)


def hash256(b):
    return sha256(b).hexdigest()


def blob(b):
    return sha1(b"blob " + str(len(b)).encode() + b"\0" + b).hexdigest()


def exact(p, h, oid=None):
    require(p.is_file() and p.resolve() == p.absolute(), "missing exact ordinary input " + str(p))
    b = p.read_bytes()
    require(hash256(b) == h and (oid is None or blob(b) == oid), "changed input " + str(p))
    return b


def env():
    return {"PATH": os.environ["PATH"], "LANG": "C", "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_COUNT": "1", "GIT_CONFIG_KEY_0": "protocol.allow",
            "GIT_CONFIG_VALUE_0": "never", "GIT_NO_LAZY_FETCH": "1", "GIT_TERMINAL_PROMPT": "0",
            "GIT_OPTIONAL_LOCKS": "0"}


def git(*args, status=0):
    ret = subprocess.run(["git","--no-replace-objects","--git-dir",str(GIT),*args],
                         capture_output=True, env=env(), timeout=10, check=False)
    require(ret.returncode == status, "immutable git read " + str(args))
    return ret.stdout


def scope():
    check("Exact public stock commit and frozen tree", H.STOCK == "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
          and git("rev-parse", H.STOCK+"^{tree}").decode().strip() == TREE)
    game = {}
    for path,(oid, digest) in STOCK.items():
        b = git("cat-file", "blob", H.STOCK+":"+path)
        check("Stock exact local+git bytes "+path, b == exact(LOCAL/path,digest,oid) and
              git("ls-tree", H.STOCK, "--", path) == f"100644 blob {oid}\t{path}\n".encode())
        game[path] = b.decode()
    game_tree = git("ls-tree","-r","--name-only",H.STOCK,"--","game").decode().splitlines()
    pattern = ("lr106_yoqand_public_help_candidate|public[ _-]+help|public_help|lost[ _-]+property|"
               "civic[ _-]+help|help[ _-]+desk|[ _-]help[ _-]station|нуқтаи[ _-]ёр[ӣи]")
    found = git("grep","--no-textconv","-inE","-e",pattern,H.STOCK,"--","game",status=1)
    check("Exact stock game tree has no proposed help desk registration or keyed occupation",
          70 < len(game_tree) < 150 and not found and not any("public_help" in x for x in game_tree) and
          "[node name=\"StillWaters\" type=\"Node3D\"]" in game["game/main.tscn"])
    check("Old teahouse author point distinct and no existing place renamed",
          'const COMMUNITY := Vector2(26,174)' in game["game/village_layout.gd"] and
          '{"id":"teahouse", "name":"Чойхонаи деҳа"' in game["game/village_layout.gd"] and
          'func _build_teahouse() -> void:' in game["game/settlement.gd"] and
          'const LEVEL := 6.5' in game["game/village_layout.gd"])
    check("Actual stock Sarband shelter thresholds separately modeled",
          'return rain > 0.08 or wind > 0.73 or fog > 0.55' in game["game/village_residents.gd"] and
          '"shelter": daylight < 0.38 or rain > 0.08 or wind > 0.73 or fog > 0.55' in game["game/climate.gd"])
    check("Stock restoration path no quick write or adoption; held counterexample sourced",
          "game.player.global_position=value.player.position+Vector3.UP*.06" in game["game/world_save.gd"])
    r = exact(SHARED/"orom-lr106-housing-chekal/inputs/roster.v1.json",ROSTER_SHA,ROSTER_BLOB)
    lock=json.loads(exact(SHARED/"orom-lr106-resident-routine-v2/handoff/source-lock.json",
                           "3415457038a965e16121a379963d6c13b258f45acee0315d50333dca898de19d"))
    anchor=lock["related_source_inputs"]["roster"]
    check("Historical exact roster pin anchored separately",anchor["sha256"]==ROSTER_SHA and
          anchor["public_commit"]==ROSTER_HEAD and anchor["git_blob"]==ROSTER_BLOB and anchor["bytes"]==len(r))
    rr=json.loads(r); all_houses=rr["households"]; all_people=[(h,m) for h in all_houses for m in h["members"]]
    local_h = [h for h in all_houses if h["site_id"] == H.VILLAGE]
    local = [m for h in local_h for m in h["members"]]
    roles = Counter(m["day_role"] for _,m in all_people)
    related=[(h,m) for h,m in all_people if m["day_role"] in ("clinic_admin","tea_service","water_service")]
    check("Exact all-world and local count; original household placement scope untouched",
          len(all_houses)==40 and len(all_people)==159 and len(local_h)==14 and len(local)==54 and
          Counter(m["life_stage"] for m in local)=={"adult":25,"elder":4,"adolescent":10,"child":15} and
          Counter(h["home_binding"]["state"] for h in local_h)=={"existing_home":3,"awaiting_placement":11})
    check("No public-help desk role label across exact roster; home, care or utility is not employment",
          len(roles)==19 and not any(re.search("civic|help|visitor|wayfind|desk|public",k,re.I) for k in roles) and
          H.SITE not in r.decode() and all(getattr(H,n)==() for n in
                                       ("ACTUAL_STAFF_ASSIGNMENTS","ACTUAL_SUBSTITUTE_ASSIGNMENTS",
                                        "ACTUAL_PUBLIC_SERVICE_ADMISSION")))
    check("Analogous clinic desk/utility labels not substitutes; both tea-role labels outside Sarband",
          roles["clinic_admin"]==3 and roles["water_service"]==3 and roles["tea_service"]==2 and
          [(m["day_role"], h["home_binding"]["state"]) for h,m in related if h["site_id"]==H.VILLAGE]
          ==[("water_service","awaiting_placement"),("clinic_admin","awaiting_placement")] and
          {h["site_id"] for h,m in related if m["day_role"]=="tea_service"}=={"chashmasor"})
    check("Six exact stock Sarband adult characters remain unrelated role-free profiles",
          len(re.findall(r'"id":"[^"]+","name":"[^"]+","home":"home_0[123]","family"',game["game/village_residents.gd"]))==6)
    for n,s in SIBLINGS.items():
        check("Separate earlier frozen manifest retained "+n, bool(exact(SHARED/n/"freeze-manifest.json",s)))
    return {"stock_game_file_count":len(game_tree), "roster_world_households": len(all_houses),
            "roster_world_members":len(all_people), "roster_local_households":len(local_h),
            "roster_local_members":len(local), "local_roster_adults":25, "local_roster_elders":4,
            "local_roster_children_and_adolescents":25,"world_public_help_roster_labels":0,
            "mapped_stock_staff_or_substitute":0,"local_potentially_confusable_role_counts":
            {"clinic_admin":1,"water_service":1,"tea_service":0},"world_job_labels":len(roles),
            "exact_stock_input_path_to_git_blob":{p:x[0] for p,x in STOCK.items()}}


def station():
    manifest=json.loads(exact(STATION/"freeze-manifest.json",STATION_SHA))
    for path,e in manifest["files"].items():
        check("Archived station exact byte+size "+path,len(exact(STATION/path,e["sha256"]))==e["bytes"])
    policy=json.loads(exact(STATION/"service-preview-policy.json",ARC_POLICY_SHA))
    plan=json.loads(exact(STATION/"site-plan.json",H.SITE_PLAN))
    result_bytes=exact(STATION/"station-source-replay.json",ARC_RESULT_SHA)
    r=json.loads(result_bytes)
    cli=[sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(STATION/"verify_public_help_station.py"),
         "--stock-git",str(GIT),"--shared",str(SHARED),"--spatial",str(SHARED/"orom-lr106-spatial-guard"),
         "--travel-v2",str(SHARED/"orom-lr106-travel-spine-v2"),
         "--travel-v3",str(SHARED/"orom-lr106-travel-spine-v3/source-v3-replay.json"),
         "--clinic",str(SHARED/"orom-lr106-clinic-site-alternate"),
         "--debland",str(SHARED/"orom-lr106-housing-debland/debland-v1/handoff/evidence.json"),
         "--goat-v21",str(SHARED/"orom-lr106-livestock-v2.1/site-handoff.NON_RUNNABLE.json")]
    replay=subprocess.run(cli,capture_output=True,env=env(),timeout=45,check=True)
    check("Exact archived geometry, stock separation and preview re-execute byte-for-byte", replay.stdout==result_bytes)
    check("Archived station is detached and offline with no published-adoption claim",
          manifest["owner_cut"]==plan["owner_cut"]==r["owner_cut"]==ARC_OWNER and
          manifest["stock_head"]==plan["stock_public_head"]==r["stock_head"]==H.STOCK and
          r["stock_tree"]==TREE and r["source_plan_sha256"]==H.SITE_PLAN and
          r["source_preview_policy_sha256"]==ARC_POLICY_SHA and manifest["local_source_site_only"] and
          manifest["native_authority_receipt_sha256"] is None and not manifest["native_started"] and
          not r["native_scene_ran"] and not r["actual_placement_count"])
    adm=plan["admission"]; old=tuple(plan["old_stock_ground_pose_must_not_overwrite_or_trap"])
    fixed=plan["static_shared_near_far_source_collider_contract"]
    oldlocal=(old[2]-H.ROOT[2],old[1]-H.ROOT[1],H.ROOT[0]-old[0])
    rear=next(x for x in fixed["shared_fixed_box_shapes"] if x["id"]=="back_room_wall")
    check("Continue, Default, LAN and placement remain held by actual prior stock pose intersection",
          adm["hold_required"] is True and {k for k,v in adm.items() if v is False}==
          {"continue","default","lan","map","mount","network","npc","officer_role","private_records"} and
          adm["verified_native_and_isolated_profile"] is None and
          tuple(r["declared_old_stock_possible_pose"])==old==(20.23,6.56,190.) and
          all(a-1e-9 <= b <= c+1e-9 for a,b,c in zip(rear["box_min"],oldlocal,rear["box_max"])))
    check("Exact root/site/label, west opening and counter distinct from old visitor buildings",
          tuple(plan["root_xyz_m"])==H.ROOT and plan["yaw_deg"]==-90 and
          plan["stable_proposed_id"]==H.SITE and plan["historical_village_id"]==H.VILLAGE and
          plan["site_display_tg"]=="Ёҳғанд" and plan["world_front_direction"]=="west" and
          plan["name_tg"]==policy["title_tg"]==H.NAME_TG and tuple(plan["entrance_world_xyz_m"])==H.ENTRANCE and
          tuple(plan["counter_stand_world_xyz_m"])==H.COUNTER)
    check("Source small body access across both mesh tiers only with centered opening and ramp",
          fixed["open_passage"]=={"clear_head_height_m":2.28,"no_door_leaf_or_hidden_obstruction":True,
                                  "walkable_y_m":.06,"width_m":1.72} and
          r["clearance_and_source_features"]["measured_from_source_off_axis_clearance_m"]<0 and
          r["clearance_and_source_features"]["clear_chest_eye_and_original_plaque_focus_tiers"]==["near","far"] and
          r["clearance_and_source_features"]["ramp_grade_ratio"]==.04 and
          all(x["sampled_conservative_extra_clearance_m"]==.3075 for x in
              r["clearance_and_source_features"]["centered_route"].values()) and
          [r["assets"][x]["triangles"] for x in ("near","far")]==[780,576])
    geo=plan["stock_route_geometry_world_m"]
    inside=[(18-z,6.5+min(.06,max(0.,(4.65-z)*.04)),190+x) for x,z in plan["local_inside_route_xz_m"]]
    physical=(tuple(geo["stock_gravel_loop_centre"]),tuple(geo["stock_shoulder"]),*inside)
    check("Exact 8 local checkpoints derive from unchanged gravel edge and original dry plan only",
          len(physical)==len(H.APPROACH)==8 and all(dist(a,b)<1e-9 for a,b in zip(physical,H.APPROACH)) and
          physical[0]==H.LOOP and physical[1]==H.SHOULDER and tuple(geo["toe"])==H.TOE and
          r["site_proof"]["actual_shore_mesh_tile_indices"]==[58,59] and
          r["site_proof"]["exact_flat_stock_mesh_vertices"]==162 and
          r["site_proof"]["flat_source_patch_probes"]==4225 and
          r["site_proof"]["dry_source_terrain_only_not_live"] and
          r["cross_cut_source_inventory_comparison"]["deliberate_unchanged_stock_surface_contact_only"]=="sarband_loop")
    intents={kind:tuple(sorted(metadata["choices_tg"])) for kind,metadata in policy["planned_services"].items()}
    check("Original 08:00–18:00 hours and exact neutral menu, no records or actual service",
          tuple(policy["game_minutes_open"])==H.OPEN==(480,1080) and
          intents=={"lost_item":("bag","keys","other"),"public_help":("blocked","lost"),
                    "wayfinding":("loop","shore","tea")} and
          policy["explicitly_not_law_enforcement"] and not policy["actual_dispatch"] and
          not policy["requests_free_text"] and not policy["retains_personal_data"] and not policy["supported_effects"])
    return {"archive_sha256":STATION_SHA,"plan_sha256":H.SITE_PLAN,"archive_result_sha256":ARC_RESULT_SHA,
            "archive_test_cases":r["pure_public_preview"]["source_policy_calls"],"root_xyz":H.ROOT,
            "entrance_xyz":H.ENTRANCE,"counter_xyz":H.COUNTER,"path_source_length_3d_m":
            round(sum(dist(a,b) for a,b in zip(physical,physical[1:])),8),
            "terrain_sample_tiles":[58,59],"original_model_near_far":[780,576],"off_axis_jamb_denial":True,
            "local_segment_only":True,"old_stock_continue_pose_xyz":old,
            "old_pose_intersects_proposed_rear_wall":True,"actual_authority":False}


STAMP=H.Stamp(H.STOCK,H.SITE_PLAN,H.SITE,H.VILLAGE,H.FIXTURE,H.SAMPLE_SCENE,5,27)
WEATHER=H.Weather(0., .28, 0., False, "dry")
ACCESS=H.Access(H.VISITOR,"clear",H.APPROACH,H.COUNTER,"centered","chest_and_eye_clear")
PRIMARY=H.Duty(H.PRIMARY,H.SITE,H.VILLAGE,5,"primary",33,(480,1080),(720,750),"at_desk",
               "local_walk_proved_in_fixture",None)
RESERVE=H.Duty(H.RESERVE,H.SITE,H.VILLAGE,5,"substitute",41,(700,800),None,"at_desk",
               "local_walk_proved_in_fixture",H.PRIMARY)
BASE=H.Observation(STAMP,510,"none",WEATHER,ACCESS,(PRIMARY,))
BAG=H.Request("lost_item","bag")
LOOP=H.Request("wayfinding","loop")
KEYS=H.Request("lost_item","keys")
OTHER=H.Request("lost_item","other")
TEA=H.Request("wayfinding","tea")
SHORE=H.Request("wayfinding","shore")
BLOCKED=H.Request("public_help","blocked")
LOST=H.Request("public_help","lost")
BAD=H.Request("medical","next")
TALLY=Counter()
DIRECT=[]


def run(label,q,b,a,expected,duty="",path=(),direct=True):
    out=H.preview(q,b,a)
    need = (type(out) is H.Result and out.status==expected and out.duty_sample==duty and
            out.route_sample==path and out.actual_effects==() and
            out.world_status=="HOLD_DETACHED_NO_ASSIGNED_STAFF_NO_NATIVE_OR_CONTINUE_ADMISSION")
    require(need,label+" got "+str(out))
    if expected in ("neutral_text_sample","local_segment_sample","beyond_verified_segment",
                    "posted_closure_sample","outside_posted_window","weather_hold_sample"):
        require(type(out.notice_tg) is str and out.notice_tg and not any(s in out.notice_tg
                for s in (H.PRIMARY,H.RESERVE,H.VISITOR,"http","://","@","+992")),label+" non-neutral notice")
    else:
        require(not out.notice_tg,label+" precondition should not publish text")
    if direct:
        DIRECT.append(label)
    TALLY[out.status]+=1
    return out


def cases():
    for q in (BAG,KEYS,OTHER,BLOCKED,LOST):
        run("valid "+str(q),q,BASE,BASE,"neutral_text_sample","primary")
    run("verified return path only",LOOP,BASE,BASE,"local_segment_sample","primary",tuple(reversed(H.APPROACH)))
    for q in (TEA,SHORE):
        run("known landmark unverified outward route "+q.option,q,BASE,BASE,"beyond_verified_segment","primary")
    for q in (None,(),{},["lost_item","keys"],H.Request("",""),H.Request("LOST_ITEM","keys"),
              H.Request("lost_item","private_name"),H.Request("lost_item","bag\nPerson"),
              H.Request("lost_item","claim"),H.Request("lost_item","handover"),
              H.Request("wayfinding","outside_village"),H.Request("wayfinding","private_house"),
              H.Request("public_help","emergency"),H.Request("public_help","urgency"),
              H.Request("network","send"),H.Request("report","register"),H.Request("medical","urgent"),
              H.Request("official_dispatch","call"),H.Request("security","operation"),H.Request(1,True)):
        run("unsupported or untyped payload #"+str(len(DIRECT)),q,BASE,BASE,"unsupported_request")
    class Hook(str):
        def __eq__(self, other):
            raise RuntimeError("unvalidated comparison hook executed")
        def __hash__(self):
            raise RuntimeError("unvalidated hash hook executed")
    injected=H.Request(Hook("lost_item"),"keys")
    run("untyped string subclass not dispatched",injected,BASE,BASE,"unsupported_request")
    for k, values in {"build":("stock",Hook(H.STOCK)),"plan":("layout",None),"site":("teahouse","clinic"),
       "village":("bogiston","Ёҳғанд"),"scope":("native","dev"),"room":("counter","game"),
       "day":(-1,100000,True),"frame":(0,2**31,False,27.)}.items():
        for v in values:
            n=BASE._replace(stamp=STAMP._replace(**{k:v}))
            run("wrong stamp "+k+" #"+str(len(DIRECT)),BAG,n,n,"invalid_fixture_capture")
    for k, fields in {"rain":(-.1,1.1,float("nan"),True,10**400),
       "wind":(-.1,float("inf"),True),"fog":(float("-inf"),-1,"0"),
       "approaching":(0,None,"false"),"ground":(None,"firm","")}.items():
        for v in fields:
            x=BASE._replace(weather=WEATHER._replace(**{k:v}))
            run("invalid weather "+k+" #"+str(len(DIRECT)),BAG,x,x,"invalid_fixture_capture")
    for w in (WEATHER._replace(rain=.08000001),WEATHER._replace(wind=.73000001),
              WEATHER._replace(fog=.55000001),WEATHER._replace(approaching=True),WEATHER._replace(ground="wet")):
        x=BASE._replace(weather=w)
        run("known weather blockage "+str(w),LOOP,x,x,"weather_hold_sample")
    x=BASE._replace(weather=H.Weather(.08,.73,.55,False,"dry"))
    run("stock equal thresholds are not shelter trigger",BAG,x,x,"neutral_text_sample","primary")
    x=BASE._replace(weather=WEATHER._replace(ground="unknown"))
    run("unknown weather surface",BAG,x,x,"weather_access_unverified")
    for field, vs in {"visitor":(H.PRIMARY,"visitor",None),
          "travel":("vehicle","private",True),"route":([],H.APPROACH+(H.LOOP,),tuple([False]*8)),
          "stance":((True,6.56,190.51),(float("nan"),6.56,190.51),(4097,6.56,190.51),
                    [18.86,6.56,190.51],(18.86,6.56)),
          "door":("other_site","front",True),"visibility":("ray_from_other_actor",False)}.items():
        for v in vs:
            x=BASE._replace(access=ACCESS._replace(**{field:v}))
            run("malformed access "+field+" #"+str(len(DIRECT)),BAG,x,x,"invalid_fixture_capture")
    for field, vs in {"travel":("blocked","unknown"), "route":((),H.APPROACH[:-1],H.APPROACH[1:],tuple(reversed(H.APPROACH)),
                            (H.LOOP,H.COUNTER),H.APPROACH[:3]+(H.ENTRANCE,)+H.APPROACH[4:]),
          "stance":(H.ENTRANCE,(18.86,6.481,190.51),(18.86,6.56,190.711),(18.70,6.56,190.67)),
          "door":("jamb","unknown"),"visibility":("occluded","unknown")}.items():
        for v in vs:
            x=BASE._replace(access=ACCESS._replace(**{field:v}))
            run("unverified access "+field+" #"+str(len(DIRECT)),BAG,x,x,"counter_access_unverified")
    for d,m,expected,duty in (
         ((),510,"no_fixture_assignment",""), ((RESERVE,),730,"primary_assignment_missing",""),
         ((PRIMARY,PRIMARY),510,"conflicting_fixture_assignment",""),
         ((PRIMARY,PRIMARY._replace(presence="away")),510,"conflicting_fixture_assignment",""),
         ((PRIMARY,RESERVE),711,"conflicting_fixture_assignment",""),
         ((PRIMARY,RESERVE),720,"neutral_text_sample","substitute"),
         ((RESERVE,PRIMARY),749,"neutral_text_sample","substitute"),
         ((PRIMARY,RESERVE),750,"conflicting_fixture_assignment",""),
         ((PRIMARY,RESERVE),800,"neutral_text_sample","primary"),
         ((PRIMARY,RESERVE._replace(travel="unknown")),720,"fixture_staff_unconfirmed",""),
         ((PRIMARY,),720,"fixture_staff_unconfirmed",""),
         ((PRIMARY._replace(presence="away"),RESERVE),701,"neutral_text_sample","substitute"),
         ((PRIMARY._replace(presence="en_route"),RESERVE),701,"neutral_text_sample","substitute"),
         ((PRIMARY._replace(presence="unknown"),RESERVE),701,"fixture_staff_unconfirmed",""),
         ((PRIMARY._replace(shift=(480,700),pause=None),RESERVE),701,"neutral_text_sample","substitute"),
         ((PRIMARY._replace(travel="blocked"),),510,"fixture_staff_unconfirmed",""),
         ((PRIMARY._replace(travel="unknown"),),510,"fixture_staff_unconfirmed","")):
        x=BASE._replace(duties=d,minute=m)
        run("staff resolution "+str(len(DIRECT)),BAG,x,x,expected,duty)
    for field, vs in {"worker":(H.VISITOR,"stock_gulnora","any_person"),"site":("teahouse","clinic"),
       "village":("bogiston",""),"day":(4,6,True),"role":("substitute","baker","clinic_admin","student"),
       "age":(2,17,121,33.,True),"shift":((479,540),(480,1081),(600,600),(900,600),[480,1080]),
       "pause":((460,480),(480,479),(720,720),(1079,1081)), "presence":("maybe",None),
       "travel":("hired","reachable",True),"covers":(H.PRIMARY,H.RESERVE,True)}.items():
        for v in vs:
            x=BASE._replace(duties=(PRIMARY._replace(**{field:v}),))
            run("not a valid adult site duty "+field+" #"+str(len(DIRECT)),BAG,x,x,"invalid_fixture_capture")
    for v in (None,H.RESERVE,H.VISITOR,"another_primary"):
        x=BASE._replace(minute=721,duties=(PRIMARY,RESERVE._replace(covers=v)))
        run("invalid substitute link "+str(v),BAG,x,x,"invalid_fixture_capture")
    for v in (-1,1440,True,510.0,"510"):
        x=BASE._replace(minute=v)
        run("malformed local time "+str(v),BAG,x,x,"invalid_fixture_capture")
    for v in ("official","active",True,None):
        x=BASE._replace(closure=v)
        run("malformed closure "+str(v),BAG,x,x,"invalid_fixture_capture")
    for x in (None,{},tuple(BASE),lambda: BASE,BASE._replace(duties=[PRIMARY]),
              BASE._replace(duties=(PRIMARY,PRIMARY,PRIMARY)), BASE._replace(access=tuple(ACCESS))):
        run("untyped/sized capture "+str(len(DIRECT)),LOOP,BASE,x,"invalid_fixture_capture")
    deltas=(BASE._replace(minute=511),BASE._replace(closure="posted"),BASE._replace(closure="unknown"),
        BASE._replace(weather=WEATHER._replace(rain=.081)),BASE._replace(weather=WEATHER._replace(wind=.34)),
        BASE._replace(weather=WEATHER._replace(ground="unknown")),BASE._replace(access=ACCESS._replace(travel="blocked")),
        BASE._replace(access=ACCESS._replace(door="jamb")),BASE._replace(access=ACCESS._replace(visibility="unknown")),
        BASE._replace(access=ACCESS._replace(stance=(18.9,6.56,190.51))),BASE._replace(duties=()),
        BASE._replace(duties=(PRIMARY._replace(age=34),)),BASE._replace(duties=(PRIMARY._replace(pause=None),)),
        BASE._replace(duties=(PRIMARY._replace(presence="away"),)),BASE._replace(stamp=STAMP._replace(frame=28)),
        BASE._replace(stamp=STAMP._replace(day=6),duties=(PRIMARY._replace(day=6),)))
    for i,x in enumerate(deltas):
        run("changed valid final projection %02d"%i,BAG,BASE,x,"fixture_capture_changed")
        run("changed initial projection %02d"%i,LOOP,x,BASE,"fixture_capture_changed")
    y=BASE._replace(minute=730,duties=(PRIMARY,RESERVE))
    run("same-stamp order switch cannot reuse earlier answer",LOOP,y,y._replace(duties=tuple(reversed(y.duties))),
        "fixture_capture_changed")

    for m in range(1440):
        x=BASE._replace(minute=m)
        lo,hi=(480,1080)
        expectation=("outside_posted_window","") if not lo<=m<hi else (
            ("fixture_staff_unconfirmed","") if 720<=m<750 else ("neutral_text_sample","primary"))
        run("exact 1440-minute timetable",BAG,x,x,*expectation,direct=False)

    clocks=(0,479,480,600,720,749,750,1079,1080,1439)
    close=("none","posted","unknown")
    weathers=(WEATHER,WEATHER._replace(rain=.081),WEATHER._replace(fog=.551),
              WEATHER._replace(ground="wet"),WEATHER._replace(ground="unknown"))
    accesses=(ACCESS,ACCESS._replace(travel="blocked"),ACCESS._replace(door="jamb"),ACCESS._replace(visibility="unknown"))
    observed_duties=((),(PRIMARY,),(PRIMARY,RESERVE),(PRIMARY,PRIMARY),(RESERVE,),
                     (PRIMARY._replace(presence="unknown"),RESERVE))
    requests=(BAG,KEYS,OTHER,LOOP,TEA,SHORE,BLOCKED,LOST,BAD)
    for m,c,wi,ai,di,qi in product(clocks,close,range(len(weathers)),range(len(accesses)),
                                  range(len(observed_duties)),range(len(requests))):
        x=H.Observation(STAMP,m,c,weathers[wi],accesses[ai],observed_duties[di])
        duty=""; path=()
        if qi==8:
            expected="unsupported_request"
        elif c!="none":
            expected={"posted":"posted_closure_sample","unknown":"closure_unverified"}[c]
        elif m<480 or m>=1080:
            expected="outside_posted_window"
        elif wi:
            expected="weather_access_unverified" if wi==4 else "weather_hold_sample"
        elif ai:
            expected="counter_access_unverified"
        elif di in (0,3,4) or (di==5 and m not in (720,749)):
            expected={0:"no_fixture_assignment",3:"conflicting_fixture_assignment",
                      4:"primary_assignment_missing",5:"fixture_staff_unconfirmed"}[di]
        elif m in (720,749) and di==1:
            expected="fixture_staff_unconfirmed"
        elif m==750 and di==2:
            expected="conflicting_fixture_assignment"
        else:
            expected=("local_segment_sample" if qi==3 else "beyond_verified_segment" if qi in (4,5)
                      else "neutral_text_sample")
            duty="substitute" if m in (720,749) and di in (2,5) else "primary"
            if qi==3:
                path=tuple(reversed(H.APPROACH))
        run("independent cross-product oracle "+str((m,c,wi,ai,di,qi)),requests[qi],x,x,expected,duty,path,direct=False)
    return {"directed":len(DIRECT),"minute_cases":1440,"cross_product": 10*3*5*4*6*9,
            "directed_labels":DIRECT,"status_counts":dict(TALLY),"effects":0,
            "same_stamp_payload_changes_verified":2*(len(deltas)-2)+1,
            "changed_frame_or_day_directional_cases":4}


def main():
    evidence=scope()
    archive=station()
    report={"schema":"orom.lr118.public-help-desk-read-only-replay/1",
            "owner_LR118_head":OWNER,"owner_blob":OWNER_BLOB,"bundle_j2_ack":ACK,
            "source_evidence_checks":checks,"source_evidence":evidence,
            "public_help_station_original_offline":archive,"testing":cases(),
            "world_status":H.WORLD_HOLD,"no_real_public_service_or_routing":True,"no_new_stock_content":True,
            "runtime_engine_started":False,"repo_write":False,"native_authority":False}
    print(json.dumps(report,indent=2,ensure_ascii=False,sort_keys=True,allow_nan=False))


if __name__=="__main__":
    main()
