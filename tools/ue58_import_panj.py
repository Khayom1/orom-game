"""Import the independent Blender geography into an isolated UE 5.8 editor project."""
from pathlib import Path
import hashlib,json,os
import unreal as u

def main():
    export=Path(os.environ['PANJ_INDEPENDENT_EXPORT']).resolve(strict=True)
    manifest=json.loads((export/'panj_scene.json').read_text(encoding='utf-8'))
    required={'Panj_Terrain.glb','Panj_Roads.glb','Panj_Buildings.glb','Panj_Exteriors.glb','Panj_Markings.glb','Panj_Curbs.glb'}
    allowed=required|{'Panj_Civic.glb','Panj_Rudaki_PublicRealm.glb','Panj_Rudaki_Courtyards.glb','Panj_Vegetation.glb'}
    paths=[]
    for row in manifest['outputs']:
        if row['file'] not in allowed:
            raise RuntimeError('Unexpected asset group')
        f=export/row['file']
        if hashlib.sha256(f.read_bytes()).hexdigest()!=row['sha256']:
            raise RuntimeError(f'Staged data do not match manifest: {f.name}')
        paths.append(f)
    if not required<={f.name for f in paths} or len(set(paths))!=len(paths):raise RuntimeError('Missing or duplicated Panj layers')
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
    n=0;rudaki_bounds=None
    collider_layers={'Panj_Terrain','Panj_Roads','Panj_Buildings','Panj_Civic','Panj_Curbs'}
    stat=u.get_editor_subsystem(u.StaticMeshEditorSubsystem)
    for f in paths:
        t=u.AssetImportTask()
        for k,v in {'filename':str(f),'destination_path':base+'/Meshes/'+f.stem,'automated':True,'save':True,'replace_existing':False}.items():
            t.set_editor_property(k,v)
        u.AssetToolsHelpers.get_asset_tools().import_asset_tasks([t])
        meshes=[v for v in t.get_objects() if isinstance(v,u.StaticMesh)]
        if not meshes:raise RuntimeError(f'No static meshes imported for {f.name}')
        for mesh in meshes:
            name=mesh.get_name().lower()
            solid=(f.stem in collider_layers or
                   (f.stem=='Panj_Rudaki_PublicRealm' and any(tag in name for tag in ('_poles','_tree_bark','_dry_drainage'))) or
                   (f.stem=='Panj_Rudaki_Courtyards' and any(tag in name for tag in ('mortaredyardscreen','steppedstonework','craftedopengate'))))
            # Grass, gravel and foliage stay visual. Collision for additional
            # shade-tree trunks should use separately verified trunk shapes.

            if solid:
                body=mesh.get_editor_property('body_setup')
                if not body:
                    stat.add_simple_collisions(mesh,u.ScriptingCollisionShapeType.BOX)
                    body=mesh.get_editor_property('body_setup')
                if not body:raise RuntimeError('A drivable or blocking object has no body setup')
                body.set_editor_property('collision_trace_flag',u.CollisionTraceFlag.CTF_USE_COMPLEX_AS_SIMPLE)
                if not assets.save_loaded_asset(mesh,False):raise RuntimeError('Could not save collision mesh')
            actor=act.spawn_actor_from_class(u.StaticMeshActor,vec(0,0,0))
            if not actor or not actor.static_mesh_component.set_static_mesh(mesh):
                raise RuntimeError('Native placement failed')
            if solid:actor.static_mesh_component.set_collision_profile_name('BlockAll')
            else:actor.static_mesh_component.set_collision_enabled(u.CollisionEnabled.NO_COLLISION)
            if f.stem=='Panj_Markings':actor.static_mesh_component.set_editor_property('cast_shadow',False)
            actor.set_actor_label(mesh.get_name());n+=1
            if f.stem=='Panj_Rudaki_PublicRealm' and '_poles' in mesh.get_name().lower():
                rudaki_bounds=actor.get_actor_bounds(False)
    sun=act.spawn_actor_from_class(u.DirectionalLight,vec(0,0,0),u.Rotator(roll=0,pitch=-47,yaw=34))
    if not sun:raise RuntimeError('Could not create fixed daylight')
    sun.set_actor_label('Fixed afternoon key — visual preset pending calibrated import')
    sun.get_component_by_class(u.DirectionalLightComponent).set_editor_property('intensity',65000.)
    act.spawn_actor_from_class(u.SkyAtmosphere,vec(0,0,0))
    act.spawn_actor_from_class(u.SkyLight,vec(0,0,0))
    # Static environment captures, not ray-traced reflections; native pixel scale is unchanged.
    probes=[(0,0,240,12500.),(15000,-10000,240,12500.),(-16000,6000,240,12500.)]
    if rudaki_bounds is not None:
        center,extent=rudaki_bounds
        if extent.x+extent.y>1000. and extent.z>50.:
            # Mesh bounds are already in Unreal centimetres; no assumed Blender axis transform.
            probes.append((center.x,center.y,center.z-extent.z+230.,8200.))
        else:
            u.log_warning("Rudaki pole asset has unexpected world units; local reflection probe not placed")
    if 'Panj_Rudaki_PublicRealm.glb' in {f.name for f in paths} and rudaki_bounds is None:
        u.log_warning("Rudaki pole mesh not identified; inspect imported object names before baking reflections")
    for i, (x,y,z,radius) in enumerate(probes):
        capture=act.spawn_actor_from_class(u.SphereReflectionCapture,vec(x,y,z))
        if not capture:raise RuntimeError('Could not place the street reflection capture')
        capture.set_actor_label(f'Panj street reflection probe {i+1}')
        comp=capture.get_component_by_class(u.SphereReflectionCaptureComponent)
        if comp:comp.set_editor_property('influence_radius',radius)
    if not lev.save_current_level():raise RuntimeError('Native Panj level was not saved')
    u.log(f'PANJ_INDEPENDENT_MAP_SAVED meshes={n}')

if __name__=='__main__':main()
