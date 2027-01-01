"""Plot the actual sewing-line dimensions and the bolt cut blocks in millimetres."""
import json
from pathlib import Path
import sys

import matplotlib.pyplot as plt
from matplotlib.collections import LineCollection
from matplotlib.patches import Rectangle
import numpy as np

def main():
    work=Path(sys.argv[1])
    data=json.loads((work/'pattern.json').read_text())
    points=np.array(data['mm'])
    fig,(bolt,sleeve)=plt.subplots(1,2,figsize=(10.4,6),width_ratios=[1,2])
    fig.patch.set_facecolor('#f2f0ea')
    for ax in (bolt,sleeve):
        ax.set_facecolor('#f2f0ea')
        ax.set_aspect('equal')
        ax.grid(color='#d2d1c7',alpha=.5)
        ax.set_xlabel('Cross-grain (mm)')
        ax.set_ylabel('Grain (mm)')
    width,length=data['bolt']
    bolt.add_patch(Rectangle((0,0),width,length,fill=False,lw=1.3,edgecolor='#191f29'))
    for n,(x,y,w,h) in data['layout'].items():
        bolt.add_patch(Rectangle((x-10,y-10),w,h,facecolor='#d3e2e8',edgecolor='#4c6b7b'))
        bolt.text(x+w*.45,y+h*.37,n,ha='center',va='center',rotation=90,fontsize=7)
    bolt.set(xlim=(-24,width+28),ylim=(-50,length+55),title=f'Bolt of cloth\n{width:.0f} × {length:.0f} mm')
    faces=[points[q+q[:1]] for q in data['faces'] if data['names'][q[0]]=='SodeL']
    sleeve.add_collection(LineCollection(faces,colors='#adbac1',linewidths=.7))
    fold=next(m for m in data['marks'] if m['name']=='SodeyamaL')
    p=points[fold['ids']]
    sleeve.plot(*p.T,'--',label='Shoulder fold',color='#4b596b')
    for mark in data['marks']:
        if mark['name'] in ('SodeguchiL','FuriL'):
            p=points[mark['ids']]
            sleeve.plot(*p.T,color='#a25148',lw=2.2,label='Open edge')
    for seam in data['seams']:
        if seam['name'] in ('SodetsukeL','CuffBelowL','SodeshitaL'):
            for side in ('a','b'):
                q=seam[side]
                if data['names'][q[0]]!='SodeL':continue
                sleeve.plot(*points[q].T,lw=2.2,color='#266782',label='Sewing line')
    sleeve.annotate('sleeve opening',xy=(380,590),xytext=(440,650),arrowprops={'arrowstyle':'-','color':'#a25148'})
    sleeve.annotate('sleeve vent',xy=(0,275),xytext=(-145,200),arrowprops={'arrowstyle':'-','color':'#a25148'})
    sleeve.set(xlim=(-155,650),ylim=(-35,1210),title='One sleeve from one folded piece\n380 × 1,176 mm inside the allowances')
    handles,names=sleeve.get_legend_handles_labels()
    labels=dict(zip(names,handles))
    sleeve.legend(labels.values(),labels.keys(),loc='upper right')
    fig.tight_layout()
    fig.savefig(work/'Traveler-Tanmono-layout.png',dpi=150)

if __name__=='__main__':
    main()
