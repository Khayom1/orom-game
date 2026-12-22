"""Offline, seeded fabric albedos in the shipped Kamol body's original UVs.
Keeps skin/footwear and shared normal and roughness mapping; no rig edits.
Based on Microsoft Rocketbox Male Adult 01; see assets/characters/LICENSE*.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / 'assets/characters/textures/kamol_m002_body_color.png'
OUT = ROOT / 'assets/panj_workwear'
N = 1024
def pixels(points):
    return [(round(x * N), round(y * N)) for x, y in points]

def bake(key, shirt, lower, trim):
    original = Image.open(SRC).convert('RGB')
    base = np.asarray(original,dtype=np.float32)
    yy, xx = np.mgrid[0:N,0:N]
    u, v = xx / N, yy / N
    cloth = ((u>.32)&(u<.68)&(v>.023)&(v<.86)) | ((((u<.31)|(u>.686)))&(v>.430)&(v<.627))
    # Use only occupied torso/sleeve texels. Skin in the wrist/hand UV islands
    # and the separate shoes and face stay original. Collar shadow is retained.
    occupied=(base.max(axis=2)>30)
    exposed_skin=(base[:,:,0]-base[:,:,2]>36)&(base[:,:,0]-base[:,:,1]>22)
    cloth &= occupied & ~exposed_skin
    pants = ((u<.307)|(u>.692))&(v<.46)&occupied&~cloth
    luminance = base @ [0.2126,.7152,.0722]
    env = np.asarray(Image.fromarray(np.uint8(luminance)).filter(ImageFilter.MedianFilter(9)))
    broad = np.asarray(Image.fromarray(np.uint8(luminance)).filter(ImageFilter.GaussianBlur(14)), dtype=float)
    # Rebuild the cloth at low contrast rather than tinting the old striped shirt.
    detail = .59+np.clip(.29*env/170+.12*broad/170,0,.49)
    weave = np.sin(xx*1.57)*np.sin(yy*1.50)*.007
    folds = np.clip(.84+(luminance-broad)/270+broad/1050,.63,1.14)
    fabric=np.zeros_like(base);fabric[:]=shirt
    im = Image.fromarray(fabric.astype('uint8'))
    draw=ImageDraw.Draw(im)
    def poly(coords, fill): draw.polygon(pixels(coords), fill=fill)
    def line(coords, fill,width=3): draw.line(pixels(coords),fill=fill,width=width,joint='curve')
    def rect(x0,y0,x1,y1,color): draw.rectangle(pixels([(x0,y0),(x1,y1)]),fill=color)
    def pocket(x,y,w,h,color,ed):
        pts=[(x,y),(x+w,y),(x+w,y+h*.83),(x+w*.49,y+h),(x,y+h*.83),(x,y)]
        poly(pts,color);line(pts,ed,2);line([(x,y+.005),(x+w,y+.005)],ed,2)
    if key in ['grocer','seller']:
        # Cotton bib apron with stitched pocket, shoulder straps and waist ties.
        for x in [.432,.549]:
            poly([(x,.496),(x+.018,.500),(x+.023,.62),(x+.004,.62)],trim)
        poly([(.432,.595),(.568,.595),(.575,.69),(.642,.739),(.657,.854),(.343,.854),(.358,.739),(.425,.69)],trim)
        edging=tuple(min(255,int(n*1.18)+6) for n in trim)
        line([(.434,.597),(.566,.597)],edging,3)
        pocket(.447,.745,.106,.058,trim,edging)
        for x in [.434,.566]:
            draw.ellipse(pixels([(x-.004,.598),(x+.004,.605)]),fill=(174,145,97))
        # Back placement in reverse island orientation (neck below).
        line([(.433,.408),(.459,.323),(.556,.215)],trim,11)
        line([(.562,.408),(.538,.323),(.45,.215)],trim,11)
        rect(.327,.173,.674,.186,trim)
    elif key=='pharmacy':
        # Piped white short-sleeve dispensary coat over a green undershirt.
        poly([(.444,.495),(.554,.495),(.50,.594)],trim)
        line([(.446,.500),(.462,.548),(.480,.544),(.5,.594),(.520,.543),(.538,.548),(.554,.500)],(149,161,156),3)
        line([(.5,.596),(.501,.854)],(149,167,160),2)
        for y in [.632,.686,.741,.796]:
            draw.ellipse(pixels([(.497,y),(.504,y+.006)]),fill=(146,155,155))
        pocket(.534,.631,.046,.044,shirt,(144,161,158))
        rect(.541,.618,.545,.639,(47,106,98))
        rect(.534,.627,.578,.635,(207,216,208))
        rect(.535,.627,.539,.635,(37,114,91))
    else:
        # Orderly's washable V-neck scrubs, thin neckline, chest pocket and ID.
        poly([(.433,.49),(.565,.49),(.50,.592)],trim)
        line([(.437,.502),(.50,.592),(.562,.502)],(106,152,160),4)
        pocket(.534,.636,.051,.045,shirt,(73,115,131))
        rect(.536,.620,.571,.640,(201,214,207))
        rect(.536,.620,.545,.640,trim)
    out=base.copy(); colors=np.asarray(im,dtype=float)
    out[cloth]=colors[cloth]*(detail[cloth]+weave[cloth])[:,None]
    out[pants]=np.asarray(lower)*(folds[pants]+weave[pants])[:,None]
    OUT.mkdir(exist_ok=True)
    Image.fromarray(out.clip(0,255).astype(np.uint8)).save(OUT / (key+'.webp'), quality=88,method=6)

if __name__=='__main__':
    bake('grocer',(179,181,164),(52,61,67),(43,92,72))
    bake('seller',(174,163,141),(74,68,65),(132,74,48))
    bake('pharmacy',(219,223,212),(56,85,84),(66,111,100))
    bake('hospital',(72,132,147),(51,91,107),(46,87,98))
