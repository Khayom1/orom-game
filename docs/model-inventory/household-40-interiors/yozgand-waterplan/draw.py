#!/usr/bin/env python3
"""Rebuild village-local planning diagram from canonical household registers."""
from pathlib import Path
import sys, json, math, itertools, html, subprocess
from collections import defaultdict,deque
from xml.etree import ElementTree
from water_net import network
out=Path(__file__).resolve().parent
reg=Path(sys.argv[1]) if len(sys.argv)>1 else out.parent
def load(f):return json.loads((reg/f).read_text())
def save(name,x): (out/name).write_text(json.dumps(x,ensure_ascii=False,indent=2)+'\n')
areg=load('panj-address-school-register.json')['houses']
addr={a['house_id']:a for a in areg if a['village']=='yozgand'}
orig=load('panj-village-building-register.json')['villages']['yozgand']['plots']
homes=[{k:r[k] for k in ('house_id','household_id','lot_id','lot_local_xz_m','lot_size_m','house_local_xz_m','approx_footprint_m','gate_local_xz_m','road_center_z_m','entrance_faces_local_z','storeys','resident_count','shape_label_tg','lane_tg','facade_tg','features_tg')}|{'address':addr[r['house_id']]['address'],'registered_school_age_count':len(addr[r['house_id']]['school_age_ids'])} for r in orig]
# coordinates: rectangles [minX,minZ,maxX,maxZ]; +Z points down on sheet, not a compass direction.
civ=[
('01','school','Мактаби хурд','Ду синф, ҳоҷатхона, дастшӯяк ва майдон.',[-62,13,-14,44],[-14,25],[-8,25],'ped'),
('02','mosque','Масҷиди деҳа','Ҳавлии сояафкан ва оби таҳорат.',[-59,48,-14,73],[-14,64],[-8,64],'ped'),
('03','shop','Мағозаи хурд','Озуқаворӣ ва рафи маҳсулоти деҳа.',[-33,-30,-12,-9],[-22,-9],[-22,-4],'ped'),
('04','clinic','Бунгоҳи тиббӣ','Утоқи фелдшер; мошин аз роҳ медарояд.',[-60,-30,-37,-9],[-46,-9],[-46,-4],'ped'),
('05','bus','Истгоҳи нақлиёт','Ҷайби ҷудои мошин, соябон ва гузаргоҳ.',[-59,4.2,-34,10],[-33.9,6],[-33.9,4],'ped'),
('06','water','Оби нӯшокӣ','Манбаи муҳофизатшуда, зарф ва ҷумак.',[-57,86,-30,108],[-30,94],[-22,94],'ped'),
('07','field','Киштзор ва обёрӣ','Ҷӯйбор, обтақсимкунак ва обпарто.',[5,-63,161,-38],[159,-38],[167,-38],'farm'),
('08','tools','Устохона ва анбор','Таъмири абзор ва ҷамъоварии ҳосил.',[178,8,209,33],[178,22],[171,22],'farm'),
('09','power','Барқи деҳа','Трансформатори маҳкам ва равшании роҳ.',[179,42,192,54],[179,47],[171,47],'farm'),
('10','waste','Ҷамъоварии партов','Майдони девордор бо дари хизматӣ.',[199,58,216,69],[199,64],[171,64],'farm'),
('11','herd','Чарогоҳ ва оғил','Охур, обхӯра ва ҷойи муоинаи чорво.',[183,88,250,144],[242,88],[242,80],'herd'),
('12','orchard','Боғи мева','Соябон барои ҷудо кардану бастани мева.',[12,120,158,144],[158,130],[167,130],'farm'),
]
sites=[dict(zip(('no','id','name_tg','purpose_tg','bounds_xz','gate_xz','access_join_xz','access'),s)) for s in civ]
roads=[('entry_lane','road',6,[[-69,0],[-4,0],[167,0]]),('house_lane','road',5.8,[[-4,78],[167,78]]),('west_link','road',5,[[-4,0],[-4,78]]),('agri_link','farm',4,[[167,-59],[167,130]]),('herd_approach','herd',3.5,[[269,80],[242,80],[242,88]])]
foot=[('walk_'+str(z),'ped',1.4,[[-64 if z in (-4,4) else -8,z],[171,z]]) for z in (-4,4,74,82)]+[('westwalk','ped',1.5,[[-8,-4],[-8,82]]),('eastwalk','ped',1.5,[[0,-4],[0,82]]),('farmverge','farm',1.5,[[171,-38],[171,130]]),('farmcross','farm',1.6,[[167,-38],[171,-38]]),('orchcross','farm',1.6,[[167,130],[171,130]]),('clean_service','ped',1.6,[[-8,82],[-22,82],[-22,94]])]
# Footway crossings are represented distinctly; intersections with local lanes are slow raised crossings.
links=[('market_cross','cross',2.6,[[-34,-4],[-34,4]]),('school_cross','cross',2.6,[[0,5],[-8,5]]),('lane_cross','cross',2.6,[[0,76],[-8,76]]),('gate_cross','cross',2.6,[[0,-4],[0,4]])]
for name,z,x in [('tools',22,178),('power',47,179),('waste',64,199)]:
 foot.append(('farm_join_'+name,'farm',3,[[167,z],[171,z]]))
