"""Describe (not causally attribute) a native sampling gap via the observed scheduler interval."""
from pathlib import Path
import json,re,sys
root=Path(sys.argv[1]);rows=[json.loads(l) for l in (root/'scheduler.jsonl').read_text().splitlines() if l.strip()]
def nearest(t):
 return min(rows,key=lambda r:abs(r['wall_ms']-t))
out={}
for side in ['host','guest']:
 marks=[]
 for row in rows:
  for e in row.get('events',{}).get(side,[]):
   m=re.match(r'ROOM_SOAK_GAP \w+ gap_ms=(\d+) phase=(\w+) prior_minute=(-?\d+) prior_seats=(-?\d+)',e)
   if m:marks.append((int(m[1]),row,int(m[3]),int(m[4]),m[2]))
 marks.sort(key=lambda x:x[0],reverse=True)
 out[side]=[]
 for delay,end,minute,seats,phase in marks[:5]:
  beg=nearest(end['wall_ms']-delay);b=beg.get(side,{});a=end.get(side,{})
  item={'engine_sample_gap_ms':delay,'observed_wall_end_ms':end['wall_ms'],'observed_interval_ms':end['wall_ms']-beg['wall_ms'],'prior_game_minute':minute,'prior_seats':seats,'endpoint_phase':phase}
  for k in ['main_running_ms','main_runnable_wait_ms','main_dispatches','all_cpu_ms']:
   if k in b and k in a:item[k+'_delta']=a[k]-b[k]
  rr=[r for r in rows if beg['wall_ms']<=r['wall_ms']<=end['wall_ms']]
  item['kernel_samples']=len(rr)
  item['native_main_states']={k:sum(r.get(side,{}).get('state')==k for r in rr) for k in ['R','S','D','T']}
  item['rss_mb_max']=max((r.get(side,{}).get('rss_mb',0) for r in rr),default=0)
  item['aggregate_load1_range']=[min((r['aggregate'].get('loadavg_1min',0) for r in rr),default=0),max((r['aggregate'].get('loadavg_1min',0) for r in rr),default=0)]
  out[side].append(item)
print(json.dumps(out,indent=2));(root/'observed-longest-gaps.json').write_text(json.dumps(out,indent=2))
