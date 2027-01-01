"""Measure triangle intersections in the 60 Hz sleeve-to-hakama replay."""
from pathlib import Path
import sys
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from face_contacts import records, tree

def main(prefix):
    print("tick,outer_cloth_skirt,proxy_cloth_skirt,outer_cloth_skirt_proxy")
    for sample in sorted((p for p in prefix.parent.glob(prefix.name + ".*") if p.suffix[1:].isdigit()),
                         key=lambda p: int(p.suffix[1:])):
        cloth, indices, cage, cage_indices, skirt, skirt_faces, tube = records(
            sample,"f3 i3 f3 i3 f3 i3 f3"
        )
        faces=[]
        for row in range(8):
            for col in range(24):
                a,b=row*24+col,row*24+(col+1)%24
                faces += [[a,b,b+24],[a,b+24,a+24]]
        outer=indices[(indices%2==0).all(axis=1)]
        skirt_index = tree(skirt, skirt_faces)
        skirt_proxy = tree(tube, np.array(faces))
        cloth_index = tree(cloth, outer)
        cloth_proxy = tree(cage, cage_indices)
        def count(a,b):
            return len({i for i,_ in a.overlap(b)})
        print(sample.suffix[1:],count(cloth_index,skirt_index),
              count(cloth_proxy,skirt_index),count(cloth_index,skirt_proxy),sep=",")

if __name__=="__main__":
    main(Path(sys.argv[-1]))
