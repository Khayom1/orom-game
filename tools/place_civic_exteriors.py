"""Place authored civic models on three screened design sites (not actual facility pins)."""
import argparse,bisect,hashlib,json,math,sys
from pathlib import Path
from mathutils import Matrix
import bpy
a=argparse.ArgumentParser(description=__doc__)
a.add_argument('stage',type=Path);a.add_argument('asset_dir',type=Path);a.add_argument('export_dir',type=Path)
arg=a.parse_args(sys.argv[sys.argv.index('--')+1:])
data=json.loads(arg.stage.read_text());d=data['terrain'];X,Y,Z=d['x'],d['y'],d['z']
def z(x,y):
 i=max(0,min(len(X)-2,bisect.bisect_right(X,x)-1));j=max(0,min(len(Y)-2,bisect.bisect_right(Y,y)-1))
 u=min(1,max(0,(x-X[i])/(X[i+1]-X[i])));v=min(1,max(0,(y-Y[j])/(Y[j+1]-Y[j])))
 return (1-v)*((1-u)*Z[j][i]+u*Z[j][i+1])+v*((1-u)*Z[j+1][i]+u*Z[j+1][i+1])
def dist(x,y,r):
 ax,ay,bx,by,*_=r;dx,dy=bx-ax,by-ay;q=dx*dx+dy*dy
 t=min(1,max(0,((x-ax)*dx+(y-ay)*dy)/q)) if q else 0
 return math.hypot(x-ax-t*dx,y-ay-t*dy)
rds=[]
for r in data['roads']:
 for p,q in zip(r['points'],r['points'][1:]):
  if math.hypot(p[0]-q[0],p[1]-q[1])>.1:rds.append((*p[:2],*q[:2],r['design_width_m']/2,r['osm_tags']['highway']))
boxes=[(min(p[0] for p in b['ring']),min(p[1] for p in b['ring']),max(p[0] for p in b['ring']),max(p[1] for p in b['ring'])) for b in data['buildings']]
sites=[];spawned=[]
for o in list(bpy.data.objects):
    if o.get('panj_art_directed_site') or o.name in {'panj_market_mesh','panj_school_mesh','panj_clinic_mesh'}:
        bpy.data.objects.remove(o,do_unlink=True)
spec=[('market',36.00,10.99,(-50,-450),{'primary','tertiary','residential','unclassified'}),
      ('school',28.90,14.63,(-290,-320),{'residential','unclassified'}),
      ('clinic',22.79,17.495,(440,-790),{'primary','tertiary','residential','unclassified'}),
      ('central_hospital',25.65,11.95,(620,-1230),{'primary','tertiary','residential','unclassified'})]
for name,width,depth,target,classes in spec:
    radius=.5*math.hypot(width,depth)+4.0
    best=None
    for r in rds:
        ax,ay,bx,by,rw,cls=r
        if cls not in classes:continue
        L=math.hypot(bx-ax,by-ay)
        tx,ty=(bx-ax)/L,(by-ay)/L
        for u in (.25,.5,.75):
            ex,ey=ax+u*(bx-ax),ay+u*(by-ay)
            for sgn in (-1,1):
                nx,ny=-ty*sgn,tx*sgn
                for off in (radius+rw+1,radius+rw+7,radius+rw+14):
                    xx,yy=ex+nx*off,ey+ny*off
                    score=math.hypot(xx-target[0],yy-target[1])+.9*off
                    if best and score>=best[0]:continue
                    if not X[3]+radius<xx<X[-4]-radius or not Y[3]+radius<yy<Y[-4]-radius:continue
                    if any(math.hypot(xx-bx,yy-by)<radius+rad+10 for bx,by,rad in [(f['x_m'],f['y_m'],f['clear_radius_m']) for f in sites]):continue
                    if any(math.hypot(max(0,l-xx,xx-h),max(0,b-yy,yy-t))<radius for l,b,h,t in boxes):continue
                    if any(dist(xx,yy,w)<radius+w[4] for w in rds):continue
                    zz=z(xx,yy);slope=max(abs(z(xx+ox,yy+oy)-zz) for ox,oy in ((radius,0),(-radius,0),(0,radius),(0,-radius)))
                    if slope>.65:continue
                    best=(score,xx,yy,zz,nx,ny,slope)
    if best is None:raise RuntimeError(f'No non-overlapping authored site for {name}')
    _,xx,yy,zz,nx,ny,slope=best
    fn=arg.asset_dir/f'panj_{name}.glb'
    before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(fn.resolve()))
    new=set(bpy.data.objects)-before
    # Source Blender fronts face -Y. Rotate that vector toward the nearby road.
    angle=math.atan2(-ny,-nx)+math.pi/2
    bpy.context.view_layer.update()
    # Set the lowest footprint sample at ground; apron geometry closes grade errors separately.
    for o in new:
        if o.parent is None:o.matrix_world=Matrix.Translation((xx,yy,zz))@Matrix.Rotation(angle,4,'Z')@o.matrix_world
    for o in new:o['panj_art_directed_site']=name
    spawned.extend(o for o in new if o.type=='MESH')
    sites.append({'id':name,'x_m':round(xx,3),'y_m':round(yy,3),'z_m':round(zz,3),'clear_radius_m':round(radius,3),'nearby_grade_delta_m':round(slope,3),'yaw_deg':round(math.degrees(angle),2),'status':'art-directed fictional placement; not a confirmed site'})
bpy.context.view_layer.update()
bpy.ops.wm.save_as_mainfile(filepath=str((arg.export_dir/'Panj-Independent.blend').resolve()),compress=True)
bpy.ops.object.select_all(action='DESELECT')
for o in spawned:o.select_set(True)
out=arg.export_dir/'Panj_Civic.glb'
bpy.ops.export_scene.gltf(filepath=str(out.resolve()),export_format='GLB',use_selection=True,export_animations=False,export_cameras=False,export_lights=False)
sc=arg.export_dir/'panj_scene.json';d=json.loads(sc.read_text())
d['outputs']=[r for r in d['outputs'] if r['file']!=out.name]+[{'file':out.name,'sha256':hashlib.sha256(out.read_bytes()).hexdigest()}]
d['art_directed_civic_sites']=sites
sc.write_text(json.dumps(d,indent=2)+'\n');print('CIVIC DESIGN SITES',json.dumps(sites))
