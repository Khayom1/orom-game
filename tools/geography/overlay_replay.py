"""Overlay geography sources and test harnesses over an independently verified stock Android replay ZIP.
Does not build an APK or make a hardware frame-time claim. Run from repo root.
"""
import argparse,pathlib,zipfile
p=argparse.ArgumentParser();p.add_argument('baseline');p.add_argument('output');args=p.parse_args()
root=pathlib.Path(__file__).resolve().parents[2]
paths=[*sorted((root/'assets/yozgand_west').glob('*')),*(root/'game/yozgand'/q for q in ('west_neighborhood.gd','west-neighborhood.json','yozgand_real.gd','world_contact.gd','district_minimap.gd'))]
paths += [*sorted((root/'assets/panj_quarter').glob('*')),root/'game/yozgand/panj_quarter.gd',root/'game/yozgand/panj_access_decks.gd',root/'game/yozgand/panj_civic_arrival.gd',root/'game/yozgand/panj_housing_walk.gdshader',root/'game/yozgand/district_shell_pages.gd',root/'game/yozgand/panj-quarter.json',root/'assets/yozgand_real/streets.gd',*sorted((root/'qa').glob('panj_quarter_*.gd'))]
paths += [root/'qa'/'yozgand_real_life_cross_region_test.gd',root/'qa'/'yozgand_panj_lower_lane_test.gd',root/'qa'/'yozgand_world_physics_stress.gd',*sorted((root/'qa').glob('west_*.gd'))]
paths += [root/path for path in ('game/yozgand/settlement_landscape.gd','game/yozgand/district-landscape.json','game/yozgand/settlement_cover.gdshaderinc','game/yozgand/settlement_cover.res','game/yozgand/solid_landscape.gd','game/yozgand/route_corridor.gd','game/yozgand/route_ground.gdshader','assets/panj_yozgand_real/terrain/terrain.gd','assets/panj_yozgand_real/terrain/earth.gdshader')]
paths += list((root/'qa').glob('neighborhood_landscape*.gd'))
patch={p.relative_to(root).as_posix():p for p in paths if p.is_file() and p.suffix!='.uid'}
def source_name(p):
 if p.endswith('.remap'):p=p[:-6]
 if p.endswith('.gdc'):p=p[:-4]+'.gd'
 return p
with zipfile.ZipFile(args.baseline) as old,zipfile.ZipFile(args.output,'w',zipfile.ZIP_DEFLATED,compresslevel=1) as z:
 for inf in old.infolist():
  if source_name(inf.filename) in patch:continue
  z.writestr(inf,old.read(inf.filename))
 for n,f in patch.items():z.write(f,n)
print(len(patch),'overlays;',pathlib.Path(args.output).stat().st_size,'bytes')
