"use strict";
const el = id => document.getElementById(id);
const data = STUDY;
const fmt = n => n.toLocaleString("en-US");
const human = s => s[0].toUpperCase() + s.slice(1).replaceAll("_", " ");
const keys = Object.keys(data.items).sort();
const areas = {
  orchard: ["Orchard lane", "Роҳи боғ", "Left: the old low-fork fruiting tree stays fixed. Right: the trained tree or a seasonal alternative. A controlled comparison, not two simultaneous growing seasons.",
            "Keep the older crown away from routes. Its 2.91 m radial reach below 2.15 m contrasts with 0.119 m for the trained trial. Test real player and camera clearance separately."],
  bank: ["Irrigation edge", "Канори ҷӯй", "A riverside willow, verge and shoal, reedbed, sedge, canal turnout and two maize instances. Willow is on the gravel side, not over a walking line.",
         "Keep willow away from paths. Check thin leaves, tassels and cobbles in motion. The blue strip does not simulate water flow."],
  yard: ["Courtyard", "Ҳавлии корӣ", "Red-slip jar, tea table and service opposite the standpipe, watering can and hose. Only the lane’s material changes between dry and wet.",
         "Service rests on the measured 0.266 m tabletop. Keep clean items raised. Check the lip and handle during LOD changes; neither water nor contact physics is present."]
};
let current = "orchard", state = "apricot_blossom", angle = 0;
function choose(parent, items, value, onSelect) {
  const root = el(parent);
  const focused = root.contains(document.activeElement);
  root.replaceChildren();
  for (const [id, title] of Object.entries(items)) {
    const btn = document.createElement("button");
    btn.textContent = title;
    btn.setAttribute("aria-pressed", String(value === id));
    btn.addEventListener("click", () => onSelect(id));
    root.append(btn);
    if (focused && value === id) btn.focus({preventScroll:true});
  }
}
const stat = (k,n) => '<span class="stat"><small>'+k+'</small><b>'+fmt(n)+'</b></span>';
function study() {
  const shots = data.shots.filter(x => x.study === current);
  const variants = Object.fromEntries(shots.map(x => [x.state, x.label]));
  choose("sites", Object.fromEntries(Object.entries(areas).map(([k,v]) => [k,v[0]])), current,
    k => { if (k !== current) { current = k; state = data.shots.find(x => x.study === k).state; study(); } });
  choose("states", variants, state, k => {state=k; study();});
  choose("angle", {"0":"Front","1":"Oblique"}, String(angle), k => {angle=Number(k); study();});
  const [name, tg, intro, decision] = areas[current];
  el("heading").textContent = tg;
  el("heading").lang = "tg";
  const pair = shots.filter(x => x.angle === angle && x.state === state);
  el("compare").innerHTML = pair.map(s =>
    '<figure><img width="960" height="560" alt="'+[name,s.label,s.tier,angle?"oblique":"front"].join(" · ")+'" src="media/'+s.file+'">'+
    '<figcaption class="caption"><span class="tag">'+human(s.tier)+'</span>'+stat("Triangles",s.triangles)+stat("GLB bytes",s.unique_glb_bytes)+stat("Embedded B",s.embedded_bytes)+'</figcaption></figure>').join("");
  el("frame").textContent = "1.70 m staff · 10 cm bands · "+pair[0].angles.join("° / ")+"°";
  el("description").textContent = intro;
  el("decision").innerHTML = '<b class="key">Integration note. </b>'+decision;
  el("placements").innerHTML = pair[0].instances.map(([k,x,y,z]) =>
    '<p>'+human(k)+' · '+[x,y,z].join(", ")+'</p><code>'+data.items[k].near.path+'</code><code>'+data.items[k].far.path+'</code>').join("");
}
function models() {
  const find = el("query").value.trim().toLowerCase().replaceAll(" ","_");
  const group = el("group").value, order = el("order").value;
  const selected = keys.filter(k => (!group || data.items[k].group === group) && k.includes(find));
  if (order==="overlap") selected.sort((a,b)=>data.items[a].minimum-data.items[b].minimum);
  if (order==="triangles") selected.sort((a,b)=>data.items[b].near.triangles-data.items[a].near.triangles);
  const sum = (tier) => selected.reduce((total,k)=>total+data.items[k][tier].triangles,0);
  el("count").textContent = selected.length ? selected.length+" pairs · "+fmt(sum("near"))+" → "+fmt(sum("far"))+" triangles at one of each." : "No matches. Clear the search or change the group.";
  el("cards").innerHTML=selected.map(k=>{
    const i=keys.indexOf(k), a=data.items[k], b=a.near, c=a.far;
    const pos=(i%4)*100/3+"% "+Math.floor(i/4)*5+"%";
    return '<article><div class="meta">#'+data.pins[a.group].pr+' · '+(b.uv?"Atlas near":"Vertex color")+(b.double_sided?" · Two-sided":"")+'</div><h3>'+human(k)+'</h3>'+
      '<div class="models" role="img" aria-label="'+human(k)+' near and far" style="background-position:'+pos+'"></div>'+
      '<div class="bar">'+stat("Near tri",b.triangles)+stat("Far tri",c.triangles)+stat("Min overlap",a.minimum.toFixed(3))+'</div>'+
      '<p class="quiet">'+b.span.join(" × ")+' m · XYZ near</p><p class="quiet">'+fmt(b.bytes)+" → "+fmt(c.bytes)+' B</p>'+
      '<details><summary>Files and measurements</summary><p>Far XYZ: '+c.span.join(" × ")+' m<br>Six overlaps: '+a.overlap.join(", ")+'</p>'+
      '<code>'+b.path+'</code><code>'+c.path+'</code></details></article>';
  }).join("");
}
function tiles() {
  el("materials").innerHTML=Object.keys(data.terrain).sort().map((k,i)=>{
    const a=data.terrain[k];
    return '<article><h3>'+a.title+'</h3><div class="ground" role="img" aria-label="Color, normal and roughness for '+a.title+'">'+
      [0,50,100].map(r=>'<div class="tile" style="background-position:'+(i*100/7)+'% '+r+'%"></div>').join("")+
      '</div><p>'+a.design+'</p><div class="bar">'+stat("Repeat m",a.repeat_metres)+stat("PNG bytes",a.png_bytes)+stat("Max seam ratio",a.max_step_ratio.toFixed(3))+'</div>'+
      '<details><summary>Original PNGs</summary>'+Object.values(a.maps).map(f=>'<code>'+f.file+' · '+fmt(f.bytes)+' B</code>').join("")+'</details></article>';
  }).join("");
}
const nav = [...document.querySelectorAll("[data-tab]")];
for (const button of nav) button.addEventListener("click",()=>{
  for (const tab of nav) {
    tab.setAttribute("aria-pressed", String(tab===button));
    el(tab.dataset.tab).hidden = tab!==button;
  }
});
for (const key of ["query","group","order"]) el(key).addEventListener("input", models);
el("pins").innerHTML=[...new Set(Object.values(data.pins).map(x=>'<code>#'+x.pr+' · '+x.sha+'</code>'))].join("");
study();models();tiles();
