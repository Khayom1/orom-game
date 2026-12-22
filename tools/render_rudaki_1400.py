"""Render two repeatable street-height Blender views of Panj's authored Rudaki asphalt."""
import argparse
from datetime import date
import hashlib
import json
import math
from pathlib import Path
import sys
import time

import bpy
from mathutils import Vector

P=argparse.ArgumentParser(description=__doc__)
P.add_argument("stage",type=Path,help="local-metre Panj stage JSON")
P.add_argument("out",type=Path)
P.add_argument("--start-node",type=int,default=2,help="index in OSM way 398042157")
P.add_argument("--stop-node",type=int,default=3)
P.add_argument("--window-start",type=float,default=21.)
P.add_argument("--window-stop",type=float,default=132.)
P.add_argument("--overlay",type=Path,help="optionally import the documented Rudaki design overlay GLB")
P.add_argument("--width",type=int,default=1280)
P.add_argument("--height",type=int,default=720)
P.add_argument("--samples",type=int,default=24)
P.add_argument("--date",default="2026-09-22",help="solar date; always use 14:00 UTC+05:00")
P.add_argument("--views",choices=["street","driver","both"],default="both")
P.add_argument("--only-setup",action="store_true")
P.add_argument("--material-state",default="Current blend artwork")
A=P.parse_args(sys.argv[sys.argv.index("--")+1:])
A.out.mkdir(parents=True,exist_ok=True)
stage=json.loads(A.stage.read_text())
way=next(r for r in stage["roads"] if str(r["id"])=="398042157")
points=[Vector(p) for p in way["points"][A.start_node:A.stop_node+1]]
dist=[(points[i+1].xy-points[i].xy).length for i in range(len(points)-1)]
full_length=sum(dist)
length=A.window_stop-A.window_start
assert len(points)>1 and 85<length<140 and 0<=A.window_start<A.window_stop<=full_length, (A.start_node,A.stop_node,length,full_length)

def sample(s):
    if not 0<=s<=length:raise ValueError(s)
    s+=A.window_start
    for i,L in enumerate(dist):
        if s<=L+1e-8:
            P,Q=points[i:i+2]
            d=(Q.xy-P.xy).normalized()
            return P.lerp(Q,s/L),d
        s-=L
    raise RuntimeError("chainage exhausted")

if A.overlay is not None: bpy.ops.import_scene.gltf(filepath=str(A.overlay.resolve()))
scene=bpy.context.scene
scene.render.engine="CYCLES"
scene.cycles.device="CPU"
scene.cycles.samples=A.samples
scene.cycles.max_bounces=5
scene.cycles.diffuse_bounces=3
scene.cycles.glossy_bounces=3
scene.cycles.transparent_max_bounces=4
scene.cycles.use_adaptive_sampling=True
scene.cycles.adaptive_threshold=.05
try:
    scene.cycles.denoiser="OPENIMAGEDENOISE"
    scene.cycles.use_denoising=True
except (TypeError,ValueError):
    scene.cycles.use_denoising=False # system Blender can be built without OIDN support
scene.render.image_settings.file_format="PNG"
scene.render.image_settings.color_mode="RGB"
scene.render.image_settings.color_depth="8"
scene.render.resolution_x=A.width
scene.render.resolution_y=A.height
scene.render.resolution_percentage=100
scene.render.film_transparent=False
scene.view_settings.view_transform="AgX"
scene.view_settings.exposure=0.
scene.view_settings.gamma=1.
# Disable any legacy scene illumination; all geometry/material inputs remain untouched.
for obj in bpy.context.scene.objects:
    if obj.type=="LIGHT":obj.hide_render=True

def sun_vector(day,lat,lon):
    # NOAA compact solar-position equation, local standard time, no refraction.
    Y=2*math.pi/365*(day.timetuple().tm_yday-1+(14-12)/24)
    eq=229.18*(.000075+.001868*math.cos(Y)-.032077*math.sin(Y)-.014615*math.cos(2*Y)-.040849*math.sin(2*Y))
    decl=.006918-.399912*math.cos(Y)+.070257*math.sin(Y)-.006758*math.cos(2*Y)+.000907*math.sin(2*Y)-.002697*math.cos(3*Y)+.00148*math.sin(3*Y)
    h=math.radians((14*60+eq+4*lon-60*5)/4-180)
    la=math.radians(lat)
    return Vector((-math.cos(decl)*math.sin(h),
        math.sin(decl)*math.cos(la)-math.cos(decl)*math.cos(h)*math.sin(la),
        math.sin(decl)*math.sin(la)+math.cos(decl)*math.cos(h)*math.cos(la))).normalized()
