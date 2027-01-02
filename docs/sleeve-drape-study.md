# Local contact and free-fold study

Tailored D remains the standard solver and model. The two diagnostic flags
are independent. Build the native libraries and prepare the project using
`bash scripts/prepare-d.sh` before using either flag.

- `godot -- --fitted-sleeve-arm` compares tapered upper-arm and forearm
  contacts. The taper follows the actual Traveler standing arm sections
  along the bones, with a conservative allowance around the shoulder and
  elbow. The same profile drives the capsule, cloth-edge contact, the
  upper-arm/forearm plane and the moving forearm sweep. The cuff, hand
  sweep, hakama and scabbard keep their existing contact rules.
- `godot -- --relaxed-sleeve-fold` reduces the rest-fold correction on
  fully mobile lower-pocket hinges and bend chords outside the cuff.
  Edge and shear rest lengths, area and reach limits, sewn supports and
  the closed pocket with its open cuff are unchanged. The radius study
  and the fold study can be run together.

Replay the actual island input with the following command. The replay
checks the native backend, sprint, reversal, the two jump impulses,
settling and the existing open-cuff/recovery limits. Add `--face-audit`
to save a skin/cloth contact sample and use `tools/cloth/face_contacts.py`
in Blender to count actual intersecting triangles.

```sh
godot --headless --fixed-fps 60 --script tests/cloth_transfer.gd -- \
  near build/sleeve-fold 60 --both-lods --relaxed-sleeve-fold
```

## PC comparison at 60 Hz

Both sleeves' rendered width at 1.20 m after two seconds in the fixed
standing pose was 644 mm in Tailored D, 637 mm with the arm-contact
change, 619 mm with the free-fold change, and 637 mm with both changes.
The crease study showed 516 / 619 / 742 / 813 mm at heights
1.29 / 1.20 / 1.11 / 1.02 m, compared with D's 524 / 644 / 750 /
812 mm. That narrowed the upper silhouette while preserving the lowest
measured cross-section. The arm-contact change narrowed the first-step
upper width from 502 to 468 mm at 1.29 m, but most of that difference
dissipated. The result still depends on the shape of the worn pocket.

In the same 19 near-view samples around run, reversal, double jump and
landing, the D / fold-only / arm-only / combined forearm intersection
totals were 8 / 0 / 5 / 0. Hand totals were 171 / 187 / 332 / 490.
The fold-only hand peak was 71 triangles compared with 46 in D.
Nine matched near-view samples gave 1,991 vs 1,699 intersecting
sleeve-triangle frames against the skinned hakama, with an increase at
the sampled double-jump frame. Counts include transient grazing and
do not measure depth or screen visibility.

The fold-only comparison passed near and far native runs and repeated
stop recovery. It raised the maximum material edge ratio from 1.51 to
1.56 in the replay. In the separate descent check, the most responsive sleeve rose 7.72 mm
in the single-jump far-view run, below the existing 8 mm requirement.
The stock run gave 13.25 mm. Both produced the same 19.67 mm hakama lift
and 7.46 mm width response. A gentler local 55% bend trial instead
exceeded the post-landing residual limit (20.34 mm vs 14 mm). The
35% flag remains useful as an isolated comparison candidate;
the ARM skin patch and combined version showed substantially more hand
contact. None of these alternatives is a replacement for the standard
configuration. Android, performance under matched load, and penetration
depth against the scabbard have not been measured in this study.

## Local upper-arm tests

The upper sleeve has a separate contact guide from the cuff and pouch.
In Tailored D the upper contact plane imposes a minimum of about 71 mm
from the local arm axis, and the last arm contact pass uses a 74 mm
radius. The bare standing upper arm's sampled p95 radius was about
32–33 mm. That contact guide explains much of the first-step flare.
It does not explain all of the settled width.

These optional flags localize tests to the upper sleeve. They can be
enabled independently, with Tailored D still the default.

- `--fitted-upper-sleeve` blends the stock guide toward a tapered
  52–43 mm upper-arm capsule in the outer upper band. It applies the
  same blend in the native point, edge and moving-face contacts.
- `--upper-sleeve-predrape` also tests a revised worn 3D fold in that
  band. It uses the new worn pose for the local bend guide. The 2D cut,
  material edge lengths, stitch paths and area targets are retained.
- `--upper-sleeve-flex` tests less resistance to closing the shoulder
  and elbow fold without removing material length, shear, area or
  reach constraints. Only mobile points outside the cuff are in scope.

