"""Import the independent Blender geography into an isolated UE 5.8 editor project."""
from pathlib import Path
import hashlib,json,os
import unreal as u

def main():
    export=Path(os.environ['PANJ_INDEPENDENT_EXPORT']).resolve(strict=True)
    manifest=json.loads((export/'panj_scene.json').read_text(encoding='utf-8'))
    paths=[]
    for row in manifest['outputs']:
        if row['file'] not in ('Panj_Terrain.glb','Panj_Roads.glb','Panj_Buildings.glb'):
            raise RuntimeError('Unexpected asset group')
        f=export/row['file']
        if hashlib.sha256(f.read_bytes()).hexdigest()!=row['sha256']:
            raise RuntimeError(f'Staged data do not match manifest: {f.name}')
        paths.append(f)
    if len(set(paths))!=3:raise RuntimeError('All three independent Panj layers are required')
    base='/Game/PanjIndependent'
    assets=u.get_editor_subsystem(u.EditorAssetSubsystem)
    if assets.list_assets(base,True,True):
        raise RuntimeError('Refusing to replace an existing Panj map; use a clean project')
    if u.EditorLoadingAndSavingUtils.get_dirty_map_packages() or u.EditorLoadingAndSavingUtils.get_dirty_content_packages():
        raise RuntimeError('Save unrelated work before starting')
    lev=u.get_editor_subsystem(u.LevelEditorSubsystem)
    act=u.get_editor_subsystem(u.EditorActorSubsystem)
    if not lev.new_level(base+'/Maps/Panj',False):raise RuntimeError('Native map cannot be created')
    def vec(*p):return u.Vector(*p)
    n=0
    for f in paths:
        t=u.AssetImportTask()
        for k,v in {'filename':str(f),'destination_path':base+'/Meshes/'+f.stem,'automated':True,'save':True,'replace_existing':False}.items():
            t.set_editor_property(k,v)
        u.AssetToolsHelpers.get_asset_tools().import_asset_tasks([t])
        meshes=[v for v in t.get_objects() if isinstance(v,u.StaticMesh)]
        if not meshes:raise RuntimeError(f'No static meshes imported for {f.name}')
        for mesh in meshes:
            actor=act.spawn_actor_from_class(u.StaticMeshActor,vec(0,0,0))
            if not actor or not actor.static_mesh_component.set_static_mesh(mesh):
                raise RuntimeError('Native placement failed')
            actor.set_actor_label(mesh.get_name());n+=1
    sun=act.spawn_actor_from_class(u.DirectionalLight,vec(0,0,0),u.Rotator(roll=0,pitch=-47,yaw=34))
    if not sun:raise RuntimeError('Could not create fixed daylight')
    sun.set_actor_label('Fixed afternoon key — visual preset pending calibrated import')
    sun.get_component_by_class(u.DirectionalLightComponent).set_editor_property('intensity',65000.)
    act.spawn_actor_from_class(u.SkyAtmosphere,vec(0,0,0))
    act.spawn_actor_from_class(u.SkyLight,vec(0,0,0))
    if not lev.save_current_level():raise RuntimeError('Native Panj level was not saved')
    u.log(f'PANJ_INDEPENDENT_MAP_SAVED meshes={n}')

if __name__=='__main__':main()
