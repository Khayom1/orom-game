"""CPU-only test of exact direct indexed-GLB layouts; does not emit GLBs."""
#!/usr/bin/env python3
from argparse import ArgumentParser
from pathlib import Path
import itertools
import json
import struct
import sys
import zlib

sys.dont_write_bytecode = True
sys.path.insert(0,str(Path(__file__).resolve().parent))
from transport import SETS, load, need

S={'P':('POSITION',12),'N':('NORMAL',12),'C':('COLOR_0',4),'I':('indices',2)}
groups=('PNCI','PCNI','NPCI','NCPI','CPNI','IPNC','INPC','ICNP', 'PICN','PCIN',
         'PNC|I','PCN|I','NCP|I','CPN|I','CNP|I','PN|C|I','NP|C|I','PC|N|I','CP|N|I','P|NC|I','P|CN|I')
groups=tuple(dict.fromkeys(('P|N|C|I',*tuple('|'.join(g) if len(g)==4 else g for g in groups))))
axis=list(itertools.permutations(range(3)))
orders=['existing','reverse','z','p','group2','group4','group8','group16','group32','group64','group128','group256','group512']
orders += ['pos'+''.join(map(str,a)) for a in axis]
orders += ['color'+''.join(map(str,a)) for a in axis]
orders += ['normal'+''.join(map(str,a)) for a in axis]

def parse(b):
 n=struct.unpack_from('<I',b,12)[0]
 d=json.loads(b[20:20+n]); attr=b[28+n:]
 rows=[]
 for m in d['meshes']:
  p,=m['primitives']
  out={}
  for k,(name,w) in S.items():
   i=p[name] if k=='I' else p['attributes'][name]
   a=d['accessors'][i]; v=d['bufferViews'][a['bufferView']]
   start=v['byteOffset']+a.get('byteOffset',0)
   stride=v.get('byteStride',w)
   out[k]=[attr[start+j*stride:start+j*stride+w] for j in range(a['count'])]
  rows.append(out)
 return d,rows

def glb(d,raw):
 h=json.dumps(d,separators=(',',':'),ensure_ascii=False).encode()
 h+=b' '*(-len(h)%4)
 return struct.pack('<4sIII4s',b'glTF',2,28+len(h)+len(raw),len(h),b'JSON')+h+struct.pack('<I4s',len(raw),b'BIN\0')+raw

def reorder(q,order):
 n=len(q['P'])
 if order=='existing':return q
 xyz=[struct.unpack('<3f',p) for p in q['P']]
 if order=='reverse':
  rm=list(reversed(range(n)))
 elif order.startswith('group'):
  g=int(order[5:])
  rm=sorted(range(n),key=lambda i:(i//g,*xyz[i],q['N'][i],q['C'][i]))
 elif order in ('p','z'):
  rm=sorted(range(n),key=lambda i:q['P'][i] if order=='p' else tuple(xyz[i][k] for k in (2,1,0)))
 else:
  a=list(map(int,order[-3:]))
  kind=order[:-3]
  rm=sorted(range(n),key=lambda i:(q['N' if kind=='normal' else 'C'][i] if kind!='pos' else b'',*(xyz[i][j] for j in a)))
 oldnew=[0]*n
 for new,old in enumerate(rm):oldnew[old]=new
 return {**{k:[q[k][i] for i in rm] for k in 'PNC'},
         'I':[struct.pack('<H',oldnew[int.from_bytes(j,'little')]) for j in q['I']]}

def encode(d,rows,layout,all_):
 d={**d,'accessors':[dict(a) for a in d['accessors']],'bufferViews':[]}
 buf=bytearray()
 activities=[(j,g) for j in range(len(rows)) for g in layout.split('|')]
 if all_:activities=sorted(activities,key=lambda item:layout.split('|').index(item[1]))
 for mi,atts in activities:
  p=d['meshes'][mi]['primitives'][0]
  off=len(buf)
  values=[rows[mi][k] for k in atts]
  block = b''.join(values[0]) if len(values)==1 else b''.join(b''.join(r) for r in zip(*values))
  v={'buffer':0,'byteOffset':off,'byteLength':len(block),'target':34963 if atts=='I' else 34962}
  if len(atts)>1:v['byteStride']=sum(S[k][1] for k in atts)
  prior=0
  for k in atts:
   name,w=S[k]
   a=d['accessors'][p['indices'] if k=='I' else p['attributes'][name]]
   a['bufferView']=len(d['bufferViews'])
   if prior:a['byteOffset']=prior
   else:a.pop('byteOffset',None)
   prior+=w
  d['bufferViews'].append(v)
  buf.extend(block)
  buf.extend(bytes(-len(buf)%4))
 d['buffers']=[{'byteLength':len(buf)}]
 return glb(d,buf)

def score(x,l=6):
 return len(zlib.compress(x,l))-6


def scene(d):
 return {k:d[k] for k in ("asset","scene","scenes","nodes","materials")},[
   (m["name"],m["primitives"][0]["material"]) for m in d["meshes"]]


def stream(rows):
 return [tuple(tuple(q[k][int.from_bytes(i,"little")] for k in "PNC") for i in q["I"]) for q in rows]


def run(root,threshold):
 by_variant={}
 for v,paths in SETS.items():
  picked={k:p for k,p in paths.items() if "_indexed.glb" in k}
  selected=load(picked,root,threshold)
  originals=load(picked.values(),root,threshold)
  files={}
  for key,raw in selected.items():
   d,rows=parse(raw)
   best=(score(raw),len(raw),"as-published","existing",False)
   payload=raw
   attempts=0
   for order in orders:
    copies=[reorder(q,order) for q in rows]
    for layout in groups:
     for together in ((False,True) if len(rows)>1 else (False,)):
      data=encode(d,copies,layout,together)
      attempts+=1
      option=(score(data),len(data),layout,order,together)
      if len(data)<=len(raw) and option<best:
       best,payload=option,data
   d2,decoded=parse(payload)
   need(scene(d2)==scene(d) and stream(decoded)==stream(rows),"experimental stream changed")
   files[key]={"best_level6":{"layout":best[2],"order":best[3],"group_channels":best[4]},
               "tested":attempts,"raw_old":len(raw),"raw_candidate":len(payload),
               "raw_deflate_bytes":{n:{"original_unindexed":score(originals[picked[key]],n),
                     "existing_indexed":score(raw,n),"best_level6_candidate":score(payload,n)} for n in (1,3,6,9)}}
  fields=files[next(iter(files))]["raw_deflate_bytes"][6].keys()
  by_variant[v]={"files":files,"totals":{n:{k:sum(r["raw_deflate_bytes"][n][k] for r in files.values())
                    for k in fields} for n in (1,3,6,9)}}
 return {"scope":"Direct binary-layout experiment, no emitted asset variants, raw per-GLB DEFLATE only.",
         "criterion":"World-space geometry and all expanded corner attributes must be exact; choose "
                     "smallest size at level 6 at no raw-byte increase, then raw size and stable tie breakers. "
                     "A reorder has unknown native fetch-locality impact. Do not promote.",
         "zlib":zlib.ZLIB_RUNTIME_VERSION,"layouts":len(groups),"orders":len(orders),"results":by_variant}


if __name__=="__main__":
 cli=ArgumentParser(description=__doc__)
 cli.add_argument("--root",type=Path,required=True)
 cli.add_argument("--threshold-root",type=Path,required=True)
 x=cli.parse_args()
 print(json.dumps(run(x.root,x.threshold_root),indent=2,sort_keys=True))
