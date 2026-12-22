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
g=defaultdict(list)
for r in data['roads']:
    if r['lane_count']!=2:continue
    for p,q in zip(r['points'],r['points'][1:]):
        mx=(p[0]+q[0])/2;my=(p[1]+q[1])/2
        g[math.floor(mx/75),math.floor(my/75)].append((p,q))
best=None
for b in data['buildings']:
    ring=b['ring'];cx=sum(v[0] for v in ring)/len(ring);cy=sum(v[1] for v in ring)/len(ring)
    if math.hypot(cx,cy)>3500:continue
    area=.5*sum(p[0]*q[1]-q[0]*p[1] for p,q in zip(ring,ring[1:]+ring[:1]))
    if area<0:ring=ring[::-1]
    for p,q in zip(ring,ring[1:]+ring[:1]):
        le=math.hypot(q[0]-p[0],q[1]-p[1])
        if le<6.0 or le>22:continue
        mx,my,mz=[(p[i]+q[i])*.5 for i in range(3)]
        dx,dy=unit(q[0]-p[0],q[1]-p[1]);ox,oy=dy,-dx
        kx,ky=math.floor(mx/75),math.floor(my/75)
        for r,s in (t for i in (-1,0,1) for j in (-1,0,1) for t in g[kx+i,ky+j]):
            sx,sy=nearest(mx,my,*r[:2],*s[:2]);vx,vy=sx-mx,sy-my;d=math.hypot(vx,vy)
            if not 3<d<45 or (vx*ox+vy*oy)/d<.33:continue
            count=sum(1 for ed in data['buildings'] if math.hypot(ed['ring'][0][0]-mx,ed['ring'][0][1]-my)<40)
            score=count*2-.12*abs(d-13)-.001*math.hypot(cx,cy)
            if best is None or score>best[0]:
                best=(score,(sx+dx*4.8,sy+dy*4.8,mz+2.25),(mx,my,mz+1.55),b['id'])
if not best:raise ValueError('No street-facing sample fits the safe preview framing')
_,eye,subject,way=best
print('Panj street artwork sample OSM way',way,'camera',eye,flush=True)
view('Panj-street-Blender.jpg',eye,subject,30,820,540)
if a.wide:
    ox,oy,_=subject
    view('Panj-neighborhood-Blender.jpg',(ox-240,oy-235,196),(ox-18,oy+72,5),46,900,610)
