from pathlib import Path
from PIL import Image,ImageOps
import os,json,numpy as np
p=Path(os.environ["OROM_STREET_SOURCE_BUILD"])
out=p/'atlases'
out.mkdir(parents=True,exist_ok=True)
ids=['painted_wooden_bench','planter_pot_clay','plastic_crate_01','planter_box_01']
for key in ['diff','nor_gl','arm']:
 atlas=Image.new('RGB',(2048,2048),(127,127,255) if key=='nor_gl' else (255,255,0) if key=='arm' else (128,128,128))
 for i,slug in enumerate(ids):
  tex=next((p/'source'/slug/'textures').glob(f'*_{key}_1k.jpg'))
  photo=Image.open(tex).convert('RGB').resize((992,992),Image.Resampling.LANCZOS)
  rgb=np.array(photo)
  # glTF sets explicit metallicFactor=0 on bench and pottery.
  if key=='arm' and i<2:rgb[:,:,2]=0
  pix=np.pad(rgb,((16,16),(16,16),(0,0)),mode='edge')
  atlas.paste(Image.fromarray(pix),((i%2)*1024,(i//2)*1024))
 # Lossless normal/ARM, higher-quality color. Original maps retained in reproducible atlas.
 atlas.save(out/(key+'.webp'),lossless=key!='diff',quality=93,method=4)
 print(key,(out/(key+'.webp')).stat().st_size,flush=True)
