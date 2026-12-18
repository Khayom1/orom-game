from pathlib import Path
import json
def network(model):
    nodes={
      'street1_head':[160.6,-3.14],'street1_outlet':[-77.4,-3.14],
      'street2_head':[160.6,74.90],'street2_outlet':[-75.9,74.90],
      'rill_head':[-76.6,107.0],'river_join':[-101.7,-49.],
      'river_head':[-104.8,113.0],'river_continuation':[-104.2,-76.0],
    }
    def edge(i,u,v,kind,w,mid=(),relation=None):
        return {'id':i,'from':u,'to':v,'kind':kind,'width_m':w,'points_xz':[nodes[u],*map(list,mid),nodes[v]],'road_id':relation}
    edges=[
      edge('ditch_street_1','street1_head','street1_outlet','residential_rill',.26,relation='entry_lane'),
      edge('ditch_street_2','street2_head','street2_outlet','residential_rill',.26,relation='house_lane'),
      edge('ravine_upper','rill_head','street2_outlet','tributary',1.30),
      edge('ravine_middle','street2_outlet','street1_outlet','tributary',1.30,[(-75.3,61),(-76.6,31),(-75.8,12)]),
      edge('ravine_tail','street1_outlet','river_join','tributary',1.30,[(-78.7,-23),(-82,-37),(-90,-49)]),
      edge('big_river_above','river_head','river_join','river_symbol',5.6,[(-105,84),(-103.2,55),(-104.2,24),(-104.9,-11),(-103.4,-32)]),
      edge('big_river_below','river_join','river_continuation','river_symbol',5.6,[(-102.5,-63)])
    ]
    # Caps leave all agreed tracks and gate lines fixed. Formal culvert sizes
    # here are the along-ditch lengths of a removable cover, not pipe design.
    caps=[{'channel':'ditch_street_1','x0':-9.5,'x1':1.56,'z':-3.14,'purpose':'existing westwalk, eastwalk and gate_cross; west road junction reserve','kind':'path_culvert'},
          {'channel':'ditch_street_1','x0':-35.58,'x1':-32.42,'z':-3.14,'purpose':'market_cross','kind':'path_culvert'},
          {'channel':'ditch_street_2','x0':-9.59,'x1':1.59,'z':74.9,'purpose':'existing westwalk, west_link carriageway, lane_cross and eastwalk','kind':'path_culvert'},
          {'channel':'ditch_street_1','x0':-47.33,'x1':-44.67,'z':-3.14,'purpose':'clinic access lip','kind':'path_culvert'},
          {'channel':'ditch_street_1','x0':-23.33,'x1':-20.67,'z':-3.14,'purpose':'shop access lip','kind':'path_culvert'}]
    for h in model['houses']:
        x,z=h['gate_local_xz_m']
        road=h['road_center_z_m']
        if z<road and road in (0,78):
            st='ditch_street_1' if road==0 else 'ditch_street_2'
            caps.append({'channel':st,'x0':round(x-1.35,3),'x1':round(x+1.35,3),'z':-3.14 if road==0 else 74.9,'purpose':f"gate_{h['address']} frontage; dry connection retained",'kind':'house_frontage_cap','address':h['address']})
    return {
      'stage':'directed village-local planning model only','schematic_river_not_world_geometry':True,
      'world_anchor_xyz':None,'world_stream_mouth_xyz':None,'flow_gradient_verified':False,
      'hydraulic_service_sized':False,'terrain_elevations_bound':False,
      'flow':'intended, no observed discharge or elevation claim',
      'nodes_xz':nodes,'edges':edges,'covers':caps,
      'crossing_reserve':{'location_xz':[-76.7,0.0],'reason':'Only if future western external route crosses the tributary; not existing approach geometry and not validated to terrain.'},
      'excluded_connections':{'potable_water':'separate source, storage and protection; no edge in this network',
                              'sewage':'not routed or connected in this proposal',
                              'livestock_waste':'no drainage edge; collection/handling stays separate',
                              'waste_site':'no edge or discharge to these channels',
                              'existing_field_supply_return':'retained as original independent system; not connected to sanitary/drinking networks'},
      'notes_tg':['Ҷӯйборҳои ду кӯча ба як ҷӯйчаи канори деҳа мерезанд; он ба дарёи калон меравад.',
                  'Оби нӯшокӣ ва корез ҷудоанд. Аз оғил ва партовгоҳ ба ҷӯйбор роҳ нест.',
                  'Хатҳои об ғафстар кашида шудаанд, то дар нақша хонда шаванд. Нишебӣ, баландӣ ва пайвасти дарё дар ҷаҳони бозӣ ҳанӯз санҷида нашудаанд.']}
