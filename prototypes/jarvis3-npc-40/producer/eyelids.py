"""Preserve the fitted canthi; shape only native hm08 eyelid loops."""
import numpy as np
def sculpt(points, colors):
    x=points.copy()
    for offset in (0,6784):
        upper=np.array([18,15,12,9,6,0,1,54,57,60])+offset
        lower=np.array([27,30,33,36,41,44,47,50,53])+offset
        mid=np.array([16,13,10,7,2,3,55,58,61])+offset
        crease=np.array([17,14,11,8,4,5,56,59,62])+offset
        corners=np.array([63,64,65,66,67,68,69,70,71,72])+offset
        # Submillimetre lid folds, with a slimmer pigmented lash base along the edge.
        x[upper,2]+=.00016
        x[mid,2]+=.00034
        x[crease,2]-=.00017
        x[lower,2]+=.00020
        colors[upper]*=[.34,.29,.24]
        colors[mid]*=[.84,.81,.79]
        colors[crease]*=[.81,.77,.74]
        colors[lower]*=[.91,.78,.74]
        colors[corners]*=[.95,.68,.67]
    return x,colors
