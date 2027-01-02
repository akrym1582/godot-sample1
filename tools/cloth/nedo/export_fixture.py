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
    parser.add_argument("--one-sleeve", action="store_true")
    parser.add_argument("--motion-scale", type=float, default=1.)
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
    if args.one_sleeve:
        if not sleeve:
            parser.error("--one-sleeve requires sleeves")
        length=len(panels[0]["rest"])
        start,surface=start[:length],surface[:length]
        pins=[i for i in pins if i<length]
        faces=[indices[i:i+3] for i in range(0,len(indices),3)]
        indices=[i for face in faces if max(face)<length for i in face]
    if not 0.<=args.motion_scale<=1.:
        parser.error("--motion-scale must be between zero and one")
    def mix(a,b):
        return [x+(y-x)*args.motion_scale for x,y in zip(a,b)]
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
        pin_field="pins" if sleeve else "hakama"
        limb_field="arms" if sleeve else "legs"
        radii = (.043,.032,.026) if sleeve else (.075,.055)
        def capsules(frame):
            groups=frame[limb_field][:1] if args.one_sleeve else frame[limb_field]
            result=[(limb[i],limb[i+1],r) for limb in groups for i,r in enumerate(radii)]
            if sleeve:
                result.append((*frame["torso"],.119))
            return result
        first=frames[0]
        initial_capsules=capsules(first)
        for frame in frames:
            for i in pins:
                line(*mix(first[pin_field][i],frame[pin_field][i]))
            line(len(initial_capsules))
            for (a,b,r),(a0,b0,_) in zip(capsules(frame),initial_capsules):
                line(*mix(a0,a),*mix(b0,b),r)

if __name__ == "__main__":
    main()
