"""Bake a small amplitude envelope from the exact local OROM voice clips.
This is per prerecorded line, not microphone input, ASR, phoneme identification
or transmitted audio. Syntax: python tools/people/voice_envelopes.py <ogg-dir>.
"""
import array,json,math,pathlib,subprocess,sys
root=pathlib.Path(__file__).resolve().parents[2]
rate=16000;hz=18;result={}
for role,lines in json.loads((root/'game/people/dialogue.json').read_text()).items():
 for i in range(len(lines)):
  name=f'{role}_{i}';src=pathlib.Path(sys.argv[1])/(name+'.ogg')
  samples=array.array('f',subprocess.check_output(['ffmpeg','-v','error','-i',str(src),'-ac','1','-ar',str(rate),'-f','f32le','pipe:1']))
  if sys.byteorder!='little':samples.byteswap()
  levels=[]
  for t in range(0,math.ceil(len(samples)*hz/rate)):
   frame=samples[round(t*rate/hz):round((t+1)*rate/hz)]
   levels.append(math.sqrt(sum(v*v for v in frame)/max(1,len(frame))))
  peak=max(.015,sorted(levels)[int((len(levels)-1)*.89)])
  # Slow release avoids jitter and keeps little vowels differentiated.
  values=[];sm=0.
  for e in levels:
   amp=min(1.,max(0.,(e-.005)/(peak-.005)))
   sm=sm*.13+amp*.87 if amp>sm else sm*.3+amp*.7
   values.append(round(sm*15))
  result[name]=[round(len(samples)*1000/rate),''.join(format(v,'x') for v in values)]
(root/'game/people/voice_jaws.json').write_text(json.dumps({'samples_per_second':hz,'lines':result},separators=(',',':'))+'\n')
