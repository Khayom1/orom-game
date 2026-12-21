"""Bound native stall windows conservatively despite delayed external event observation.
No in-game instrumentation: an event arrived between the previous external read's
start bound and this role's next read end. Attribute CPU/run-queue counters only
to two measurements completely inside the intersection of all possible windows."""
import json,re,sys
from pathlib import Path
r=Path(sys.argv[1]); rows=[json.loads(s) for s in (r/'scheduler.jsonl').read_text().splitlines() if s]
out={'samples':len(rows),'min_max_aggregate_loadavg1':[min(x['aggregate']['loadavg_1min'] for x in rows),max(x['aggregate']['loadavg_1min'] for x in rows)],'max_collector_read_span_ms':max(x['capture_end_ms']-x['wall_ms'] for x in rows)}
for role in ('host','guest'):
 marks=[]
 for i,row in enumerate(rows):
  if i==0:continue
  for event in row['events'].get(role,[]):
   m=re.match(r'ROOM_SOAK_GAP \w+ gap_ms=(\d+) phase=(\w+) prior_minute=(-?\d+) prior_seats=(-?\d+)',event)
   if not m:continue
   delay=int(m[1]); lo=rows[i-1]['wall_ms']; hi=row['events_read_ms'][role]
   inside=[x[role] for x in rows if 'main_running_ms' in x[role] and x[role]['read_begin_ms']>=hi-delay and x[role]['read_end_ms']<=lo]
   item={'engine_gap_ms':delay,'end_observed_within_ms':[lo,hi],'end_uncertainty_ms':hi-lo,'guaranteed_inside_range_ms':[hi-delay,lo] if hi-delay<lo else None,'samples_completely_inside':len(inside),'phase_after_gap':m[2],'prior_game_minute':int(m[3]),'prior_seats':int(m[4])}
   if len(inside)>=2:
    a,b=inside[0],inside[-1]
    item['inner_counter_elapsed_bounds_ms']=[b['read_begin_ms']-a['read_end_ms'],b['read_end_ms']-a['read_begin_ms']]
    item['inner_main_cpu_ms']=b['main_running_ms']-a['main_running_ms']
    item['inner_main_runnable_wait_ms']=b['main_runnable_wait_ms']-a['main_runnable_wait_ms']
   marks.append(item)
 out[role]={'observed_gap_events':len(marks),'largest':sorted(marks,key=lambda x:x['engine_gap_ms'],reverse=True)[:5]}
(r/'bracketed-gaps.json').write_text(json.dumps(out,indent=2)+'\n')
print(json.dumps(out,indent=2))