sunward=sun_vector(date.fromisoformat(A.date),37.2312,69.1005)
sunalt=math.asin(sunward.z)
sunrot=math.atan2(sunward.y,sunward.x)
earth=bpy.data.worlds.new("Panj 14:00 • repeatable daylight")
earth.use_nodes=True
scene.world=earth
sky=earth.node_tree.nodes.new("ShaderNodeTexSky")
sky.sky_type="NISHITA"
sky.sun_disc=False # separate direct SUN, not duplicate direct illumination
sky.sun_elevation=sunalt
sky.sun_rotation=sunrot
sky.altitude=.368
sky.air_density=1.0
sky.dust_density=.85
sky.ozone_density=.95
bg=earth.node_tree.nodes.get("Background")
earth.node_tree.links.new(sky.outputs["Color"],bg.inputs["Color"])
bg.inputs["Strength"].default_value=.28
kind=bpy.data.lights.new("Panj 14:00 directional solar light","SUN")
kind.energy=2.65
kind.angle=math.radians(.53)
kind.color=(1.0,.952,.87)
sun=bpy.data.objects.new(kind.name,kind)
scene.collection.objects.link(sun)
sun.rotation_euler=(-sunward).to_track_quat("-Z","Y").to_euler()

def basename(o):
    return o.name.split(".")[0]

def ground_on(s,offset,prefixes):
    p,d=sample(s)
    right=Vector((d.y,-d.x))
    xy=p.xy+right*offset
    world=bpy.context.scene
    depsgraph=bpy.context.evaluated_depsgraph_get()
    up=p.z+32.
    for _ in range(12):
        ok,loc,norm,ix,obj,mat=world.ray_cast(depsgraph,Vector((xy.x,xy.y,up)),Vector((0,0,-1)),distance=70.)
        if not ok:break
        if basename(obj).startswith(prefixes):
            materials=getattr(obj.data,"materials",())
            slot=obj.data.polygons[ix].material_index if 0 <= ix < len(obj.data.polygons) else -1
            material=materials[slot].name if 0 <= slot <len(materials) and materials[slot] else None
            return loc,d,{"object":obj.name,"surface_material":material,"normal":list(norm)}
        up=loc.z-.002
    raise RuntimeError(f"No expected authored surface under camera: chainage={s:.1f}, lateral={offset:.2f}, XY={tuple(xy)}, candidates={prefixes}")

def camera(view):
    # Nearward positions vary; both cameras focus along the exact same road chain.
    # Height estimates describe view points, not a measured camera inside BMW cabin.
    is_street=view=="street"
    s=7.8 if is_street else 18.
    offset=-4.4 if is_street else way["design_width_m"]*.25-.33
    prefixes=("Curbs_","Rudaki_","Terrain_","Roads_") if is_street else ("Roads_","Rudaki_")
    base,forward,surface=ground_on(s,offset,prefixes)
    h=1.65 if is_street else 1.16
    pos=base+Vector((0,0,h))
    look,lookd,target_surface=ground_on(50. if is_street else 63.,1.9 if is_street else 1.3,("Roads_","Rudaki_"))
    aim=look+Vector((0,0,1.53 if is_street else 1.14))
    fname=f"Rudaki-1400-{view}-Blender"
    optics=bpy.data.cameras.new(fname)
    optics.lens=32. if is_street else 40.
    optics.clip_start=.045
    optics.clip_end=5200.
    c=bpy.data.objects.new(fname,optics)
    scene.collection.objects.link(c)
    c.location=pos
    c.rotation_euler=(aim-pos).to_track_quat("-Z","Y").to_euler()
    scene.camera=c
    rec={"name":view,"camera_m":list(pos),"target_m":list(aim),"above_surface_m":h,
         "chainage_m":s,"lateral_offset_m":offset,"lens_mm":optics.lens,
         "camera_surface":surface,"target_surface":target_surface}
    print("CAMERA",json.dumps(rec),flush=True)
    if not A.only_setup:
        scene.render.filepath=str((A.out/(fname+".png")).resolve())
        prev=time.monotonic()
        bpy.ops.render.render(write_still=True)
        out=Path(scene.render.filepath)
        rec.update({"output":str(out),"sha256":hashlib.sha256(out.read_bytes()).hexdigest(),"elapsed_seconds":round(time.monotonic()-prev,2)})
    return rec

path=Path(bpy.data.filepath)
meta={"renderer":"Blender "+bpy.app.version_string+" Cycles CPU; not UE or Android FPS",
    "source_blend":str(path),"source_sha256":hashlib.sha256(path.read_bytes()).hexdigest(),
    "road_source":"https://www.openstreetmap.org/way/398042157","chainage_nodes":[A.start_node,A.stop_node],
    "segment_m":length,"way_segment_m":full_length,"way_window_m":[A.window_start,A.window_stop],
    "segment_xy_m":[list(sample(0.)[0].xy),list(sample(length)[0].xy)],
    "optional_authored_overlay":str(A.overlay) if A.overlay else None,
    "daylight_local":A.date+"T14:00:00+05:00",
    "sun_elevation_deg":math.degrees(sunalt),"sun_azimuth_deg":math.degrees(math.atan2(sunward.x,sunward.y))%360,
    "sample_count":A.samples,"frame_px":[A.width,A.height],"material_state":A.material_state,"views":[]}
for view in (["street","driver"] if A.views=="both" else [A.views]):
    meta["views"].append(camera(view))
    (A.out/"rudaki-1400.json").write_text(json.dumps(meta,indent=2)+"\n")
