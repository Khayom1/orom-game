from PIL import Image,ImageEnhance
import numpy as np
from scipy.ndimage import distance_transform_edt
from pathlib import Path
import math,random,argparse
parser=argparse.ArgumentParser();parser.add_argument('source_dir',type=Path);parser.add_argument('--output-dir',type=Path,default=Path(__file__).resolve().parents[2]/'assets/yozgand_real');args=parser.parse_args()
D=args.source_dir.resolve();dest=args.output_dir.resolve();dest.mkdir(parents=True,exist_ok=True)
src=[]
for i in range(4):
 im=Image.open(D/f'cluster_{i}.png').convert('RGBA')
 box=im.getchannel('A').getbbox()
 src.append(im.crop(box))
def composite(seed):
 r=random.Random(seed);im=Image.new('RGBA',(1024,1024),(0,0,0,0))
 # Stack actual rendered branch sprays along a botanical backbone. Small
 # branches remain distinct at walking distance; no hand-painted leaf pixels.
 for row in range(6):
  p_y=850-row*132
  for sign in [-1,1]:
   p_x=512+sign*(88+71*math.sin(math.pi*(row+1)/7))
   part=src[(row+int(sign>0)+seed)%len(src)]
   scale=r.uniform(.68,.96); h=int((235+55*math.sin(math.pi*(row+1)/7))*scale)
   w=max(1,round(h*part.width/part.height))
   tile=part.resize((w,h),Image.Resampling.LANCZOS)
   # Leaf remains actual measured material; only natural exposure variation.
   rgb=ImageEnhance.Brightness(tile.convert('RGB')).enhance(r.uniform(.85,1.18));rgb.putalpha(tile.getchannel('A'))
   tile=rgb.rotate(sign*r.uniform(24,58),Image.Resampling.BICUBIC,expand=True)
   x=int(p_x-tile.width/2+sign*r.uniform(0,45));y=int(p_y-tile.height*.72)
   im.alpha_composite(tile,(x,y))
 for row in range(5):
  part=src[(row+seed+2)%len(src)]
  h=r.randrange(190,275);w=round(h*part.width/part.height)
  tile=part.resize((w,h),Image.Resampling.LANCZOS).rotate(r.uniform(-20,20),Image.Resampling.BICUBIC,expand=True)
  im.alpha_composite(tile,(int(512-tile.width/2+r.uniform(-80,80)),int(880-row*159-tile.height*.87)))
 # A second, airy layer of genuine sprays fills lateral gaps where the old
 # illustrated card had the same coverage. Keep leaf size physically modest.
 for row in range(5):
  for sign in [-1,1]:
   part=src[(seed+row+1+int(sign>0))%len(src)]
   h=r.randint(180,245);w=round(h*part.width/part.height)
   tile=part.resize((w,h),Image.Resampling.LANCZOS).rotate(sign*r.uniform(35,78),Image.Resampling.BICUBIC,expand=True)
   x=int(512+sign*(236+45*math.sin(row*.8))-tile.width/2)
   y=int(820-row*145-tile.height*.70+r.uniform(-27,27))
   im.alpha_composite(tile,(x,y))
 # Trim empty border then retain 7px guard (close atlas coordinates).
 box=im.getchannel('A').getbbox(); im=im.crop(box)
 im.thumbnail((980,998),Image.Resampling.LANCZOS)
 canvas=Image.new('RGBA',(1024,1024));canvas.alpha_composite(im,((1024-im.width)//2, (1024-im.height)//2))
 arr=np.array(canvas);mask=arr[:,:,3]>30
 # RGB dilation into transparent space prevents black edges in mipmaps.
 _,inds=distance_transform_edt(~mask,return_indices=True)
 arr[:,:,:3]=arr[inds[0],inds[1],:3]
 return Image.fromarray(arr,'RGBA')
atlas=Image.new('RGBA',(2048,1024));atlas.paste(composite(13),(0,0));atlas.paste(composite(37),(1024,0))
atlas.save(dest/'orchard_photo_sprays.png',optimize=True)
# Derive repeatable bark strip from a genuine continuous part of the old
# trunk unwrap. Mirroring removes seam jumps at the texture borders.
wood=Image.open(D/'textures/tree_small_02_diff_1k.jpg').convert('RGB').crop((58,350,220,850))
tile=Image.new('RGB',(wood.width*2,wood.height*2))
tile.paste(wood,(0,0));tile.paste(wood.transpose(Image.Transpose.FLIP_LEFT_RIGHT),(wood.width,0))
tile.paste(wood.transpose(Image.Transpose.FLIP_TOP_BOTTOM),(0,wood.height));tile.paste(wood.transpose(Image.Transpose.ROTATE_180),(wood.width,wood.height))
tile.resize((512,1024),Image.Resampling.LANCZOS).save(dest/'bark_photo_strip.webp',quality=92,method=6)
