"""Generate the runtime index from the game's pinned *fictional* roster, not real homes."""
import argparse,collections,hashlib,json,pathlib
root=pathlib.Path(__file__).resolve().parents[2]
ap=argparse.ArgumentParser(); ap.add_argument('roster',type=pathlib.Path)
args=ap.parse_args(); raw=args.roster.read_bytes()
assert hashlib.sha256(raw).hexdigest()=='5300955f10f1633bb2cea3ec9b99abe8e2cbcda4503ef74763f761ec2c6f8298'
data=json.loads(raw); src=root/'docs/model-inventory/household-40-interiors'
people={k['resident_id']:k for k in json.loads((src/'panj-resident-home-details.json').read_text())['residents']}
school={s['id']:s for s in json.loads((src/'panj-address-school-register.json').read_text())['students']}
occupations=collections.Counter(); seats=collections.Counter(); rows=[]
for hi,h in enumerate(data['households']):
 for mi,member in enumerate(h['members']):
  p=people[member['id']]; shift=school.get(member['id'],{})
  assert member['age_years']==p['age'] and member['day_role']==p['canonical_day_role']
  site=shift.get('school_id',''); s=shift.get('shift',''); idx=-1
  if shift: idx=seats[(site,s)];seats[(site,s)]+=1
  role=member['day_role']; rank=occupations[role]; occupations[role]+=1
  rid=f"F{hi+1:02}M{mi+1:02}"; age=p['age']
  model=rid if rid in ['F01M01','F01M02','F01M03','F01M04','F02M03','F02M04'] else 'F02M03' if age>=62 else ['F01M01','F01M02'][(hi+mi)%2] if age>=18 else 'F02M04' if age>=12 else ['F01M03','F01M04'][(hi+mi)%2]
  rows.append(dict(id=member['id'],name=member['name'],address=p['address'],village=p['village'],age=age,role=role,template=member["routine"],rank=rank,category=p['category'],art=model,own_art=model==rid,school=site,shift=s,seat=idx))
assert len(rows)==159 and len({r['id']for r in rows})==159
assert seats[('panj_town_existing','morning')]==24 and seats[('panj_town_existing','afternoon')]==24
(root/'game/people/roster.json').write_text(json.dumps(rows,ensure_ascii=False,separators=(',',':'))+'\n')
