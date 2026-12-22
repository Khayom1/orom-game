from pathlib import Path
import sys
s=Path(sys.argv[1]).read_text()
body=s.split('class DecorSamples:\n',1)[1].split('\nfunc _clear_plot',1)[0]
body='\n'.join(l[1:] if l.startswith('\t') else l for l in body.splitlines())
body=body.replace('extends RefCounted','extends RefCounted\nconst Rural = preload("res://game/rural_layout.gd")',1)
Path('qa/sampler.gd').write_text(body+'\n')
