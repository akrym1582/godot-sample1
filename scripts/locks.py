"""Bake four original hair clumps, without external inputs. NumPy + Pillow."""
from PIL import Image, ImageDraw
import numpy as np
rng = np.random.default_rng(130)
n = 2048
im = Image.new("RGBA",(n,n),(128,0,128,0))
draw = ImageDraw.Draw(im)
for group,count in enumerate([61,35,20,10]):
    for i in range(count):
        base = rng.normal(0,.142)
        tip = base*.62+rng.uniform(-.246,.246)
        end = rng.uniform(.55,.96)
        bend = rng.uniform(-.16,.16)
        shade = int(rng.uniform(58,216))
        r = rng.uniform(3,9)
        old = None
        for t in np.linspace(0,1,101):
            x = .5+base*(1-t)+tip*t+bend*np.sin(np.pi*t)+.036*np.sin(t*6+base)
            point = (int((group+np.clip(x,.035,.965))*n/4),int(t*end*n))
            if old:
                slope = (point[0]-old[0])/max(1,point[1]-old[1])
                width = max(1,int(r*(1-t**2)))
                draw.line([old,point],fill=(int(128+80*slope),int(255*(1-t*t)),shade,255),width=width)
            old = point
im.resize((512,512),Image.Resampling.LANCZOS).save("avatar/fringe.png")
