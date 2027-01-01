"""Compare the isolated face study to the natural-paint canonical seed."""
import json
from pathlib import Path
import sys

from check_master import geometry,skin_contract
from build import read_glb,np


def main():
    baseline,study,spans=map(Path,sys.argv[1:])
    for name in ("Traveler","TravelFar"):
        a,b=[read_glb(folder/(name+".glb")) for folder in (baseline,study)]
        contracts=[skin_contract(*pair) for pair in (a,b)]
        assert contracts[0][:3]==contracts[1][:3] and np.array_equal(contracts[0][3],contracts[1][3])
        first,last=dict(geometry(*a)),dict(geometry(*b))
        groups=json.loads((spans/(name+".glb.json")).read_text())
        allowed=np.zeros(len(first["Skin"]["POSITION"]),dtype=bool)
        for title,(part,start,count) in groups.items():
            if title.startswith(("Face  /  ","Brows  /  ")):
                assert part==2
                allowed[start:start+count]=True
        for part, attrs in first.items():
            for key, original in attrs.items():
                revised=last[part][key]
                if part=="Skin" and key in ("POSITION","NORMAL"):
                    assert np.array_equal(original[~allowed],revised[~allowed])
                elif key=="Blink":
                    assert np.allclose(original,revised,rtol=0.,atol=1.3e-7)
                else:
                    assert np.array_equal(original,revised),(name,part,key)
        changes=np.linalg.norm(first["Skin"]["POSITION"]-last["Skin"]["POSITION"],axis=1)
        assert 0<float(changes.max())<.003
        print(name,"preserved eyes, skin/lip palette, all binds and Blink; moved",sum(changes>0),"vertex positions up to",float(changes.max()*1000),"mm")


if __name__=="__main__":
    main()