foot.append(('vet_visit_only','farm',2.5,[[167,85],[176,85],[176,111],[183,111]]))
paths=[{'id':i,'mode':m,'width_m':w,'points_xz':ps} for i,m,w,ps in roads+foot+links]
for s in sites:
 paths.append({'id':'access_'+s['id'],'mode':s['access'],'width_m':2 if s['access']=='ped' else 3,'points_xz':[s['gate_xz'],s['access_join_xz']]})
for r in homes:
 x,z=r['gate_local_xz_m'];lane=r['road_center_z_m'];r['footway_join_xz']=[x,lane+(4 if z>lane else -4)]
 paths.append({'id':'gate_'+str(r['address']),'mode':'ped','width_m':1.2,'points_xz':[[x,z],r['footway_join_xz']]})
model={'village_tg':'Ёзғанд','type':'OROM local masterplan, proposals only','axes':'Village-local X/Z metres, +Z down on diagram. No absolute compass or terrain placement.','world_anchor_xyz':None,'source_files':['panj-village-building-register.json','panj-address-school-register.json'],'houses':homes,'civic_and_farm_proposals':sites,'paths':paths,'irrigation':{'type':'open channel with return drain; not potable','supply_xz':[[4,-35],[220,-35],[222,-51]],'drain_xz':[[6,-66],[251,-66],[251,-42]],'culverts_xz':[[167,-35]],'water_source_approval_required':True},'safe_walk_note':'Raised crossing proposals at the western centre; route simulation, accessibility slopes and lighting to be tested in Godot.','settlement_context':{'road_target_km_approx':3,'road_distance_measured':False,'relationship':'Ёзғанд → шаҳраки Панҷ → Дебланд, on opposite sides. No world arm assigned.','town_school':'Future enlargement remains in Panj. Local school is a new proposal; no pupils or personnel reassigned.'},'units':'m'}
save('yozgand-plan.json',model)
model['village_school']={'reserved_seats_up_to':24,'initial_classroom_bays':2,'allocation_changed':False,'current_yozgand_school_age':sum(r['registered_school_age_count'] for r in homes),'future_expansion_space':True};model['herd_access']={'herd_external_approach_xz':[269,80],'world_connection_tested':False,'human_only_service_gate_xz':[183,111],'rule':'Livestock use a separate external track; people/veterinary and supplies use a gated spur from the agricultural road. No access for livestock to village streets, school, or potable-water yard.'}
save('yozgand-plan.json',model)
master_path=out.parent/'yozgand-masterplan'/'yozgand-plan.json'
model=json.loads(master_path.read_text())
model['water_network']=network(model)
homes=model['houses'];sites=model['civic_and_farm_proposals'];paths=model['paths']
save('yozgand-water-plan.json',model)
save('water-network.json',model['water_network'])
# SVG graphics; labels in Tajik Cyrillic (no embedded remote imagery or fonts).
svg=[];P=svg.append
def esc(s):return html.escape(str(s),quote=True)
def tag(t,**attrs):return '<'+t+' '+' '.join(f'{k.replace("_","-")}="{esc(v)}"' for k,v in attrs.items() if v is not None)+'/>'
def rect(x,y,w,h,fill,stroke=None,sw=1,rx=0,**attrs):P(tag('rect',x=x,y=y,width=w,height=h,rx=rx,fill=fill,stroke=stroke,stroke_width=sw,**attrs))
def circ(x,y,r,fill,stroke=None,sw=1):P(tag('circle',cx=x,cy=y,r=r,fill=fill,stroke=stroke,stroke_width=sw))
def line(x1,y1,x2,y2,col,w=1,d=None):P(tag('line',x1=x1,y1=y1,x2=x2,y2=y2,stroke=col,stroke_width=w,stroke_dasharray=d,stroke_linecap='round'))
def path(ps,col,w=1,fill='none',dash=None):P(tag('polyline',points=' '.join(f'{x:.2f},{y:.2f}' for x,y in ps),stroke=col,stroke_width=w,fill=fill,stroke_dasharray=dash,stroke_linejoin='round',stroke_linecap='round'))
def txt(x,y,t,size,fill='#173f39',weight=400,anchor=None,space=None):P(f'<text x="{x:.2f}" y="{y:.2f}" font-family="DejaVu Sans, sans-serif" font-size="{size}" font-weight="{weight}" fill="{fill}" text-anchor="{anchor or "start"}" letter-spacing="{space or 0}">{esc(t)}</text>')
S=3.62;X=lambda x:437+x*S;Y=lambda z:477+z*S
def wr(b,fill,stroke=None,sw=1,rx=0):rect(X(b[0]),Y(b[1]),(b[2]-b[0])*S,(b[3]-b[1])*S,fill,stroke,sw,rx)
def wc(x,z,r,fill,stroke=None,sw=1):circ(X(x),Y(z),r*S,fill,stroke,sw)
def wl(x,z,u,v,c,w=1,d=None):line(X(x),Y(z),X(u),Y(v),c,w,d)
def wp(ps,c,w=1,fill='none',dash=None):path([(X(x),Y(z)) for x,z in ps],c,w,fill,dash)
def wt(x,z,t,size,col='#173f39',weight=400,a='middle'):txt(X(x),Y(z),t,size,col,weight,a)
P('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1920 1430" width="1920" height="1430" role="img"><title>Ёзғанд — нақшаи деҳаи бозии OROM</title><desc>Бист ҳавлии рақамдор, ду кӯча, маркази хурди деҳа ва минтақаҳои кишоварзӣ. Нақшаи пешниҳодӣ, на акси бозӣ.</desc>')
P('''<defs><pattern id="field" width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(20)"><rect width="10" height="10" fill="#b8c88d"/><path d="M0 0v10" stroke="#829f66" stroke-width="2.3"/></pattern><pattern id="crop2" width="10" height="10" patternUnits="userSpaceOnUse" patternTransform="rotate(-17)"><rect width="10" height="10" fill="#dac587"/><path d="M0 0v10" stroke="#b29b5e" stroke-width="1.8"/></pattern><pattern id="grass" width="19" height="17" patternUnits="userSpaceOnUse"><rect width="19" height="17" fill="#c9d8a9"/><path d="m5 9 1 2 2-3" fill="none" stroke="#9eb784" stroke-width="1.1"/></pattern><pattern id="orchard" width="28" height="23" patternUnits="userSpaceOnUse"><rect width="28" height="23" fill="#d2dcb9"/><circle cx="9" cy="11" r="5" fill="#a4b983"/><circle cx="8" cy="10" r="3.6" fill="#bdcc9a"/></pattern><pattern id="paper" width="50" height="50" patternUnits="userSpaceOnUse"><path d="M0 50V0h50" fill="none" stroke="#838e75" stroke-width=".8" opacity=".2"/></pattern><clipPath id="map"><rect x="30" y="182" width="1390" height="916" rx="14"/></clipPath></defs>''')
rect(0,0,1920,1430,'#f7f3e9')
rect(0,0,1920,153,'#143e38');rect(31,33,8,81,'#e9b45e',rx=4)
txt(64,51,'OROM   /   НОҲИЯИ ПАНҶ',22,'#c5d7bd',700,space=1.7);txt(60,119,'Ёзғанд',70,'#fff7e9',700)
txt(410,95,'Нақшаи обу кӯчаҳо',38,'#eff1de',400);txt(413,124,'Ду ҷӯйбор → ҷӯйчаи канорӣ → дарёи калон',20,'#cbdbc9')
for x,num,label in [(1252,'20','ҳавлӣ'),(1458,'81','сокин'),(1650,'35','хонандаи 7–17-сола')]:
 txt(x,86,num,54,'#fff2d7',700);txt(x,118,label,19,'#d0dbc6')
