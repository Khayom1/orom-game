#!/usr/bin/env python3
"""Build a source-evidence plate and statistics from the four matched Blender outputs."""
import argparse
from hashlib import sha256
import json
from pathlib import Path

import numpy as np
from PIL import Image,ImageDraw,ImageFont


def require(ok,why):
    if not ok:raise ValueError(why)


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--renders",type=Path,required=True)
    p.add_argument("--output-dir",type=Path,required=True)
    a=p.parse_args()
    b=a.renders
    names=("stock_near_studio","normal_v2_near_studio","stock_near_facing","normal_v2_near_facing")
    pictures={name:Image.open(b/(name+".png")).convert("RGBA") for name in names}
    arr={k:np.asarray(v) for k,v in pictures.items()}
    require(all(p.shape==(192,224,4) for p in arr.values()),"camera size")
    on=arr[names[0]][:,:,3]
    require(all(np.array_equal(on,img[:,:,3]) for img in arr.values()),"non-equivalent alpha coverage")
    def reds(name):
        img=arr[name].astype(np.float64)
        r,g,b0,alpha=img.transpose(2,0,1)
        return int(np.count_nonzero((r>1.75*g)&(r>1.7*b0)&(r>160)&(alpha>245)))

    imp=json.loads((b/"blender-import.json").read_bytes())
    require([imp["objects"][x]["reversed_corner_normals"]
             for x in ("stock_near","normal_v2_near","stock_far")]==[194,0,0],"unchanged near defect")
    stock,fixed=reds(names[2]),reds(names[3])
    require(stock>=25 and fixed==0,"visual hemisphere witness")
    dif=np.abs(arr[names[0]].astype(np.int16)-arr[names[1]].astype(np.int16))
    m=(dif[:,:,:3].max(2)>5)&(on>245)
    require(int(m.sum())>50,"no matched material lighting difference")
    receipt={"input_render_sha256":{n:sha256((b/(n+".png")).read_bytes()).hexdigest() for n in names},
             "alike_opacity_masks_exact":True,"safe_replay_accepts_minimum_stock_diagnostic_pixels":25,
             "same_camera_full_alpha_pixels":int((on>245).sum()),
             "visible_negative_hemisphere_diagnostic_pixels":{"stock":stock,"corrected":fixed},
             "visible_authored_material_rgb_pixels_changed_at_least_6":int(m.sum()),
             "blender_import":imp,
             "scope":"offline Blender 4.x CPU import, fixed camera. Red is review-only diagnostic, not shipped paint. No device claim."}
    page=Image.new("RGB",(960,840),"#19211f")
    brush=ImageDraw.Draw(page)
    def line(p,s,font_size,f="#eff4ec",bold=False):
        font=ImageFont.truetype("DejaVuSans"+("-Bold" if bold else "")+".ttf",font_size)
        brush.text(p,s,font=font,fill=f)
    line((32,32),"OROM  /  Nursery shading repair",35,bold=True)
    line((34,83),"The same model, pose and materials. Only the invalid shading normals change.",16,"#b9c9bd")
    for label,x in (("ORIGINAL",34),("NORMALS V2",498)):
        line((x,128),label,20,"#d9e7ce",True)
    for idx,name in enumerate(names):
        left=32+464*(idx%2)
        top=163+313*(idx//2)
        brush.rounded_rectangle((left,top,left+430,top+267),radius=14,fill="#2f3b33")
        tile=pictures[name].resize((336,288),Image.Resampling.LANCZOS)
        page.paste(tile,(left+47,top-8),tile)
        if idx>=2:
            n=stock if idx==2 else fixed
            line((left+14,top+235),f"{n} diagnostic pixels",17,
                 "#ffc7b9" if idx==2 else "#a9e6be",True)
    line((34,441),"Review-only red: interpolated shading normal points behind its visible triangle.",15,"#b9c9bd")
    line((34,789),"Blender CPU witness   •   194 → 0 wrong-facing corners   •   identical geometry / alpha masks",
         13,"#d4e2d6")
    out=a.output_dir.resolve()
    out.mkdir(parents=True,exist_ok=True)
    with (out/"normal-comparison.png").open("xb") as f:page.save(f,"PNG",optimize=True)
    with (out/"blender-render-evidence.json").open("xb") as f:
        f.write((json.dumps(receipt,sort_keys=True,indent=2)+"\n").encode())
    print(json.dumps(receipt,sort_keys=True,indent=2))


if __name__=="__main__":
    main()
