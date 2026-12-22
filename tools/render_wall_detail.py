"""Generate actual Blender frames of independent Panj exterior work."""
import argparse,json,math,sys
from pathlib import Path
import bpy
from mathutils import Vector
from collections import defaultdict

p=argparse.ArgumentParser(description=__doc__);p.add_argument('stage',type=Path);p.add_argument('out',type=Path);p.add_argument('--wide',action='store_true')
a=p.parse_args(sys.argv[sys.argv.index('--')+1:]);a.out.mkdir(parents=True,exist_ok=True)
data=json.loads(a.stage.read_text());sc=bpy.context.scene
sc.render.engine='CYCLES';sc.cycles.samples=10;sc.cycles.max_bounces=4;sc.cycles.use_denoising=False
sc.render.image_settings.file_format='JPEG';sc.render.image_settings.quality=95
sc.view_settings.view_transform='AgX'
w=bpy.data.worlds.new('Panj afternoon sky');w.use_nodes=True;sc.world=w
n=w.node_tree.nodes.new('ShaderNodeTexSky');n.sky_type='NISHITA';n.sun_disc=False;n.sun_elevation=math.radians(47.39);n.sun_rotation=math.radians(33.9);n.dust_density=.8
bg=w.node_tree.nodes.get('Background');w.node_tree.links.new(n.outputs['Color'],bg.inputs[0]);bg.inputs[1].default_value=.27
sun=bpy.data.lights.new('14:00 by design','SUN');sun.energy=2.65;sun.angle=math.radians(.53);sun.color=(1,.92,.81)
sl=bpy.data.objects.new(sun.name,sun);sc.collection.objects.link(sl);sl.rotation_euler=Vector((.37,.56,-.736)).to_track_quat('-Z','Y').to_euler()
def view(filename,pos,target,lens,width,height):
    d=bpy.data.cameras.new(filename);d.lens=lens;d.clip_end=10000
    o=bpy.data.objects.new(filename,d);sc.collection.objects.link(o);o.location=pos;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();sc.camera=o
    sc.render.resolution_x=width;sc.render.resolution_y=height;sc.render.resolution_percentage=100
    sc.render.filepath=str((a.out/filename).resolve());bpy.ops.render.render(write_still=True)
def unit(x,y):
    r=max(.00001,math.hypot(x,y));return x/r,y/r
def nearest(px,py,ax,ay,bx,by):
    vx,vy=bx-ax,by-ay;d=vx*vx+vy*vy
    t=max(0.,min(1.,((px-ax)*vx+(py-ay)*vy)/d)) if d else 0.
    return ax+t*vx,ay+t*vy
# Choose a real generated street-side window; ray check a portrait preview avoids
# shooting into neighboring building. Mesh sets, shade and material are the city scene.
dg=bpy.context.evaluated_depsgraph_get()
best=None
for ob in bpy.context.scene.objects:
    if ob.type!='MESH' or not ob.name.startswith('Exteriors_'):continue
    for f in ob.data.polygons:
        m=ob.data.materials[f.material_index]
        if not m or not ('glaz' in m.name.lower() or 'glass' in m.name.lower()):continue
        c=ob.matrix_world @ f.center; n=f.normal.copy()
        if f.area<.25 or abs(n.z)>.13 or abs(c.x)>1800 or abs(c.y)>2800:continue
        n.normalize();tx=Vector((-n.y,n.x,0.))
        target=c-Vector((0,0,.40))
        eye=c+n*3.6+tx*1.85-Vector((0,0,.15))
        ok,loc,_,_,hit,_=sc.ray_cast(dg,eye,(c-eye).normalized(),distance=(eye-c).length+.2)
        if not ok or hit is not ob:continue
        score=(c.x*c.x+(c.y+420)**2)**.5-160.*n.dot(Vector((-.37,-.56,0.)))
        if best is None or score<best[0]:best=(score,eye,target)
if not best:raise RuntimeError('No clear ground-accessible facade angle in this scene')
_,eye,target=best
view('Panj-wall-window-detail-Blender.jpg',eye,target,50,900,640)
