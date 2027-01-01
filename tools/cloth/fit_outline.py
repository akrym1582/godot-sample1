"""Fold the outside of the fitted sleeve without taking out material length."""

import argparse
import json
from pathlib import Path

import numpy as np

from fit_cuff import smooth


def fit(panel, side, inset):
    rest = np.array(panel["rest"])
    delta = np.zeros(len(rest))
    toward_body = -1 if side == 0 else 1
    # The perspective contour runs from column 10 at the shoulder to
    # columns 8–9 above the cuff. The peak moves across the continuous
    # cloth, so there is no crease introduced along a single grid line.
    shoulders_to_cuff = (0, .52, .84, 1, 1, 1, .91, .56, 0)
    for row, (ring, weight) in enumerate(zip(panel["rings"], shoulders_to_cuff)):
        crest = 10 - min(1.75, max(0, row - 2) * .38)
        for column, node in enumerate(ring):
            if node < 0 or panel["cuff"][node] or panel["pin_sites"][node] >= 0:
                continue
            band = 1 - smooth(.55, 4.25, abs(column - crest))
            delta[node] = max(delta[node], inset * weight * band)
    rest[:, 0] += toward_body * delta
    panel["rest"] = rest.round(8).tolist()
    return int(np.count_nonzero(delta > .001))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--inset-mm", type=float, default=24.)
    args = parser.parse_args()
    if not 0 < args.inset_mm <= 30:
        parser.error("Use a positive lateral inset of at most 30 mm.")
    data = json.loads(args.source.read_text())
    if data["cut_revision"].get("crown_inset_mm") or data["cut_revision"]["take_in"] != .12:
        raise ValueError("Start from the unmodified Tailored study.")
    for side, panel in enumerate(data["panels"]):
        print("sleeve", side, "moved physical sites >1 mm:", fit(panel, side, args.inset_mm * .001))
    data["cut_revision"]["outer_fold_inset_mm"] = args.inset_mm
    args.destination.write_text(json.dumps(data, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
