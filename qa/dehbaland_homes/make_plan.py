"""Recreate the review diagram from stock Godot world metres. Not a cadastral or aerial map."""
import html,json
from pathlib import Path
root=Path(__file__).resolve().parents[2]
read=lambda p:json.loads((root/p).read_text())
stage=read('world/dehbaland/preview_sites.json')['sites']; old=read('game/yozgand/yozgand.json');extra=read('game/yozgand/west-neighborhood.json')
def xy(p):return (29+(p[0]+454)*1.55,72+(p[1]-293)*1.55)
def points(ps):return ' '.join('%.1f,%.1f'%xy(p) for p in ps)
parts=['''<svg xmlns="http://www.w3.org/2000/svg" width="850" height="590" viewBox="0 0 850 590" role="img" aria-labelledby="title desc"><title id="title">Деҳбаланд: ҷойи шаш хонаи OROM</title><desc id="desc">Нақшаи ҷойҳои тахайюлии бозӣ дар назди кӯчаҳои мавҷуда. Харитаи манзилҳои воқеии сокинон нест.</desc><defs><clipPath id="map"><rect x="29" y="72" width="559" height="441" rx="10"/></clipPath></defs><rect width="850" height="590" fill="#faf8f1"/><g font-family="DejaVu Sans, sans-serif" fill="#1d3835"><text x="29" y="38" font-size="23" font-weight="700">Деҳбаланд · шаш ҳавлии OROM</text><text x="29" y="60" font-size="13">Нақшаи бозӣ · ҷойгиркунии озмоишӣ</text><g clip-path="url(#map)"><rect x="29" y="72" width="559" height="441" fill="#e7eddb"/>''']
for f in old['fields']:parts.append('<polygon points="%s" fill="#d5dfbd"/>'%points(f['polygon']))
for r in old['roads']+extra['roads']:
 pts=points(r['points']); w=r['width_m']*1.55
 for color,stroke in [('#a0a6a0',w+2),('#faf8ef',w)]:
  parts.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="%.2f" stroke-linejoin="round" stroke-linecap="round"/>'%(pts,color,stroke))
for row in stage:
 color='#d17a34' if row['storeys']==2 else '#2e817e'
 parts.append('<polygon points="%s" fill="%s" stroke="#324646" stroke-width="1.1"/>'%(points(row['corners']),color))
 x,y=xy(row['pad_center_xz']);gx,gy=xy(row['gate_xz'])
 parts.append('<text x="%.1f" y="%.1f" font-size="12" font-weight="700" fill="white" text-anchor="middle">%d</text><circle cx="%.1f" cy="%.1f" r="2.2" fill="#ffef93" stroke="#333" stroke-width=".6"/>'%(x,y+4,row['address'],gx,gy))
for p,lab,dx,dy in [([-205.11255,480.0768],'Деҳбаланд',9,-9),([-183.55,347.56],'Дарвозаи мактаб',9,-5)]:
 x,y=xy(p);parts.append('<circle cx="%.1f" cy="%.1f" r="4" fill="#602e57" stroke="white" stroke-width="1.5"/><text x="%.1f" y="%.1f" font-size="12" font-weight="700" fill="#543b4e" stroke="#f5f4e5" stroke-width="3" paint-order="stroke">%s</text>'%(x,y,x+dx,y+dy,lab))
parts.append('''<path d="M54 482h77.5 M54 479v6 M131.5 479v6" fill="none" stroke="#2c413d" stroke-width="2"/><text x="72" y="477" font-size="12">50 м</text><text x="47" y="98" font-size="13" font-weight="700">↑ Шимол</text></g>
<text x="609" y="95" font-size="18" font-weight="700">Суроғаҳои бозӣ</text><text x="609" y="119" font-size="12">Рақам · ошёна · сокинон</text>''')
for i,r in enumerate(stage):
 y=152+i*33;c='#d17a34' if r['storeys']==2 else '#2e817e'
 parts.append('<rect x="609" y="%d" width="12" height="12" rx="2" fill="%s"/><text x="631" y="%d" font-size="14">№%d · %d ошёна · %d нафар</text>'%(y-10,c,y,r['address'],r['storeys'],r['resident_count']))
parts.append('''<text x="609" y="385" font-size="14" font-weight="700">Ҳамагӣ: 26 сокини бозӣ</text><text x="609" y="412" font-size="12">Нуқтаи зард: дарвозаи ҳавлӣ.</text><text x="609" y="439" font-size="12">Нуқтаи бунафш: нишонаи</text><text x="609" y="456" font-size="12">деҳа ё дарвозаи мактаби бозӣ.</text>
<text x="29" y="543" font-size="13" font-weight="700">Инҳо суроғаҳои қаҳрамонҳои бозиянд, на манзилҳои тасдиқшудаи одамони воқеӣ.</text><text x="29" y="567" font-size="12">Кӯчаҳо ва нуқтаи деҳа: © OpenStreetMap contributors, ODbL. Ҳавлиҳо ва мактаб: OROM.</text></g></svg>''')
(root/'qa/dehbaland_homes/plan.svg').write_text('\n'.join(parts)+'\n')
