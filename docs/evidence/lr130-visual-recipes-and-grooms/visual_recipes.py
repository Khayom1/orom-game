"""Original detached visual design data for the exact fictional OROM roster."""
from collections import Counter
from hashlib import sha1,sha256
import json
from pathlib import Path
import re
import sys

OWNER='fa0ea686c45de4ea5f77693e38ef92ba97e20064'
OWNER_BLOB='97e6c2f0a8f24f5f9a1748d6f5a66208888fc33f'
ROSTER='a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e'
ROSTER_BLOB='7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0'
ROSTER_SHA='5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298'
COVERAGE='59dd2db402067d579f2df8d41450ab0eea9a5b5f'
COVERAGE_SHA='dbcbd2ac87f065ce5385271fa762832ab812445a966e077652facad37975c47c'
ROSTER_PATH='orom-lr106-civic-peer/work/roster.v1.json'
COVERAGE_PATH='orom-lr125-126-family-coverage-readiness/coverage.json'
STAGES={'child':45,'adolescent':30,'adult':71,'elder':13}
STYLE_DOMAIN='lr130:visual_recipe:v1:'
ID_RE=re.compile(r'[a-z][a-z0-9_]{0,47}\Z',re.ASCII)

# Authored material swatches, all sRGB. No race, health, wealth or social class is represented.
SWATCHES={
 'outer':{
  'slate_teal':'#466B70','river_blue':'#4A6C93','lichen':'#73816A','soft_clay':'#A65D50',
  'berry':'#805069','warm_ochre':'#BF9250','oat':'#D4C3A1','lavender_gray':'#89809E',
  'dark_indigo':'#425477','dust_rose':'#AB737B','copper_olive':'#8C824F','pond_green':'#598275',
 },
 'lower':{'ink':'#313B50','warm_charcoal':'#414249','pea_gray':'#666D59','bitter_cocoa':'#5B473D',
          'wash_blue':'#616D83','stone':'#8A806E'},
 'hair':{'near_black':'#25232A','deep_brown':'#363030','walnut':'#514139','cool_brown':'#474043',
         'medium_brown':'#655046','ash_brown':'#665C58','salted_brown':'#756962',
         'warm_gray':'#9C928A','soft_silver':'#B6AFA9'},
 'skin':{'warm_light':'#D8A083','muted_rose':'#B98267','earth_tan':'#AD7456',
         'amber_brown':'#9D664C','deep_warm':'#835540','muted_brown':'#704C40'},
 'shoe':{'slate_sole':'#4C4D51','old_brown':'#514239','blue_canvas':'#576271'},
}
CUTS={
 'child':('crew_sweater','soft_collar_tunic','zip_layer','button_overshirt'),
 'adolescent':('crew_sweater','button_overshirt','zip_layer','open_vest','boxy_jacket'),
 'adult':('button_overshirt','soft_collar_tunic','simple_cardigan','open_vest','boxy_jacket','workweight_jacket'),
 'elder':('simple_cardigan','soft_collar_tunic','open_vest','button_overshirt','zip_layer'),
}
LOWERS=('straight_trouser','relaxed_trouser','cuffed_trouser','wide_ankle_trouser')
SHOES=('flat_closed_shoe','canvas_walk_shoe','low_rubber_sole_shoe')
FACES=('soft_round','long_oval','broad_low_cheek','tapered_soft_jaw','balanced_oval')
HAIR_STYLE={
 'child':('crop_soft','side_part','short_curl','brushed_back','rounded_crop','loose_short'),
 'adolescent':('crop_soft','side_part','short_curl','brushed_back','rounded_crop','loose_short'),
 'adult':('crop_soft','side_part','short_curl','brushed_back','rounded_crop','loose_short'),
 'elder':('crop_soft','side_part','short_curl','brushed_back','rounded_crop','loose_short'),
}
ACCESSORY={
 'child':('none','none','simple_knit_cap','folded_neckerchief','soft_brim_hat'),
 'adolescent':('none','none','simple_knit_cap','soft_brim_hat','plain_canvas_pouch','folded_neckerchief'),
 'adult':('none','none','simple_knit_cap','soft_brim_hat','plain_canvas_pouch','short_neck_wrap'),
 'elder':('none','none','simple_knit_cap','soft_brim_hat','plain_canvas_pouch','short_neck_wrap'),
}
DETAILS={'child':('minimal_planes','soft_cheek_planes'),
         'adolescent':('soft_cheek_planes','clear_brow_planes'),
         'adult':('clear_brow_planes','light_expression_lines','minimal_planes'),
         'elder':('gentle_eye_line','gentle_smile_line','fine_expression_line')}
