"""Offline noncommercial-edition speech; original Tajik lines, same licensed MMS voice as OROM.
Usage: python tools/people/voice_author.py <verified offline model directory> <ogg output directory>.
Never ships model weights, accesses microphones or connects to a speech service during gameplay.
"""
import sys, pathlib, hashlib, json, subprocess
root=pathlib.Path(__file__).resolve().parents[2]; sys.path.insert(0,str(root/'tools'))
from prepare_voices import render, WEIGHTS, RATE, digest
import torch
from transformers import AutoTokenizer,VitsModel
directory=pathlib.Path(sys.argv[1]);out=pathlib.Path(sys.argv[2]);out.mkdir(exist_ok=True,parents=True)
if digest(directory/'model.safetensors')!=WEIGHTS:raise SystemExit('incorrect pinned weights')
torch.set_num_threads(2);model=VitsModel.from_pretrained(directory,local_files_only=True).eval();tok=AutoTokenizer.from_pretrained(directory,local_files_only=True)
for key,lines in json.loads((root/'game/people/dialogue.json').read_text()).items():
 for i,line in enumerate(lines):
  name=key+'_'+str(i)
  if (out/(name+".ogg")).is_file():continue
  pcm=render(model,tok,line,name)
  filt='rubberband=pitch=1.22:tempo=1.025' if key=='pupil' else 'rubberband=pitch=0.96:tempo=.965' if key=='elder' else 'anull'
  subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(RATE),'-ac','1','-i','pipe:','-af',filt,'-c:a','libvorbis','-q:a','3',str(out/(name+'.ogg'))],input=pcm,check=True)
  print(name, round(len(pcm)/4/RATE,2),flush=True)
