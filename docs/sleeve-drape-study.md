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