With the same pose and near render mesh, the cross-section widths were
measured on the rendered vertices within 16 mm of each listed height.
Widths span both sleeves, in millimeters.

| Upper sleeve test | First solve at 1.29 m | Settled at 1.29 m | Settled at 1.20 m | Settled at 1.02 m |
| --- | ---: | ---: | ---: | ---: |
| Skinning alone | 454 | 454 | 529 | 747 |
| Tailored D | 502 | 524 | 644 | 812 |
| Local contact | 458 | 513 | 638 | 812 |
| Predrape only | 502 | 522 | 642 | 812 |
| Contact and predrape | 457 | 512 | 634 | 813 |
| Contact and flex | 463 | 490 | 607 | 794 |

After two seconds, local contact alone improved the upper width by
11 mm and essentially preserved the lowest sampled width. Combining
it with fold flexibility widened the differences, but also narrowed
the lower pouch by 18 mm. Moving the worn shape alone changed the
settled upper widths by only 2–3 mm, so pre-draping with the same cut
and constraint network cannot account for the flare at equilibrium.

Run the fixed 60 Hz island comparison and the independent natural
descent check after `bash scripts/prepare-d.sh`:

```sh
godot --headless --fixed-fps 60 --script tests/cloth_transfer.gd -- \
  near build/sleeve-crown 60 --both-lods --face-audit --fitted-upper-sleeve
godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- \
  --fitted-upper-sleeve
```

The two checks measure different forms of recovery. With local contact
alone, the descent test passed. The sleeve hem residual was 3.8 mm for
the single jump and 6.5 mm for the double jump, versus 10.4 and 5.0 mm
for D. The hakama's measured downward-airflow response was identical.
In the restart-and-stop stress sequence, however, the local-contact
sleeve mesh had 60–78 mm RMS and one side hung about 29 mm higher than
its own first stationary reference. Treat those figures as a shape
difference after repeated motion, separate from the descent-hem test.

In 19 near rendered reversal/jump samples, actual intersecting forearm
triangle counts were 8 for D and 0 for each combined or contact-only
variant. Hand counts were 171 for D, 234 for contact alone, 315 for
contact plus predrape and 222 for contact plus flex. These sums count
triangle occurrences across sampled frames. An open cuff can normally
touch the hand, and these samples give neither penetration depth nor
continuous contact coverage. In nine matched near frames, intersections
with rendered hakama triangles totaled 1,991 for D, 2,024 for contact
plus predrape and 1,763 for contact plus flex. Neither forearm nor
hakama intersections were sampled on an Android handset.

Contact plus predrape failed the near double-jump descent/recovery
gate (14.7 mm residual and 95.9 mm peak additional sleeve rise).
Contact plus flex ran the native backend on both LODs through a full
11 m/s reversal and two jump impulses, but raised the far single-jump
sleeve by as much as 85.7 mm compared with 13.3 mm for D. Its maximum
material edge ratio rose from 1.510 to 1.557. The comparison keeps the
stock runtime and all three flags for research. The best stable local
change is small enough in the settled view that it is not a replacement
for improved distribution of length and folds across the upper panel.

The contact-only replay also passed at fixed main-loop cadences of
30 and 90 FPS with physics held at 60 Hz, on both LODs. Each replay
reached 11 m/s, reversed, jumped twice, and settled, with peak material
edge ratio 1.512 in all four samples. These are headless PC timing
checks. Changing the production physics rate itself to 30 or 90 Hz was
rejected by the existing model-registry guard.

### Interaction with corrected finger motion

A separate Motion Lab comparison ran the same corrected animation
library from PR #72 through Tailored D and the local-contact variant.
All three clips used the same duration and 60 Hz physics with active
native panels in both LODs. Over 40 matched poses per LOD, the
near forearm/sleeve triangle occurrences were 118 for Tailored D and
127 for local contact. The far totals were 48 and 50. Hand/sleeve
occurrences more than 25 mm from either cuff ring were 56 and 46 near,
and 11 and 13 far. Frames taken two seconds after the end had zero
sampled intersections for all clips and variants. The local-contact
variant reduced continued resting motion for Forward roll, but
increased it for the two gestures. These results separate the
hand-retargeting benefit from changes to the upper-sleeve contact guide.

## Folded upper sleeve on the original material — PC research only

