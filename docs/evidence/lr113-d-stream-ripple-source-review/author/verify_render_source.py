#!/usr/bin/env python3
"""LR122/D exact stock render source audit and detached stream-impulse oracle.
Does not open a game, Godot, cache, media, profile, device or network.
"""
import argparse
from collections import Counter
import hashlib
import itertools
import json
import math
from pathlib import Path
import re
import struct
import subprocess
import sys

ROOT=Path(__file__).resolve().parent
C="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
T="c22088d6472efbd1a9651ac522fd330dc6aa524b"
OWNER="28580bf13c9eeb0cde495abd7f51ccd08a826682"
A35="5fe5ba6e41e54571879bd5501f7983176c02f233"
AM="c40417a35695d8b355e2bec3160ab50573e2f85ad811b60170203d00cb1a3523"
AR="cf6c72b33320df4b51ab81ae17fce0dbd9bf02ae0919016a7aad817e71e6a5cf"
AP="b3c97fbf299da16a8c0ba92c88f232739a0b4950d1897df9967d05678312f619"
ASCRIPT="902e0fce45ce23307296752a0f09846cca6d0ff7434791b6e17239890b904b6a"
AHELP="7fec65eceded3ea2d7210672d05553d4df99dba6d6c70ff86c9d1485436aa0e0"
PUB_PREFIX="docs/evidence/lr053-rural-assets/asset-pack/lr103/a35-readiness-v1.2/"
PUB_MAP={"freeze-manifest.json":("1b1e4baf16109beb4fde42ebdc89e9c86047f0e4",4355,AM),
         "source-replay.json":("96d3bd930f05b3094aa3e9ecb455c5117616022d",102935,AR),
         "peer/independent-a35-v1.2.json":("c6c6386672524fdfd8aed484f2da7ee8543316bf",5197,AP)}
LR117="a1362b2c78e6fcd9d7c66e7710e06d9c85eeac27f1fd18a5401f61353c686d6d"
LR119="6a8e758b7a37960fc217ee9ab1dd453bbdcb879411d12d21860c92366e76f0ac"
STREAM="shaders/rural_stream.gdshader"
RING_LOC="candidate/rural_stream_ring.fragment.txt"


def need(ok,why):
    if not ok:
        raise ValueError(why)


def has(s,*parts):
    for p in parts:
        need(p in s,"source clause missing "+p[:85])


def sha(b):
    return hashlib.sha256(b).hexdigest()


def oid(kind,b):
    return hashlib.sha1((kind+" "+str(len(b))+"\0").encode("ascii")+b).hexdigest()


def read(path,h=None):
    need(path.is_file() and path.resolve()==path.absolute() and path.stat().st_size<5000000,"only directly named public source preimages")
    b=path.read_bytes()
    need(h is None or sha(b)==h,"digest mismatch: "+path.name)
    return b


def func(src,name):
    m=re.search(r"(?m)^(?:static )?func "+re.escape(name)+r"\(",src)
    need(m is not None,"missing GDS source fragment: "+name)
    return re.split(r"(?m)^(?:static )?func ",src[m.start():],maxsplit=2)[1]


def literals(s):
    return [float(x) for x in re.findall(r"(?<![A-Za-z0-9_.])-?(?:\d+(?:\.\d*)?|\.\d+)",s)]


def git_factory(db):
    env={"PATH":"/usr/bin:/bin","LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":"/dev/null",
         "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_OPTIONAL_LOCKS":"0","GIT_ALLOW_PROTOCOL":"",
         "GIT_TERMINAL_PROMPT":"0"}
    def git(*args):
        return subprocess.run(["/usr/bin/git","-c","protocol.allow=never","--git-dir="+str(db),*args],
                              env=env,capture_output=True,check=True,timeout=12).stdout
    return git


def stock(ss,git):
    g=git("cat-file","commit",C)
    need(oid("commit",g)==C and g.startswith(("tree "+T+"\n").encode()) and oid("tree",git("cat-file","tree",T))==T,
         "exact stock commit/tree")
    runtime=[]
    for line in git("ls-tree","-r","-z",T,"--","game","shaders").split(b"\0"):
        if not line:
            continue
        p=line.split(b"\t",1)[1].decode()
        if Path(p).suffix in (".gd",".tscn",".gdshader",".gdshaderinc"):
            runtime.append(p)
    need(len(runtime)==98 and len(set(runtime))==98 and len([k for k in runtime if k.endswith(".gd")])==82,
         "render source inventory")
    fs={}; index={}
    for key in runtime+["project.godot","qa/render_budget_capture.gd","docs/RENDER_BUDGET_17.md","docs/RENDER_WORK_05.md"]:
        b=git("cat-file","blob",C+":"+key)
        obj=oid("blob",b)
        need(git("ls-tree",T,"--",key)==f"100644 blob {obj}\t{key}\n".encode(),"stock Git object "+key)
        fs[key]=b.decode("utf-8")
        index[key]={"sha256":sha(b),"git_blob":obj,"bytes":len(b)}
    need(len(index)==102,"stock closure")
    local=ss/"orom-lr103-lan-fixture-project/lan-fixture-source-v1/frozen-stage/project"
    keys=["project.godot"]+["game/"+p+".gd" for p in ("main","atmosphere","climate","settlement","rural_world","rural_layout",
        "world_stream","render_budget","performance_meter","phone","npc","rural_resident","village_resident",
        "rural_life","rural_residents","village_residents","lodges","orchard_lod","ripple","settings_panel")]+[
        STREAM,"shaders/water.gdshader","shaders/rain.gdshader","shaders/panorama.gdshader","shaders/lake_sky.gdshaderinc",
        "shaders/terrain.gdshader","shaders/rural_terrain.gdshader"]
    for k in keys:
        need(read(local/k,index[k]["sha256"])==fs[k].encode(),"local source drift "+k)
    need(index[STREAM]["sha256"]=="b7ae51debf93348c10c6cdae7d67460f24d5a89b0e92b5e9bdaf2bb5df61e43a",
         "stream kernel exact pinned preimage")
    return fs,runtime,{"all_stock_source_bytes":sum(v["bytes"] for v in index.values()),"runtime_file_count":len(runtime),
                      "total_pinned_blobs":len(index),"local_donor_crosscheck_count":len(keys),
                      "all_pins_digest":sha(json.dumps(index,sort_keys=True,separators=(",",":")).encode()),
                      "discussed_render_preimages":{k:index[k] for k in keys+["qa/render_budget_capture.gd","docs/RENDER_BUDGET_17.md","docs/RENDER_WORK_05.md"]}}