BODY={'child':(708,817,1190,830,785),'adolescent':(856,965,1080,944,915),
      'adult':(931,1084,1000,1000,1000),'elder':(917,1064,1022,984,986)}


def need(ok,why):
    if not ok:
        raise ValueError(why)


def exact(raw,digest):
    return type(raw) is bytes and sha256(raw).hexdigest()==digest


def json_bytes(obj):
    return (json.dumps(obj,ensure_ascii=False,sort_keys=True,indent=2,allow_nan=False)+'\n').encode('utf-8')


def u(actor,trait):
    return int.from_bytes(sha256((STYLE_DOMAIN+actor+'|'+trait).encode('ascii')).digest()[:8],'big')


def choice(actor,trait,options):
    return options[u(actor,trait)%len(options)]


def irange(actor,trait,low,high):
    return low+u(actor,trait)%(high-low+1)


def rgb(s):
    return tuple(int(s[k:k+2],16) for k in (1,3,5))


def color_difference(a,b):
    return sum(abs(x-y) for x,y in zip(rgb(a),rgb(b)))


def recipe(actor,years,band,grounded):
    """A stable visual design; no housing, role, anthropometry, or asset/engine authority."""
    need(type(actor) is str and ID_RE.fullmatch(actor) is not None and type(years) is int and
         type(band) is str and band in STAGES and type(grounded) is bool,'exact actor/style parameters')
    need((6<=years<=11 if band=='child' else 12<=years<=17 if band=='adolescent' else
          18<=years<=64 if band=='adult' else 65<=years<=110) and
         (not grounded or band=='adult'),'fictional life-stage boundary')
    lo,hi,head,leg,shoulder=BODY[band]
    if band in ('child','adolescent'):
        y_min,y_max=(6,11) if band=='child' else (12,17)
        # Monotone age bins with modest variation: still only a design preference.
        base=lo+((years-y_min)*(hi-lo-24))//(y_max-y_min)
        stature=base+irange(actor,'figure_height',0,24)
    else:
        stature=irange(actor,'figure_height',lo,hi)
    cut=choice(actor,'top_cut',CUTS[band])
    upper=choice(actor,'upper_swatch',tuple(SWATCHES['outer']))
    options=tuple(k for k,v in SWATCHES['lower'].items() if color_difference(SWATCHES['outer'][upper],v)>=54)
    lower=choice(actor,'lower_swatch',options)
    hair_color_keys=tuple(SWATCHES['hair'])
    hair_color_options=hair_color_keys[:6] if band in ('child','adolescent') else (
        hair_color_keys[:7] if band=='adult' else hair_color_keys[2:]+('deep_brown','warm_gray'))
    acc=choice(actor,'nonfunctional_accessory',ACCESSORY[band])
    hairstyle=choice(actor,'individual_hair_form',HAIR_STYLE[band])
    return {
      'actor_id':actor,'source_age_years':years,'age_band':band,'design_id':STYLE_DOMAIN+actor,
      'source_basis':'stock_profile_reference_only' if grounded else 'fictional_roster_only',
      'rendered_actor_or_outfit':False,'design_status':'concept_recipe_only',
      'design':{
        'body_proportion_guide_permille':{
          'stature_relative_to_neutral_adult_design':stature,
          'head_relative_to_age_adjusted_stature':head+irange(actor,'head',-34,34),
          'leg_relative_to_age_adjusted_stature':leg+irange(actor,'leg',-35,35),
          'shoulder_relative_to_age_adjusted_stature':shoulder+irange(actor,'shoulder',-49,49),
        },
        'face':{'silhouette':choice(actor,'face_silhouette',FACES),
                'cheek_plane_pm':irange(actor,'cheek_plane',915,1085),
                'jaw_plane_pm':irange(actor,'jaw_plane',915,1085),
                'brow_rounding_pm':irange(actor,'brow',900,1100),
                'bridge_plane_pm':irange(actor,'bridge',940,1060),
                'surface_study':choice(actor,'subtle_age_detail',DETAILS[band]),
                'material_swatch':choice(actor,'skin_material_only',tuple(SWATCHES['skin']))},
        'hair':{'silhouette':hairstyle,'material_swatch':choice(actor,'hair_tone',hair_color_options)},
        'wardrobe':{'outer_cut':cut,'outer_material_swatch':upper,
                    'outer_finish':choice(actor,'fabric_surface',('unbranded_plain_cotton','muted_woven_texture','fine_knit')),
                    'lower_cut':choice(actor,'lower_cut',LOWERS),'lower_material_swatch':lower,
                    'shoe_shape':choice(actor,'shoe_shape',SHOES),'shoe_material_swatch':choice(actor,'shoe_material',tuple(SWATCHES['shoe'])),
                    'accessory_design':acc,'headwear_is_separate_from_hair':acc in ('simple_knit_cap','soft_brim_hat')},
      },
    }


