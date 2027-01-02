"""Convert the cloth study driver into a plain NeDO CPU benchmark input."""
import argparse
import math
import json
from pathlib import Path


def read_json(path):
    return json.loads(path.read_text())


def norm(v):
    return math.sqrt(sum(x*x for x in v))


def pattern(a, b, c):
    ab, ac = ([y-x for x, y in zip(a, p)] for p in (b, c))
    width = norm(ab)
    offset = sum(x*y for x, y in zip(ab, ac)) / width
    height = math.sqrt(max(0., norm(ac)**2 - offset**2))
    if height < 1e-5:
        raise ValueError("Degenerate material triangle")
    return 0., 0., width, 0., offset, height


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("drivers", type=Path)
    parser.add_argument("cloth", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--clip", default="Female1Turn")
    parser.add_argument("--region", choices=("sleeves","hakama"), default="sleeves")
    args = parser.parse_args()
    driver = read_json(args.drivers)
    frames = driver["clips"][args.clip]
    sleeve = args.region=="sleeves"
    start = frames[0]["start" if sleeve else "hakama"]
    indices = driver["faces" if sleeve else "hakama_faces"]
    pins = driver["pinned"] if sleeve else list(range(24))
    panels = read_json(args.cloth)["panels"]
    surface = ([p for panel in panels for p in panel["cut"]["metric"]["material"]]
               if sleeve else driver["hakama_rest"])
    pin_set = set(pins)
    with args.output.open("w") as stream:
        def line(*x):
            print(*x, file=stream)
        line(len(start), len(indices)//3, len(frames), driver["fps"])
        for i, p in enumerate(start):
            line(*p,int(i in pin_set))
        for j in range(0,len(indices),3):
            a,b,c = indices[j:j+3]
            line(a,b,c,*pattern(surface[a],surface[b],surface[c]))
        for frame in frames:
            for i in pins:
                line(*frame["pins" if sleeve else "hakama"][i])
            groups = frame["arms" if sleeve else "legs"]
            radii = (.043,.032,.026) if sleeve else (.075,.055)
            capsules = [(limb[i],limb[i+1],r) for limb in groups for i,r in enumerate(radii)]
            if sleeve:
                capsules.append((*frame["torso"],.119))
            line(len(capsules))
            for a,b,r in capsules:
                line(*a,*b,r)

if __name__ == "__main__":
    main()