rect(29,181,1392,918,'#eee9db','#c5caba',1.5,15);P('<g clip-path="url(#map)">')
rect(30,182,1390,916,'url(#paper)')
# landscape / hedgerows
for b in [(-68,-64,-8,-38),(178,-62,214,-40),(222,-63,248,-38),(-66,116,-7,143)]:wr(b,'url(#orchard)','#b5c49c',1.5,6)
for j,(a,b) in enumerate([(5,53),(55,104),(106,161)]):wr((a,-63,b,-38),'url(#crop2)' if j==1 else 'url(#field)','#93a875',1.5)
wr((12,120,158,144),'url(#orchard)','#93aa79',1.5,4)
wr((183,88,250,144),'url(#grass)','#899b70',2,4)
for z in (92,139):
 for x in range(188,249,8):wl(x,z,x,z+1.5,'#8a7962',2)
# channels / local culvert
for key in ['supply_xz','drain_xz']:
 wp(model['irrigation'][key], '#91c3bf' if key=='supply_xz' else '#a0b9b1',6 if key=='supply_xz' else 2.5)
for x in (35,92,149):wl(x,-35,x,-43,'#84b1ad',2.5)
# roads with proper shoulders
for p in paths[:5]:
 ps=p['points_xz'];w=p['width_m']*S;mode=p['mode']; wp(ps,'#c7b28e',w+4);wp(ps,'#dccbac' if mode!='herd' else '#b39974',w)
 if p['id']=='entry_lane':wp([(-69,0),(-8,0)],'#f7ecce',1.6,dash='9 9')
