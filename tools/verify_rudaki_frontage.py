import collections, json, math, sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
from fresh_frontage import Frontage, names_match, nearest
from fresh_exteriors import describe_scene


assert all(names_match({'name':s}) for s in ('кӯчаи Рӯдакӣ','улица Рудаки','A. Rudaki Avenue'))
assert not names_match({'name':'Ноҳияи Рӯдакиён'})
# Map stage inputs alone; no geometry or street names borrowed from the older game.
stage=json.loads(Path(sys.argv[1]).read_text())
named=[r for r in stage['roads'] if names_match(r['osm_tags'])]
assert {r['id'] for r in named}=={'377332176','377422971','398042157'}
def validate(data):
    s=collections.Counter()
    def verify(name,verts,faces,mi):
        s['vertices']+=len(verts);s['triangles']+=sum(len(f)-2 for f in faces)
        assert len(faces)==len(mi) and all(all(map(math.isfinite,v)) for v in verts)
    m=describe_scene(data,verify,lambda *a:a,[])
    return dict(m,**s)
upgraded=validate(stage)
baseline={'decorated_mapped_buildings':671,'exterior_door_artwork':671,'exterior_window_artwork':11819,'roof_edge_treatments':2735}
for key,value in baseline.items():
    assert value==upgraded[key],(key,upgraded[key])
for key in ('frontage_plinth','frontage_downpipe','frontage_awning','frontage_access_apron','frontage_grille'):assert upgraded[key]>0,key
assert upgraded['frontage_focus_ways_named_osm']==3 and not upgraded.get('frontage_focus_ways_design_only')
focus_total=sum(sum(nearest(*a[:2],b,b)[0] for a,b in zip(r['points'],r['points'][1:])) for r in named)
print('Rudaki named source span m',round(focus_total,1))
print('Lane counts verified',json.dumps(upgraded,sort_keys=True))
# Home's outside normal is -Y; road outer buffer = 2+1 m around y=-5.
ctx={"roads":[{'id':'toy','osm_tags':{'name':'Рӯдакӣ'},'points':[(-7,-5),(15,-5)],'design_width_m':4}],
     "buildings":[{'id':77,'ring':[(3.83,-1.22),(4.22,-1.19),(4.4,-.96),(4.02,-.85)]}]}
kit=Frontage(ctx,lambda *a:None,lambda *m:m,[])
pos=lambda a,z,o:(a,-o,z)
assert kit.open_rectangle(99,pos,.3,2,0.,1.97)
assert not kit.open_rectangle(99,pos,.3,2,0.,2.01)
assert not kit.open_rectangle(99,pos,3.5,4.6,0.,1.35)
print('PASS exact road-buffer and slanted neighbor-footprint rejection')
