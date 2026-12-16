"""Render the checked GLB triangle buffers; no engine, network or template assets."""
from build import parse,ROOT,norm,vec
from PIL import Image,ImageDraw,ImageFont
import numpy as np

def depth_pass(t,origin,aim,wh,zoom,ortho=True):
    w,h=wh
    away=norm(vec(origin)-vec(aim))
    side=norm(np.cross([0,1,0],away))
    matrix=np.stack([side,np.cross(away,side),away],axis=1)
    # Orthographic camera zoom in px/m or perspective focal length in px.
    def project(pts):
        q=(pts-vec(origin))@matrix
        xy=q[...,:2]*[zoom,-zoom]
        if not ortho:xy/=np.maximum(-q[...,2:],.00001)
        return xy+[w/2,h/2],q[...,2]
    v,z=project(t)
    d=np.full((h,w),-1.e9)
    idx=np.full((h,w),-1,dtype=int)
    for i,tri in enumerate(v):
        if np.max(z[i])>=-.02:continue
        lo=np.maximum(np.floor(tri.min(0)).astype(int),0)
        hi=np.minimum(np.ceil(tri.max(0)).astype(int),[w,h])
        if np.any(hi<=lo):continue
        A,B,C=tri
        u=B-A;q=C-A
        denom=u[0]*q[1]-q[0]*u[1]
        if denom>=-1.e-7:continue
        x,y=lo;X,Y=hi
        xx=np.arange(x,X)[None,:]+.5-A[0]
        yy=np.arange(y,Y)[:,None]+.5-A[1]
        b=(xx*q[1]-yy*q[0])/denom;c=(u[0]*yy-u[1]*xx)/denom
        a=1-b-c
        z0,z1,z2=z[i]
        if ortho:dist=a*z0+b*z1+c*z2
        else:
            inv=a/z0+b/z1+c/z2
            dist=1/np.minimum(inv,-1.e-7)
        take=(a>=-1.e-8)&(b>=-1.e-8)&(c>=-1.e-8)&(dist>d[y:Y,x:X])
        d[y:Y,x:X][take]=dist[take]
        idx[y:Y,x:X][take]=i
    return idx,d,project,matrix

def render(tier,eye,target,size,span,interior=False):
    t,c,stats=parse(ROOT/('school_'+tier+'.glb'))
    if not interior:
        # Presentation ground only; it isn't part of the kit or a playable scene.
        t=np.concatenate([t,[[[-26,-.015,-26],[-26,-.015,26],[26,-.015,26]],
                             [[-26,-.015,-26],[26,-.015,26],[26,-.015,-26]]]])
        c=np.concatenate([c,[[.78,.68,.505],[.78,.68,.505]]])
    light=norm(vec([-.52,.92,.78]))
    if interior:
        # Clip the room shell to the forward preview frustum, including walls crossing the eye plane.
        out=[];cc=[];dir=norm(vec(target)-vec(eye))
        for tri,col in zip(t,c):
            poly=[]
            for a,b in zip(tri,np.roll(tri,-1,axis=0)):
                aa=(a-eye)@dir-.05;bb=(b-eye)@dir-.05
                if aa>0:poly.append(a)
                if (aa>0)!=(bb>0):poly.append(a+(b-a)*aa/(aa-bb))
            for i in range(1,len(poly)-1):
                out.append([poly[0],poly[i],poly[i+1]]); cc.append(col)
        t=np.array(out);c=np.array(cc)
    w,h=size
    scale=2
    zoom=scale*w/span
    W,H=w*scale,h*scale
    ids,d,_,mat=depth_pass(t,eye,target,(W,H),zoom,not interior)
    normal=np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0])
    normal/=np.linalg.norm(normal,axis=1)[:,None]
    shade=.62+.13*normal[:,1] if interior else .50+.15*normal[:,1]
    out=np.full((H,W,3),[.74,.85,.84])
    y,x=np.where(ids>=0)
    k=ids[y,x]
    if interior:
        br=shade[k]+.22*np.maximum(normal[k]@norm(vec([-.57,.41,.9])),0)
    else:
        sw=1536
        _,shadow,lightproj,_=depth_pass(t,light*32,[0,0,0],(sw,sw),sw/23.)
        coords=np.stack([(x+.5-W/2)/zoom,(H/2-y-.5)/zoom,d[y,x]],axis=1)@mat.T+eye
        uv,s=lightproj(coords)
        u,v=np.clip(uv.T.astype(int),1,sw-2)
        lit=sum((shadow[v+j,u+i]<s+.033).astype(float) for i in (-1,0,1) for j in (-1,0,1))/9.
        lit[np.any((uv<2)|(uv>=sw-2),axis=1)]=1
        br=shade[k]+.55*np.maximum(normal[k]@light,0)*lit
    out[y,x]=c[k]*br[:,None]
    return Image.fromarray(np.clip(255*np.power(out,1/2.2),0,255).astype('uint8')).resize(size,Image.Resampling.LANCZOS)

def sheet():
    p=Image.new('RGB',(1280,1050),'#f6f2ea')
    draw=ImageDraw.Draw(p)
    def caption(x,y,t,size,ink='#183b3b',bold=False):
        f=ImageFont.truetype('DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf',size)
        draw.text((x,y),t,font=f,fill=ink)
    caption(34,19,'МАКТАБ   /   Мактаби деҳот',34,bold=True)
    caption(858,34,'OROM     •     LR 087     /     SCHOOL',19,'#42746e')
    p.paste(render('near',[18.,10.46,48.],[0,2.34,0],(1212,492),18.2),(34,80))
    caption(34,582,'01     /     НАМОИ ПЕШ     •     '+str(parse(ROOT/'school_near.glb')[2]['triangles'])+' △',18,bold=True)
    caption(859,582,'11.2 × 8.7 m    /    +Z    /    1 m',18)
    p.paste(render('near',[0.,1.69,2.22],[0,1.32,-2.5],(595,324),2.48,True),(34,636))
    p.paste(render('far',[18.,10.46,48.],[0,2.34,0],(595,324),18.2),(651,636))
    caption(34,977,'02     /     СИНФХОНА',18,bold=True)
    caption(651,977,'03     /     АЗ ДУР     •     '+str(parse(ROOT/'school_far.glb')[2]['triangles'])+' △',18,bold=True)
    caption(34,1014,'GLB geometry preview only. No terrain placement, walk test or device capture.',15,'#527570')
    p.quantize(colors=224,dither=Image.Dither.NONE).save(ROOT/'school.png',optimize=True)
if __name__=='__main__':sheet()

