# Shorter sleeve attachment fitting study

The garment is built from the tapered flat panels with an open mouth and
shared bodice/sleeve mid-surface, as in tanmono-remeshed-sleeve.md. In this
comparison the full 589–600 mm cut path is retained on the bodice, but
the sleeve is sewn only along the first approximately 210 mm of each
half from the crest. The later portion remains open as the bodice
underarm vent, separate from the sleeve furi. The new flat lengths are
411.59 mm on the left and 418.64 mm on the right. Positions are chosen
on real edges. Front and back halves retain their own measured lengths.

The initial upper fabric wraps around the exposed arm's actual surface
from separate front and rear directions. Rows beyond the upper wrapping
band descend under gravity in the seed and start on the outside of the
pleated hakama when the lateral probe hits it. The lit comparison retains
the existing face, hair, collar, sash and hakama. The study is an offline
projective fit with contact samples over the fabric's triangles.

| Fit | Standing intersecting skin / hakama faces | Bent intersecting skin / hakama faces | Peak edge or shear ratio |
| --- | ---: | ---: | ---: |
| Full attachment with game skin contact | 99 / 42 | 81 / 6 | 1.66 |
| Shorter attachment with wrapped placement | 106 / 36 | 91 / 0 | 1.77 |

The counts are intersecting sleeve mid-surface triangles (709 full
attachment or 680 shorter). Measured over the same two positions, the
shorter sewing line removes the previous need to add about 170–180 mm
to the pattern and reduces skirt contacts. It does not yet cover the
upper arm consistently or satisfy the local cloth-length target. The
rough fit can settle into sharp folds. Retain this stage as a comparison
only. Both runtime LODs and Tailored D continue to use the existing model.

Reproduce with the inputs used by the previous remesh study:

    OPENBLAS_NUM_THREADS=1 blender -b --factory-startup -t 3 --disable-autoexec --python-exit-code 1 -P tools/tanmono/remesh-game-sleeve.py -- WORK MARKS --face-contact --game-skin --shorter-attachment
    blender -b MASTER.blend -t 4 --disable-autoexec --python-exit-code 1 -P tools/tanmono/review-remeshed-sleeve.py -- WORK
