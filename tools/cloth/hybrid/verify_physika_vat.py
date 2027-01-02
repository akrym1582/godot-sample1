"""Create independent point references for Physika's official Godot VAT check."""
import argparse
import json
from pathlib import Path

import numpy as np
import physika as pk


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("take", type=Path)
    parser.add_argument("vat", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    take = pk.Take(args.take)
    meta = json.loads((args.vat / "vat.json").read_text())
    count, frames = int(meta["count"]), int(meta["frames"])
    if not meta["soft"] or not 1 <= count <= 256 * 256:
        raise ValueError("The reference renderer needs a soft VAT with at most 65536 points")
    args.output.mkdir(exist_ok=False)
    for index in (0, frames // 2, frames - 1):
        points = take.array(index, "cloth", "P", width=3)
        if len(points) != count:
            raise ValueError("VAT and take vertex counts differ")
        grid = np.zeros((256 * 256, 4), dtype=np.float32)
        grid[:count, :3] = points[:, (0, 2, 1)] * [1, 1, -1]
        grid[:count, 3] = 1.
        grid.tofile(args.output / f"{index}.bin")


if __name__ == "__main__":
    main()
