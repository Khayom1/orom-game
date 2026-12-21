"""Offline trace review. A stage's end is observed, otherwise duration is a lower bound."""
import json,os,pathlib,sys
def slices(dir):
 out={};clock=[json.loads(v) for v in (dir/'clock.jsonl').read_text().splitlines()];hz=os.sysconf('SC_CLK_TCK')
 for role in ('host','guest'):
  data=[json.loads(v[13:]) for v in (dir/(role+'.log')).read_text(errors='replace').splitlines() if v.startswith('REJOIN_TRACE ')]
  ids=list(dict.fromkeys(x['world'] for x in data if x['world'])); out[role]=[]
  for w in ids:
   arr=[x for x in data if x['world']==w]; ix=0; stages=[]
   while ix<len(arr):
    start=arr[ix];j=ix
    while j<len(arr) and arr[j]['stage']==start['stage']: j+=1
    end=arr[j] if j<len(arr) else arr[-1];dur=end['elapsed_ms']-start['elapsed_ms']; closed=j<len(arr)
    result={'stage':start['stage'],'ms':dur,'closed':closed,'largest_between_frame_ms':max(q['max_frame_gap_since_row_ms'] for q in arr[ix:min(j+1,len(arr))])}
    if start['stage']=='exteriors':
     result.update(first_cell_seen=start['cells_entered'],end_cell_seen=end['cells_entered'],exteriors_emitted=end['exterior_cells'],last_cell=end['last_cell'],largest_adjacent_cell_emission_ms=end['max_adjacent_cell_begin_gap_ms'],last_building_counter=end['exterior_buildings'])
    if dur>=1000:
     # Interior samples only. Omits interval edges, never extrapolates gaps.
     section=[x for x in clock if start['unix']<=x['utc']<=end['unix']]
     if len(section)>1:
      a,b=section[0],section[-1];result['cpu_sampled_s']=round(b['s']-a['s'],3);result['monitor_gap_inside_s']=max(x['monitor_gap_s'] for x in section[1:])
      for rr in ('host','guest'):
       if a[rr] and b[rr]:
        result[rr+'_process_cpu_s']=round((b[rr]['cpu_ticks']-a[rr]['cpu_ticks'])/hz,3)
        result[rr+'_main_scheduled_s']=round((b[rr]['main_run_ns']-a[rr]['main_run_ns'])/1e9,3)
        result[rr+'_main_runnable_wait_s']=round((b[rr]['main_runnable_wait_ns']-a[rr]['main_runnable_wait_ns'])/1e9,3)
    stages.append(result);ix=j
   out[role].append({'world':w,'stages':stages})
 return out
if __name__=='__main__':
 directory=pathlib.Path(sys.argv[1]);print(json.dumps(slices(directory),indent=2))