def deps(a,ss,git):
    frozen=ss/"orom-lr103-a35-perf-corrected/a35-readiness-v1.2"
    ref=ss/"orom-lr103-a35-perf/reference"
    peer=ss/"orom-lr103-a35-v12-peer"
    helper=ss/"orom-lr103-a35-peer/independent_a35.py"
    receipt_path=peer/"independent-a35-v1.2.json"
    script=peer/"independent_review.py"
    read(helper,AHELP);read(script,ASCRIPT)
    manifest=json.loads(read(frozen/"freeze-manifest.json",AM))
    peer_data=json.loads(read(receipt_path,AP))
    local=json.loads(read(ROOT/"published-a35-provenance.json"))
    files={f.relative_to(frozen).as_posix() for f in frozen.rglob("*") if f.is_file()}
    need(files==set(manifest["candidate_files"])|{"freeze-manifest.json"} and len(files)==14,"unsealed A35 input")
    for k,v in manifest["candidate_files"].items():
        b=read(frozen/k,v["sha256"])
        need(len(b)==v["bytes"],"A35 inventory bytes")
    need(local["ref"]==A35 and local["path_prefix"]==PUB_PREFIX and
         set(local["paths"])=={PUB_PREFIX+f for f in files|{"peer/independent-a35-v1.2.json","peer/independent_a35.py","peer/independent_review.py"}} and
         len(local["paths"])==17 and local["device_observed"] is False and local["externally_written"] is False,
         "A35 public commit is evidence-only")
    for name,(blob,count,h) in PUB_MAP.items():
        p=receipt_path if name.startswith("peer/") else frozen/name
        b=read(p,h); r=local["readbacks"][name]
        need(r["git_blob"]==oid("blob",b)==blob and r["bytes"]==len(b)==count and
             r["url"]=="https://github.com/Khayom1/orom-game/blob/"+A35+"/"+PUB_PREFIX+name,
             "public Git blob and local source receipts")
    need(manifest["baseline_commit"]==C and manifest["baseline_tree"]==T and manifest["advisory_default_off"] and
         manifest["synthetic"]["independently_witnessed_device_frames"]==0 and manifest["synthetic"]["raw_intervals"]==10521 and
         not any(manifest[k] for k in ("native_runtime_started","actual_android_presentation_verified","physical_device_verified",
                                     "measured_android_memory_thermal_or_gpu_verified","apk_or_ci_executed")) and
         peer_data["status"]=="ACCEPT_SOURCE_ONLY" and not peer_data["Godot_started"] and not peer_data["real_A35_metrics"],
         "no hardware claim from A35")
    lock=json.loads(read(frozen/"stock.lock.json",manifest["stock_lock_sha256"]))
    need(lock["commit"]==C and lock["tree"]==T and len(lock["sources"])==18,"A35 exact baseline")
    for k,v in lock["sources"].items():
        b=read(ref/k,v["sha256"])
        need(len(b)==v["bytes"] and oid("blob",b)==v["git_blob"] and git("cat-file","blob",C+":"+k)==b,"A35 frozen preimage "+k)
    e=json.loads(read(ss/"orom-lr117-driving-eligibility-v1.1-peer/independent-result.json",LR117))
    f=json.loads(read(ss/"orom-lr119-j2-transfer-candidate/source-file-allowlist.json",LR119))
    need(e["stock"]==f["stock"]==C and e["stock_tree"]==f["tree"]==T and
         not e["runtime_or_integration_or_native_or_save_or_CI"] and not f["native_approval"] and not f["stock_approval"],
         "previous lane dependencies are not rendering approval")
    if a.replay_a35:
        proc=subprocess.run([sys.executable,"-IOB" if sys.flags.optimize else "-IB",str(script),str(frozen),str(ref),
          "--manifest",AM,"--parser",str(a.parser_dir),"--prior-helper",str(helper)],check=True,capture_output=True,timeout=60)
        need(sha(proc.stdout)==AP,"A35 independent replay not exact")
    return {"published_a35":A35,"published_paths":17,"local_a35_manifest":AM,"local_a35_source_replay":AR,
            "a35_prior_independent_receipt":AP,"a35_exact_source_preimages":18,"observed_a35_frames":0,
            "synthetic_a35_intervals":10521,"only_portable_advice_default_off":True,
            "lr119_source_dependency":LR119,"lr117_final_eligibility_peer_dependency":LR117,
            "no_prior_authority_carried_into_render":True}


def smooth(lo,hi,v):
    f=min(max((v-lo)/(hi-lo),0.),1.)
    return f*f*(3.-2.*f)


def clamp(v,lo=0.,hi=1.):
    return min(max(v,lo),hi)


