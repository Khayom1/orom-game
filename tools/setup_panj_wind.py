"""Opt-in editor-only setup for imported UV-leaf-masked Panj grass, never roads or trees."""
from pathlib import Path
import os
import re
import sys
import unreal as u

# Run from Output Log: py "/.../tools/setup_panj_wind.py"
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from verify_panj_wind_glb import verify

PAL={
 "Dry khaki grass":((.211,.193,.075),.91),
 "Old wheat stalks":((.28,.219,.092),.88),
 "Deep roadside blue-green":((.066,.099,.033),.88),
 "Fresh olive grass":((.126,.166,.047),.82),
 "Young leaves":((.184,.217,.066),.85),
 "Bronze ground herb":((.129,.117,.033),.91),
}
PARAM_NAMES=("WalkerPos","WalkerDir","CarPos","CarDir")
SCALAR_NAMES=("WalkerPower","CarPower")
EDITOR=u.MaterialEditingLibrary

def prop(obj,name,value):
    obj.set_editor_property(name,value)
def key(name):
    return re.sub(r"[^a-z0-9]","",str(name).lower())
def material_name(info):
    candidates=[info.get_editor_property("material_slot_name"),info.get_editor_property("imported_material_slot_name")]
    v=info.get_editor_property("material_interface")
    if v:candidates.append(v.get_name())
    for pretty in PAL:
        base=key(pretty)
        if any(re.fullmatch("(mi|m|material)?"+base+r"\d*",key(n)) for n in candidates):
            return pretty
    raise RuntimeError(f"Grass batch contains unknown material slot: {candidates}")

def expression(material,cls,x,y,**props):
    n=EDITOR.create_material_expression(material,cls,x,y)
    if n is None:raise RuntimeError(f"Could not create {cls} expression")
    for k,v in props.items():prop(n,k,v)
    return n
def connect(src,dst,label):
    if not EDITOR.connect_material_expressions(src,"",dst,label):
        raise RuntimeError(f"Could not connect grass node input {label}")
def property_link(node,field):
    if not EDITOR.connect_material_property(node,"",field):
        raise RuntimeError(f"Could not connect grass material {field}")

def make_mpc(at,base):
    path=base+"/MPC_PanjGrassWind"
    if u.EditorAssetLibrary.does_asset_exist(path):raise RuntimeError("Use a fresh reducer namespace or approved new map build")
    out=at.create_asset("MPC_PanjGrassWind",base,u.MaterialParameterCollection,u.MaterialParameterCollectionFactoryNew())
    if out is None:raise RuntimeError("Wind parameter collection creation failed")
    rows=[]
    for n in PARAM_NAMES:
        row=u.CollectionVectorParameter()
        prop(row,"parameter_name",u.Name(n))
        prop(row,"default_value",u.LinearColor(0,0,0,0))
        rows.append(row)
    prop(out,"vector_parameters",rows)
    rows=[]
    for n in SCALAR_NAMES:
        row=u.CollectionScalarParameter()
        prop(row,"parameter_name",u.Name(n))
        prop(row,"default_value",0.0)
        rows.append(row)
    prop(out,"scalar_parameters",rows)
    if (set(map(str,out.get_vector_parameter_names()))!=set(PARAM_NAMES) or
        set(map(str,out.get_scalar_parameter_names()))!=set(SCALAR_NAMES)):
        raise RuntimeError("Generated collection did not expose all grass emitter slots")
    return out

def make_material(at,base,name,collection,palette):
    rgb,rough=palette
    path="M_Wind_"+key(name)
    mat=at.create_asset(path,base,u.Material,u.MaterialFactoryNew())
    if mat is None:raise RuntimeError(path)
    prop(mat,"two_sided",True)
    prop(mat,"max_world_position_offset_displacement",13.)
    color=expression(mat,u.MaterialExpressionConstant3Vector,-450,-480,constant=u.LinearColor(*rgb,1.))
    roughness=expression(mat,u.MaterialExpressionConstant,-450,-340,r=rough)
    property_link(color,u.MaterialProperty.MP_BASE_COLOR)
    property_link(roughness,u.MaterialProperty.MP_ROUGHNESS)
    position=expression(mat,u.MaterialExpressionWorldPosition,-900,0,
        world_position_shader_offset=u.WorldPositionIncludedOffsets.WPT_EXCLUDE_ALL_SHADER_OFFSETS)
    camera=expression(mat,u.MaterialExpressionCameraPositionWS,-900,100)
    distance=expression(mat,u.MaterialExpressionDistance,-650,100)
    connect(position,distance,"A");connect(camera,distance,"B")
    tex=expression(mat,u.MaterialExpressionTextureCoordinate,-900,280,coordinate_index=1)
    mask=expression(mat,u.MaterialExpressionComponentMask,-650,280,r=True,g=False,b=False,a=False)
    connect(tex,mask,"Input")
    clock=expression(mat,u.MaterialExpressionTime,-650,420,ignore_pause=False)
    projected={
       "WorldCm":position,"ViewDistance":distance,"RootTip":mask,"TimeSec":clock,
       **{label:expression(mat,u.MaterialExpressionCollectionParameter,-675,530+130*i,
                         collection=collection,parameter_name=u.Name(label))
          for i,label in enumerate(PARAM_NAMES+SCALAR_NAMES)}
    }
    node=expression(mat,u.MaterialExpressionCustom,-275,260,description="Bounded Rudaki grass; rooted UV1 U")
    names=[]
    for label in projected:
        item=u.CustomInput()
        prop(item,"input_name",u.Name(label))
        names.append(item)
    prop(node,"inputs",names)
    prop(node,"output_type",u.CustomMaterialOutputType.CMOT_FLOAT3)
    shared=(HERE/"panj_wind_field.inl").read_text(encoding="utf-8")
    shared=re.sub(r"PANJ_OUT_FLOAT\(([a-z]+)\)",r"out float \1",shared)
    prop(node,"code",shared+"""
    PanjWindField field;
    // Panj's local ENU scene is a few km wide; Epic's documented LWC demotion is
    // safe here. No geocentric coordinates are fed into this expression.
    float3 p=LWCHackToFloat(WorldCm);
    float3 wpo;
    field.bend(p.x,p.y,p.z,TimeSec,RootTip,ViewDistance,
        WalkerPos.x,WalkerPos.y,WalkerPos.z,WalkerPower,WalkerDir.x,WalkerDir.y,
        CarPos.x,CarPos.y,CarPos.z,CarPower,CarDir.x,CarDir.y,wpo.x,wpo.y,wpo.z);
    return wpo;
    """)
    for label,src in projected.items():connect(src,node,label)
    property_link(node,u.MaterialProperty.MP_WORLD_POSITION_OFFSET)
    EDITOR.recompile_material(mat)
    return mat

