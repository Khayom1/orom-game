#!/usr/bin/env python3
"""List the district's bundled files; do not export the entire coastal game."""
from pathlib import Path
import argparse
import json
import re

ROOT = Path(__file__).resolve().parent.parent
ENTRY = "game/yozgand/district_main.tscn"
TEXT = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres"}
REFERENCES = re.compile(r'["\']res://([^"\'\r\n]+)["\']')
RELATIVE = re.compile(r'\b(?:preload|load)\(["\']([^"\'\r\n]+)["\']\)')
# Native binary scenes and materials are not traversed by the text walker.
# Keep these explicitly selected even after refresh; fail if the original
# licensed avatars have not been hydrated instead of making a partial APK.
REQUIRED_BINARY_AND_CHARACTER = (
    "assets/traffic_fleet/niva_artist_base.res",
    "assets/traffic_fleet/niva_artist_normal.res",
    "assets/traffic_fleet/niva_artist_orm.res",
    "assets/traffic_fleet/w202_optics.res",
    "assets/characters/player.glb",
    "assets/characters/player_arms.glb",
    "assets/characters/kamol.glb",
)
# These are streamed by service type, not hard-referenced by the PackedScene.
DYNAMIC = (
    # These six previously archived indigenous house layouts are looked up
    # through the register by path at runtime, not loaded as six eager scenes.
    "world/dehbaland/house_placer.gd", "world/dehbaland/house_sites.json",
    "assets/panj_housing/H04/house.tscn", "assets/panj_housing/H06/house.tscn",
    "assets/panj_housing/H07/house.tscn", "assets/panj_housing/H09/house.tscn",
    "assets/panj_housing/H21/house.tscn", "assets/panj_housing/H22/house.tscn",
    "assets/panj_service_bodies/*.scn",
    "assets/traffic_fleet/*_far.scn", "assets/traffic_fleet/*_near.scn",
    "assets/panj_quarter/*.scn", "assets/panj_quarter/cells.json",
    "assets/yozgand_west/*.scn", "assets/yozgand_west/cells.json",
    "assets/school/*_near.scn", "assets/hospital/*_near.scn",
    "assets/reception/*_near.scn", "assets/storefronts/*_near.scn",
    "assets/storefronts/*_far.scn", "assets/bazaar/*_near.glb",
    "assets/phone/music/*.ogg", "assets/phone/icons/*.svg",
    "assets/yozgand_sound/*.ogg", "assets/yozgand_sound/*.wav",
    "assets/yozgand_astra_audio/*.ogg",
    "assets/panj_workwear/*.webp",
    # Binary grass meshes reference external photo material and two atlases.
    "assets/vegetation_photographic/*.res", "assets/vegetation_photographic/*.webp",
    "assets/vegetation_photographic/*.tres", "assets/vegetation_photographic/*.gdshader",
    # Source shrub mesh uses two photo atlases through its binary material.
    "assets/flowering_shrub/*.res", "assets/flowering_shrub/*.webp",
    "assets/flowering_shrub/*.tres", "assets/flowering_shrub/*.gdshader",
    "assets/shoulder_stones/*.res", "assets/shoulder_stones/*.tres",
    "assets/shoulder_stones/*.jpg",
    "assets/audio/bird_recorded.ogg", "assets/audio/bird_recorded_1.ogg", "assets/audio/step_water_recorded.res",
    "assets/phone/wallpaper.svg",
    "game/people/*.gd", "game/people/*.gdshader", "game/people/*.json", "game/people/rigs/*.scn",
    "game/people/rigs/*.res", "game/people/voices/*.res",
    "game/yozgand/*.gd", "game/yozgand/*.gdshader",
    "game/yozgand/panj_market_fascias.res", "game/yozgand/panj_school_mural_caption.res",
    "game/yozgand/*.gdshaderinc", "game/yozgand/*.json",
    "game/yozgand/fleet/runtime/*/*.gd", "game/yozgand/fleet/runtime/*/*.json",
)
# The active district uses the player/arms and the Kamol rig for one
# authored Solo resident. Other rigs remain in archived scenes only.
LEGACY_ACTORS = {"assets/characters/"+name+".glb" for name in (
    "companion", "visitor", "manizha", "nilufar", "firuz")}
