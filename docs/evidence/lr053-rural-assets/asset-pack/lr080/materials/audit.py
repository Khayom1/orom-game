"""Compare frozen LR-074 bytes against LR-080, at equal physical texel pitch."""
from argparse import ArgumentParser
from pathlib import Path
from tempfile import TemporaryDirectory
import json
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
import make

OLD = Path("assets/rural/reference_pack_lr053/lr074")
PIN = {
    "canal_mud": [
        "68a39595f063067e28f816e25adde3e1391413c0684c03b1087a9ea53dd03149",
        "ae2ad6778cb3bed3b2b66dda7c0c4b4e38fe42b0111b33c16f6182d569f9f56d",
        "db19373d090e4cb586f817075d53ea5b689775440c9d2b87c11eec765ea5415e"],
    "cart_path": [
        "3465163bffb1b1e0784094496e6bb05613fbb6b5c0fa4b04af1ed2580b58bd90",
        "e6ad91decb7ea2070f6d58a80b8543acfb409bfc727a5f6ba00fc6857c01b0d6",
        "7d64384d43195f3ae076186c9a777db74b06d474b8581e58c195f0476a3a405d"]
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def decode(directory, name, checks, size):
    results = []
    for role,pin in zip(make.ROLES,checks,strict=True):
        p = directory/f"{name}_{role}.png"
        require(make.digest(p.read_bytes()) == pin, "input is not pinned: "+p.name)
        with Image.open(p) as im:
            require(im.size==tuple(size) and im.format=="PNG", "dimensions")
            require(im.mode==("L" if role=="roughness" else "RGB"), "channel layout")
            results.append(np.asarray(im, dtype=np.float64)/255)
    return results


def maps(old_dir,new_dir):
    inv = json.loads((new_dir/"inventory.json").read_text())
    require(inv["base"]==make.BASE,"base pin")
    output = {}
    for k,(old,size,period,seed) in make.SETS.items():
        row = inv["materials"][k]
        require(row["prior"]==old and row["size"]==list(size) and row["period"]==list(period), "period metadata")
        original = [period[i] / size[i]*256 for i in range(2)]
        old_pitch = 1.6 if k == "silt_long" else 3.2
        require(original == [old_pitch, old_pitch], "pixel pitch")
        require(row["seed"]==seed,"seed")
        src = decode(old_dir,old,PIN[old], (256,256))
        dst = decode(new_dir,k,[row["maps"][role]["sha256"] for role in make.ROLES], size)
        require(row["estimated_full_mips_etc2_eac"] == make.blocks(*size)*32, "mips")
        require(len({x["sha256"] for x in row["maps"].values()})==3, "distinct maps")
        require(sum((new_dir/x["file"]).stat().st_size for x in row["maps"].values())==row["source_png_bytes"], "source bytes")
        output[k] = src, dst
    return output,inv


def avg_corr(x, shift, axis):
    return float(np.mean(x*np.roll(x,shift,axis))/np.mean(x*x))


def correlation(x,axis, detrend):
    # Centered texture lookup; blur only the evaluated channel by 5 pixels
    # to analyze the visible motif at a distance. Delivered pixels untouched.
    f = gaussian_filter(x, sigma=5., mode="wrap")
    f -= f.mean(axis=0, keepdims=True) if detrend else f.mean()
    exact = avg_corr(f,256,axis)
    nearby = max(abs(avg_corr(f,lag,axis)) for lag in range(224,289))
    return [round(exact,4),round(nearby,4)]


def hp(x):
    return float(np.sqrt(np.mean((x-gaussian_filter(x,.8,mode="wrap"))**2)))


def verify(old_dir,new_dir):
    assets,inv = maps(old_dir,new_dir)
    report = {}
    for k,(src,dst) in assets.items():
        before,after = {},{}
        for block,out in [(src,before),(dst,after)]:
            lum = block[0] @ [.2126,.7152,.0722]
            for role,plane in [("luma",lum),("roughness",block[2])]:
                for axis,label in [(0,"V"),(1,"U")] if k=="silt_long" else [(0,"V")]:
                    out[f"{role}_{label}"] = correlation(plane,axis,False)
                    if k=="cart_long":
                        out[f"{role}_{label}_detrended"] = correlation(plane,axis,True)
            out["local_highpass_rms"] = [round(hp(v),6) for v in (lum,block[1][...,0],block[1][...,1],block[2])]
            out["mean_luma"] = round(float(lum.mean()),6)
            out["wet_below_point4"] = round(float((block[2]<.40).mean()),4)
            out["peak_seam_ratio"] = round(max(
                abs(s[0]-s[-1]).mean()/abs(np.diff(s,axis=0)).mean()
                for a in block for s in [np.moveaxis(a,0,0), np.moveaxis(a,1,0)]),4)
            normal = block[1]*2-1
            out["max_normal_error"] = round(float(abs(np.linalg.norm(normal,axis=-1)-1).max()),6)
            require(normal[...,2].min()>0,"tangent positive z")
        report[k] = dict(before=before, after=after)
        require(after["max_normal_error"]<.007 and after["peak_seam_ratio"] < 1.5, "warm seam/normal gate")
        require(abs(after["mean_luma"]-before["mean_luma"])<.045, "palette drift")
        require(all(.75 < a/b < 1.4 for a,b in zip(after["local_highpass_rms"], before["local_highpass_rms"])), "detail loss or excessive sharpening")
        for key in before:
            if key.endswith("_detrended") or (k=="silt_long" and key.endswith(("_U","_V"))):
                require(before[key]==[1.,1.] and after[key][1] < .55, "old-lag peak persisted: "+key)
        if k=="silt_long":
            require(abs(after["wet_below_point4"]-before["wet_below_point4"]) < .15,"wrong wetness mix")
    # Deliberately repeat the first half: the texture is smooth at its wrap
    # in some content but still fails the target-lag check.
    patch = assets["cart_long"][1][0][...,0]
    repeated = np.concatenate((patch[:256], patch[:256]))
    require(correlation(repeated,0,True)==[1.,1.], "periodicity negative control")
    all_bytes = sum(x["source_png_bytes"] for x in inv["materials"].values())
    all_targets = sum(x["estimated_full_mips_etc2_eac"] for x in inv["materials"].values())
    require(all_bytes <= 1_350_000 and all_targets <= 1_055_000, "cost cap")
    report["combined"] = {"source_png_bytes":all_bytes,"modeled_mip_bytes":all_targets}
    return report


def rebuild(new_dir):
    with TemporaryDirectory() as tmp:
        make.generate(Path(tmp))
        rebuild_dir = Path(tmp)/make.OUT
        a,b = {p.name:p.read_bytes() for p in new_dir.iterdir()}, {p.name:p.read_bytes() for p in rebuild_dir.iterdir()}
        require(a==b, "byte rebuild mismatch")


if __name__=="__main__":
    cli=ArgumentParser(description=__doc__)
    cli.add_argument("old_checkout", type=Path)
    cli.add_argument("--report", type=Path)
    args=cli.parse_args()
    location=make.ROOT/make.OUT
    report=verify(args.old_checkout/OLD,location)
    rebuild(location)
    rendered=json.dumps(report,indent=2)+"\n"
    if args.report:
        args.report.write_text(rendered)
    print(rendered,end="")
    print("PASS: six exact PNG and inventory rebuilds; repeated-half negative control detected.")
