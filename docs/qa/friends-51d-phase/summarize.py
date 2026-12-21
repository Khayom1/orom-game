"""Report observation windows by role and counters INSIDE them, not coincident chains as proven root causes."""
import json, pathlib, sys, re
r=pathlib.Path(sys.argv[1]);rows=[json.loads(x) for x in (r/'scheduler.jsonl').read_text().splitlines() if x]
result={'collector_rows':len(rows),'aggregate_load_1min_range':[min(x['aggregate']['loadavg_1min'] for x in rows),max(x['aggregate']['loadavg_1min'] for x in rows)]}
for role in ['host','guest']:
 sn=[];edges=[];gaps=[]
 for i,x in enumerate(rows):
  got=x['events'].get(role,[])
  for e in got:
   token=e.partition(' ')[0];_,sep,rest=e.partition(' '+role+' ')
   if not sep:continue
   if token in ('PHASE_SLOW','PHASE_SNAPSHOT'):
    item=json.loads(rest);item['external_seen_bracket']=[rows[max(0,i-1)]['wall_ms'],x['events_read_ms'][role]]
    (edges if token=='PHASE_SLOW' else sn).append(item)
   elif token=='ROOM_SOAK_GAP':
    m=re.match('gap_ms=(\\d+) phase=(\\w+) prior_minute=(-?\\d+) prior_seats=(-?\\d+)',rest)
    if not m:continue
    ms=int(m[1]);L=rows[max(0,i-1)]['wall_ms'];H=x['events_read_ms'][role]
    inside=[y[role] for y in rows if 'main_running_ms' in y[role] and y[role]['read_begin_ms']>=H-ms and y[role]['read_end_ms']<=L]
    rec={'game_gap_ms':ms,'seen_bracket_ms':[L,H],'phase_after':m[2],'prior_minute':int(m[3]),'prior_seats':int(m[4]),'inner_samples':len(inside)}
    if len(inside)>1:
     a,b=inside[0],inside[-1];rec['inner_wall_ms']=[b['read_begin_ms']-a['read_end_ms'],b['read_end_ms']-a['read_begin_ms']]
     rec['inner_counters']={k:b[k]-a[k] for k in ('main_running_ms','main_runnable_wait_ms','all_cpu_ms','minor_faults','major_faults','main_io_delay_ticks','io_rchar','io_syscr','io_read_bytes','io_write_bytes') if k in a and k in b}
    gaps.append(rec)
 max_edge=[max((s['edge_max_us'][j] for s in sn),default=0) for j in range(5)]
 out={'native_observer_samples':len(sn),'flagged_observer_spans':len(edges),'max_phase_edges_ms':[round(x*.001,3) for x in max_edge],'largest_phase_spans':sorted(edges,key=lambda a:-a['elapsed_us'])[:8],'largest_strict_observation_gaps':sorted(gaps,key=lambda a:-a['game_gap_ms'])[:5]}
 for g in out['largest_strict_observation_gaps']:
  L,H=g['seen_bracket_ms'];d=g['game_gap_ms'];g['possibly_overlapping_phase_spans']=[{'category':v['category'],'duration_us':v['elapsed_us'],'seen':v['external_seen_bracket']} for v in edges if v['external_seen_bracket'][0]-v['elapsed_us']*.001<=H and v['external_seen_bracket'][1]>=L-d][:40]
 result[role]=out
(r/'phase-report.json').write_text(json.dumps(result,indent=2)+'\n')
print(json.dumps({k:{n:v for n,v in z.items() if n in ['native_observer_samples','flagged_observer_spans','max_phase_edges_ms']} for k,z in result.items() if k in ('host','guest')}))
