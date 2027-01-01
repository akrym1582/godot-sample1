# Traveler D upper-arm fitting study

This branch starts from trial consolidation #70. Use the Blender authoring
references in tools/tanmono and the optional desktop study flags below.
The trial export does not activate them.

## Geometry and measurements

The first ray intersection from the joint axis was measured on the
original posed skin, simulated surface and full rendered sleeve. Each
section has 37 directions at 5° intervals on the outward half of each arm.
Values below are medians of the 74 skin-to-sleeve radial gaps. The measure
is a one-sided clearance. Some rays reach an inner fold.

| Pose and LOD | Upper arm D → shaft fit | Elbow D → shaft fit | Forearm D → shaft fit |
|---|---:|---:|---:|
| Standing, near | 52.5 → 37.4 mm | 53.4 → 48.9 mm | 55.1 → 55.0 mm |
| Standing, far | 53.3 → 37.9 mm | 52.6 → 49.2 mm | 54.5 → 56.2 mm |
| Arm raised and folded, near | 53.2 → 43.0 mm | 44.2 → 42.0 mm | 57.2 → 46.1 mm |
| Arm raised and folded, far | 54.3 → 44.6 mm | 44.8 → 44.1 mm | 43.7 → 43.2 mm |

The closed Blender fit form put the upper-arm shaft's 99th-percentile
axis radius near 38.5 mm in four authored poses. The original native
shaft uses a 60 mm point capsule, a 66 mm edge envelope and a directional
74 mm stand-off. A test reducing only the directional plane gave a small
difference (53.3 → 52.1 mm on the far standing upper arm). Bringing all
three terms closer to the measured shaft was effective. The shaft-fit
window ramps in between normalized positions .12 and .46 and ramps
out between .71 and .96. It leaves the original cuff and lower envelope.
The smallest point radius of 42 mm still has clearance over the observed
midshaft samples. The form and these samples cannot certify every motion.

## Contact and recovery

With the full adjustment the reversal exposed a face intersection around
tick 232 (33 outer triangles near, 16 far). The lighter adjustment moved
it to tick 231 (26 near, 5 far). The simulation proxy had zero forearm
intersections at both events. The median distances from the intersecting
rendered vertices to the proxy were 27.6 and 22.1 mm in the near view.
This is evidence of a render-to-proxy gap in these folds.

Preserving room at the elbow gave zero sampled forearm intersections in
both LODs, as with D. Over the same 19 sample frames, hand/cloth triangle
counts increased from 256 to 565 near and from 78 to 168 far. This counts
overlapping triangles across all samples, including brief contacts at the
naturally open cuff. It measures neither visibility nor penetration depth.
The intentional cuff opening, its 12 sites, and lower pattern lengths
are unchanged. Sample peak edge ratio is 1.474 versus 1.474 for D.
The shaft fit passed the two-LOD 60 Hz touch replay with 550 main-replay
native steps per side. After three stress runs the mean hem drop was
293／282 mm. The retained reference was the pose after the first run.
Local concurrent captures gave sleeve step p95 near 31.5 ms and far
42.5 ms. These timings include CPU contention. No device performance
comparison or broad 30/90 Hz claim follows from this run.

## Reproduction

Build the desktop native extension as in tools/cloth/native/README.md.
Use the D flags listed there with the unchanged source manifest. For
rendered sections omit --bag-trial and run tests/sleeve_fit_sections.gd
with arguments PREFIX near (or far), the D flags and the desired study
flag. The script writes binary points and triangles, and near render
views. Use prefixes d-near, shaft-near, d-far and shaft-far so that
tools/cloth/fit_sections.py can align the captures inside Blender.

For the reversal audit use tests/cloth_transfer.gd with --bag-trial,
--both-lods and --face-audit. Run tools/cloth/face_contacts.py on the two
sample prefixes in Blender. The study flags are --fit-upper-plane,
--fit-upper-arm, --fit-upper-moderate and --fit-upper-shaft. Use only one
at a time. The narrow shaft is the candidate for visual review.

Run tools/tanmono/build-fit.sh to build the editable flat-pattern and
fitted reference. A 400 mm design bolt contains both sleeve blocks, the
body halves, front inserts and collar. Each sleeve is one 380 × 1,176 mm
sewing-line rectangle, folded at 588 mm. The shoulder and waist bridge
of the neutral form are inferred from the existing authored shape.
The Blender prototype still has visible shoulder exposure in the
outstretched pose and local bodice stretch up to 1.71×. It is a fitting
reference. D runtime garments use their original material mesh. The
native adjustments tested here are independent of this flat-cut source.

The editable source master still uses the authored 51-joint rig. The
91-bone master conversion and round-trip to near/far and D cloth data
remain open. No APK was built for this fitting branch.

## Sleeve and hakama contact follow-up

A second 60 Hz replay captured both actual weighted render meshes and
their physical proxies through idle, walking, turning, two jumps and
settling. The blue marks beside the sleeve in the rear view coincide
with actual sleeve/hakama face intersections. At standing tick 149
the original D showed 641 intersecting sleeve outer triangles, and the
shaft fit showed 639. The contact was present before narrowing the arm.
In this pose 67 physical sleeve faces also cross the displayed hakama.
These are unordered counts of distinct sleeve faces, with display
densities differing between the LODs.

The new optional --fit-skirt-clearance keeps the cloth-side allowance
already returned by the live hakama rings. D had scaled that return
by .91. The allowance now fades over the waistband region. The garment
solver, leg weights, face and bone data are unchanged. In the same near
replay the standing count changed from 639 to 200, the physical sleeve
against the displayed hakama count from 67 to 22. The stop at tick 419
changed from 288 to 141. The 19-sample forearm audit is a separate test.
Geometric counts alone cannot decide if the remaining lines are visible.

Run tests/sleeve_skirt_contacts.gd with PREFIX near (or far), the D
study flags and --fit-upper-shaft. Run the same command again with
--fit-skirt-clearance. Use --skirt-photos with a display for fixed
rear/side captures. Read each prefix in Blender with
tools/cloth/sleeve_skirt_contacts.py.

In the far standing sample the same allowance changed 186 to 56 sleeve
faces. A full allowance throughout fast movement reintroduced forearm
intersections in two reversal samples. The walking-speed version
--fit-skirt-clearance-slow keeps the same standing result and smoothly
fades the addition between 1.5 and 3.2 m/s of ground-plane travel.
This variant passed the 60 Hz 550-step near/far native replays and
settled after three runs. No forearm intersections were found in
either LOD across the 19 samples. Hand triangle counts are 413 near and
130 far. The stop sample still has 155 sleeve/hakama outer faces
intersecting at near LOD. The game draw confirms the large blue patch
near the sleeve bottom is reduced, with smaller intersections remaining.

The 60 Hz descent test passed in both jump modes with a settled wind
difference of 2.63/3.33 mm. The hakama's double-jump wind change matched D,
17.40 mm rise and 8.02 mm spread. Sleeve flare differs from D. The
double-jump case's largest single-side wind lift dropped from 176.18 to
34.70 mm. The single-jump case's largest went from 21.78 to 95.19 mm.
The current study should be reviewed in motion before adoption.