def climate_model(src):
    sample=func(src,"sample")
    text=src.split("const FRONTS := [",1)[1].split("]",1)[0]
    fronts=[tuple(literals(x)) for x in re.findall(r"Vector3\(([^)]+)\)",text)]
    need(fronts==[(11.85,2.15,.92),(42.8,3.3,.74),(77.,2.7,1.)],"weather front preimages")
    has(src,"const CYCLE_HOURS := 96.0","const SECONDS_PER_HOUR := 60.0")
    has(func(src,"_pulse"),"smoothstep(start, peak, t) * (1.0 - smoothstep(fall, end, t))")
    has(sample,"var phase := (hour - 6.0) * TAU / 24.0","sin(phase) * 0.86 + 0.09",
        "smoothstep(-0.17, 0.18, elevation)","Vector3(cos(phase), elevation, -0.48 - 0.14 * sin(phase)).normalized()",
        "fposmod(total_hours - front.x + 12.0, CYCLE_HOURS) - 12.0",
        "_pulse(-2.8, -0.38, front.y - 0.2, front.y + 2.35, t)",
        "_pulse(0, 0.44, front.y - 0.6, front.y, t)","0.91 + 0.09 * sin(t * 9.4)",
        "_pulse(0, 0.56, front.y, front.y + 3.7, t)",
        "_pulse(front.y - 0.5, front.y + 0.4, front.y + 0.65, front.y + 2.3, t) * 0.37",
        "_pulse(3.0, 5.1, 6.0, 8.4, hour) * (0.64 - 0.29 * cos(weather_phase))",
        "0.22 + 0.12 * cos(weather_phase * 5.0) + 0.09 * sin(weather_phase * 8.0)",
        "lerpf(fair_cloud, 0.97, cloud_front)",'elif fog > 0.43: description = "Туман"')
    def phase(t):
        h=t%24.
        w=((h-6.)*math.tau)/24.
        el=math.sin(w)*.86+.09
        day=smooth(-.17,.18,el)
        sun=(math.cos(w),el,-.48-.14*math.sin(w))
        sun_y=sun[1]/math.hypot(*sun)
        pulse=lambda a,b,c,d,t:smooth(a,b,t)*(1.-smooth(c,d,t))
        cloud,rain,wet,mist=0.,0.,0.,0.
        for at,length,power in fronts:
            q=(t-at+12.)%96.-12.
            cloud=max(cloud,pulse(-2.8,-.38,length-.2,length+2.35,q))
            rain=max(rain,pulse(0.,.44,length-.6,length,q)*power*(.91+.09*math.sin(q*9.4)))
            wet=max(wet,pulse(0.,.56,length,length+3.7,q)*power)
            mist=max(mist,pulse(length-.5,length+.4,length+.65,length+2.3,q)*.37)
        wphase=t*math.tau/96.
        mist=max(mist,pulse(3.,5.1,6.,8.4,h)*(.64-.29*math.cos(wphase)))
        fair=.22+.12*math.cos(wphase*5.)+.09*math.sin(wphase*8.)
        return {"daylight":day,"sun_y":sun_y,"cloud":fair+(.97-fair)*cloud,"rain":rain,"wetness":wet,"fog":mist}
    return phase


def math_weather(v,q,z,indoors):
    e=(.105*(1.-v["daylight"])+smooth(-.05,.46,v["sun_y"])*1.12)*(1.-v["cloud"]*.86)
    rain=v["rain"]
    mist=v["fog"]
    extinction=max(0.,mist*.071+rain*.012)
    fog=(.00072 if z>216. else .0018)+mist*.071+rain*.012
    visible=rain>.012 and not indoors
    return {"preset":q,"eye_zone_z_m":z,"indoors":indoors,"stock_analytic_fog_density":round(fog,12),
            "stock_weather_only_horizon_opacity":round(1.-math.exp(-extinction*1200.),12),
            "daylight_directional_energy_scalar":round(e,12),"sun_shadow_weather_gate":q>0 and e>.18,
            "sun_shadow_frozen_QA_after_apply_settings":q>0,"sun_shadow_distance_m":(22,42,64)[q],
            "sun_shadow_splits_configured":2,"scheduled_rain_quads_if_visible":int((900,1600,2500)[q]*math.sqrt(rain)) if visible else 0,
            "rain_visible_by_stock_gate":visible,"allocated_rain_instances":2500}


