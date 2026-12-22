"""Project convex horizontal faces onto the *same* triangles as the terrain."""
from bisect import bisect_right

class TerrainConform:
    def __init__(self,x,y,z):
        self.x,self.y,self.z=x,y,z

    def cell(self,x,y):
        return (max(0,min(len(self.x)-2,bisect_right(self.x,x)-1)),
                max(0,min(len(self.y)-2,bisect_right(self.y,y)-1)))

    def uv(self,x,y,i,j):
        return ((x-self.x[i])/(self.x[i+1]-self.x[i]),
                (y-self.y[j])/(self.y[j+1]-self.y[j]))

    def plane(self,u,v,i,j,lower):
        a,b=self.z[j][i:i+2]
        d,c=self.z[j+1][i:i+2]
        return a+u*(b-a)+v*(c-b) if lower else a+v*(d-a)+u*(c-d)

    def height(self,x,y):
        i,j=self.cell(x,y)
        u,v=self.uv(x,y,i,j)
        u,v=max(0,min(1,u)),max(0,min(1,v))
        return self.plane(u,v,i,j,u>=v)

    @staticmethod
    def clip(poly, distance):
        out=[]
        if not poly:
            return out
        p=poly[-1]; dp=distance(*p)
        for q in poly:
            dq=distance(*q)
            if (dp>=0)!=(dq>=0):
                t=dp/(dp-dq)
                r=tuple(a+t*(b-a) for a,b in zip(p,q))
                if not out or r!=out[-1]:out.append(r)
            if dq>=0 and (not out or q!=out[-1]):out.append(q)
            p,dp=q,dq
        if len(out)>1 and out[-1]==out[0]:out.pop()
        return out

    def project(self,vertices,faces,lift):
        out,tri=[],[]
        for f in faces:
            p=[tuple(vertices[k][:2]) for k in f]
            ax,ay=map(min,zip(*p)); bx,by=map(max,zip(*p))
            left,bottom=self.cell(ax,ay); right,top=self.cell(bx,by)
            for j in range(bottom,top+1):
                for i in range(left,right+1):
                    xy=[self.uv(x,y,i,j) for x,y in p]
                    for fn in (lambda u,v:u,lambda u,v:1-u,lambda u,v:v,lambda u,v:1-v):
                        xy=self.clip(xy,fn)
                    for lower in (True,False):
                        polygon=self.clip(xy,(lambda u,v:u-v) if lower else (lambda u,v:v-u))
                        if len(polygon)<3:continue
                        start=len(out); local=[]
                        for k in range(1,len(polygon)-1):
                            a,b,c=polygon[0],polygon[k],polygon[k+1]
                            cross=(b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
                            if abs(cross)>1e-12:local.append((start,start+k,start+k+1) if cross>0 else (start,start+k+1,start+k))
                        if not local:continue
                        for u,v in polygon:
                            x=self.x[i]+u*(self.x[i+1]-self.x[i])
                            y=self.y[j]+v*(self.y[j+1]-self.y[j])
                            out.append((x,y,self.plane(u,v,i,j,lower)+lift))
                        tri.extend(local)
        return out,tri
