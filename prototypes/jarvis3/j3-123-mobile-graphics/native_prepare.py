"""Create the scoped native preview with verified immutable assets in a new folder."""
import argparse
import json
from pathlib import Path
import shutil

import sources
import village


def wire_plan(placed):
    result={"eye":village.EYE,"centre":village.CENTRE,
            "cell_metres":village.CELL_M,"instances":len(placed),"models":[]}
    for key,detail in (("full",True),("mixed",False)):
        parts=[]
        for (name,cx,cz),sites in village.plan(placed,detail).items():
            if name!="ground" and name not in result["models"]:
                result["models"].append(name)
            parts.append({"model":name,"cell":[cx,cz],"entries":[{"id":s.token,"origin":s.transform()[:3],
                                                                "scale":s.scale} for s in sites]})
        result[key]=parts
    result["models"].sort()
    return result


def prepare(git_dir,destination):
    payload=sources.load_pins(git_dir)
    if destination.exists() or destination.is_symlink():
        raise ValueError("refuse existing destination")
    destination.mkdir()
    native=Path(__file__).resolve().parent/"native"
    for name in ("project.godot","preview.tscn","stage.gd","chunk_builder.gd"):
        shutil.copyfile(native/name,destination/name)
    for anchor in ("j3-122-vegetation-wind-preview","j3-013-lighting-references"):
        for n,raw in payload[anchor].items():
            if n!="manifest.json":
                (destination/n).write_bytes(raw)
    models=destination/"assets";models.mkdir()
    for anchor in ("j3-008-tajik-house-exterior","j3-010-native-vegetation","j3-011-mountain-erosion"):
        for n,raw in payload[anchor].items():
            if n.endswith(".gltf"):
                (models/n).write_bytes(raw)
    plan=wire_plan(village.village())
    (destination/"plan.json").write_text(json.dumps(plan,sort_keys=True)+"\n")
    return plan


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--git-dir",type=Path,required=True)
    parser.add_argument("--destination",type=Path,required=True)
    result=prepare(**vars(parser.parse_args()))
    print(json.dumps({k:len(result[k]) for k in ["models","full","mixed"]},sort_keys=True))