def scene_source(s,runtime):
    m=s["game/main.gd"]; a=s["game/atmosphere.gd"]; rw=s["game/rural_world.gd"]
    ss=s["game/settlement.gd"]; sw=s["game/world_stream.gd"]; phone=s["game/phone.gd"]; o=s["game/orchard_lod.gd"]
    p=s["project.godot"]; qa=s["qa/render_budget_capture.gd"]; water=s["shaders/water.gdshader"]
    has(p,'renderer/rendering_method="mobile"','lights_and_shadows/directional_shadow/size=1024','window/stretch/mode="canvas_items"',
        'anti_aliasing/quality/msaa_3d=0','common/physics_ticks_per_second=60')
    has(func(m,"_create_environment"),"environment.fog_enabled = true","environment.background_mode = Environment.BG_SKY")
    setup=func(a,"setup")
    has(setup,"Sky.PROCESS_MODE_INCREMENTAL","Sky.RADIANCE_SIZE_64","env.fog_sky_affect = 0.0",
        "DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS","batch.mesh = QuadMesh.new()","batch.instance_count = 2500",
        "rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF")
    apply=func(a,"apply")
    has(apply,"sunlight.light_energy = (0.105 * (1.0 - day) + smoothstep(-0.05, 0.46, sun_dir.y) * 1.12) * (1.0 - clouds * 0.86)",
        "quality > 0 and sunlight.light_energy > 0.18","(0.00072 if eye.z>216.0 else 0.0018) + mist * 0.071 + strength * 0.012",
        "maxf(0.0, mist * 0.071 + strength * 0.012)","weather_extinction * WEATHER_HORIZON_PATH_M",
        'mat.set_shader_parameter("weather_haze", weather_haze)',"rain.visible = strength > 0.012 and not indoors",
        "int([900, 1600, 2500][quality] * sqrt(strength))")
    has(a,"const WEATHER_HORIZON_PATH_M := 1200.0")
    mature=func(m,"_apply_settings")
    has(mature,"msaa_3d=Viewport.MSAA_2X if q==2 else Viewport.MSAA_DISABLED",
        "sun.directional_shadow_max_distance=[22.0,42.0,64.0][q]","sun.shadow_enabled=q>0",
        "if settlement!=null: settlement.quality=q","lodges.quality=q","atmosphere.quality=q")
    has(func(m,"_render_surface_size"),"if viewport is Window:return (viewport as Window).size","stretched2D visible rect")
    has(func(m,"_create_ui"),"var layer:=CanvasLayer.new()","layer.add_child(controls)","layer.add_child(settings_panel)")
    has(func(m,"_adapt_quality"),"not bool(settings.adaptive) or smoke_test or settings_panel.visible","Engine.get_frames_per_second()")
    has(func(m,"_process"),"_update_rural_observers()","_update_climate(wall_interval)","rural_world.set_water_phase(")
    has(func(m,"_update_climate"),"lodges.under_roof(player.global_position)",
        "products.seat>=0","atmosphere.apply(state, camera.global_position, foreground, inside)","lodges.light_scene(state, camera.global_position)")
    has(s["game/performance_meter.gd"],"const CAPS := [30,60,120]",
        'RenderingServer.frame_post_draw.connect','"presentation_timing":false')
    has(phone,"const SCREEN_SIZE := Vector2i(480,1000)","const CAMERA_SIZE := Vector2i(360,640)",
        "screen_viewport.disable_3d=true","camera_viewport.world_3d=get_viewport().world_3d",
        "camera_viewport.msaa_3d=Viewport.MSAA_DISABLED",
        "lens.current=true")
    has(func(phone,"_update_viewports"),'UPDATE_ALWAYS if is_open and screen_on and not _background',
        'ui!=null and ui.current_app=="camera" and not _background')
    has(func(rw,"_render_cameras"),"SubViewport.UPDATE_DISABLED:continue","viewport.get_camera_3d()")
    has(o,"const CHECK_INTERVAL:=0.25","const CAMERA_STEP:=0.25","const NEAR_DISTANCE:=25.0",
        "const MID_DISTANCE:=75.0","const FAR_DISTANCE:=190.0","ids.size()<2")
    has(rw,"[0.0,25.0,75.0][lod]","[25.0,75.0,190.0][lod]",
        "SHADOW_CASTING_SETTING_SHADOWS_ONLY if batch in [6,7]",
        "const SITE_LOAD:=280.0","const SITE_UNLOAD:=340.0",
        "const DECOR_LOAD:=150.0","const DECOR_UNLOAD:=212.0","const DECOR_BUDGET_USEC:=2000")
    has(sw,"const CELL_SIZE:=64.0","const PHYSICS_RADIUS:=80.0","const MIDDLE_RADIUS:=192.0","const VIEW_RADIUS:=384.0",
        "const RECONCILE_MS:=220","const MAIN_BUDGET_US:=2000")
    has(func(rw,"_process"),"_advance_stream(delta)","site:=Settlement.new()","site.configure_site(definition)",
        "site.set_observer(player.global_position);site.update_climate(state)")
    fog_flags=[k for k in runtime+["project.godot"] if re.search(r"\bvolumetric_fog[\w]*",s[k])]
    need(not fog_flags,"unexpected volumetric fog token")
    shader_pass={"lake_engine_fog_disabled":"fog_disabled" in water.splitlines()[1],
                 "inland_stream_engine_fog_explicitly_disabled":"fog_disabled" in s[STREAM].splitlines()[1],
                 "authored_shadow_off_for_lake_and_stream": "surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF" in func(m,"_create_water")
                     and "water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF" in func(rw,"_build_stream")}
    need(shader_pass=={"lake_engine_fog_disabled":True,"inland_stream_engine_fog_explicitly_disabled":False,
                       "authored_shadow_off_for_lake_and_stream":True},"water surface policy")
    has(water,"if (mist == 0.0 && rain == 0.0)","if (weather_haze.a > 0.0)","if (distant_weight > 0.0)")
    has(s["shaders/panorama.gdshader"],"if (AT_CUBEMAP_PASS)","COLOR = lit_sky(")
    has(s["shaders/rain.gdshader"],"depth_draw_never, shadows_disabled","ALPHA = amount * opacity")
    terrain=s["shaders/rural_terrain.gdshader"]
    has(terrain,"vec3 dx=dFdx(world_position);","if (backdrop) {","discard;","if (outer_distance<.01)",
        "if (max(road,shoulder)>0.0)","if (rock>0.0)","if (rock_normal_weight>0.0)",
        "rain_wetness*(.60+.40*macro)+riverside*.09")
    reads=re.findall(r"(?m)^    (?!if ).*?\btextureGrad\((field|soil_albedo|soil_normal|soil_roughness),",terrain)
    need(Counter(reads)==Counter({"field":2,"soil_albedo":1,"soil_normal":1,"soil_roughness":1}),
         "ordinary terrain unconditional Grad source expressions")
    need(not re.search(r"\bfog\b",terrain),"terrain conditional passes not directly selected by fog")
    has(func(phone,"_capture_allowed"),'not _background and is_open and screen_on',
        'ui.current_app=="camera"')
    has(func(qa,"scenario"),"game.set_process(false)","game.player.set_physics_process(false)","await settle_scene()",
        "game.atmosphere.apply(Climate.sample(hour),eye,0.0,false)","game.process_mode=Node.PROCESS_MODE_DISABLED;Engine.time_scale=0.0")
    has(func(qa,"measure"),"game.settings.adaptive=automatic;game._apply_settings()","for sample in 60:",
        "raw.append(row)")
    has(func(qa,"run"),'"village-fog",14.65,Vector3(-250,Rural.height(-250,760)+1.62,760),Vector3(-250,44,945)',
        '"coast-day",8.5,Vector3(64,Shore.height(64,38)+3,38)')
    has(func(qa,"settle_scene"),"not stream.worker_active","stream.queued_cells==0","not content.decor_pending",
        "content.sites_building.is_empty()")
    has(s["docs/RENDER_BUDGET_17.md"],"There is\nno final report, ABBA timing block, or image-quality acceptance for this run.",
        "The cause of signal9 is not established.")
    npc=s["game/npc.gd"]
    has(s["game/rural_resident.gd"],'extends "res://game/village_resident.gd"')
    has(s["game/village_resident.gd"],'extends "res://game/npc.gd"','super._physics_process(delta)')
    has(func(npc,"_physics_process"),"(0.32 if distance_to_player < 24.0 else 1.3) + rng.randf_range(0.0, 0.09)",
        "_perceive(player_ref)")
    see=func(npc,"_perceive")
    has(see,"if perceived_distance > 20.0:", "perceived_distance > 2.3 and forward.dot(offset.normalized()) < -0.15",
        "1 | 16","intersect_ray(query).is_empty()")
    need("fog" not in see and see.count("intersect_ray(")==1,"vision confound not fog-specific")
    has(s["game/rural_life.gd"],"const NEAR_DISTANCE:=225.0","const FAR_DISTANCE:=250.0","const STEP:=0.5")
    phase=climate_model(s["game/climate.gd"])
    now=phase(14.65); mild=phase(8.5)
    village=math_weather(now,1,760.,False)
    coast=math_weather(mild,1,38.,False)
    clear=math_weather(now|{"fog":0.},1,760.,False)
    need(abs(now["fog"]-.37)<1e-10 and now["rain"]==0. and now["wetness"]>.7 and
         village["stock_analytic_fog_density"]==.02699 and village["sun_shadow_weather_gate"] and
         village["scheduled_rain_quads_if_visible"]==0 and coast["stock_analytic_fog_density"]==.0018 and
         village["sun_shadow_weather_gate"]==clear["sun_shadow_weather_gate"] and clear["stock_analytic_fog_density"]==.00072,
         "computed frozen fixture weather contexts")
    convert=lambda x:{k:round(v,12) for k,v in x.items()}
    threshold=[]
    for rain,indoors,q in itertools.product((math.nextafter(.012,0.),.012,math.nextafter(.012,1.),.36,1.),(False,True),range(3)):
        val=math_weather(now|{"rain":rain},q,760.,indoors)
        want=0 if rain<=.012 or indoors else int((900,1600,2500)[q]*math.sqrt(rain))
        need(val["scheduled_rain_quads_if_visible"]==want and val["rain_visible_by_stock_gate"] is (rain>.012 and not indoors),
             "rain threshold separate")
        threshold.append([rain,indoors,q,want])
    return {"stock_ordinary_optical_fog_enabled":True,"no_volumetric_fog_script_or_scene_tokens":fog_flags,
            "qa_render_cases":{"documented_coast_8.5":{"climate":convert(mild),"settings":coast},
                "documented_village_14.65":{"climate":convert(now),"settings":village},
                "same_village_counterfactual_only_fog_scalar_changed":{"settings":clear,"is_real_stock_time":False}},
            "camera_state":{"shore_village_qa_not_paired_for_fog_attribution":True,"uses_artificial_frozen_scene":True,
                "historical_second_signal9_cause_not_established":True,"camera_targets_are_not_device_readback":True,
                "closed_phone_camera_disabled":True,"camera_viewport_nominal_size":[360,640],
                "camera_viewport_nominal_pixels":230400,"separate_2d_phone_screen_nominal_size":[480,1000],
                "main_ui_not_replaced_or_scaled_by_this_packet":True},
            "neighborhood":{"forest_lod_m":[25,75,190],"site_load_unload_m":[280,340],"decor_load_unload_m":[150,212],
                "terrain_phys_mid_view_m":[80,192,384],"terrain_reconcile_ms":220,"decor_soft_budget_source_us":2000,
                "npc_near_far_m":[225,250],"npc_vision_ray_at_most_one_per_eligible_decision":True,
                "npc_vision_radius_m":20.0,"npc_vision_timer_near_s":[.32,.41],"npc_vision_timer_far_s":[1.3,1.39],
                "stock_fog_does_not_gate_that_ray":True,"queue_activity_may_confuse_unsettled_benchmark":True},
            "water_path_differences":shader_pass,"rain_threshold_controls":len(threshold),
            "rural_terrain_source_work":{"unconditional_textureGrad_calls_for_surviving_fragments":dict(Counter(reads)),
                "backdrop_coverage_discards_before_projection":True,"gravel_rock_and_normal_branches_spatial_not_fog":True,
                "wetness_changes_shading_not_this_branch_count":True,"actual_fragment_count":None},
            "known_source_ui_and_scale_budget":scaling(s["game/render_budget.gd"]),
            "village_lamp_source_rows":lamps(s,now)}