def setup(base="/Game/PanjIndependent", glb=None):
    """Call after per-node vegetation import, before final map save. Idempotent refusal."""
    path=Path(glb or os.environ["PANJ_WIND_GLB"]).resolve(strict=True)
    source=verify(path)
    actor_api=u.get_editor_subsystem(u.EditorActorSubsystem)
    level=u.get_editor_subsystem(u.LevelEditorSubsystem)
    for actor in actor_api.get_all_level_actors():
        if actor.get_class().get_name()=="PanjWindDirector":
            raise RuntimeError("One Panj wind director already exists; no changes made")
    cls=u.load_class(None,"/Script/PanjIndependent.PanjWindDirector")
    if not cls:raise RuntimeError("Native PanjWindDirector missing. Build the Unreal project first.")
    assets=u.get_editor_subsystem(u.EditorAssetSubsystem)
    meshes_api=u.get_editor_subsystem(u.StaticMeshEditorSubsystem)
    dst=base+"/Wind"
    if assets.list_assets(dst,True,True):
        raise RuntimeError("Refusing to write over an existing wind setup")
    found={}
    for actor in actor_api.get_all_level_actors():
        if not isinstance(actor,u.StaticMeshActor):continue
        comp=actor.static_mesh_component
        mesh=comp.get_editor_property("static_mesh")
        if not mesh or not mesh.get_path_name().startswith(base+"/Meshes/Panj_Vegetation/"):continue
        if not ("panjveggrass" in key(actor.get_actor_label()) or "panjveggrass" in key(mesh.get_name())):continue
        materials=[material_name(slot) for slot in mesh.get_editor_property("static_materials")]
        if not materials or comp.get_num_materials()!=len(materials):raise RuntimeError(f"Unexpected material slots: {mesh.get_name()}")
        found.setdefault(mesh.get_path_name(),(mesh,materials,[]))[2].append(comp)
    if len(found)!=source["grass_meshes"]:
        # Import per authored node, not one combined static mesh. This diagnostic
        # protects against accidentally bending road, gravel, or bark.
        raise RuntimeError(f"Expected {source['grass_meshes']} separate grass meshes, found {len(found)}")
    for mesh,slots,components in found.values():
        # Protect UV1 from build-time lightmap unwrap; the source GLB itself is unchanged.
        settings=meshes_api.get_lod_build_settings(mesh,0)
        if settings.get_editor_property("generate_lightmap_u_vs"):
            prop(settings,"generate_lightmap_u_vs",False)
            meshes_api.set_lod_build_settings(mesh,0,settings)
        if meshes_api.get_num_uv_channels(mesh,0)<2:
            raise RuntimeError(f"Wind UV1 missing in imported mesh: {mesh.get_name()}")
        if not assets.save_loaded_asset(mesh,False):raise RuntimeError(mesh.get_name())
    asset_tools=u.AssetToolsHelpers.get_asset_tools()
    collection=make_mpc(asset_tools,dst)
    materials={k:make_material(asset_tools,dst,k,collection,PAL[k])
        for k in sorted({s for _,slots,_ in found.values() for s in slots})}
    for made in [collection,*materials.values()]:
        if not assets.save_loaded_asset(made,False):raise RuntimeError(f"Wind asset did not save: {made.get_name()}")
    director=actor_api.spawn_actor_from_class(cls,u.Vector(0,0,0))
    if director is None:raise RuntimeError("Panj wind director spawn failed")
    director.set_actor_label("Panj grass wind and vehicle wake")
    prop(director,"wind_parameters",collection)
    for mesh,slots,components in found.values():
        for comp in components:
            for i,k in enumerate(slots):comp.set_material(i,materials[k])
            # Padding only for grass WPO. Never changes cull distance, mip scale,
            # render resolution, navigation, mesh shape, or other materials.
            prop(comp,"bounds_scale",max(1.08,comp.get_editor_property("bounds_scale")))
    if not level.save_current_level():raise RuntimeError("Panj level did not save")
    u.log(f"PANJ_GRASS_WIND_SAVED actor={director.get_actor_label()} grass_meshes={len(found)} material_slots={len(materials)}")
    return director

if __name__=="__main__":
    setup(os.getenv("PANJ_WIND_ASSET_ROOT","/Game/PanjIndependent"))
