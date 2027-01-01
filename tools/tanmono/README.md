# Flat cut fitting checkpoint

Independent unfinished authoring study based on #69. No runtime resources.
Run from the repository root with Blender 4.3.2 (NumPy and SciPy), Python 3,
NumPy and SciPy. Use an empty output directory outside the repository.

    out=/tmp/tanmono-fit
    blender -b art/Traveler.blend -t 5 --disable-autoexec --python-exit-code 1 -P tools/tanmono/study.py -- "$out"
    python3 tools/tanmono/cut.py "$out"
    OPENBLAS_NUM_THREADS=1 python3 tools/tanmono/drape.py "$out"

base.blend preserves the original and adds a hidden-in-render fit shell to
20 | Measurement. It is a neutral merged envelope with estimated shoulder,
waist and boot infill. The first run had one component, Euler 2 and no open
or non-manifold edges. form.npz contains the shell and bone positions in
metres on source frames 1081, 1, 169 and 1177. The original art rig is
still 51 bones. For the next authoring pass create an editable copy with
the game's 91 bones from tools/single_humanoid/build.py and editable.py.
Match bind transforms and action poses before moving the shell and clothes.
Do not assume identical rest coordinates or rename 51 joints to claim parity.

pattern.json records a proposed 400 mm bolt, cut blocks, grain along +Y,
10 mm edge allowance, inner sewing lines in mm, seam pairs, open boundaries,
folds and welded bind indices. Dimensions are estimates for this short
costume. Curved or slanted allowance contours, lining and collar return
are not yet modeled in 3D. Each sleeve has one fold and no internal ties.
The paired cuff and hem edges share their corner. fits.npz contains four
independent quasi-static fits, not motion. fit<frame> is in mm. Use
bind[flat_index] to map each pattern face corner to a 3D vertex, retaining
the original corner UVs. Reconcile winding before solidifying. The garment
is not yet inserted into base.blend. Check sleeve/body and thigh clearance
before use. Some lower points cross the body midline. Local bodice stretch
up to 1.71x and sleeve compression are unresolved. No self-contact or
dynamic validation. Preserve the currently accepted D and hakama.

References for construction, not measurements:
- .agents/skills/island-wafuku/references/guide.md
- .agents/skills/island-body/references/guide.md
- https://khirin.rekihaku.ac.jp/en/pid/nmjh_collection/F-148-1-7.html
- https://73canvas.com/articles/yukata-sode/

## Editable upper sleeve fitting reference

From the repository root, run the following with Blender 4.3.2 and
Python with NumPy, SciPy and Matplotlib.

    bash tools/tanmono/build-fit.sh /tmp/tanmono-crown

Traveler-Tanmono-Crown.blend contains the original artist project, the
continuous measurement form, flat pattern pieces, and four welded
fitting poses. The cloth middle surface carries metre-space pattern UVs
and a separate lining modifier. The standalone pattern JSON records
matched edges, and the layout PNG shows the cutting blocks on the bolt.
The initial drape target is lowered around the upper arm with the
same pattern lengths. Cloth seam fit, bend and skin contact still need
work. This stage uses the authored 51-joint pose library. The production
Blender-to-Godot export and its 91-joint canonical skeleton remain a
separate pipeline.

## Outside sleeve recut

This independent study compares two sewn fits of the same one-piece
sleeve. The game keeps Tailored. Build the comparison with:

    bash tools/tanmono/build-outer-study.sh /tmp/traveler-outer
    # Optional second argument: an editable Traveler .blend, including the natural lip paint copy.

It saves a Blender file with both flat patterns and four welded poses
per pattern, a 400 × 1196 mm SVG sewing-line template, and matched
wearing pictures. The SVG has a 50 mm scale mark. Add allowances when
developing a physical cut from these experimental sewing lines. The 2D
JSON records grain, fold, matching seam vertices, laid-out panels and
the undeformed metric. The 3D meshes retain pattern-space UVs, each
face's `PatternPanelId` and each corner's `PatternVertexId`. Verify these
corner identities before making a physics mesh or mapping near and far
display meshes. They also survive reloading the authoring file. The
source rig is still the 51-bone rig used to fit the source poses. The
standard 91-bone source and game export can consume the material
correspondence in a separate authoring change after the fit is accepted.

Both variants keep the 380 mm sleeve mountain, the 420 mm sleeve-to-body
attachment, and the 390.6 mm opening in the flat pattern. The live cuff
measurement of Tailored uses a different projected metric. The sleeve
remains a single piece on the bolt. The curved cut absorbs up to 36 mm
within the first 168 mm of each half, varying across nine stations and
zero at both ends. The lower pouch retains its depth measured below the
altered band. Equal front and rear hem paths are sewn edge to edge
(388.6 mm after the curve, from 380.0 mm). There are no new internal ties.

The 51-bone source standing pose and seated pose (82° left and 91° right
elbow flexion) are both independently fitted against the same closed
measurement shell. Relative to the original flat pattern, the marked
right shoulder and elbow outline moved 5.9 and 6.3 mm inward in the
standing view. The forearm moved 2.5 mm outward. The standing right
sleeve intersections with the fit shell increased from 43 to 65 of 320
triangles; in the seated pose they increased from 55 to 60. These counts
sample geometric face contact with the measurement shell. They describe
neither visible skin area nor a physical penetration depth. The paired
images show exposed shoulder skin and cloth crossing the hakama at the
back. Tapering the upper band helped parts of the silhouette, but the
right elbow region did not retain enough motion ease. A representative
flat elbow diagonal shortened from 63.4 to 58.0 mm while the sewn
diagonal stretch p95 on the right seated sample rose from 1.044 to
1.073. The 380 mm folded path alone is not a sufficient fit criterion.
The static comparison did not pass the gate for Godot integration or
motion tests. Before a follow-on recut, use the seated body's outer-elbow
surface paths to redistribute that diagonal reserve and trial the sleeve
on the existing game bodice and its hakama collision shape.