def scaling(src):
    has(src,"const BASE_SCALES:=[0.68,0.85,1.0]","const SHORT_EDGES:=[540.0,720.0]","const LONG_EDGES:=[1200.0,1600.0]",
        "var bounded:=adaptive and q<2 and valid","minf(SHORT_EDGES[q]/short_edge,LONG_EDGES[q]/long_edge)",
        "minf(0.60,ceiling)","maxi(1,int(framebuffer.x*scale_factor))")
    examples={}
    for w,h in ((2340,1080),(1080,2340),(1280,720),(2560,1440)):
        preset=[]
        for q,adaptive in itertools.product(range(3),(False,True)):
            cap=(.68,.85,1.)[q]
            if adaptive and q<2:
                cap=min(cap,(540,720)[q]/min(w,h),(1200,1600)[q]/max(w,h))
            preset.append({"preset":q,"adaptive":adaptive,"estimate_3d":[int(w*cap),int(h*cap)],
                           "ceiling":round(cap,12),"floor":round(min(.6,cap),12),"UI_pixel_extent_not_reduced":True})
        examples[f"{w}x{h}"]=preset
    need(examples["2340x1080"][3]["estimate_3d"]==[1560,720] and examples["2340x1080"][2]["estimate_3d"]==[1989,918] and
         examples["1280x720"][3]["estimate_3d"]==[1088,612],"stock budget arithmetic")
    return {"examples_not_device_readback":examples}


