"""Continuous head surface with local feature displacements in head units."""
from math import cos, sin, tau, exp, sqrt
from body import grid, loft, SKIN, INK


def face(p):
    h = 1/p.heads
    # chin to crown. Width, front radius and sagittal offset vary independently.
    profile = [(0,.055,.09,-.14),(.05,.17,.21,-.06),(.14,.28,.31,0),
               (.26,.345,.38,.027),(.41,.39,.426,.05),(.55,.4,.446,.071),
               (.69,.396,.434,.079),(.8,.353,.398,.08),(.9,.279,.31,.08),
               (.97,.158,.18,.08),(1,.024,.028,.08)]

    def section(z):
        for i,(a,b) in enumerate(zip(profile, profile[1:])):
            if z <= b[0]:
                t = (z-a[0])/(b[0]-a[0])
                prev = profile[max(0,i-1)]
                nxt = profile[min(i+2,len(profile)-1)]
                def smooth(k):
                    left = (b[k]-prev[k])/(b[0]-prev[0])
                    right = (nxt[k]-a[k])/(nxt[0]-a[0])
                    return (a[k]+(b[k]-a[k])*t*t*(3-2*t)
                            +(b[0]-a[0])*t*(1-t)*((1-t)*left-t*right))
                r,f,c = map(smooth,(1,2,3))
                return r*(1+(p.jaw-1)*max(0,1-z/.43)), f, c

    def relief(x,z):
        def bump(cx,cz,w,t):
            return exp(-((abs(x)-cx)/w)**2-((z-cz)/t)**2)
        return (.034*bump(p.spacing,.47,.105,.072)-.031*bump(.17,.57,.14,.046)
                -.032*bump(.21,.365,.105,.075)-.038*bump(0,.225,.127,.06)
                -.029*bump(0,.11,.1,.064)-p.nose*(.045*bump(0,.423,.048,.114)
                +.079*bump(0,.331,.055,.046)+.023*bump(.048,.315,.035,.022)))

    def world(x,y,z):
        return x*h, y*h, 1-h+z*h

    def surface(x,z,lift=0):
        r,f,c = section(z)
        return world(x,c-f*sqrt(max(0,1-(x/r)**2))+relief(x,z)-lift,z)

    rows = []
    for i in range(81):
        z = i/80
        r,f,c = section(z)
        row = []
        for j in range(128):
            a = tau*j/128
            x = r*sin(a)
            y = c-f*cos(a)+relief(x,z)*min(1,max(0,cos(a)*4))
            row.append(world(x,y,z))
        rows.append(row)
    grid("Head",rows,SKIN,True,True)

    def ribbon(name, point, color):
        grid(name,[[point(i/16,edge) for i in range(-16,17)] for edge in (-1,-.5,0,.5,1)],color)

    for d, side in [(1,".L"),(-1,".R")]:
        loft("Ear"+side, [(1-h+z*h,d*.386*h,.037*h,w*h,t*h) for z,w,t in
            [(.31,.014,.026),(.36,.042,.052),(.46,.057,.064),(.504,.031,.043)]])
        def eye(u, v):
            return surface(d*(p.spacing+u*.092),.46+.01*u+v*.042*(1-.96*u*u),.006)
        ribbon("Sclera"+side, eye, "fff4da")
        for name, radius, depth, color, shift in [
            ("Iris",.039,.011,"135058",0), ("Pupil",.023,.016,"070913",0),
            ("Glint",.009,.021,"ffffff",.012)]:
            ribbon(name+side, lambda u,v: surface(d*p.spacing+u*radius-shift,
                .46+shift+v*radius*sqrt(1-.999*u*u),depth),color)
        ribbon("Lid"+side, lambda u,v: surface(d*(p.spacing+.096*u),
            .46+.01*u+.042*(1-u*u)+v*.008,.013),INK)
        ribbon("Brow"+side, lambda u,v: surface(d*(p.spacing+.098*u),
            .56+.028*(1-u*u)+v*.012*(1-.7*u*u),.007),INK)
    ribbon("Mouth", lambda u,v: surface(.105*u,.206+p.smile*u*u+
           v*.008*(1-.9*u*u),.006),"612530")