def pinned_sources(shared):
    out=[]
    for rel in (ROSTER_PATH,COVERAGE_PATH):
        p=shared/rel
        need(p.is_file() and p.resolve()==p and 0<p.stat().st_size<=130_000,'exact direct staged metadata only')
        out.append(p.read_bytes())
    return tuple(out)


def derive(roster_bytes,coverage_bytes):
    need(exact(roster_bytes,ROSTER_SHA) and len(roster_bytes)==43112 and
         sha1(b'blob '+str(len(roster_bytes)).encode()+b'\0'+roster_bytes).hexdigest()==ROSTER_BLOB and
         exact(coverage_bytes,COVERAGE_SHA),'frozen roster, public Git blob, and family readiness hashes')
    roster,cov=(json.loads(x) for x in (roster_bytes,coverage_bytes))
    households=roster['households']
    people=sorted((p for h in households for p in h['members']),key=lambda p:p['id'])
    require_grounded={a['id'] for h in cov['grounded_household_rows'] for a in h['adults']}
    found={p['id'] for p in people if 'legacy_profile' in p}
    need(len(households)==40 and len({h['id'] for h in households})==40 and
         len(people)==len({p['id'] for p in people})==159 and {p['id'] for p in people}.issuperset(found) and
         require_grounded==found and len(found)==18 and
         Counter(p['life_stage'] for p in people)==STAGES and
         cov['status']=='SOURCE_COVERAGE_REPRODUCED__ACTUAL_GODOT_INTEGRATION_NOT_RUN','correct source census, not spawn list')
    p023={p['id'] for p in people if p['id'].startswith('p023_')}
    need(len(p023)==3 and not p023&found and cov['p023']['current_stock_house_neither_assigned_nor_inferred'],
         'p023 remains roster context only')
    return {
      'schema':'orom.lr130.fictional-visual-recipes/1',
      'status':'159_ORIGINAL_DESIGN_RECIPES_ONLY__NO_MODELED_NPCS_OR_INTEGRATION',
      'source_counts':{'household_rows':40,'roster_actors':159,'grounded_reference_actors':18,
                       'roster_only_actors':141,'age_bands':STAGES,'modeled_actors':0,'spawned_actors':0},
      'provenance':{'owner_LR130':OWNER,'owner_live_requests_blob':OWNER_BLOB,'roster_commit':ROSTER,
                    'roster_git_blob':ROSTER_BLOB,'roster_sha256':ROSTER_SHA,
                    'family_readiness_public':COVERAGE,'family_readiness_source_sha256':COVERAGE_SHA},
      'swatch_palette_srgb':SWATCHES,
      'recipes':[recipe(p['id'],p['age_years'],p['life_stage'],p['id'] in found) for p in people],
      'limitations':{'looks_original_style_directions_not_real_people':True,
                     'scaling_is_concept_not_physical_measurement_or_rig_binding':True,
                     'never_infers_gender_ethnicity_or_occupation':True,
                     'never_assigns_housing_kinship_roles_actor_access_or_movement':True,
                     'no_runtime_no_apk_ci_or_public_changes':True,
                     'a_style_name_never_asserts_that_asset_exists':True},
    }


if __name__=='__main__':
    need(sys.flags.isolated and sys.dont_write_bytecode,'run with -IB or -IOB')
    sys.stdout.buffer.write(json_bytes(derive(*pinned_sources(Path(__file__).resolve().parents[1]))))