# walkways and short gate approaches
for p in paths[5:]:
 ps=p['points_xz'];m=p['mode']
 if m=='cross':continue
 wp(ps,'#ccae7d' if m!='herd' else '#a38265',max(3,p['width_m']*S+1.2))
 wp(ps,'#fff3d2' if m=='ped' else '#e2cb9d',max(2,p['width_m']*S-.9))
for p in paths:
 if p['mode']=='cross':wp(p['points_xz'],'#fcf8ec',p['width_m']*S,dash='3 4')
# homes, actual outlines plus roofs, threshold, landscape and address. Keep individual gate aligned.
for i,r in enumerate(homes):
 cx,cz=r['lot_local_xz_m'];w,d=r['lot_size_m'];hx,hz=r['house_local_xz_m'];hw,hd=r['approx_footprint_m'];gx,gz=r['gate_local_xz_m'];f=r['entrance_faces_local_z'];two=r['storeys']==2
 wr((cx-w/2,cz-d/2,cx+w/2,cz+d/2),'#f3ebd4','#a79b78',1.7,2)
 # Gate breaks fence, feet stop at house threshold.
 wl(gx-1.4,gz,gx+1.4,gz,'#f6dfac',4);wl(gx,gz,gx,gz-4*f,'#d2b98c',3)
 wl(gx,gz-4*f,hx,hz+f*hd/2,'#dfcd9e',3)
 # tree and kitchen garden at edges, not in roof footprint
 side=1 if hx<cx else -1
 for j in range(2):
  tx=cx+side*(w/2-2.7);tz=cz+(-2+j*5);wc(tx+.3,tz+.4,1.7,'#a4b783');wc(tx,tz,1.65,'#b5c793','#8f9f76',.7)
 for j in range(3):wl(cx-side*(w/2-1)-side*j*.75,cz-1,cx-side*(w/2-1)-side*j*.75,cz+3,'#a0b283',1.3)
 # roof slope, eaves and veranda shade from register orientation
 b=(hx-hw/2,hz-hd/2,hx+hw/2,hz+hd/2);wr((b[0]+.65,b[1]+.85,b[2]+.65,b[3]+.85),'#b5a583')
 roof='#377b71' if two else '#c68b61';edge='#285e57' if two else '#9b644d';wr(b,roof,edge,1.5)
 wp([(b[0],b[1]),(hx-2,hz),(hx+2,hz),(b[2],b[1])],edge,1)
 wp([(b[0],b[3]),(hx-2,hz),(hx+2,hz),(b[2],b[3])],edge,1)
 ez=hz+f*hd/2;wl(hx-hw*.32,ez+f*.8,hx+hw*.32,ez+f*.8,'#aa9a76',3.5)
 # numbers printed in yard, away from road and roof
 ty=gz-f*5.7;ww=39
 rect(X(cx)-ww/2,Y(ty)-9.4,ww,18.8,'#f9f2df',rx=3)
 txt(X(cx),Y(ty)+6.1,str(r['address']),17,'#253f3a',700,'middle')
