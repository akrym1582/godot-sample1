"""Verify the local eyelid study did not change other surfaces or the rig."""
from pathlib import Path
import sys

from build import np,read_glb
from check_master import geometry,skin_contract


def main():
    prior,candidate=(Path(arg) for arg in sys.argv[1:])
    for filename in ("Traveler.glb","TravelFar.glb"):
        a,b=[read_glb(path/filename) for path in (prior,candidate)]
        first,second=(skin_contract(*sample) for sample in (a,b))
        assert first[:3]==second[:3] and np.array_equal(first[3],second[3])
        before,after=(dict(geometry(*sample)) for sample in (a,b))
        additions={}
        for name,part in before.items():
            for key,values in part.items():
                result=after[name][key]
                if name in ("Skin","Blink") and key in ("POSITION","NORMAL","Blink"):
                    assert np.isfinite(result).all()
                else:
                    assert np.array_equal(values,result),(filename,name,key)
            if name in ("Skin","Blink"):
                p,r=part["POSITION"],after[name]["POSITION"]
                distance=np.linalg.norm(p-r,axis=1)
                touched=distance>1e-7
                assert distance.max()<.0017
                assert np.all((p[touched,1]>1.592)&(p[touched,1]<1.634))
                if name=="Blink":
                    closed=p+part["Blink"]
                    revised=r+after[name]["Blink"]
                    assert np.max(np.linalg.norm(closed-revised,axis=1))<.0017
                additions[name]=[int(touched.sum()), round(float(distance.max()*1000),3)]
        print(filename,"rounded eye surface and closed keys verified",additions)


if __name__=="__main__":
    main()
