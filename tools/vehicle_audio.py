#!/usr/bin/env python3
"""Original deterministic offline synthesis for OROM 4x4, CC0-1.0.
No recording, cloned voice, codec service or model API is used.
"""
from pathlib import Path
import hashlib,json,subprocess,tempfile,wave
import numpy as np
from scipy.signal import butter,sosfilt
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'assets/vehicles/audio';OUT.mkdir(parents=True,exist_ok=True)
SR=24000;rng=np.random.default_rng(5054)
def low(x,frequency):return sosfilt(butter(3,frequency,fs=SR,output='sos'),x)
def save(name,x,loop=False):
 x=np.asarray(x,dtype=np.float64);x-=np.mean(x);x=.82*x/max(.01,np.max(np.abs(x)))
 if not loop:
  ramp=min(int(SR*.012),len(x)//3);x[:ramp]*=np.linspace(0,1,ramp);x[-ramp:]*=np.linspace(1,0,ramp)
 with tempfile.TemporaryDirectory() as tmp:
  path=Path(tmp)/'a.wav'
  with wave.open(str(path),'wb') as w:w.setnchannels(1);w.setsampwidth(2);w.setframerate(SR);w.writeframes((x*32767).astype('<i2').tobytes())
  subprocess.run(['ffmpeg','-v','error','-y','-i',str(path),'-c:a','libvorbis','-q:a','4',str(OUT/f'{name}.ogg')],check=True)
 p=OUT/f'{name}.ogg';return {'file':p.name,'sha256':hashlib.sha256(p.read_bytes()).hexdigest(),'duration_seconds':round(len(x)/SR,5),'bytes':p.stat().st_size,'loop':loop,'source':'tools/vehicle_audio.py','license':'CC0-1.0','method':'original deterministic synthesis; not field-recorded Toyota audio'}
items=[]
# A smoothly periodic combustion family; a slow band-limited texture avoids a
# pure sine note. Runtime pitch scales with RPM and load changes the mix level.
t=np.arange(SR*4)/SR;phase=2*np.pi*36*t
engine=sum(np.sin(phase*n+.22*n)/(n**1.35) for n in range(1,13))
noise=low(rng.normal(size=t.size),1300);noise-=low(noise,90)
fade=np.minimum(1.,np.minimum(t*16,(4-t)*16))
engine=.67*engine+.10*noise*fade+.10*np.sin(2*np.pi*9*t)*np.sin(phase)
items.append(save('engine',engine,True))
t=np.arange(SR*4)/SR;n=low(rng.normal(size=t.size),2200)-low(rng.normal(size=t.size),130);env=.7+.13*np.sin(2*np.pi*6*t)+.07*np.sin(2*np.pi*17*t)
x=n*env;blend=1024;x[:blend]=x[:blend]*np.linspace(0,1,blend)+x[-blend:]*np.linspace(1,0,blend)
items.append(save('tyres',x,True))
t=np.arange(int(SR*.42))/SR;click=low(rng.normal(size=t.size),4200)*np.exp(-t*26)+.6*np.sin(2*np.pi*90*t)*np.exp(-t*18);click+=.25*np.sin(2*np.pi*170*t)*np.exp(-abs(t-.13)*80)
items.append(save('latch',click))
t=np.arange(int(SR*.47))/SR;click=.48*low(rng.normal(size=t.size),2500)*np.exp(-t*28)+.14*np.sin(2*np.pi*(380*t+25*t*t))*np.exp(-t*6)
items.append(save('open',click))
t=np.arange(int(SR*.38))/SR;horn=np.sin(2*np.pi*370*t)+.65*np.sin(2*np.pi*466*t)+.18*np.sin(2*np.pi*740*t)
items.append(save('horn',horn))
(OUT/'manifest.json').write_text(json.dumps({'creator':'OROM project','license':'CC0-1.0','samples':items},indent=2)+'\n')
print('OROM_VEHICLE_AUDIO_OK',len(items))