# proposed civic/farm parcels; deliberately not on existing lots
def box(x,z,u,v,base='#e5d6b8',roof='#a98465'):
 wr((x+0.6,z+0.6,u+.6,v+.6),'#b8ac91',rx=1);wr((x,z,u,v),base,'#867b65',1.3,1)
 if roof:wl(x+.6,(v+z)/2,u-.6,(v+z)/2,roof,1.8)
for s in sites:
 n=s['id'];x,z,u,v=s['bounds_xz']
 if n in ('orchard','field','herd'):continue
 if n=='bus':wr((x,z,u,v),'#ddc8a4','#b39b78',1.5,8);box(x+3,z+1.5,x+13,z+4.1,'#738e8b');continue
 wr((x,z,u,v),'#dfe6ca' if n in ('school','mosque','water') else '#e8deca','#9eaa90' if n in ('school','mosque','water') else '#b8aa8b',1.4,4)
 if n=='school':
  box(x+3,z+3,x+19,v-5,'#be8e71');box(x+18,z+3,x+30,z+10,'#c69a7b')
  wr((x+23,z+13,u-3,v-4),'#d4dcb9','#9ea785',1)
  wl(x+25,z+20,u-5,z+20,'#f6eddb',1.4)
 elif n=='mosque':
  box(x+4,z+4,x+25,v-3,'#91ab91','#719483');wc(x+14,z+13,5,'#739b88','#4c7668',2);wc(x+25,z+4,2,'#9eae90','#708b78',1.2)
 elif n=='shop':box(x+2,z+3,u-3,v-3,'#cda87b')
 elif n=='clinic':box(x+2,z+3,u-3,v-3,'#9aafab')
 elif n=='water':
  for k in (6,15):wc(x+k,z+7,3.5,'#89b7ba','#527f82',1.5)
  box(x+3,z+13,x+12,v-3,'#a5b8ab')
 elif n=='power': box(x+2,z+3,u-2,v-3,'#92978b')
 elif n=='tools':box(x+4,z+3,u-3,z+12,'#ac9c7e');box(x+8,z+17,u-3,v-2,'#b6a384')
 elif n=='waste':
  for k in (3,7,11):box(x+k,z+3,x+k+2.5,z+6.2,'#87978b')
# Animal shed, water trough & barn sited off school/clean water; tiny field props.
box(221,92,245,103,'#bd9976');box(229,106,244,112,'#af9677');wr((216,103,220,108),'#88b6b6',rx=2)
box(145,121,156,126,'#ae987e')
# Light poles at school crossing.
for x,z in [(-9,3),(-9,70)]:wc(x,z,.65,'#697469');wl(x,z,x+1,z-1.2,'#667167',1)
def badge(x,z,no):
 wc(x+.15,z+.4,3.7,'#b8b79b')
 col='#2c665a' if int(no)<=6 else '#736349';wc(x,z,3.7,col,'#fff6db',1.6);wt(x,z+1.2,no,13,'#fffbea',700)
