"""Combine verified authored Blender detail layers without replacing mapped meshes."""
import argparse,hashlib,json,shutil,sys
from pathlib import Path
import bpy

def digest(f):return hashlib.sha256(f.read_bytes()).hexdigest()
def copy(src,dst):
    if src.resolve()!=dst.resolve():shutil.copy2(src,dst)

def main(a):
    out=a.output.resolve();out.mkdir(parents=True,exist_ok=True)
    base=a.base.resolve()
    painted=a.material.resolve()
    if Path(bpy.data.filepath).resolve()!=painted/'Panj-Independent.blend':
        raise RuntimeError('Start Blender from the material-pass scene')
    manifest=json.loads((base/'panj_scene.json').read_text())
    shaders=json.loads((painted/'panj_material_layers.json').read_text())
    asset={r['file']:(base/r['file'],r['sha256']) for r in manifest['outputs']}
    for row in shaders['outputs']:asset[row['file']]=(painted/row['file'],row['sha256'])
    # Old map reference empties are not creative inputs for this release.
    for o in list(bpy.context.scene.objects):
        if o.type=='EMPTY' and o.get('osm_url'):
            bpy.data.objects.remove(o,do_unlink=True)
    base_objs=set(bpy.data.objects.keys())
    lanes={}
    scene=bpy.context.scene
    for kind,collection,blend,glb,qa in a.layer:
        blend,glb,qa=map(Path,(blend,glb,qa))
        if kind not in {'Panj_Vegetation','Panj_Rudaki_Courtyards'} or kind in lanes:
            raise RuntimeError('Unexpected or duplicate layer')
        if collection in bpy.data.collections:raise RuntimeError('Additive collection already exists')
        with bpy.data.libraries.load(str(blend.resolve()),link=False) as (src,dst):
            if collection not in src.collections:raise RuntimeError('Additive collection missing')
            dst.collections=[collection]
        coll=dst.collections[0]
        scene.collection.children.link(coll)
        if not list(coll.all_objects) or any(o.name in base_objs for o in coll.all_objects):
            raise RuntimeError('No additive meshes or duplicate originals found')
        reports=json.loads(qa.read_text())
        report_hash=next((reports[k] for k in ('sha256','glb_sha256','layer_sha256','overlay_sha256','output_sha256') if k in reports),None)
        check=digest(glb)
        if report_hash and report_hash!=check:
            raise RuntimeError('Incoming GLB does not match lane QA')
        asset[kind+'.glb']=(glb,check)
        lanes[kind]={'collection':collection,'objects':len(list(coll.all_objects)),'mesh_report':reports}
    rows=[]
    for name,(source,want) in asset.items():
        if digest(source)!=want:raise RuntimeError(f'GLB does not match input manifest: {name}')
        copy(source,out/name)
        rows.append({'file':name,'sha256':want})
    # Paths are local inputs for the build tool, not included in publication metadata.
    manifest['outputs']=rows
    manifest['map_reference_in_art']='Mapped street axes and building footprints only; no mapped POI markers in saved art.'
    manifest['original_material_pass']={'glass_roughness':shaders['glass_roughness'],'plaster_maps_px':512}
    manifest['original_street_detail']={k:{key:v for key,v in info.items() if key!='mesh_report'} for k,info in lanes.items()}
    (out/'panj_scene.json').write_text(json.dumps(manifest,indent=2)+'\n')
    (out/'panj_detail_report.json').write_text(json.dumps(lanes,indent=2)+'\n')
    bpy.ops.wm.save_as_mainfile(filepath=str(out/'Panj-Independent.blend'),compress=True)
    print('DETAIL_LAYER_ASSEMBLY',len(rows),len(lanes),[(k,x['objects']) for k,x in lanes.items()])

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('base',type=Path);p.add_argument('material',type=Path);p.add_argument('output',type=Path)
    p.add_argument('--layer',action='append',default=[],nargs=5,metavar=('NAME','COLLECTION','BLEND','GLB','QA'))
    main(p.parse_args(sys.argv[sys.argv.index('--')+1:]))
