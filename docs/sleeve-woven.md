# Woven Free sleeve

Traveler · Free sleeve (Woven) starts in Motion Lab and in the standard island game. The seven earlier choices remain in their original order around the model selector, including Traveler · Free sleeve with the 0.31 material and solver. Game test uses the selected registration when that registration supports gameplay. The lab-only Soft and Sleeve choices show the Woven game target. Back to game keeps the active island and its outfit.

The new preset uses the original Free sleeve attachments, sleeve cut, mesh, 91-bone body and animation catalog. At sprint speed the local constraints in 0.31 can take several substeps to carry tension from the sewn edge through the panel. The cloth can temporarily extend much farther than the resting pattern permits. Woven adds a slack long-range tension limit measured from the sewn corner along adjacent links in the resting cage. Local quad area bounds and a bend response beyond ordinary curvature guide the shape during large deformations. They distribute corrections by inverse mass and apply most of the correction to the stored sample as well, limiting an artificial rebound. Existing contact runs after the new corrections. The upper sleeve also carries most of each seam and contact position correction into its previous sample. At a held pose this prevents contact projection from adding spurious velocity.

The underarm transfer averages short local ripples between neighboring columns and still takes its main shape from the simulated sheet. Alternating procedural ridges and geometric face-normal lighting have less weight on the Woven sleeves. This can soften the appearance of a crease when the underlying mesh still folds sharply. The actual sewn tip of the cuff uses a local copy of the wrist contact and gravity support. The surrounding loose facing keeps the Free sleeve transfer.

## Editing and testing

The `traveler-woven-sleeve` collection in `art/cloth/TravelerCloth.blend` contains independently editable copies of the inertial proxies with the same sewing topology. Its pocket settings specify a mass ratio of 1.18, damping of 9.5 per second, wind gain of 0.55, and bend response coefficient of 0.36 in the Godot adapter. These are model parameters. In the inertial solver the uniform pocket mass ratio scales the wind acceleration. Gravity is shared and the relative mass along the pocket is set by the existing depth gradient. The bend, tension and damping responses also contribute to the appearance. The preset represents a somewhat heavier woven cloth without assigning a specific textile or lab-measured material constants. The remaining garment parts use their existing inertial material settings.

```sh
blender -b art/cloth/TravelerCloth.blend --python-exit-code 1 -P tools/cloth/export_profile.py -- /tmp/cloth-profiles
godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 near 6 /tmp/free-fabric.jsonl
godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 near 7 /tmp/woven-fabric.jsonl
```

Use matching physics and frame-rate arguments of 30 or 90 for the other rates, and `far` for the lower-detail mesh. The trace contains the same island input sequence for both profiles, a grid-area and diagonal-fold sample, and 256 neighboring triangle pairs from each of the rendered lower pocket and upper gusset selections. Each pair records its smaller triangle-to-rest area ratio. A pair is marked without an angle if either triangle collapses or has less than 4% of its rest area. Count these pairs separately. Area and angle statistics describe these samples. Use `tests/sleeve_hold.gd` and `tests/sleeve_rotation.gd` to compare backward hanging and response to rotation independently.
