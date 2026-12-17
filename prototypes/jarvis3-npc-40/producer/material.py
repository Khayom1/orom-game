"""Compile procedural facial microstructure and base material in linear light."""
import numpy as np
from PIL import Image
from skin_fields import skin_fields

def compile_face(stream, albedo):
    fields=skin_fields(*stream,size=albedo.size,adult_stubble=True)
    samples=np.asarray(albedo,dtype=np.float32)/255.
    linear=np.where(samples<=.04045,samples/12.92,((samples+.055)/1.055)**2.4)
    linear*=fields['pigment']*fields['occlusion'][:,:,None]
    srgb=np.where(linear<=.0031308,linear*12.92,1.055*linear**(1/2.4)-.055)
    return Image.fromarray(np.clip(np.rint(255*srgb),0,255).astype(np.uint8))
