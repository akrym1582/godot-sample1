"""Verify a face-only edit against the two original packaged GLBs."""
from pathlib import Path
import json
import sys

from build import np, read_glb
from check_master import geometry, skin_contract


def main():
    baseline, candidate = map(Path, sys.argv[1:])
    spans = json.loads(Path(__file__).with_name("face_polish_spans.json").read_text())
    for asset in ("Actions.glb", "tailored-d.json"):
        assert (baseline / asset).read_bytes() == (candidate / asset).read_bytes(), asset
    for name, source in spans.items():
        old, new = [read_glb(folder / f"{name}.glb") for folder in (baseline, candidate)]
        reference, altered = (skin_contract(*model) for model in (old, new))
        assert reference[:3] == altered[:3] and len(reference[0]) == 91
        assert np.array_equal(reference[3], altered[3])
        old_parts, new_parts = (dict(geometry(*model)) for model in (old, new))
        assert old_parts.keys() == new_parts.keys()
        for part, channels in old_parts.items():
            assert channels.keys() == new_parts[part].keys()
            for channel, values in channels.items():
                result = new_parts[part][channel]
                if part not in ("Skin", "Blink") or channel not in ("POSITION", "NORMAL", "Blink", "COLOR_0"):
                    assert np.array_equal(values, result), (name, part, channel)
                    continue
                allowed = np.zeros(len(values), dtype=bool)
                for label, (group, start, length) in source.items():
                    eligible = (part == "Skin" and group == 2) or (part == "Blink" and group == 3)
                    if channel == "COLOR_0":
                        eligible = eligible and label in ("Lips  /  rouge", "Lips  /  smile", "Lip dew")
                    if eligible:
                        allowed[start:start + length] = True
                assert np.array_equal(values[~allowed], result[~allowed]), (name, part, channel)
                assert np.isfinite(result).all()
            if part in ("Skin", "Blink"):
                updated = new_parts[part]
                delta = np.linalg.norm(updated["POSITION"] - channels["POSITION"], axis=1)
                assert .001 < delta.max() < .005
                closed = 0.
                if part == "Blink":
                    closed = np.linalg.norm(updated["POSITION"] + updated["Blink"]
                                            - channels["POSITION"] - channels["Blink"], axis=1).max()
                    assert closed < .005
                print(name, part, "maximum open/closed adjustment mm",
                      round(float(delta.max() * 1000), 3), round(float(closed * 1000), 3))
    print("PASS 91 bind joints, skin weights, mesh indices, hair, outfit, cloth data and authored actions")


if __name__ == "__main__":
    main()
