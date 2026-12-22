"""Portable static Yozgand lane for the Panj preview. No second map, fake transit, NPC or vehicle."""
import hashlib,json,math,sys
from pathlib import Path
from panj_axes import landmark

LANDMARKS={'mosque','school','clinic','shop'}
def stage_assets(raw,dest):
    from prepare_editor_assets import portable,read_glb
    raw,dest=Path(raw),Path(dest)
    data=json.loads((raw/'yozgand.json').read_text())
    roads=data['mapped_road_ids']; rows=data['rows']; origin=data['panj_origin_godot_m']
    if len(roads)!=15 or len(set(roads))!=len(roads) or len(origin)!=3 or not all(map(math.isfinite,origin)):
        raise ValueError('Unexpected native map or Panj route frame')
    ids={s['id'] for s in rows}
    if len(ids)!=len(rows) or {k for k in ids if not k.startswith('soil_')}!=LANDMARKS|{'local_streets_fields'}:
        raise ValueError('Static allowlist mismatch')
    if data['street_stats']['roads']!=len(roads)+data['civic_paths'] or data['street_stats']['fields']!=3:
        raise ValueError('Code33 local street or field missing')
    dest.mkdir(parents=True,exist_ok=True)
    for row in rows:
        if row['file']!='yz_'+row['id']+'.glb' or '/' in row['file']:raise ValueError(row)
        status=portable(raw/row['file'],dest/row['file'])
        doc,_=read_glb(dest/row['file'])
        if any(k in doc for k in ['skins','animations','cameras']):raise ValueError(row['id']+' not static')
        if any(im['mimeType'] not in ('image/jpeg','image/png') for im in doc.get('images',[])):raise ValueError(row['id'])
        count=0
        for face in doc['meshes'][0]['primitives']:
            positions=doc['accessors'][face['attributes']['POSITION']]
            if not all(map(math.isfinite,positions['min']+positions['max'])):raise ValueError(row)
            count+=doc['accessors'][face['indices']]['count']//3 if 'indices' in face else positions['count']//3
        if count!=row['triangle_count'] or count<=0:raise ValueError(('triangle mismatch',row,count))
        rel=[p-o for p,o in zip(row['position_godot_m'],origin)]
        row['location_ue_cm']=landmark([0,0,0],rel,0)
        row.update(status)
    (dest/'yozgand_static.json').write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n')
    return data

def assemble(stage,import_mesh,place_mesh):
    """Call after Panj calibration and new_level, before saving. place_mesh(label,mesh,xyz_cm,yaw_deg).
    Terrain and local road actors keep their per-tile bounds. No linking road between the cities
    is implied. Panj preview's origin must be the native route endpoint.
    """
    import unreal as u
    stage=Path(stage)
    data=json.loads((stage/'yozgand_static.json').read_text())
    if data.get('schema')!=1:raise ValueError('Unsupported Yozgand manifest')
    pending=[]
    # Validate all SHA digests before changing anything in the editor.
    for r in data['rows']:
        path=stage/r['file']
        if path.parent.resolve()!=stage.resolve() or hashlib.sha256(path.read_bytes()).hexdigest()!=r['sha256']:
            raise RuntimeError('Unverified Yozgand asset: '+r['id'])
        pending.append((r,path))
    spawned=[]
    for r,path in pending:
        sm=import_mesh(path)
        actor=place_mesh('Yozgand_'+r['id'],sm,r['location_ue_cm'],-r['yaw_godot_deg'])
        if r['ground']:
            bs=sm.get_editor_property('body_setup')
            if bs is None:raise RuntimeError('Missing terrain BodySetup')
            # Immutable tiles only, never for the player's vehicle.
            bs.set_editor_property('collision_trace_flag',u.CollisionTraceFlag.CTF_USE_COMPLEX_AS_SIMPLE)
            if not u.get_editor_subsystem(u.EditorAssetSubsystem).save_loaded_asset(sm,False):
                raise RuntimeError('Could not save collision on '+r['id'])
            actor.static_mesh_component.set_cast_shadow(False)
        elif r['id']=='local_streets_fields':
            actor.static_mesh_component.set_cast_shadow(False)
            actor.static_mesh_component.set_collision_enabled(u.CollisionEnabled.NO_COLLISION)
        spawned.append(actor)
    return spawned

if __name__=='__main__':
    if len(sys.argv)!=3:raise SystemExit('python yozgand_static.py GODOT_EXPORT_DIR UE_STAGE_DIR')
    d=stage_assets(*sys.argv[1:]);print('verified meshes',len(d['rows']),'triangles',sum(r['triangle_count'] for r in d['rows']))