def lamps(s,climate):
    site=s["game/settlement.gd"]; layout=s["game/rural_layout.gd"]
    has(site,"var quality := 1")
    has(func(site,"_process"),"if _light_clock<0.25: return","15.0 if inside else 24.0",
        "distance_squared_to(_observer)<limit*limit and (inside or _light_level>0.34)",
        "if quality==0 and light.global_position.distance_to(_observer)>9.0: light.visible=false")
    has(func(site,"_lamp"),"lamp.omni_range = 4.4","lamp.shadow_enabled = false","lamp.visible = false")
    has(func(s["game/lodges.gd"],"light_scene"),"13.0 if inside else 25.0","level>0.32","quality == 0 and distance > 8.0")
    has(func(s["game/lodges.gd"],"_lamp"),"lamp.shadow_enabled = false")
    has(func(site,"_build_home"),'guest_room := site_id=="sarband" and str(data.id)=="home_02"',
        "for room in 2:","_lamp(node,furniture,Vector3(x-1.25,1.24,4.1))",
        "if not guest_room:_lamp(node,furniture,Vector3(-.6,2.55,-2.0))")
    has(func(site,"_shell"),"_lamp(node,art,Vector3(-4.82,2.02,-5.40),false)")
    has(func(site,"_build_teahouse"),"for table in 3:", "var z := -3.1+table*3.0","_lamp(node,furniture,Vector3(2.3,2.45,z))")
    need("_lamp(" not in func(site,"_service_details"),"unexpected extra service lamp")
    has(func(site,"_root"),"-PI/2 if center.x<site_center.x else PI/2")
    d=layout.split('{"id":"bogiston"',1)[1].split('{"id":"chashmasor"',1)[0]
    centers={name:tuple(map(float,vec.split(","))) for name,vec in re.findall(r'{"id":"(bog_home_\d+)"[^}]+?"center":Vector2\(([^)]+)\)',d)}
    need(len(centers)==3 and '"community":Vector2(-221,824)' in d and '"center":Vector2(-250,800)' in d,
         "frozen three houses and community")
    level=clamp(max(1.-climate["daylight"],climate["cloud"]*.52))
    coords=[]
    for key,(x,z) in (centers|{"community":(-221.,824.)}).items():
        lamp=[((-4.82,2.02,-5.4),False)]
        if key=="community":
            lamp += [((2.3,2.45,-3.1+3*j),True) for j in range(3)]
        else:
            lamp += [((v-1.25,1.24,4.1),True) for v in (-3,3)]+[((-.6,2.55,-2.),True)]
        side=-1. if x<-250. else 1.
        coords += [(key,(x+side*p[2],34.+p[1],z-side*p[0]),inside) for p,inside in lamp]
    ranges=[]
    for key,p,inside in coords:
        d=math.dist((p[0],p[2]),(-250.,760.))
        ranges.append((d,inside,key))
    counts={
       "allocated_authored_village_omnis_if_site_completed":len(coords),
       "indoor":sum(i for _,i,_ in ranges),"outdoor":sum(not i for _,i,_ in ranges),
       "upper_bound_eligible_by_qa_eye_horizontal_only":sum(d<(15. if i else 24.) and (i or level>.34) for d,i,_ in ranges),
       "nearest_airline_to_any_authored_lamp_qa_xz_m":round(min(d for d,_,_ in ranges),8),
       "nominal_village_cloud_light_level":round(level,8),
       "default_streamed_site_quality_1_no_direct_site_quality_set_in_constructor":True,
       "not_live_visibility_or_draw_calls":True,"locally_authored_omni_shadows":False}
    need(len(coords)==16 and counts["indoor"]==12 and counts["upper_bound_eligible_by_qa_eye_horizontal_only"]==0,
         "world lamp upper bound")
    return counts


def fragment_pair(s):
    scene=s["game/rural_world.gd"]; life=s["game/ripple.gd"]; shader=s[STREAM]
    has(func(scene,"_build_stream"),'preload("res://shaders/rural_stream.gdshader")',
        "water.name=\"MountainStream\"","for i in 6:_stream_impulses.append(Ripple.new())",
        "[Vector2(-1000,5),Vector2(1000,5),Vector2(1000,2300),Vector2(-1000,2300)]")
    has(func(scene,"_advance_stream"),'if _stream_material==null:return','"impulse_%d"%i,_stream_impulses[i].shader_data()')
    has(func(scene,"add_stream_ripple"),"not is_finite(Rural.water_height(at.x,at.y)) or at.y<=5.0",
        "_stream_impulses[_next_stream_impulse].start(at,power)")
    has(func(s["game/rural_layout.gd"],"water_height"),"not is_finite(x) or not is_finite(z)",
        "channel.y if channel.x<=STREAM_HALF_WIDTH else -INF")
    has(life,"const LIFETIME: float = 6.0","var age: float = 100.0","var strength: float = 0.0",
        "strength = clampf(power, 0.0, 1.0)","age = minf(age + maxf(delta, 0.0), 100.0)",
        "strength if age < LIFETIME else 0.0")
    has(func(s["game/main.gd"],"_add_ripple"),"if at.y>5.0:","rural_world.add_stream_ripple(at,power)",
        "ripples[active_ripple].start(at,power)")
    orig=re.search(r"(?m)^float ring\(vec4 impulse\) \{\n(?: [^\n]+\n)+\}",shader)[0]+"\n"
    need(orig==("float ring(vec4 impulse) {\n float radius=impulse.z*1.45;\n"
                " float d=distance(world_xz,impulse.xy);\n"
                " return sin((d-radius)*16.0)*exp(-abs(d-radius)*5.0)*exp(-impulse.z*.9)*impulse.w;\n}\n"),
         "exact original arithmetic")
    calls=[int(x) for x in re.findall(r"ring\(impulse_(\d+)\)",shader)]
    uniforms=[int(x) for x in re.findall(r"(?m)^uniform vec4 impulse_(\d+)=",shader)]
    need(calls==uniforms==list(range(6)),"independent fixed kernel count")
    has(shader,"ALBEDO=mix(mix(","vec3(.12,.15,.12)*abs(impact)",
         "normalize(vec3(wave+impact*.13,.02*cos(UV.y*13.0-clock_seconds*4.0)+impact*.08,1.0))*.5+.5;")
    guard=" if (impulse.w == 0.0) { return 0.0; }\n"
    title="// Detached LR122/D source specimen. Not a complete shader; do not mount.\n"
    exact=title+orig.replace(" {\n"," {\n"+guard,1)
    def valid(text):
        # No arbitrary compiler, shader file, scene or activation capability.
        return (text==exact and text.removeprefix(title).replace(guard,"",1)==orig and
                text.count("float ring(")==1 and text.count("return 0.0;")==1)
    candidate=read(ROOT/RING_LOC).decode("utf-8")
    need(valid(candidate),"only the exact zero guard is allowed")
    bad=[candidate.replace("== 0.0","<= 0.0001",1),candidate.replace("impulse.w ==","impulse.z ==",1),
         candidate.replace("return 0.0;","return 1.0;",1),candidate.replace("*16.0","*16.1",1),
         candidate.replace("float d=", "float d=fwidth(world_xz.x)+",1),
         candidate.replace("float radius=impulse.z*1.45;","float radius=impulse.z*1.40;",1),
         candidate.replace(guard,"",1),candidate+"void fragment() { ALBEDO=vec3(0); }\n",
         candidate.replace("if (impulse.w == 0.0) { return 0.0; }","if (impulse.w != 0.0) { return 0.0; }",1)]
    need(len(set(bad))==9 and all(not valid(it) for it in bad),"altered kernels fail closed")
    return {"stock_fragment_sha256":sha(orig.encode()),"detached_fragment_sha256":sha(candidate.encode()),
            "stock_uniform_slots":uniforms,"current_lake_shader_written":False,
            "other_inland_wave_or_terrain_arithmetic_changed":False,
            "no_visual_or_shader_asset_path_executed":True,"strict_fragment_substitution_negatives":len(bad)}


