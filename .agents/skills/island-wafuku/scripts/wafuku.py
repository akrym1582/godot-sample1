"""Visual pattern study, with an unrolled overlap, open cuffs and layered edges."""
from math import sin, cos, pi, tau
from body import grid, loft, mesh

TEAL = "10434b"
GOLD = "da8736"
INDIGO = "171932"


def dress(p):
    if p.outfit == "base":
        return
    coat = p.outfit == "haori"
    skirt = p.outfit in ("hakama","haori")
    # Negative angle starts on the wearer's left panel, ends under it on the right.
    def shell(outer):
        rows, trim = [], [[],[]]
        bottom = .39 if outer else (.46 if skirt else .054)
        levels = [(bottom,.162,.136,.46),(.49,.132,.11,.53),
                  (.585,.115,.097,.60),(.65,.122,.102,.55),
                  (.71,p.shoulder+.023,.11,.32),(.75,p.shoulder+.02,.091,-.06),
                  (.773,.098,.071,-.35),(.795,.052,.055,-.69)]
        if skirt and not outer:
            levels[:2] = [(bottom,.128,.104,.46),(.49,.126,.105,.53)]
        for z,w,b,over in levels:
            if outer:
                over = -.37
                w += .033
                b += .04
                z += .009
            def point(t, lift=0):
                a = -over+t*(tau+2*over)
                # First turn is the outer layer. Keep the underlap inside.
                offset = .011*(1-t)+lift
                folds = max(0,.53-z)*.009*cos(12*a)
                return ((w+offset+folds)*sin(a),-(b+offset+folds)*cos(a),z)
            rows.append([point(j/80) for j in range(81)])
            for k in (0,1):
                trim[k].append([point(k+(1-2*k)*j*.00056/w,.003) for j in range(6)])
        name = "Haori" if outer else "Kimono"
        grid(name,rows,INDIGO if outer else TEAL,thickness=.0017)
        for k in (0,1):
            grid(name+(".Under" if k else ".Top"),trim[k],
                 "49374b" if outer else "f4d799",thickness=.0015)
        for d,side in [(1,".L"),(-1,".R")]:
            # Loft a hanging pouch, then close the distal edge only below the cuff.
            sleeve = []
            for i in range(13):
                t = i/12
                x = p.shoulder*.79+(.382-p.shoulder*.79)*t
                top = .778-.012*t
                low = top-p.sleeve-.012*t
                b = .061-.014*t
                if outer:
                    x += .008
                    top += .012
                    low -= .018
                    b += .018
                sleeve.append([(d*x,y*b,z) for y,z in [
                    (-.72,.675),(-1,.72),(-.79,top-.013),(0,top),(.79,top-.013),
                    (1,.72),(.72,.675),(.62,low+.018),(0,low),(-.62,low+.018)]])
            grid(name+".Sleeve"+side,sleeve,INDIGO if outer else TEAL,True,False,.002)
            end = sleeve[-1]
            mesh(name+".Seam"+side,[end[i] for i in (0,6,7,8,9)],[(0,1,2,3,4)],
                 INDIGO if outer else TEAL,thickness=.0018)
    shell(False)
    if coat:
        shell(True)
        tie = []
        for i in range(-16,17):
            x = i*.004
            z = .686+abs(x)*.36
            y = -.16+.018*(i/16)**2
            tie.append([(x,y+.004*cos(j*tau/10),z+.004*sin(j*tau/10)) for j in range(10)])
        grid("Tie",tie,GOLD,True,True)
    if skirt:
        rows = []
        for z,w,b in [(.043,.191,.159),(.18,.178,.149),(.46,.151,.134),(.576,.14,.122)]:
            row = []
            for j in range(120):
                a = tau*j/120
                crease = (.58-z)*.019*((j%8)/7-.5)
                row.append(((w+crease)*sin(a),-(b+crease)*cos(a),z))
            rows.append(row)
        grid("Andon",rows,INDIGO,True,False,.002)
    for name,low,high,w,b,col in [
        ("Obi",.559,.64,.145,.127,GOLD),("Cord",.593,.604,.148,.13,"ad3932")]:
        grid(name,[[(w*sin(t*tau/64),-b*cos(t*tau/64),z)
                    for t in range(64)] for z in (low,high)],col,True,False,.002)
    if not coat:
        loft("Knot",[(.555,0,.128,.053,.031),(.604,0,.139,.085,.042),
                     (.666,0,.125,.068,.035)],GOLD)
