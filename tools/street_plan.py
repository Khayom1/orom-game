"""Repeatable model placements, not a survey of Panj street furniture.

OSM 398042157 v4, way segment from node 3807077361 to 3808787967.
Source © OpenStreetMap contributors, ODbL. EPSG:32642 in scene meters.
"""
from math import hypot
A=(842.4309043799876,-1617.7979419701733)
B=(738.5728406379931,-1498.9863323601894)
L=hypot(B[0]-A[0],B[1]-A[1])
U=((B[0]-A[0])/L,(B[1]-A[1])/L)
N=(-U[1],U[0])
ROAD_HALF=3.40
WALK_OUTER=5.18
DESIGN_STATION=(21.,132.)
POLES=(21.,48.,75.,102.,129.)
TREES=(42.,96.)
DRAINS=((53.,64.),(101.,112.))
POLE_OFFSET=-6.35
TREE_OFFSET=8.05
DRAIN_OFFSET=-5.90
def position(s,offset):
    return (A[0]+s*U[0]+offset*N[0],A[1]+s*U[1]+offset*N[1])
def station_and_offset(x,y):
    x,y=x-A[0],y-A[1]
    return x*U[0]+y*U[1], x*N[0]+y*N[1]
