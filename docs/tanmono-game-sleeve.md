# Fitting the flat sleeve to Traveler's game bodice

This Blender comparison uses the existing 91-bone Traveler master. The
original collar, body clothing, hakama, palette, face and hair are
retained. The original sleeve is shown alongside the trial in the same
two poses. The comparison scene is isolated from the master exporter.

## Material reserve and seam

The closed measurement shell was sampled at mid-bend and on two
oblique lanes with 4 mm clearance. The marked right side had complete
coverage on all 29 ray stations per lane. At standing flexion (14.6°)
the three outside-elbow arcs were 221.6/222.9/225.4 mm. At 90° they
were 229.3/232.6/237.0 mm. The maximum paired increase of 11.63 mm
was returned to the upper bias band of the previous slimmer pattern
on each half. The two clean right-side poses supported a symmetric
cutting experiment. The left ray lanes had missing intersections or
possible branches; they do not certify the symmetric addition.

The hem and under-cuff seams are welded in the fitted panel, with separate
flat and bent coordinates. The sleeve-to-body opening is matched to
positions sampled along the boundary of the retained existing garment.
There is no production weld or LOD remesh yet. The revision after the
first render moved the root points to the real cut boundary, and added
coverage in the first two shoulder stations. The standing shoulders
look covered from the front after the revision. The bent shoulder and
back still show skin through the shirt, and the rear pouch intersects the
hakama. Static native-geometry comparison is not enough to certify motion.

| Pose | Sleeve skin shell intersections (out of 320 per sleeve), L/R | Peak fitted strain, L/R |
|---|---:|---:|
| Standing, revised | 57/64 | 1.641/1.634 |
| Elbow at 90°, revised | 37/65 | 1.559/1.637 |

These are intersections with the technical fit shell, not a count of
visible skin patches. Early fitting used approximate anchor locations;
the revised armhole still does not match the complete game boundary.
The short 3D shoulder bridge needs a true shared stitch curve with
consistent lining, then the remaining upper-sleeve material can be
allocated to accommodate that curve in two poses. Resolve these and the
back/waist contacts before any 165-site cloth rebuild. No native transfer,
motion gate or Android validation was attempted for this rejected fit.

## Repeat

Use Blender 4.3.2 and Python 3 with NumPy/SciPy. The sewing-mark NPZ
comes from Blender's `tools/cloth/export_sleeve_pattern.py`. Generate an
exact rendering part map from the original artist project using the
existing Blender exporter with `--contact-map` and an external
`--body-output`, then copy `build/Traveler.glb.json` to
`WORK/spans/Traveler.glb.json`. The script requires the matching
folded-shoulder vertex IDs from those two exports.

    blender -b MASTER.blend -t 3 --disable-autoexec --python-exit-code 1 -P tools/tanmono/game-fit-samples.py -- WORK
    python3 tools/tanmono/game-sleeve-pattern.py WORK
    OPENBLAS_NUM_THREADS=1 python3 tools/tanmono/sew-game-sleeve.py WORK WORK/pattern-near.npz
    blender -b MASTER.blend -t 3 --disable-autoexec --python-exit-code 1 -P tools/tanmono/review-game-sleeve.py -- WORK

To proceed after a visual pass, make the retained-body stitch boundary
and the sleeve root a shared seam in both display LODs. Generate a new
physical cage from the flat cloth chart and project shell and lining
through the same panel faces. Produce material areas, rest shear/bend
and length constraints, anchors and render transfers for the new topology.
Validate the new mapping with the master gate rather than assigning old
Tailored D weights to reordered vertices.
