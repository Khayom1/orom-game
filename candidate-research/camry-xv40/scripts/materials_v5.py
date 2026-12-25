import bpy,sys,math,numpy as np
from pathlib import Path
from mathutils import Vector
p=Path(sys.argv[sys.argv.index('--')+1]);out=Path(sys.argv[sys.argv.index('--')+2]);out.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False);bpy.context.view_layer.update()
# Source-authored physically repeating upholstery weave and embossed polymers, not borrowed texture imagery.
N=256;u,v=np.meshgrid(np.arange(N)/N,np.arange(N)/N);rg=np.random.default_rng(4007);noise=rg.normal(0,.12,(N,N))
heightF=(np.sin(u*2*np.pi*32)*np.sin(v*2*np.pi*32))*.5+noise*.13
heightL=np.sin((u+v)*2*np.pi*43)*np.cos((u-v)*2*np.pi*39)*.19+noise*.25
heightC=np.sin(u*2*np.pi*28+np.sin(v*2*np.pi*17))*np.cos(v*2*np.pi*30)*.36+noise*.37
for name,h,col,rough,scale in [('LE charcoal woven cloth',heightF,(.25,.255,.26),.88,1.35),('Charcoal soft interior moulding',heightL,(.09,.095,.105),.62,.55),('Floor dark carpet',heightC,(.045,.047,.050),.90,1.15)]:
 m=bpy.data.materials[name];nt=m.node_tree;bs=nt.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(*col,1);bs.inputs['Roughness'].default_value=rough
 for link in list(bs.inputs['Normal'].links):nt.links.remove(link)
 dx=np.roll(h,-1,1)-np.roll(h,1,1);dy=np.roll(h,-1,0)-np.roll(h,1,0);normal=np.stack([dx*scale,dy*scale,np.ones_like(h)],axis=2);normal/=np.linalg.norm(normal,axis=2,keepdims=True);normal=.5+.5*normal;alpha=np.ones((N,N,1));rgba=np.concatenate([normal,alpha],axis=2).astype(np.float32)
 im=bpy.data.images.new(name+' real-scale authored normal',N,N,alpha=False);im.colorspace_settings.name='Non-Color';im.pixels.foreach_set(rgba.ravel());im.pack();tex=nt.nodes.new('ShaderNodeTexImage');tex.image=im;norm=nt.nodes.new('ShaderNodeNormalMap');norm.inputs['Strength'].default_value=.7;nt.links.new(tex.outputs['Color'],norm.inputs['Color']);nt.links.new(norm.outputs['Normal'],bs.inputs['Normal'])
 for o in bpy.data.objects:
  if o.type!='MESH' or m.name not in o.data.materials:continue
  me=o.data;uv=me.uv_layers.active or me.uv_layers.new(name='Upholstery 22 cm tile UV');w=o.matrix_world
  for f in me.polygons:
   # Dominant projected tangent plane chosen per face; repeated weave at correct real scale.
   n=w.to_3x3()@f.normal;k=max(range(3),key=lambda i:abs(n[i]));axes=[i for i in range(3) if i!=k]
   for li in f.loop_indices:
    a=w@me.vertices[me.loops[li].vertex_index].co;uv.data[li].uv=(a[axes[0]]/.22,a[axes[1]]/.22)
# Preserve actual glass and rear insert geometry; analog gauges should be visible in driver's position.
# Rear view lenses should be visibly unlit except reflections, not emissive.
for name in ['Ruby lens acrylic','White reflector lens','Amber signal lens']:
 m=bpy.data.materials[name];bs=m.node_tree.nodes.get('Principled BSDF');bs.inputs['Emission Strength'].default_value=0
# Real LE's rear lights feature clear band within the red carrier: white plastic becomes lightly smoky.
bs=bpy.data.materials['White reflector lens'].node_tree.nodes.get('Principled BSDF');bs.inputs['Base Color'].default_value=(.20,.23,.245,1);bs.inputs['Roughness'].default_value=.30;bs.inputs['Specular IOR Level'].default_value=.28
bpy.context.view_layer.update();bpy.ops.wm.save_as_mainfile(filepath=str(out/'Toyota-Camry-XV40-source.blend'),compress=True)
