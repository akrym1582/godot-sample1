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
