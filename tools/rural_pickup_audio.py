#!/usr/bin/env python3
"""Original offline diesel-like utility pickup synthesis. CC0, no recordings."""
from pathlib import Path
import hashlib,json,subprocess,tempfile,wave
import numpy as np
from scipy.signal import butter,sosfilt
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/rural_vehicle/audio';OUT.mkdir(parents=True,exist_ok=True)
SR=24000
RNG=np.random.default_rng(61604)
def low(x,f):return sosfilt(butter(3,f,fs=SR,output='sos'),x)
def save(name,data,loop=False):
 data=np.asarray(data,dtype=np.float64);data-=data.mean();data=.76*data/max(.01,abs(data).max())
 if not loop:
  count=min(int(SR*.012),len(data)//3);data[:count]*=np.linspace(0,1,count);data[-count:]*=np.linspace(1,0,count)
 with tempfile.TemporaryDirectory() as temp:
  wav=Path(temp)/'source.wav'
  with wave.open(str(wav),'wb') as f:f.setnchannels(1);f.setsampwidth(2);f.setframerate(SR);f.writeframes((data*32767).astype('<i2').tobytes())
  subprocess.run(['ffmpeg','-v','error','-y','-i',str(wav),'-c:a','libvorbis','-q:a','4',str(OUT/(name+'.ogg'))],check=True)
 output=OUT/(name+'.ogg')
 return {'file':output.name,'bytes':output.stat().st_size,'sha256':hashlib.sha256(output.read_bytes()).hexdigest(),'duration_seconds':len(data)/SR,'loop':loop,'source':'tools/rural_pickup_audio.py','license':'CC0-1.0','method':'Original deterministic synthesis, not a recording of a real diesel engine.'}
records=[]
t=np.arange(SR*3)/SR
phase=2*np.pi*(80/3)*t
combustion=sum(np.sin(phase*n+.17*n)/(n**1.22) for n in range(1,15))
texture=low(RNG.normal(size=t.size),1800)-low(RNG.normal(size=t.size),200)
fade=np.minimum(1,np.minimum(t*20,(3-t)*20))
pulses=np.maximum(0,np.sin(phase))**7
engine=.52*combustion+.16*texture*pulses*fade+.13*np.sin(2*np.pi*(40/3)*t)
records.append(save('engine',engine,True))
n=low(RNG.normal(size=t.size),2300)-low(RNG.normal(size=t.size),160)
rolling=n*(.66+.15*np.sin(2*np.pi*8*t)+.05*np.sin(2*np.pi*17*t))
blend=1200;rolling[:blend]=rolling[:blend]*np.linspace(0,1,blend)+rolling[-blend:]*np.linspace(1,0,blend)
records.append(save('tyres',rolling,True))
t=np.arange(int(SR*.5))/SR
latch=low(RNG.normal(size=t.size),3800)*np.exp(-t*27)+.45*np.sin(2*np.pi*184*t)*np.exp(-t*13)
latch+=.24*np.sin(2*np.pi*410*t)*np.exp(-abs(t-.085)*65)
records.append(save('latch',latch))
t=np.arange(int(SR*.58))/SR
opening=.36*low(RNG.normal(size=t.size),2100)*np.exp(-t*22)+.16*np.sin(2*np.pi*(220*t+45*t*t))*np.exp(-t*6)
records.append(save('open',opening))
t=np.arange(int(SR*.40))/SR
records.append(save('horn',np.sin(2*np.pi*405*t)+.65*np.sin(2*np.pi*510*t)+.12*np.sin(2*np.pi*810*t)))
(OUT/'manifest.json').write_text(json.dumps({'creator':'OROM project','license':'CC0-1.0','samples':records},indent=2)+'\n')
print('OROM_RURAL_PICKUP_AUDIO_OK samples=5')
