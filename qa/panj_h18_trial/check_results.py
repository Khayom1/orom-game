"""Compare measured route/siting contracts to the committed diagnostic evidence.
Input: directory from run.py, full_run.py, or the captured results bundled here."""
from pathlib import Path
import json,math,sys
root=Path(sys.argv[1]) if len(sys.argv)>1 else Path(__file__).resolve().parent/'results'
counts={'initial_bare':2,'initial_fitted':9,'screened_bare':2,'screened_fitted':2,
        'rotated_bare':2,'rotated_fitted':2,'rotated_terrace':10,'rotated_aligned':10,
        'full_initial_fitted':9,'full_rotated_aligned':10}
def expect(ok, description):
    if not ok:raise SystemExit('FAIL: '+description)
found=0
for name,n in counts.items():
    path=root/(name+'.json')
    if not path.exists():continue
    d=json.loads(path.read_text());found+=1
    expect(d['site_adopted'] is False,name+' adopted a coordinate')
    expect(d['missing_terrain_rays']==0 and d['terrain_samples']==3215,name+' surface coverage')
    expect(len(d['continuous_waypoints_passed'])==n,name+' unexpected route result')
    expect(len(d['authored_tree_centers_in_lot'])==(2 if 'initial' in name else 0), name+' vegetation')
    expect(d['npc_traffic_verified'] is False,name+' claims unsupported whole-day NPC verification')
    if 'aligned' in name:
        expect(d['ramp_aligned_to_road'] and d['tree_centers_within_2m_of_fitted_access']==[],name+' ramp tree protection')
        expect(d['continuous_waypoints_passed'][-1]=='elder_bedroom',name+' does not reach elder bedroom')
        for field,value,tolerance in [('ramp_crossing_grade',.02852,.002),('road_to_toe_max_native_grade',.0251,.002),('road_to_toe_approach_m',28.5547,.03),('max_gap_below_slab_underside_m',.723,.02),('plinth_thickness_m',.783,.02),('gate_threshold_above_bare_terrain_m',.503,.02)]:
            expect(math.isclose(d[field],value,abs_tol=tolerance),name+' '+field)
    if name.startswith('full_'):
        expect('production main' in d['runtime'],name+' is not a full-main observation')
        if 'aligned' in name:
            expect(d['human_observation_samples']>0 and d['active_human_count_seen']>0,name+' empty human-observation sample')
            expect(not d['active_humans_in_lot'],name+' occupied during the specific smoke sample')
expect(found in (2,8,10),'incomplete set; pass a whole run.py or full_run.py result directory')
print(f'OK: {found} route/terrain diagnostic records; not approval for production placement.')
