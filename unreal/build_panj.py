"""Run in Unreal Editor on a new/clean project. Imports and saves a native map, never renders a substitute."""
from pathlib import Path
import hashlib,json,os,re,sys
import unreal as u
PROJECT=Path(u.Paths.convert_relative_path_to_full(u.Paths.project_dir()))
sys.path.insert(0,str(PROJECT))
from panj_axes import probe_axes,columns,landmark
from panj_sun import FROZEN_LOCAL, snapshot
from yozgand_static import assemble as assemble_yozgand
from avatar_display import prepare as prepare_avatar, place as place_avatar

def xyz(v):return [v.x,v.y,v.z]
def V(p):return u.Vector(*p)
def R(p=0,y=0,r=0):return u.Rotator(roll=r,pitch=p,yaw=y)

def main():
    avatar=prepare_avatar(PROJECT)
    stage=Path(os.environ['OROM_PANJ_STAGE']).resolve()
    yz_stage=stage/'yozgand'
    include_yozgand=os.getenv('OROM_BUILD_PANJ_ONLY')!='1'
    if include_yozgand and not (yz_stage/'yozgand_static.json').is_file():
        raise FileNotFoundError('Stage the static Yozgand assets before building the two-settlement map.')
    ident=os.getenv('OROM_PREVIEW_ID','PanjPreviewV1')
    if not re.fullmatch('PanjPreview[A-Za-z0-9_]{1,40}',ident):raise ValueError('Invalid preview ID')
    base='/Game/OROM/'+ident
    assets=u.get_editor_subsystem(u.EditorAssetSubsystem)
    if assets.list_assets(base,True,True):raise RuntimeError('Existing preview assets will not be overwritten; choose a fresh OROM_PREVIEW_ID.')
    if u.EditorLoadingAndSavingUtils.get_dirty_map_packages() or u.EditorLoadingAndSavingUtils.get_dirty_content_packages():
        raise RuntimeError('Save existing unsaved work before building this isolated map.')
    meta=json.loads((stage/'panj_approach.json').read_text());civic=json.loads((stage/'panj_civic_art.json').read_text())
    folder=stage/'interchange';converted=json.loads((folder/'conversion.json').read_text())
    for row in converted:
        assert hashlib.sha256((folder/row['file']).read_bytes()).hexdigest()==row['sha256'],row['file']
    market=meta['market'];center=market['center_cm'];yaw=market['civic_yaw_deg']
    assert max(abs(a-b) for a,b in zip(landmark(center,(0,0,8.5),yaw),market['entrance_cm']))<0.5
    act=u.get_editor_subsystem(u.EditorActorSubsystem)
    lev=u.get_editor_subsystem(u.LevelEditorSubsystem)
    stat=u.get_editor_subsystem(u.StaticMeshEditorSubsystem)
    ved=u.get_editor_subsystem(u.UnrealEditorSubsystem)
    def import_mesh(path):
        t=u.AssetImportTask()
        for k,v in {'filename':str(path),'destination_path':base+'/Meshes/'+path.stem,
                    'automated':True,'save':True,'replace_existing':False}.items():t.set_editor_property(k,v)
        u.AssetToolsHelpers.get_asset_tools().import_asset_tasks([t])
        meshes=[o for o in t.get_objects() if isinstance(o,u.StaticMesh)]
        if len(meshes)!=1:raise RuntimeError(f'{path.name}: expected one native StaticMesh, got {len(meshes)}')
        return meshes[0]
    probe=import_mesh(folder/'orom_axis_probe.glb').get_bounding_box()
    axes=probe_axes(xyz(probe.min),xyz(probe.max))
    def rotation(theta):
        x,y,z=columns(axes,theta);return u.MathLibrary.make_rot_from_xy(V(x),V(y))
    near=import_mesh(folder/'bazaar_near.glb');far=import_mesh(folder/'bazaar_far.glb')
    if stat.set_lod_from_static_mesh(near,1,far,0,False)!=1 or near.get_num_lods()!=2:raise RuntimeError('LOD import failed')
    if not stat.set_lod_screen_sizes(near,[1.0,.20]):raise RuntimeError('Could not set the near/far LOD transition')
    if not assets.save_loaded_asset(near,False):raise RuntimeError('Could not save market LOD')
    row_by_name={row['file'] for row in converted}
    assert 'road_approach.glb' in row_by_name
    road=import_mesh(folder/'road_approach.glb')
    refs=[(item,import_mesh(folder/item['file'])) for item in civic]
    # Fail closed if someone requested the single BMW but supplied no licensed asset.
    bmw=None
    if os.getenv('OROM_INCLUDE_BMW') == '1':
        candidate=folder/'orr_bmw_m5_cs.glb'
        notice=json.loads(candidate.with_suffix('.json').read_text())
        if (notice.get('model_id')!='8f74fb3420e24213aaeea33dc99450a3'
                or not notice.get('license','').startswith('CC')
                or notice.get('sha256')!=hashlib.sha256(candidate.read_bytes()).hexdigest()):
            raise ValueError('BMW asset identity, license, or checksum did not match')
        bmw=import_mesh(candidate)
    if not lev.new_level(base+'/Maps/Panj',False):raise RuntimeError('Could not create preview map')
    actors=[]
    def spawn(cls,label,location,rotation_=None):
        actor=act.spawn_actor_from_class(cls,V(location),rotation_ if rotation_ is not None else R())
        if not actor:raise RuntimeError('Failed to spawn '+label)
        actor.set_actor_label(label);actors.append(actor);return actor
    def mesh(label,m,loc,ang,*,shadow=True,collides=True):
        # Walkable objects need triangle collision, not an import-generated
        # convex box: the road and market lanes/aisles remain open to the pawn.
        if collides:
            body=m.get_editor_property('body_setup')
            if not body:
                stat.add_simple_collisions(m,u.ScriptingCollisionShapeType.BOX)
                body=m.get_editor_property('body_setup')
            if not body:raise RuntimeError('Missing collision mesh data for '+label)
            body.set_editor_property('collision_trace_flag',u.CollisionTraceFlag.CTF_USE_COMPLEX_AS_SIMPLE)
            if not assets.save_loaded_asset(m,False):raise RuntimeError('Could not save collision for '+label)
        actor=spawn(u.StaticMeshActor,label,loc,rotation(ang))
        c=actor.static_mesh_component
        if not c.set_static_mesh(m):raise RuntimeError('Could not set '+label)
        if collides:
            c.set_collision_profile_name('BlockAll')
        else:
            c.set_collision_enabled(u.CollisionEnabled.NO_COLLISION)
        if not shadow:c.set_cast_shadow(False)
        return actor
    mesh('Panj_Bazaar',near,center,yaw)
    mesh('Panj_Route_Approach',road,(0,0,0),0,shadow=False)
    if bmw is not None:
        # One parked presentation actor at the edge of the market approach, off the central pedestrian axis.
        mesh('Panj_Only_BMW_M5_CS',bmw,landmark(center,(12.0,0.015,17.0),yaw),yaw)
    for row,src in refs:
        loc=landmark(center,row['offset_east_up_south_m'],yaw)
        # Positive Godot yaw rotates -Z toward -X; UE positive yaw rotates forward toward +Y.
        # Keep shadows on buildings, stalls and awnings. Road and flat ground only
        # receive shadows; the decorative enamel was explicitly non-casting in Code33.
        mesh('Panj_'+row['id'],src,loc,yaw-row['yaw_godot_deg'],
             shadow=row['id'] not in {'enamel','surface'}, collides=row['id']!='enamel')
    if include_yozgand:
        actors_yz=assemble_yozgand(yz_stage,import_mesh,mesh)
        if not actors_yz:raise RuntimeError('Empty Yozgand scene')
    # The sun emits along its actor forward vector, opposite the observed solar
    # position. No street-yaw factor, realtime clock, second sun or day/night tick.
    solar=snapshot()
    sun=spawn(u.DirectionalLight,'Panj_Afternoon_Sun',(0,0,3000),
              R(solar.light_pitch_deg,solar.light_yaw_deg))
    comp=sun.get_component_by_class(u.DirectionalLightComponent);comp.set_mobility(u.ComponentMobility.MOVABLE)
    comp.set_editor_property('atmosphere_sun_light',True)
    comp.set_editor_property('atmosphere_sun_light_index',0)
    comp.set_editor_property('cast_shadows',True)
    comp.set_editor_property('cast_dynamic_shadows',True)
    comp.set_editor_property('use_temperature',False)
    comp.set_editor_property('light_source_angle',.53)
    comp.set_editor_property('intensity',65000.)
    comp.set_editor_property('dynamic_shadow_distance_movable_light',10000.)
    comp.set_editor_property('dynamic_shadow_cascades',2)
    u.log(f'OROM_PANJ_SUN_FROZEN local={FROZEN_LOCAL.isoformat()} zone=Asia/Dushanbe '
          f'true_azimuth={solar.true_azimuth_deg:.4f} elevation={solar.elevation_deg:.4f} '
          f'ray_yaw={solar.light_yaw_deg:.4f} ray_pitch={solar.light_pitch_deg:.4f}')
    spawn(u.SkyAtmosphere,'Panj_Atmosphere',(0,0,0))
    # Mobile Forward needs the "Is Sky" mesh, not just an atmosphere actor.
    sky_mat=u.AssetToolsHelpers.get_asset_tools().create_asset('M_PanjSky',base+'/Materials',u.Material,u.MaterialFactoryNew())
    if not sky_mat:raise RuntimeError('Cannot make the native sky material')
    sky_mat.set_editor_property('shading_model',u.MaterialShadingModel.MSM_UNLIT)
    sky_mat.set_editor_property('two_sided',True);sky_mat.set_editor_property('is_sky',True)
    lum=u.MaterialEditingLibrary.create_material_expression(sky_mat,u.MaterialExpressionSkyAtmosphereViewLuminance,-200,0)
    if not u.MaterialEditingLibrary.connect_material_property(lum,'',u.MaterialProperty.MP_EMISSIVE_COLOR):
        raise RuntimeError('Could not connect the mobile sky shading graph')
    u.MaterialEditingLibrary.recompile_material(sky_mat)
    if not assets.save_loaded_asset(sky_mat,False):raise RuntimeError('Could not save sky material')
    dome=spawn(u.StaticMeshActor,'Panj_MobileSkyDome',(0,0,0))
    dome.static_mesh_component.set_static_mesh(u.load_asset('/Engine/BasicShapes/Sphere.Sphere'))
    dome.static_mesh_component.set_material(0,sky_mat)
    dome.static_mesh_component.set_cast_shadow(False)
    dome.static_mesh_component.set_collision_enabled(u.CollisionEnabled.NO_COLLISION)
    sky_scale=26000 if include_yozgand else 4800
    dome.set_actor_scale3d(V((sky_scale,sky_scale,sky_scale)))
    sky=spawn(u.SkyLight,'Panj_Skylight',(0,0,1500))
    sk=sky.get_component_by_class(u.SkyLightComponent);sk.set_mobility(u.ComponentMobility.MOVABLE)
    # One capture for the stationary time of day, not an expensive perpetual recapture.
    sk.set_editor_property('real_time_capture',False);sk.set_editor_property('intensity',1.0);sk.recapture_sky()
    def camera(label,p,q,field):
        loc=landmark(center,p,yaw);target=landmark(center,q,yaw)
        rot=u.MathLibrary.find_look_at_rotation(V(loc),V(target));camera=spawn(u.CameraActor,label,loc,rot)
        camera.camera_component.set_field_of_view(field)
        return camera
    overview=camera('Panj_Market_Street',(8.4,2.15,21.8),(0,2.22,.9),65.0)
    camera('Panj_Market_Stalls',(2.55,1.63,8.34),(7.2,1.18,5.5),61.)
    if include_yozgand:
        manifest=json.loads((yz_stage/'yozgand_static.json').read_text())
        village=next(row['location_ue_cm'] for row in manifest['rows'] if row['id']=='local_streets_fields')
        eye=[village[0]+2800.,village[1]+214.,village[2]+225.69]
        aim=[village[0]-693.,village[1]+285.,village[2]+410.69]
        cam=spawn(u.CameraActor,'Yozgand_Mosque_View',eye,u.MathLibrary.find_look_at_rotation(V(eye),V(aim)))
        cam.camera_component.set_field_of_view(66.)
    if avatar is not None:
        place_avatar(avatar,import_mesh,mesh,landmark(center,(7.0,-.22,17.0),yaw),yaw,axes)
    spawn(u.PlayerStart,'Panj_Visitor_Start',landmark(center,(.2,1.2,10.9),yaw),R(0,yaw))
    ved.set_level_viewport_camera_info(overview.get_actor_location(),overview.get_actor_rotation())
    lev.editor_set_game_view(True)
    if not lev.save_current_level():raise RuntimeError('Native map save failed')
    u.log(f'OROM_PANJ_NATIVE_MAP_SAVED path={base}/Maps/Panj actors={len(actors)} actual_market_lods={near.get_num_lods()} axes={axes}')

if __name__=='__main__':main()