The starting point is the editable 91-bone master. Its paired display mesh
uses bind positions that already include Tailored D's local fitting offsets.
Changing only the 165-point folded cage on each side leaves a second,
competing reference shape in that surface. The study keeps all intrinsic
edges, triangle areas, supports, cuff geometry, opening, lower hem, material
coordinates, skin weights, transfer IDs, gravity, damping and solver settings.
It uses the earlier optional upper-arm contact taper. There are no new pins.

The upper band uses 39 mobile points per sleeve. A least-squares fit trades
off proximity to the arm, avoiding added tension, and retaining a folded
chord. The 30 mm parameter is a maximum inward displacement of this guide,
not a body measurement. Local backoff keeps both reference triangles'
signed projected areas above 32% of the original (before rounding). This
guard matters: without it three reference faces rotated past 90 degrees.
The resulting fold chords, dihedrals and local spacing guides change. One
section had 404 mm of material, a 309 mm dressed path and a 277 mm study
path. These are open arcs between ring columns 5 and 15, not circumferences.
Neither the shortening of a spatial chord nor the bend guide removes fabric.
The optional trim experiment actually changes material lengths and cut area
and lost up to 3.7% of longitudinal/diagonal length. Do not import that
experiment as an unchanged-cut variant.

For the matched test the eight skin coefficients, including the five
far-view rebind overrides, carry the cage displacement into the reference
position of each outer/lining pair. This is a change to the exported bind
offsets in the cloth contract. The game GLBs themselves remain unchanged.
The unmodified contract and source master stay in place.

### Reproduce in a disposable checkout

Use Blender 4.3.2, Godot 4.8, NumPy 2.3.5 and SciPy 1.17.0. To replicate
the hand interaction, overlay only the corrected clips from PR 72 in both
runs. The external motion resource SHA-256 was
`d3f765a20d05a9f10bfb9b23df1741e1a1edb86f7b9d20c8cc034ca4af9cac64`.
Keep the controls and experiment on the same bank.

```bash
set -eu
git restore --source=3fb80c3acc737800b7d13635eeee096e900ef2b1 -- motion_lab/ExternalMotions.res motion_lab/catalog.json
bash scripts/prepare-d.sh
work=$(mktemp -d)
mkdir "$work/control" "$work/fold"
export OPENBLAS_NUM_THREADS=1
python3 tools/cloth/tuck_study.py art/game-master/tailored-d.json "$work/panel.json" 30 --guard --pair
blender -b art/Traveler-Game-Master.blend --disable-autoexec --python-exit-code 1 \
  -P tools/cloth/tuck_master.py -- "$work/panel.json" "$work/Paired.blend" --paired
bash tools/single_humanoid/export-master.sh "$work/Paired.blend" "$work/export"
cmp "$work/panel.json" "$work/export/tailored-d.json"
for file in Actions.glb Traveler.glb TravelFar.glb; do
  cmp "art/game-master/$file" "$work/export/$file"
done
cp panel/bag.json "$work/stock.json"
trap 'cp "$work/stock.json" panel/bag.json' EXIT
for mode in control fold; do
  flags=()
  if [[ $mode == fold ]]; then
    cp "$work/panel.json" panel/bag.json
    flags+=(--fitted-upper-sleeve)
  fi
  dir="$work/$mode"
  godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- "${flags[@]}"
  godot --headless --fixed-fps 60 --script tests/cloth_transfer.gd -- near "$dir/replay" 60 --both-lods --face-audit "${flags[@]}"
  blender -b -P tools/cloth/face_contacts.py -- "$dir/replay"
  godot --fixed-fps 60 --script tests/tuck_sections.gd -- "$dir" "${flags[@]}"
  godot --fixed-fps 60 --script tests/tuck_roll.gd -- "$dir" "${flags[@]}"
  for lod in far near; do
    mkdir "$dir/$lod"
    if [[ $lod == near ]]; then flags+=(--near-single); fi
    godot --fixed-fps 60 --script tests/tuck_motion.gd -- "$dir/$lod" res://panel/bodies res://panel/sleeve.gdextension "${flags[@]}"
  done
done
python3 tools/cloth/tuck_audit.py "$work/control/replay" "$work/fold/replay"
```

The 342-tick video sequence takes every third tick at 20 fps. Near is a
single jump, far a double jump. The independent seven-second replay tests
the same double jump and reversal in both LODs. To isolate transfer, omit
both `--pair` and `--paired`. To reproduce the smaller reference-only fold,
use 18 instead of 30 and omit the contact flag.

### Observations

At fixed 60 Hz in the no-wind island pose, total drawn width in millimeters
across both sleeves within 16 mm of each height was:

