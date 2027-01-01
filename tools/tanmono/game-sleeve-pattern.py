"""Draft symmetric elbow reserve for the game-bodice sleeve trial."""
import argparse
import json
from pathlib import Path
import numpy as np

from cut import cut


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("stage",type=Path)
    args=parser.parse_args()
    out=args.stage
    measured=json.loads((out/"elbow.json").read_text())

    # The user's marked side has complete ray coverage in both poses.
    # Carry its extra wrap length symmetrically and report incomplete
    # contralateral measurements instead of filling missing rays.
    lanes={pose:measured[pose]["Right"] for pose in ("stand","bend")}
    if any(q["hits"]!=q["stations"] for rows in lanes.values() for q in rows):
        raise ValueError("Marked side does not have a complete exterior elbow path.")
    reserve=max(b["length_mm"]-a["length_mm"] for a,b in zip(lanes["stand"],lanes["bend"]))
    # Reinstate previously removed depth along the arm's bias lines.
    # Shape the added portion only around the outer elbow; preserve the
    # folds, sleeve-to-body attachment, continuous cuff and lower bag.
    recipe=cut(.07,outer_cut=True)
    original=np.asarray(recipe["mm"],dtype=float)
    adjusted=original.copy()
    for k,(piece,col,row) in enumerate(recipe["grid"]):
        if not piece.startswith("Sode") or row==0:
            continue
        station=np.interp(col,[0,1,2,3,4,5,6,7,8],[0.,.08,.65,1.,.9,.52,.20,.05,0.])
        band=min(1.,abs(row)/4.)
        adjusted[k,1]+=np.sign(row)*reserve*station*band
    recipe["mm"]=adjusted.tolist()
    recipe["game_elbow"]={"reserve_mm":reserve,"source":"right outside shell, complete 3 rays",
                          "left_missing_rays":any(q["hits"]!=q["stations"] for pose in measured for q in measured[pose]["Left"])}
    for seam in recipe["seams"]:
        changed=[np.linalg.norm(np.diff(adjusted[np.asarray(seam[side])],axis=0),axis=1).sum() for side in ("a","b")]
        if seam["name"].startswith("Sode"):
            if abs(changed[0]-changed[1]) > .0001:
                raise ValueError("Changed matching sleeve edge lengths")
            seam["mm"]=float(changed[0])
    (out/"sleeve-pattern.json").write_text(json.dumps(recipe,ensure_ascii=False,indent=1))
    print("Measured extra outer-elbow travel added per half",round(reserve,2),"mm")


if __name__=="__main__":
    main()
