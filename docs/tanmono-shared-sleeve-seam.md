# Shared sleeve attachment on the 91-bone master

The independently fitted flat sleeve left a gap at the bent shoulder.
This stage preserves the original contiguous Silk surface, including the
welded bodice-to-sleeve boundary and both sides of the lining. It
transfers the tapered flat pattern's remaining cross-grain take-up
(after restoring the measured outer-elbow reserve) to the free outer
sleeve using D's paired render IDs and material station weights.
No faces are deleted. The two sides of each lining pair move together,
and both sides of a shared seam have the same vertex index. The 96
transition pairs remain in the original deforming bodice. This
preserves the authentic opening boundaries, rather than covering
exposed skin or immobilizing the shoulder.

The two posed corrections are shape keys in a separate Blender study
on the existing rig. This is a material-guided fit of the existing
liner and shell, not a fully remeshed and dynamically sewn flat panel.
Its narrowness is moderate: maximum displacement about 14 mm. The
standing and 90° bend images keep shoulder coverage, natural cuffs and
the original collar, bodice and hakama. The free pouch has no triangle
intersections with the hakama in these two stills, including after the
small outward-only contact pass against the actual pleated skirt.
The fitting shell's geometry overlaps went from 494 to 494 sleeve
triangles at rest, and 479 to 483 on flexion, out of 37,106 tested
sleeve faces. This separately tracks intersections with the technical
fit shell rather than shoulder visibility or penetration depth.
Lengths of the existing display edges, relative to the same posed
baseline, had a 95th-percentile change under 0.13%; some individual
edges still stretch up to 1.31×. Near LOD only.

Do not use this fit as a drop-in replacement for the runtime D mesh.
Before dynamic evaluation, reconcile the flat chart with the existing
165 physical sites per side, regenerate the bind transfer and relaxed
shape data for both LODs, and check that the places with concentrated
edge stretch or shell overlap resolve. The old approved Tailored
remains available and the canonical Blender master stays untouched.

## Repeat

Generate the pose and cut data as in
[tanmono-game-sleeve.md](tanmono-game-sleeve.md), then run:

    blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/tanmono/shared-sleeve-seam.py -- WORK STAGING --skirt-contact
    blender -b MASTER.blend --disable-autoexec --python-exit-code 1 -P tools/tanmono/review-shared-sleeve.py -- WORK STAGING

Both scripts read immutable source meshes; the Blender result verifies
the actual pose-space correction after skinning.
