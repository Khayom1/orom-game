#!/usr/bin/env python3
"""Verify compatible stock captures and measure changes; not an art score."""
import argparse, hashlib, json, math
from pathlib import Path
from PIL import Image, ImageStat, ImageChops

POSES=('gates','lane','valley','school')
ROIS={
  'gates':{'near_window_eaves':(780,135,1280,375),'wall_foot_and_verge':(550,385,1200,645),'road':(110,540,580,705)},
  'lane':{'doorway_frontages':(0,175,740,450),'lane_surface':(240,425,1120,690)},
  'valley':{'ridge_and_horizon':(180,220,1020,400),'field_edge':(210,405,1040,660)},
  'school':{'frontage':(100,120,1180,490),'entrance_approach':(180,420,1110,690)}
}
def req(state,msg):
    if not state:raise ValueError(msg)
def entry(path,expected):
    text=(path/'run.log').read_text();rec=[json.loads(x[17:]) for x in text.splitlines() if x.startswith('GAMEPLAY_CAPTURE ')]
    req([r['pose'] for r in rec]==list(POSES),f'{path}: not four ordered poses')
    req('OROM_LOCAL_ENGINE_AFTER' in text and 'ULTRA_CAPTURE_FAIL' not in text and 'SCRIPT ERROR:' not in text,f'{path}: missing integrity or failed replay')
    for r in rec:
        req(r['source']=='stock_title_settings_solo' and r['world']=='Yozgand',f'{path}: staged view')
        req(r['profile']==expected and r['quality']=={'ultra':3,'high':2}[expected] and r['scale_3d']==1.0, f'{path}: selected profile/scale changed')
        req(r['pixels']==r['pixels_internal']=='(1280, 720)' and r['fov']==65 and r['visible_draws']>0 and r['visible_primitives']>1000,f'{path}: missing display/counters')
        req(r['guard']==0, f'{path}: adaptive guard active on {r["pose"]}, do not treat as full selected tier')
        if r['pose']=='school':req(r.get('floor63')==63,f'{path}: school walk lost physical support')
        im=Image.open(path/(r['pose']+'.png')).convert('RGB')
        req(im.size==(1280,720) and ImageStat.Stat(im.convert('L')).stddev[0]>12, f'{path}: empty/incorrect image')
    return dict(zip(POSES,rec))
def rgbhash(im):
    return hashlib.sha256(im.tobytes()).hexdigest()
def delta(a,b):
    d=ImageChops.difference(a,b); r,g,b=d.split(); m=ImageChops.lighter(ImageChops.lighter(r,g),b).histogram()
    return {'frac_changed':round(sum(m[1:])/sum(m),6),'frac_over_3':round(sum(m[4:])/sum(m),6),'rgb_abs_mean':round(sum(ImageStat.Stat(d).mean)/3,4),'max_channel_diff':max(i for i,n in enumerate(m) if n)}
def main():
    ap=argparse.ArgumentParser(description=__doc__)
    for field in ('baseline','candidate'):ap.add_argument(field,type=Path)
    ap.add_argument('--tier',choices=('ultra','high'),required=True)
    ap.add_argument('--out',type=Path);args=ap.parse_args()
    before,after=(entry(p,args.tier) for p in (args.baseline,args.candidate))
    data={'profile':args.tier,'definition':'Fixed 1280x720 FOV65, stock Solo; pixel change is not an art grade. Count guard bands are engineering tripwires, not phone FPS.','captures':{}}
    failures=[]
    for pose in POSES:
        x,y=before[pose],after[pose]
        for k in ('camera','fov','pixels','pixels_internal','scale_3d','msaa_3d','guard','renderer','render_device','world','packed_scene'):req(x[k]==y[k],f'{pose}: mismatched {k}')
        a,b=(Image.open(p/(pose+'.png')).convert('RGB') for p in (args.baseline,args.candidate))
        dc=y['visible_draws']-x['visible_draws'];pc=y['visible_primitives']-x['visible_primitives']
        allowance_dc=max(10,math.ceil(x['visible_draws']*.04))
        allowance_pc=max(6000,math.ceil(x['visible_primitives']*.06))
        item={'camera':x['camera'],'before_rgb_sha256':rgbhash(a),'after_rgb_sha256':rgbhash(b),'frame':delta(a,b),'rois':{k:dict(rect=v,**delta(a.crop(v),b.crop(v))) for k,v in ROIS[pose].items()},'draws':[x['visible_draws'],y['visible_draws']],'primitives':[x['visible_primitives'],y['visible_primitives']],'review_budget_increase':[allowance_dc,allowance_pc]}
        if args.tier=='high' and (item['before_rgb_sha256']!=item['after_rgb_sha256'] or dc!=0 or pc!=0):failures.append(pose+': High output/work changed')
        if dc>allowance_dc or pc>allowance_pc:failures.append(pose+': increased visible work beyond review band')
        data['captures'][pose]=item
    data['release_flags']=failures
    serial=json.dumps(data,ensure_ascii=False,indent=2)+'\n'
    if args.out:args.out.write_text(serial)
    else:print(serial)
    for s in failures:print('RELEASE REVIEW:',s)
    return int(bool(failures))
if __name__=='__main__':raise SystemExit(main())
