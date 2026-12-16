"""Rebuild into a new output folder, rechecking each frozen input first."""
import argparse
import json
from pathlib import Path
import numpy as np
from PIL import Image

from inventory import D, TAGS, digest, load, require
from render import CAMS, STUDIES, TIERS, catalog, scene, setup


def support(models, tier, setting):
    table = next(row for row in setting if row[0] == "low_table")
    v = models["low_table", tier].points
    highest = float(v[:, 1].max())
    # Inscribed disk conservative for the 20/40-sided 438/440 mm caps.
    for name, x, y, z in setting:
        if name not in ("piyola", "teapot", "non"):
            continue
        xyz = models[name, tier].points
        low = xyz[:, 1].min()
        require(abs(low+y-highest) < 1e-5, "table service gap")
        feet = xyz[xyz[:, 1] <= low+1e-4][:, [0, 2]]
        r = np.linalg.norm(feet + [x-table[1], z-table[3]], axis=1)
        require(r.max() < .425, "footprint over edge")


def test_support(models):
    setting = setup("yard", "dry")
    for tier in TIERS:
        support(models, tier, setting)
        try:
            support(models, tier, [(k,x,.27 if k=="teapot" else y,z) for k,x,y,z in setting])
        except ValueError as e:
            require(str(e) == "table service gap", "wrong rejection")
        else:
            raise AssertionError("4 mm table gap not rejected")


def clipped(model):
    """Extrema of each triangle clipped to the Y band, including crossing edges."""
    vertices = model.points.astype(float)
    y = vertices[:, 1]
    f = model.faces
    begin = vertices[f].reshape(-1, 3)
    end = vertices[np.roll(f, -1, axis=1)].reshape(-1, 3)
    points = [vertices[(y >= 0) & (y <= 2.15)]]
    for plane in (0., 2.15):
        edge = (begin[:, 1]-plane)*(end[:, 1]-plane) < 0
        a = begin[edge]
        vec = end[edge]-a
        points.append(a + vec*((plane-a[:, 1])/vec[:, 1])[:, None])
    pts = np.concatenate(points)
    return dict(x_min=round(float(pts[:, 0].min()), 6),
                x_max=round(float(pts[:, 0].max()), 6),
                radius=round(float(np.linalg.norm(pts[:, [0, 2]], axis=1).max()), 6))


def shelter(models):
    result = {}
    for key in ["willow", "apricot", *STUDIES[0].choices]:
        result[key] = {t:clipped(models[key,t]) for t in TIERS}
    for t in TIERS:
        for state in STUDIES[0].choices:
            for key, x, _, _ in setup("orchard", state):
                span = clipped(models[key,t])
                require(x+span["x_max"] < -1 or x+span["x_min"] > 1, "lane encroachment")
        _, x, _, _ = setup("bank", "channel")[0]
        require(x+result["willow"][t]["x_max"] < -.5, "willow inside central channel")
    require(-2.68+result["apricot"]["near"]["x_max"] > 0, "low-tree regression control")
    return result


def generate(roots, dst, pins):
    models, maps, report = load(roots, pins)
    test_support(models)
    report["slab_0_215"] = shelter(models)
    dst.mkdir(parents=True, exist_ok=False)
    shots = []
    for study in STUDIES:
        for n, angles in enumerate(CAMS):
            scales = set()
            for state, label in study.choices.items():
                for tier in TIERS:
                    scene_image, zoom = scene(study, state, tier, n, models, maps)
                    scales.add(zoom)
                    name = f"{study.key}-{state}-{n}-{tier}.webp"
                    scene_image.save(dst/name, quality=88, method=5)
                    layout = setup(study.key, state)
                    ids = [r[0] for r in layout]
                    raw = [report["items"][k][tier] for k in sorted(set(ids))]
                    shots.append(dict(study=study.key, state=state, label=label, tier=tier, angle=n,
                                      angles=angles, staff=study.staff, file=name, pixels_per_m=zoom,
                                      instances=layout, triangles=sum(len(models[k,tier].faces) for k in ids),
                                      unique_glb_bytes=sum(v["bytes"] for v in raw),
                                      embedded_bytes=sum(v["embedded_bytes"] for v in raw)))
            require(len(scales) == 1, "camera scale drift")
    report["shots"] = shots
    names = sorted(report["items"])
    contact = catalog(models, names)
    contact.save(dst/"pairs.webp", quality=92, method=5)
    # Equal areas show the same number of texels, not an equal real-world area.
    surface = Image.new("RGB", (8*128, 128*3))
    for x,k in enumerate(sorted(maps)):
        for y,role in enumerate(("albedo", "normal", "roughness")):
            src = roots["74"]/"assets/rural/reference_pack_lr053/lr074"/f"{k}_{role}.png"
            with Image.open(src) as m:
                surface.paste(m.resize((128,128), Image.Resampling.LANCZOS).convert("RGB"), (x*128, y*128))
    surface.save(dst/"tiles.webp", quality=92, method=5)
    report["proof_hashes"] = {p.name:digest(p.read_bytes()) for p in sorted(dst.glob("*.webp"))}
    report["pins"] = json.loads((D/"sources.json").read_text())
    bundle = "const STUDY = "+json.dumps(report, ensure_ascii=True, separators=(",",":"), sort_keys=True)+";\n"
    (dst/"data.js").write_text(bundle)
    print(f'{len(shots)} camera comparisons / {len(names)} LOD pairs / {len(maps)} terrain sets')
    print(f'{len(report["files"])} source pins / {len(report["proof_hashes"])} rendered proofs')


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("output", type=Path)
    for tag in TAGS:
        cli.add_argument("--p"+tag, type=Path, required=True, help="path to the review checkout root")
    a = cli.parse_args()
    raw = (D/"media"/"data.js").read_text()
    pins = json.loads(raw.removeprefix("const STUDY = ").removesuffix(";\n"))["files"]
    generate({tag:getattr(a, "p"+tag) for tag in TAGS}, a.output, pins)
