# Sleeve opening and local upper-arm fit

This desktop study starts from the upper-arm and hakama-contact comparison.
It keeps the two 165-site continuous sleeve pockets, 12 sites around
each open cuff and the support IDs. Optional flags require the native
D checkout. A trial package continues to ignore the study.

## Geometry

The generator takes in the existing material spread at the cuff, fades
the change into the preceding transverse ring and keeps the lower seam
and root. It separately updates the dressed geometry, measurements,
area, mobility, hinge chords and graph lengths. Both rendering layers
retain the same original material correspondence, with a separate
reference for transfer. The opening constraint and hand collision radii
are unchanged. No new pins or ties were added.

The most promising variant combines a 12% facing adjustment with up to
10 mm of local upper-arm recutting. This preserves the root seam and
lower pouch. The material perimeter at the two openings changed from
474.19/477.00 to 418.14/421.77 mm. These are the stitched lines on the
material spread before a pose, not the projected aperture of the moving
mesh. The projected opening measured across the same touch replay
changed from 432.3 to 386.3 mm median perimeter and 122.0 to 99.1 cm²
median area. The projected wrist-axis clearance's fifth percentile went
from 29.7 to 27.5 mm, and the fast turn alone from 29.4 to 24.7 mm.
Projecting palm tips in the same plane can place them outside the rim
because the tips and folded rim are at different depths. Evaluate
actual intersection and motion alongside those numbers.

## Comparison

| Near, median clearance | Previous fit | Sleeve opening only | Sleeve opening and upper arm |
|---|---:|---:|---:|
| Standing upper arm | 38.8 mm | 41.7 mm | 39.3 mm |
| Standing elbow | 50.5 mm | 52.3 mm | 47.4 mm |
| Standing forearm | 44.1 mm | 41.5 mm | 51.8 mm |
| Bent upper arm | 44.6 mm | 43.2 mm | 41.4 mm |
| Bent elbow | 44.1 mm | 41.0 mm | 45.9 mm |

Standing upper-arm p95 went from 56.6 to 52.7 mm. The new fit is a local
silhouette change. Some forearm and elbow directions became wider.
At tick 149 visible-surface sleeve/hakama intersections went from
200 to 300 near, and from 56 to 93 far, on the same low-speed contact
profile. Original D measured 641 near at that tick. For the same
post-landing sample the count changed from 155 to 133 near. The
garment contact issue remains visible in some poses.

Near/far game input replay passed at 60 Hz, with 550 native steps
per sleeve per LOD, 11 m/s reversal, two launches and three recoveries.
Hem drops after the repeated motion were 304.7/284.2 mm. The peak
material edge ratio was 1.506 (previous 1.471). On the repeated standing
reference, RMS differences were 29/53 mm. No rendered forearm
intersections were counted at 19 reversal/jump/landing samples per
LOD. Near hand-face count was 55 versus 413 for the previous fit.
The 7% intermediate variant intersected the forearm at tick 232.
The 12% opening-only variant failed single-jump wind recovery at
18.92 mm versus a 14 mm limit. Adding the upper-arm recut passed
both wind cases at 4.89/7.14 mm and retained the 17.40 mm hakama rise
and 8.02 mm spread of the double-jump case. Sleeve flare changes with
the different fit. No Android runtime or physical device test in this
study.

## Reproduce

Run from the repository root, replacing OUTPUT with a clean work area.
The first call with the same inputs produces the same bytes as the
tracked study asset.

    python3 tools/cloth/fit_cuff.py art/cloth/pocket.json OUTPUT/pocket.json --take-in .12 --upper-inset-mm 10
    blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/cloth/cuff_blender.py -- OUTPUT/Cuffs.blend art/cloth/pocket.json art/cloth/pocket-cuff-tailored.json

Use the D options in tools/cloth/native/README.md with
--fit-upper-shaft --fit-skirt-clearance-slow --cuff-fit-tailored.
Alternative facing study flags are --cuff-fit-light, --cuff-fit-mild
and --cuff-fit-strong. To capture opening measurements add --cuff-audit
to tests/cloth_transfer.gd and pass PREFIX.cuff to cuff_clearance.py.
Use --face-audit with face_contacts.py for actual skin/sleeve faces.
The Blender file contains paired material and dressed panels with
seam, cuff and support vertex groups. The separate tanmono source
supports a matching flat-facing design experiment via
tools/tanmono/cut.py OUTPUT --cuff-takein .07. That flat-pattern
experiment still has fit problems and is not an input to the D
runtime study. The 91-joint authoring master and its export round trip
are a separate deliverable.

## Sleeve crown take-up

The optional `--cuff-fit-crown` study keeps the 12 cuff sites and shoulder
seam from Tailored. It moves the upper fabric around its marked top fold,
tapering out along the panel and around the arm. The bottom pocket is
outside the adjustment. The 14 mm input moves 29 sites per sleeve by
more than 1 mm, with an 11.2 mm largest shift after tapering. Reproduce it
with the Tailored generator command above plus `--crown-inset-mm 14`.

Using identical poses in the 60 Hz D native touch replay, the dressed
near upper-arm outward clearance at rest changed from 39.3 to 37.2 mm
(median). In four walk, raised arm and bent-arm samples, the upper-arm
95th percentile went from 77.5 to 68.1 mm near and 75.5 to 66.0 mm far.
The live cuff's projected perimeter median was 386.3 vs 383.2 mm and
its projected area was 99.1 vs 99.3 cm². These are projection
measurements of the deformed opening. The two static cuff patterns
are identical.

The repeated 11 m/s starts, reversals and double jumps pass the native
replay checks in both LODs. Maximum measured native edge/rest ratio is
1.555 vs 1.506 for Tailored. A sleeve remains higher after the final
rest, with its measured drop changing from 284.2 to 248.2 mm. The face
audit after reversal finds 11 outer sleeve triangles intersecting
the forearm at ticks 232 and 233 near and six at 233 far. Tailored
has zero forearm intersections in the 19 sampled ticks. Captured
motion shows a briefly less even fold at the turn; the crown fit
is a comparison, gated on restoring coverage and recovery.

A second run halved the crown input to 7 mm while keeping the same
cuff. It still returned only 251.8 mm of final drop on that sleeve
and increased the worst sampled reversal forearm contact to 71 faces
near and 26 far at tick 233. Its maximum edge/rest ratio was 1.561.
Taking in the crown less did not fix the reversal contact. Tailored
remains the fallback for this comparison while the crown's motion
ease and contact path are investigated.