def f32(x):
    return struct.unpack(">f",struct.pack(">f",x))[0]


def bits(x,q):
    return struct.pack(">f" if q is f32 else ">d",x)


def valid_impulse(imp,q):
    # Deliberately separate modeled ingress. It does not claim stock rejects all
    # pathological Values or that GPU spans/subnormals have Python equivalence.
    need(type(imp) in (list,tuple) and len(imp)==4 and all(type(v) in (int,float) and math.isfinite(v) for v in imp),
         "model requires finite numeric impulse")
    x,z,age,power=imp
    need(-1000.<=x<=1000. and 5.<=z<=2300. and 0.<=age<=100. and 0.<=power<=1.,
         "outside finite authored stream test domain")
    return tuple(q(v) for v in imp)


def ring(p,inp,q,count,guarded):
    count["ring_calls"]+=1
    if guarded:
        count["uniform_zero_tests"]+=1
        if inp[3]==0.:
            return 0.
    count.update({"compact_body_entered":1,"distance":1,"sine":1,"exp":2})
    radius=q(inp[2]*q(1.45))
    x,z=q(p[0]-inp[0]),q(p[1]-inp[1])
    distance=q(math.sqrt(q(q(x*x)+q(z*z))))
    difference=q(distance-radius)
    sine=q(math.sin(q(difference*q(16.))))
    attenuation=q(math.exp(q(-q(abs(difference))*q(5.))))
    age=q(math.exp(q(-inp[2]*q(.9))))
    return q(q(q(sine*attenuation)*age)*inp[3])


def project_terms(impact,wave,other,q):
    """Operations downstream of impact in unchanged source, not rendered pixels."""
    lit=tuple(q(q(k)*q(abs(impact))) for k in (.12,.15,.12))
    x=q(wave+q(impact*q(.13)))
    y=q(other+q(impact*q(.08)))
    used=q(math.sqrt(q(q(q(x*x)+q(y*y))+1.)))
    normal=tuple(q(q(q(v/used)*.5)+.5) for v in (x,y,1.))
    return lit+normal


def aggregate(q,p,impulses,clock,after):
    need(len(impulses)==6 and -1000.<=p[0]<=1000. and 5.<=p[1]<=2300. and 0.<=clock<=36000. and math.isfinite(clock),
         "closed synthetic pixel-coordinate domain")
    pos=tuple(q(v) for v in p)
    values=[]
    count=Counter()
    for raw in impulses:
        i=valid_impulse(raw,q)
        values.append(ring(pos,i,q,count,after))
    x=values[0]
    for val in values[1:]:
        x=q(x+val)
    # GLSL positions normalized into 0.2x terrain UV; these are synthetic
    # example coordinates chosen from the frozen authored extent.
    uu=q(pos[0]*q(.2));vv=q(pos[1]*q(.2))
    wave=q(q(q(math.sin(q(q(q(uu*8.)+q(vv*4.))-q(clock*q(3.4)))))*q(.035))+
           q(q(math.sin(q(q(vv*12.)-q(clock*5.))))*q(.018)))
    other=q(q(.02)*q(math.cos(q(q(vv*13.)-q(clock*4.)))))
    return values,x,project_terms(x,wave,other,q),count