ARCHIVED_MODELS = {"assets/vehicles/sarband_4x4.glb"}
EXCLUDED = {
    "game/main.tscn", "game/main.gd", "game/product_world.gd",
    "game/rural_life.gd", "game/village_residents.gd",
    # Lazy, older-map materials. Panj still uses cedar and pebbles.
    "assets/surfaces/wood_floor_deck.jpg", "assets/surfaces/roof_slates_02.jpg",
    # Offline proof records, never game data.
    "game/yozgand/corridor-ditch-assessment.json",
}

def manifest(path):
    return json.loads((ROOT / path).read_text())

def main(check_only=False):
    missing = [path for path in REQUIRED_BINARY_AND_CHARACTER
               if not (ROOT / path).is_file()]
    if missing:
        raise SystemExit("Required district binary/character assets missing; "
                         "hydrate originals before refreshing export: " + ", ".join(missing))
    files = {ENTRY, *REQUIRED_BINARY_AND_CHARACTER}
    addresses={row["address"] for row in manifest("world/yozgand/family_sites.json")["placements"]}
    files.update(row["scene"].removeprefix("res://") for row in
                 manifest("world/yozgand/family_catalog.json")["households"] if row["address"] in addresses)
    files.update(row["scene"].removeprefix("res://") for row in manifest("game/yozgand/civic.json"))
    for pattern in DYNAMIC:
        files.update(p.relative_to(ROOT).as_posix() for p in ROOT.glob(pattern) if p.is_file())
    files.difference_update(EXCLUDED)
    todo=list(files)
    while todo:
        file=todo.pop()
        path=ROOT/file
        if path.suffix not in TEXT:
            continue
        source=path.read_text()
        found=set(REFERENCES.findall(source))
        found.update((Path(file).parent/p).as_posix() for p in RELATIVE.findall(source) if not p.startswith("res://"))
        for dep in found:
            dep=(ROOT/dep).resolve()
            if not dep.is_relative_to(ROOT) or not dep.is_file():
                continue
            relative=dep.relative_to(ROOT).as_posix()
            if relative not in files and relative not in EXCLUDED and relative not in LEGACY_ACTORS and relative not in ARCHIVED_MODELS:
                files.add(relative)
                todo.append(relative)
    assert files.isdisjoint(EXCLUDED | LEGACY_ACTORS | ARCHIVED_MODELS), files & (EXCLUDED | LEGACY_ACTORS | ARCHIVED_MODELS)
    cfg=ROOT/"export_presets.cfg"
    new="export_files=PackedStringArray("+", ".join(json.dumps("res://"+p) for p in sorted(files))+")"
    source,count=re.subn(r"^export_files=.*$",lambda _:new,cfg.read_text(),count=1,flags=re.MULTILINE)
    assert count==1
    # Run after pinned source assets are hydrated. Never silently validate the
    # obsolete selection when a new nested preload was added to source.
    if "assets/yozgand_real/field_swale.gd" not in files:
        raise SystemExit("Required authored field-drain dependency missing from closure")
    if check_only:
        # Explicit resources may have been appended for binary scenes. Their
        # order is immaterial to Godot; validate exact membership and reject
        # duplicates/malformed selections instead of rewriting a valid preset.
        listing = re.findall(r"^export_files=PackedStringArray\((.*)\)$",
                             cfg.read_text(), re.MULTILINE)
        try:
            selected = json.loads("[" + listing[0] + "]") if len(listing) == 1 else []
        except (ValueError, TypeError):
            selected = []
        if (not all(isinstance(path, str) for path in selected)
                or len(selected) != len(set(selected))
                or set(selected) != {"res://" + path for path in files}):
            raise SystemExit("Stale Android export list; hydrate the game assets, then run tools/refresh_district_export.py")
    else:
        cfg.write_text(source)
    print(f"{len(files)} explicit district resources")

if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--check", action="store_true", help="Validate without modifying the checked-in Android export list (requires hydrated assets)")
    main(cli.parse_args().check)