| case | first 1.29 m | settled 1.29 | 1.20 | 1.11 | 1.02 |
| --- | ---: | ---: | ---: | ---: | ---: |
| D | 502 | 524 | 644 | 750 | 812 |
| 18 mm fold only | 509 | 517 | 639 | 753 | 806 |
| 18 mm trimmed pattern plus taper | 463 | 507 | 635 | 756 | 802 |
| guarded 30 mm fold plus taper | 468 | 490 | 630 | 759 | 804 |
| same physics, matched display | 458 | 479 | 593 | 735 | 800 |

No sampled standing forearm intersections in either D or the matched
version. At the cuff, the hand touched 24 vs 28 outer triangles. The
19 near replay samples had 8 vs 0 forearm and 171 vs 41 hand occurrences.
Nine hakama samples gave 1,991 vs 1,914, including an increase from 504
to 579 at tick 233. The 420-tick peak material ratio increased from 1.510
to 1.525. In the 19 sampled frames the p95 ratio was 1.064 vs 1.062.
Against the original D display bind, the worst short edge was 1.19 mm
to 25.85 vs 22.73 mm at tick 255. The number of exterior triangles
below 10% of reference area increased from 390 to 440 of 352,754.
This tiny display edge is not a measure of material extension.

The single/double landing residuals were 10.35/5.04 mm for D and
4.93/8.75 mm for the study. Hem lift and widening of the hakama were
identical. After repeated reversal and jump recovery, the study had
55/40 mm whole-panel RMS differences from its own first rest, with
307/296 mm of vertical drop and both cuffs open. This is distinct
from the incremental descent-force residual.

In Motion Lab, the 40 poses per LOD of the three corrected hand clips
gave 118 vs 123 near and 48 vs 46 far forearm occurrences. Roll tick 32
had 42 vs 67 near. Near hand contacts outside the 25 mm rim neighborhood
increased from 56 to 69, far from 11 to 24. All six final two-second
samples had zero. Counts measure triangle occurrences, not exposed skin
area or depth. The bend through the roll is still problematic, including
contact through the cloth wall. A narrower static upper shape does not
justify replacing D in the app. Android and real-time handset performance
are untested for this fold.

In sequential 420-tick PC headless runs without the extra contact audit,
the logged sleeve-step p95 (near/far) was 12.74/14.84 ms for D and
10.69/11.59 ms for the paired fold. Full observed inter-tick p95 was
59.47/61.58 vs 41.17/49.32 ms. Shared machine load varied, so these
observations give no evidence of a guaranteed speedup or a 60 fps
budget. Both variants used 60 Hz simulation time, 570 native steps per
side through each main sequence, reached 11 m/s and recovered.

The rendered sequence shows a slightly closer upper sleeve, the free
pouch extending briefly behind the arm at reversal (about 1.75 s), and
a return to a downward hang after landing. The cuff and hanging panel
do not become rigid. Some sharp edges and a point near the wrist remain.
The next issue is folding and contact against a deeply flexed arm, not
another reduction of overall radius. Diagnose roll ticks 32 and 40
against the moving elbow, wrist and mouth before accepting any new cut.
The paired research contract SHA-256 is
`a108089f15777c43e21b3bf2168b96c1f20f5bdbcf104c48f1d2654f36a4dcac`.

### Forward roll follow-up

The current D and matched fold were viewed at front, oblique and rear
angles with the same corrected hand motion. At tick 32 the new near
contacts lie on the right forearm, mainly around upper cage sites 101,
81 and 86. The proxy itself intersects eight faces at that instant,
up from two. Skin is briefly visible through the cloth wall away from
the cuff; the issue is also present on stock D. At tick 40 the near
forearm totals match, with hand contacts just beyond the opening still
higher in the new variant. At tick 209, two seconds after playback
ends, neither the material proxy nor the rendered outer surface has a
sampled arm or hand intersection in either LOD. The visible pouch hangs
again. Some rearward pointed shape remains during the island reversal.

An asymmetric elbow relief pass is available with `--elbow-ease`.
It restores some space in right upper-arm ring stations 2–5 and
rebuilds both cages and paired display offsets. The control, matched
fold and local relief were replayed on the same Forward roll at 60 Hz.
At tick 32 the near visible forearm counts were 42, 67 and 104. The
far counts were 15, 15 and 38. The local relief failed the comparison
despite returning to zero two seconds after the clip. The review
candidate stays the original matched fold without the relief flag.
Runtime defaults do not use these research assets.
