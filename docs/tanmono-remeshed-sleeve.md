# Welded flat sleeve on the game bodice

This isolated Blender fitting study replaces the two sleeves with the
slim flat panels from the earlier tanmono study. The existing game collar,
hakama, sash, accessories and rig are retained. The comparison uses the
canonical near mesh in two posed stills. The original column is the
91-bone Blender master with the current outfit, without replaying D
physics. The slim column is the earlier flat sleeve with its independently
fitted attachment. The last column replaces it with a shared mid-surface.

## Cutting and sewing

The authoring export supplies the bodice's unlined triangular mid-surface
and marked sleeve attachment endpoints. The new cut follows existing
edges from each endpoint to the shoulder crest. Removing adjacency along
the two paths yields exactly three connected pieces. Only the bodice
piece enters the rebuilt garment. The old offset liner on this part
is replaced with a 0.94 mm Solidify layer on the shared mid-surface.

The tapered pattern's former 420 mm attachment is too short for this
game bodice. The neutral sewing lines measure 600.17 mm on the left
(45 existing vertices) and 589.30 mm on the right (46). This allowance is
drafted into the flat root first and tapered out before the forearm.
The mapped lengths agree within 0.006 mm between standing and the tested
elbow pose. The fine shoulder points are assigned to their actual arc
positions on the flat edges. The sleeve's first strip is remeshed to those
points and references the same vertex IDs as the bodice. Sleeve fold,
wrists and furi remain separate marked parts of the cut. The previous
elbow allowance is retained.

This gives a continuous shoulder seam and preserves much of the slimmer
front silhouette. A connected seam alone did not solve the rear placement:
the sleeves still intersect the visible arm, and cloth meets or crosses
the hakama. The first fitting uses an approximate obstacle projection.
The two contact probes additionally use nearest Blender triangles and
sample inside cloth triangles. The second probe includes nearby triangles
of the actual arm skin, since the measurement form alone does not match
the rendered arm closely enough in this pose.

| Fit | Standing arm/skin and hakama triangles | Bent arm/skin and hakama triangles |
| --- | ---: | ---: |
| Approximate vertex projection | 156 / 140 | 131 / 82 |
| Triangle samples against fitting form | 120 / 41 | 108 / 4 |
| Triangle samples plus rendered arm contact | 99 / 42 | 81 / 6 |

Each count is a sleeve triangle intersecting the named mesh, out of 709
sleeve triangles. This is a mid-surface test and does not measure the
on-screen area of exposed skin. The last fit also has localized strain
up to 1.66× its flat rest edge or shear length. The render confirms
skin coming through the rear upper-arm cloth and an inward crease of
the pouch against the skirt, even though the shoulder seam itself no
longer has disconnected borders.

## Reproduce

Generate the measured poses, slim pattern and previous pose fit following
[tanmono-game-sleeve.md](tanmono-game-sleeve.md). Use them as inputs with
the exact near sewing-mark NPZ. The fitter writes a separate mesh/flat
mapping NPZ and a JSON report. Blender 4.3.2 with NumPy/SciPy was used.

    OPENBLAS_NUM_THREADS=1 python3 tools/tanmono/remesh-game-sleeve.py WORK MARKS
    blender -b MASTER.blend -t 4 --disable-autoexec --python-exit-code 1 -P tools/tanmono/review-remeshed-sleeve.py -- WORK

For the triangle-contact comparisons, stage the same inputs in an
independent directory and run the fitter with Blender's Python:

    OPENBLAS_NUM_THREADS=1 blender -b --factory-startup -t 3 --disable-autoexec --python-exit-code 1 -P tools/tanmono/remesh-game-sleeve.py -- WORK MARKS --face-contact

Add `--game-skin` to include the rendered arm. Run the same review
script against that directory. In the Blender scene, enable
`08 | Cut panels and sewing-line dimensions` to inspect the paper
pattern. The posed shared surface's sleeve faces also carry the draft in
the `Flat cloth metres` UV layer.

This is a quasi-static projective fit with two collision probes.
There was no successful visual gate for real-time export. Both the near
and far runtime bindings remain on the prior D model. Before
regenerating either LOD, confirm that the back of the tapered panel can
wrap the actual upper arm while giving the loose pouch room beside the
skirt. Take the same three-view stills before testing movement.