for n,x,z in [('01',-24,30),('02',-23,60),('03',-22,-19),('04',-47,-19),('05',-40,7),('06',-36,99),('07',79,-50),('08',194,21),('09',186,48),('10',207,64),('11',212,119),('12',84,131)]:badge(x,z,n)
# geographic labels with opaque tags where helpful
def taglabel(x,z,t,ts=15):
 w=len(t)*ts*.67+16;rect(X(x)-w/2,Y(z)-ts*.8,w,ts*1.17,'#f7f3df',rx=3);wt(x,z+.12,t,ts,'#33534b',700)
taglabel(38,-48,'КИШТЗОР',15);taglabel(115,132,'БОҒИ МЕВА',14);taglabel(215,130,'ЧАРОГОҲ',14)
taglabel(78,0,'КӮЧАИ 1',13);taglabel(80,78,'КӮЧАИ 2',13)
taglabel(208,-19,'ЗАМИНИ ЗАХИРА',13);taglabel(233,75,'РОҲИ АЛОҲИДАИ ЧОРВО',11)
# entrance arrow
wp([(-65,-2),(-68,0),(-65,2)],'#795f40',2.4)
taglabel(-41,-37,'БА ШАҲРАКИ ПАНҶ',12)
# Planned flow path lineweights are illustrative; dimensional clearance lives in JSON.
def arrow(a,b,col='#146e89',s=3.6):
 xa,ya=X(a[0]),Y(a[1]);xb,yb=X(b[0]),Y(b[1])
 dx,dy=xb-xa,yb-ya;n=math.hypot(dx,dy);dx/=n;dy/=n
 poly=[(xb,yb),(xb-dx*s*2-dy*s,yb-dy*s*2+dx*s),(xb-dx*s*2+dy*s,yb-dy*s*2-dx*s)]
 P(tag('polygon',points=' '.join(f'{x:.2f},{y:.2f}' for x,y in poly),fill=col))
net=model['water_network']
for e in sorted(net['edges'],key=lambda e:{'river_symbol':0,'tributary':1,'residential_rill':2}[e['kind']]):
 mode=e['kind']; ps=e['points_xz']
 if mode=='river_symbol':
  wp(ps,'#d8e9e3',28);wp(ps,'#68a3b4',20,dash='9 3')
 elif mode=='tributary':
  wp(ps,'#e3f2e8',12);wp(ps,'#2b8796',7.5)
 else:
  wp(ps,'#fcf9e8',7.1);wp(ps,'#18728c',3.85)
 if mode=='residential_rill':
  for x in [128,94,57,21,-21,-54]:
   y=ps[0][1];arrow((x+2.8,y),(x,y))
 elif e['id']=='ravine_middle':
  for x,z0 in [(-75.28,55),(-76.2,20)]:arrow((x,z0+4.0),(x,z0),'#22677a',3.5)
for c in net['covers']:
 a,b,z=c['x0'],c['x1'],c['z']
 wl(a,z,b,z,'#f8f3de',6.8);wl(a,z,b,z,'#6d8290',2.5,'3.3 2.2')
 for x in [a,b]:wc(x,z,.29,'#f9f5e7','#4c7083',1.0)
for key in ['street1_outlet','street2_outlet','river_join']:
 a,b=net['nodes_xz'][key];wc(a,b,.93,'#ffffff','#14728b',2.2)
def water_tag(x,z,t,below=False):
 px,py=X(x),Y(z);w=len(t)*8.0+22
 rect(px-w/2,py-14,w,20,'#e9f4ef','#b1d2d1',.8,4)
 txt(px,py+1,t,14,'#14556b',700,'middle')
