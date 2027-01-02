"""Optional private Physika 0.6.0 CPU bake of the same recorded sleeve cages."""
import argparse
import json
from pathlib import Path

import numpy as np
import physika as pk


def z_up(points):
    data = np.asarray(points)
    return data[..., (0, 2, 1)] * [1, -1, 1]


def capsule(endpoints, radius):
    a, b = z_up(endpoints)
    direction = (b-a)/np.linalg.norm(b-a)
    axis = np.array([0., 1., 0.]) if abs(direction[0]) > .8 else np.array([1., 0., 0.])
    u = np.cross(axis,direction)
    u /= np.linalg.norm(u)
    v = np.cross(direction,u)
    sections = [(a,t) for t in (-1.49,-.83,-.39,0.)]+[(b,t) for t in (0.,.39,.83,1.49)]
    ring = np.arange(8)*np.pi/4
    radial = np.cos(ring)[:,None]*u + np.sin(ring)[:,None]*v
    return np.vstack([center+radius*(np.sin(t)*direction+np.cos(t)*radial) for center,t in sections])


def capsule_faces():
    indices = []
    for i in range(56):
        j = i//8*8+(i+1)%8
        indices.extend([(i,j,j+8),(i,j+8,i+8)])
    indices.extend((0,i+1,i) for i in range(1,7))
    indices.extend((56,56+i,57+i) for i in range(1,7))
    return indices


def audit_pins(frames, pins):
    topology=np.asarray(capsule_faces())
    for index, frame in enumerate(frames):
        points=z_up(frame["pins" if index else "start"])[pins]
        bodies={"torso": capsule(frame["torso"],.119)}
        for side, arm in enumerate(frame["arms"]):
            for segment, radius in enumerate((.045,.032,.026)):
                bodies[f"arm{side}:{segment}"]=capsule(arm[segment:segment+2],radius)
        found=[]
        for name, vertices in bodies.items():
            a,b,c=vertices[topology].transpose(1,0,2)
            normal=np.cross(b-a,c-a)
            normal/=np.linalg.norm(normal,axis=1)[:,None]
            normal*=np.where(np.sum((a-vertices.mean(axis=0))*normal,axis=-1)<0.,-1.,1.)[:,None]
            distance=np.max(np.sum((points[:,None,:]-a)*normal,axis=-1),axis=1)
            for vertex, depth in zip(pins,distance):
                if depth<0.: found.append((round(float(depth)*1000.,2),vertex,name))
        if found:
            print("PIN_PROXY",index+1,sorted(found),flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("driver", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--clip", default="Female1Turn")
    parser.add_argument("--frames", type=int, default=0, help="Run a prefix for a short smoke test.")
    parser.add_argument("--vat", type=Path)
    body = parser.add_mutually_exclusive_group()
    body.add_argument("--omit-colliders", action="store_true", help="Diagnostic only; removes all body contact.")
    body.add_argument("--omit-torso", action="store_true", help="Diagnostic only; keep the two arms.")
    parser.add_argument("--pin-audit", action="store_true", help="Report enclosed pin targets without baking.")
    args = parser.parse_args()
    source = json.loads(args.driver.read_text())
    frames = source["clips"][args.clip][:args.frames or None]
    pins = source["pinned"]
    if args.pin_audit:
        audit_pins(frames,pins)
        return
    scene = pk.Scene(fps=source["fps"])
    start = z_up(frames[0]["start"])
    targets = z_up([frame["pins"] for frame in frames])[:,pins,:]
    targets[0] = start[pins]
    topology = np.reshape(source["faces"], (-1,3))
    sleeves = scene.mesh("Traveler sleeve cages",start,topology,convex=False)
    scene.cloth(sleeves,material="cotton",pins=pins,pin_targets=targets,
                self_distance=.003,thickness=.004)
    if not args.omit_colliders:
        for side in range(2):
            for segment,radius in enumerate((.045,.032,.026)):
                poses = [capsule(f["arms"][side][segment:segment+2],radius) for f in frames]
                limb = scene.mesh(f"arm {side} segment {segment}",poses[0],capsule_faces(),convex=False,static=True)
                scene.collider(limb,dict(enumerate(poses,1)))
        if not args.omit_torso:
            poses = [capsule(f["torso"],.119) for f in frames]
            torso = scene.mesh("torso",poses[0],capsule_faces(),convex=False,static=True)
            scene.collider(torso,dict(enumerate(poses,1)))
    scene.bake(args.output,frames=len(frames),threads=3)
    take = pk.Take(args.output)
    print("PHYSIKA_CPU_RESULT",take.manifest.get("cloth_device"),len(take.array(len(frames)-1,"cloth","P",width=3)))
    if args.vat:
        take.export(args.vat)
        print("PHYSIKA_VAT_PASS",args.vat)


if __name__ == "__main__":
    main()
