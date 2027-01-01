"""Measure the live cuff opening from the native 60 Hz replay."""
from pathlib import Path
import csv
import sys

import numpy as np

sys.path.insert(0,str(Path(__file__).resolve().parent))
from inspect_transfer import records


def opening(points, limb):
    wrist = limb[2]
    axis = limb[2]-limb[1]
    axis /= np.linalg.norm(axis)
    x = np.cross(axis, [0, 0, 1])
    if np.linalg.norm(x)<.001:
        x = np.cross(axis,[0,1,0])
    x /= np.linalg.norm(x)
    basis = np.column_stack((x,np.cross(axis,x)))
    q = (points-wrist) @ basis
    nxt = np.roll(q,-1,axis=0)
    edge = nxt-q
    area = abs(.5 * np.sum(q[:,0]*nxt[:,1] - q[:,1]*nxt[:,0]))
    lengths = np.linalg.norm(edge,axis=1)
    def signed_distance(point):
        delta = point-q
        t = np.clip(np.sum(delta*edge,axis=1)/np.maximum(lengths**2,1e-12),0,1)
        distance = np.linalg.norm(delta-edge*t[:,None],axis=1).min()
        crossing = ((q[:,1]>point[1])!=(nxt[:,1]>point[1]))
        a = q[crossing]
        b = nxt[crossing]
        inside = np.sum(point[0] < a[:,0]+(point[1]-a[:,1])*(b[:,0]-a[:,0])/(b[:,1]-a[:,1])) % 2
        return distance if inside else -distance
    # Projected tip distances are conservative because the palm and cuff
    # occupy different axial offsets. Keep the test observations separate
    # from the actual skin/cloth face audit.
    palm = (limb[3:]-wrist) @ basis
    return (lengths.sum()*1000, area*10000, signed_distance(np.zeros(2))*1000,
            min(signed_distance(p) for p in palm)*1000,
            np.linalg.norm(points-np.roll(points,-1,axis=0),axis=1).sum()*1000)


def main(prefix):
    points, = records(prefix,"f3")
    writer = csv.writer(sys.stdout)
    writer.writerow(["tick","side","projected_perimeter_mm","projected_area_cm2",
                     "wrist_axis_clearance_mm","projected_palm_min_mm","world_perimeter_mm"])
    for block in points.reshape(-1,20,3):
        tick,side,size = block[0].astype(int)
        assert size==12
        writer.writerow([tick,side,*[round(value,4) for value in opening(block[8:],block[1:8])]])


if __name__=="__main__":
    main(sys.argv[1])