def operation_grid():
    pos=[(-1000.,5.),(1000.,2300.),(-140.,735.),(-139.996,735.),(-150.,1000.),(510.,1790.),(240.,5.),
         (-120.,808.),(0.,47.),(-.0,6.),(-95.,899.95),(500.,1370.),(-155.5,600.),(249.99,39.),(999.9,2299.9)]
    centers=((-140.,735.),(-150.,1000.),(510.,1790.),(240.,5.),(-95.,900.),(-155.,600.))
    scales={"binary64_model":float,"rounded_binary32_step_model":f32}
    names=("ring_calls","uniform_zero_tests","compact_body_entered","distance","sine","exp")
    # Exact operand arithmetic for active rings; both models intentionally
    # report changes in signed zero separately from downstream channels.
    by_prec={}
    for precision,q in scales.items():
        direct=Counter();changed=Counter();sign_ring=sign_sum=0;channels=0;rows=0;examples={}
        for mask,p,clock,snap in itertools.product(range(64),pos,(0.,83.2,35999.5),range(4)):
            impulses=[]
            for j,(u,v) in enumerate(centers):
                # Default, expired, last-active-age and mixed-current examples.
                if mask&(1<<j):
                    age=(0.,.25,2.3,5.999)[(j+snap)%4]
                    power=(2**-149,1e-8,.00001,.135,.52,1.)[(snap+j)%6]
                else:
                    age=(100.,6.,17.,0.)[(j+snap)%4]
                    power=-0.0 if (j+snap)%2 else 0.
                impulses.append((u,v,age,power))
            b,bi,bcol,cb=aggregate(q,p,impulses,clock,False)
            n,ni,ncol,cn=aggregate(q,p,impulses,clock,True)
            active=mask.bit_count()
            need(len(b)==len(n)==6 and cb["compact_body_entered"]==6 and cn["compact_body_entered"]==active and
                 cn["uniform_zero_tests"]==6 and all(math.isfinite(v) for v in b+n),"source operation oracle")
            for before,after,v in zip(b,n,impulses,strict=True):
                if v[3]!=0.:
                    need(bits(before,q)==bits(after,q),"active ripple exact bits")
                else:
                    need(before==0. and after==0.,"inactive finite real zero")
                    sign_ring+=bits(before,q)!=bits(after,q)
            need(bi==ni,"sum mathematical equality")
            sign_sum+=bits(bi,q)!=bits(ni,q)
            need(all(bits(x,q)==bits(y,q) for x,y in zip(bcol,ncol,strict=True)),
                 "exact synthetic downstream color-magnitude/normal channels")
            if snap==0 and p==pos[0] and clock==0. and mask in (0,1,3,7,15,31,63):
                examples[active]={"stock":{k:cb[k] for k in names},"detached":{k:cn[k] for k in names}}
            channels+=len(bcol)
            direct.update(cb);changed.update(cn);rows+=1
        need(rows==11520 and channels==69120 and len(examples)==7 and direct["distance"]==rows*6 and
             changed["distance"]==rows*3 and direct["exp"]==rows*12 and changed["exp"]==rows*6,
             "complete powerset×field grid, not approximate cost")
        by_prec[precision]={"all_input_rows":rows,"bit_equal_downstream_terms":channels,
            "signed_zero_ring_or_impact_bits_per_precision_changes":[sign_ring,sign_sum],
            "examples_by_active_uniform_count":examples,"stock_operation_evaluations":{k:direct[k] for k in names},
            "detached_operation_evaluations":{k:changed[k] for k in names}}
    bad=((math.nan,735.,10.,0.),(-140.,math.inf,10.,0.),(-140.,735.,-1.,0.),(-140.,735.,101.,0.),
         (-140.,735.,0.,False),(-140.,735.,0.,1.001),(1200.,735.,0.,0.),(-140.,4.,0.,0.),
         (-140.,735.,0.,-.1),(-140.,735.,0.,math.nan))
    for v in bad:
        try:
            valid_impulse(v,float)
        except ValueError:
            pass
        else:
            raise ValueError("nonfinite/outside input not refused")
    return {"stock_and_candidate_models":"declared expression evaluator; no compiler or pixel reads",
            "covered_points":len(pos),"all_slot_activity_masks":64,"scheduled_wave_phase_samples":3,"age_phase_sets":4,
            "rows_both_numeric_precisions":sum(v["all_input_rows"] for v in by_prec.values()),
            "out_of_scope_nonfinite_or_unbounded_controls":len(bad),
            "modes":by_prec,"compiled_gpu_instruction_counts":None,
            "runtime_fragment_visibility":None,"image_identical_on_device":None,
            "unknown_backend_float_denorm_FMA_or_branch_behavior":True}


def main():
    p=argparse.ArgumentParser()
    p.add_argument("--shared",type=Path,required=True)
    p.add_argument("--stock-git",type=Path,required=True)
    p.add_argument("--parser-dir",type=Path,required=True)
    p.add_argument("--replay-a35",action="store_true")
    a=p.parse_args()
    need(sys.flags.isolated and sys.dont_write_bytecode,"read-only interpreter mode -IB/-IOB")
    git=git_factory(a.stock_git.absolute())
    s,runtime,m=stock(a.shared.absolute(),git)
    d=deps(a,a.shared.absolute(),git)
    optical=scene_source(s,runtime)
    checked=fragment_pair(s)
    count=operation_grid()
    result={
      "schema":"orom.lr122.performance-d.exact-stock-render-source-audit/1",
      "status":"PASS_DETACHED_SOURCE_OPERATION_PROOF__HOLD_ACTUAL_RENDER_COMPOSITION_DEVICE",
      "parent_scope_request_git":OWNER,"stock_commit":C,"stock_tree":T,
      "handoff_dependencies":d,"pinned_inventory":m,"actual_stock_engineering_source":optical,
      "detached_zero_impulse_candidate":checked,"deterministic_scalar_operation_comparison":count,
      "admission":{
        "native_engine_started":False,"scene_instantiated":False,"stock_or_other_lane_modified":False,
        "apk_device_or_profile_accessed":False,"actual_gpu_or_android_frame_timing":None,
        "physical_galaxy_a35_frame_pacing_or_thermal":None,"exact_composition_and_safe_seat":None,
        "default_scaling_and_quality_hud_unchanged":True,"render_release_authorized":False,
        "other_lane_visual_or_UI_changes":False,"model_or_billing_attestation":None,
      }
    }
    print(json.dumps(result,sort_keys=True,ensure_ascii=False,indent=2,allow_nan=False))


if __name__=="__main__":
    main()

