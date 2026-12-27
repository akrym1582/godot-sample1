"""Generate the original, photo-free UV masks. Python 3, Pillow, NumPy."""
import numpy as np
from PIL import Image

rng = np.random.default_rng(73)
n = 512
u,v = np.meshgrid(np.arange(n)/n, np.arange(n)/n)
x,y = (u-.5)*.2, 1.75-v*.27

def noise(size):
    source = rng.normal(0,1,(size,size)).astype(np.float32)
    return np.array(Image.fromarray(source).resize((n,n),Image.Resampling.BICUBIC))

def spot(cx,cy,width,height):
    return np.exp(-((abs(x)-cx)/width)**2-((y-cy)/height)**2)

def write(name,*layers):
    Image.fromarray(np.clip(255*np.stack(layers,2),0,255).astype('uint8')).save('avatar/'+name+'.png')

cheek = spot(.046,1.597,.027,.016)
nose = spot(.009,1.584,.014,.011)
socket = spot(.032,1.63,.022,.009)
lip = spot(.008,1.56,.014,.005)
freckle = np.maximum(noise(160)-1.81,0)*spot(.037,1.602,.041,.01)
flush = .18+.038*noise(23)+.019*noise(65)+.51*cheek+.32*nose+.39*lip
occlusion = .38*socket+.27*spot(.032,1.616,.016,.004)+.29*spot(.006,1.579,.01,.003)
rough = .64+.05*noise(32)-.22*lip-.09*nose-.07*spot(0,1.62,.011,.041)
write('complexion',flush,occlusion+.57*freckle,rough)
relief = noise(240)+.45*noise(87)+.26*noise(n)
dv,du = np.gradient(relief)
write('relief',.5+.12*du,.5+.12*dv,.5+.095*noise(210))

# Advection bends the fine lines along the ribbon. Independent strand
# values are periodic across its width for continuous wrap at UV seams.
def fibers(count):
    t = u+.007*np.sin(v*7+u*12*np.pi)+.003*np.sin(14*v+u*26*np.pi)
    lattice = rng.normal(0,1,count)
    return np.interp((t*count)%count,np.arange(count+1),np.r_[lattice,lattice[0]])
strand = fibers(151)+.6*fibers(41)+.36*fibers(17)
write('fiber',.5+strand*.12,.5+.17*np.gradient(strand,axis=1),.5+.12*noise(12))