water_tag(49,-8.95,'ҶӮЙБОРИ КӮЧАИ 1')
water_tag(56,69.35,'ҶӮЙБОРИ КӮЧАИ 2')
water_tag(-62,53,'ҶӮЙЧАИ КАНОРӢ')
water_tag(-76,-56.2,'ҲАМРОҲШАВӢ БА ДАРЁ')
water_tag(-83,-68.6,'ДАРЁИ КАЛОН · ШАРТӢ')
# Separate symbols for measured local coordinates versus conditional world crossing.
x,z=net['crossing_reserve']['location_xz']
wc(x,z,1.53,'#fffaec','#f7ad72',2)
txt(X(x),Y(z)+4.3,'?',12,'#915530',700,'middle')
P('</g>')
rect(1441,181,449,918,'#fffaf0','#c5caba',1.4,15)
txt(1464,222,'Ҷойҳо дар харита',26,'#173f39',700)
txt(1465,248,'Рақами доираро дар нақша пайдо кунед.',15,'#637770')
for i,s in enumerate(sites):
 y=287+i*66
 fill='#2c665a' if i<6 else '#736349'
 circ(1484,y,18,fill);txt(1484,y+6,s['no'],15,'#fff6e3',700,'middle')
 txt(1513,y+5,s['name_tg'],21,'#24463e',700)
 txt(1513,y+27,s['purpose_tg'],14,'#54675f')
 if i<11:line(1467,y+40,1865,y+40,'#e4e1d4')
txt(1467,1080,'Ҳамаи 12 ҷой барои сохтмон пешниҳод шудаанд.',15,'#576b5e')
rect(30,1118,1860,110,'#e7ecdf',rx=12)
txt(53,1150,'НИШОНАҲО',14,'#4f6a58',700,space=1.2)
for x,col,title in [(52,'#c68b61','1 ошёна · 13 хона'),(305,'#377b71','2 ошёна · 7 хона')]:
 rect(x,1171,23,17,col,'#727958',1,2);txt(x+34,1186,title,19,'#244239',700)
line(550,1179,590,1179,'#c4a875',8);line(550,1179,590,1179,'#fff3d2',5);txt(606,1186,'Роҳи пиёдагард',18)
line(818,1179,855,1179,'#90bfbb',5);txt(867,1186,'Ҷӯйбор',18)
line(1023,1179,1023+S*25,1179,'#284b41',3.5);line(1023,1173,1023,1185,'#284b41',2);line(1023+S*25,1173,1023+S*25,1185,'#284b41',2);txt(1141,1186,'25 м',17)
line(1232,1141,1232,1206,'#bac6b7')
txt(1260,1155,'Ёзғанд  →  шаҳраки Панҷ  →  Дебланд',21,'#214a3e',700)
txt(1260,1189,'То шаҳрак бо роҳ: ҳадаф тақрибан 3 км; ҳанӯз чен нашудааст.',15,'#4f665a')
rect(30,1244,1860,151,'#e5efea','#afc7bb',1.3,12)
txt(54,1278,'МАСИРИ ОБ',20,'#14556b',700,space=1.0)
txt(54,1312,'Ду ҷӯйбори кӯча → ҷӯйчаи канори деҳа → дарёи калон.',19,'#1c4851',700)
txt(54,1343,'Хати канда: рӯйпӯши ҷӯйбор дар гузаргоҳ. Аломати «?» — гузаргоҳи эҳтимолии берун аз роҳ.',16,'#284752')
txt(54,1372,'Оби нӯшокӣ, корез ва партов аз ин шабака ҷудоанд.',17,'#284752')
line(1051,1267,1051,1376,'#adc4ba')
txt(1080,1280,'Нақшаи маҳаллӣ, на скриншоти бозӣ.',18,'#1c4851',700)
txt(1080,1314,'Хатҳои ғафс танҳо барои хондананд; андозаи воқеӣ дар JSON.',16,'#284752')
txt(1080,1342,'Нишебӣ ва резиши воқеӣ ба дарё ҳанӯз санҷида нашудаанд.',16,'#284752')
txt(1080,1370,'Феҳристи 20 хона, роҳҳо ва хизматрасониҳо бетағйир аст.',16,'#284752')
P('</svg>')
fp=out/'yozgand-water-map.svg';fp.write_text('\n'.join(svg));ElementTree.parse(fp)
