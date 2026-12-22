"""Determine glTF→Unreal convention from the installed importer's output, never by assumption."""
from math import sin,cos,radians

def probe_axes(low,high,tol=1.0):
    answer=[]
    for a,b in zip(low,high):
        matches=[]
        for i,unit in enumerate((100.,200.,400.)):
            for sign in (-1,1):
                t=sorted((-unit*sign,3*unit*sign))
                if max(abs(t[0]-a),abs(t[1]-b))<tol:matches.append((i,sign))
        if len(matches)!=1:raise ValueError('Unexpected calibration bounds or unit scale: '+str((low,high)))
        answer.extend(matches)
    if len(answer)!=3 or len(set(i for i,s in answer))!=3:raise ValueError('Invalid axes')
    return answer

def rotate_xy(v,yaw):
    a=radians(yaw);c,s=cos(a),sin(a)
    return [c*v[0]-s*v[1],s*v[0]+c*v[1],v[2]]

def local_vector(v,civic_yaw):
    # right-handed glTF/Godot x east, y up, z south => UE +X civic forward, +Y civic right, +Z up.
    x,y,z=v;return rotate_xy((-z,x,y),civic_yaw)

def columns(axes,yaw):
    basis=[]
    for i,s in axes:
        a=[0,0,0];a[i]=s;basis.append(local_vector(a,yaw))
    x,y,z=basis
    n=[x[1]*y[2]-x[2]*y[1],x[2]*y[0]-x[0]*y[2],x[0]*y[1]-x[1]*y[0]]
    if max(abs(a-b) for a,b in zip(z,n))>.0001:raise ValueError('Importer produced a reflected mesh basis, not a rotation.')
    return basis

def landmark(center,v,civic_yaw):
    return [round(c+100*d,4) for c,d in zip(center,local_vector(v,civic_yaw))]
