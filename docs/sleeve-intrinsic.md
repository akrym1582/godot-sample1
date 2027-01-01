# Intrinsic sleeve comparison

Offline diagnostic on the 92 mm spread cut. Keep the existing Woven registration as the product default. Use the same desktop Rounded entry as [the fitted comparison](sleeve-cut.md), adding `--intrinsic-study` to its two flags. No human rig, collision model, gameplay, source Blender file, solver rate or approved profile changes.

## Reproduce

Run the [cut preparation](sleeve-cut.md#edit-or-recreate) first. It preserves the original vertex IDs through the spread keys, fitted neutral surface and two draw LODs.

```sh
w=build/sleeve-source
python3 tools/cloth/intrinsic_sleeve.py "$w" "$w/intrinsic.json" "$w/routes.jsonl"
cmp "$w/intrinsic.json" art/cloth/intrinsic.json
flags="--continuous-sleeve-study --sleeve-cut-study"
for mode in fitted intrinsic; do
  if [ "$mode" = intrinsic ]; then flags="$flags --intrinsic-study"; fi
  godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 far 8 "$w/$mode.jsonl" $flags
done
```

The fitted run fails its existing peak limit. Run both and retain both outcomes. The optional route input includes 107 game poses. The printed deficits are in mm before numerical tolerances or forearm slide. Negative means slack. The elbow waypoint is a 66 mm radius estimate. Discrete edge paths can overestimate available cloth between arbitrary points. The probe does not certify collision-free reach.

## What changes

The 250 existing simulation sites are sampled by their original Blender IDs. The 431 triangle areas and structural lengths come from the spread mesh on this same coarse topology. Both sides of the visible cloth still share weights. No new sleeve seams or attachments are introduced. For reach to the supported rim, use the shorter route from the full and reduced spread graphs. The opening crown keeps its center and uses a rigid fit to preserve its intrinsic spacing. For example, two old right support sites spanned 72.74 mm even though their source chord is 26.48 mm. The arc cannot respect both distances when those points are pinned.

The standing pose still supplies initial placement, the fold bending links, shading frame and contacts. A projected edge has a slack interval from the shorter of dressed and material chords up to the material chord. A one-sided area projection handles excess area without inflating a fold. These constraints are approximate. A coarse triangle does not resolve the shape of a fold inside it. This test deliberately leaves the arm, scabbard and hakama response in place.

## Decision

The measured paths now fit the estimate. The minimum reserve via the elbow is about 24 mm left and 88 mm right. At tick 255 of the far 60 Hz test the original 40.75 mm draw edge (transition pair 181) still measures 140.05 mm, down from 231.59 mm. The two incident areas change from 1369/439 to 271/517 square mm. The 197.21 mm simulated edge at the same instant falls to 122.10 mm. The renderer still shows a trailing wedge and the reversed sleeve bunches at the hand. The resting right proxy depth increases from 221 to 284 mm at the first recorded pose. A lower ratio with changed reference lengths is insufficient for acceptance. This remains a rejected comparison.
