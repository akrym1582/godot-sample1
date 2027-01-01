# Continuous sleeve study

The opt-in `--continuous-sleeve-study` runs on Rounded hem in a debug build. The existing Woven and Rounded profiles and the ordinary startup are comparison entries. The human skeleton, motion library, outfit meshes and hakama solver are shared.

Each sleeve is reduced to 125 simulation points. The authored sleeve attachment, wrist opening and free opening identify the material boundaries. Farthest-point sampling follows the garment's edge graph; collapsed triangles keep that topology in the proxy. Both LODs' existing shell and lining vertices bind to the same three surface points within each material pair. The native skin frame drives the sewn edge. Near-arm and cuff corrections act on the same simulated surface as the free sleeve. The original arm transforms are never mixed into the mapped rendered triangles. The attachment and contact approximations are deliberately limited to the sleeve.

The solver uses rest lengths for stretch and weaker cross-triangle links for bending. A few material pairs that are distant along the sheet but close in space act as unilateral separation constraints near the existing folds. The wrist support can slide. The hakama envelope comes from the live skirt cross-section. Contact yields along loaded edges and the final extension pass removes excess length. Upper arm contact has a separate small correction because pulling the material tight can otherwise drive the arm through a thin collision mesh.

This is still a study. The anchor transition and expected layer thickness should be confirmed in the draw mesh. Checking only the simulated material bounds can miss a rendering fold. Edge sample, worst examples, continuous motion, contact and CPU cost all affect whether the study is suitable for a phone candidate.

## Rebuild the local binding

From the project root with Blender 4.3.2, Godot 4.8, NumPy and SciPy:

```sh
mkdir -p build/sleeve-source
blender -b --factory-startup --disable-autoexec art/Traveler.blend \
  --python-exit-code 1 -P tools/cloth/export_sleeve_pattern.py -- build/sleeve-source
godot --headless --fixed-fps 60 --script tests/sleeve_surface_source.gd -- build/sleeve-source
python tools/cloth/bind_sleeve_surface.py build/sleeve-source build/sleeve-source/check.json
cmp build/sleeve-source/check.json avatar/cloth/traveler-continuous-study.json
```

The authoring copy uses named sewing vertices and exact shell/lining pairs. `Panel` on the Lite source contains zeroed labels, so the extractor finds the sleeve from the marked seam plane and the connected component at the opening. The lightweight LOD follows the original simplification order before Solidify. The Godot rest export verifies the modeled surface matches the actual draw vertices.

## Exercise the island

```sh
godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- \
  60 near 8 build/continuous-sleeve.jsonl --continuous-sleeve-study
python tools/cloth/sleeve_strain.py avatar/cloth/traveler-woven-shaped.json build/continuous-sleeve.jsonl
godot --fixed-fps 60 --script tests/sleeve_surface_reel.gd -- \
  near build/continuous-reel --continuous-sleeve-study
```

Repeat with `far` or matching 30 or 90 Hz for the other conditions. The capture locks the requested LOD and uses a side and rear camera with matched human poses, movement and lighting. The trace retains actual material and draw edge positions. Native storage and the old rig regression remain available for comparison. The CPU figure covers the experimental sleeve step under the tested desktop load and does not establish mobile frame rate.

## Arm contact follow-up

The [first continuous surface draft](https://github.com/akrym1582/godot-sample1/pull/55) preserves the original solver for direct comparison. Both drafts use the same debug flag and the Rounded hem selection. The ordinary profiles, skin meshes and physics for hakama are shared.

The follow-up bounds arm, forearm and hand capsules once per frame and tests each nearby material edge once per substep. The closest segment points detect an edge crossing even when both endpoints lie outside the capsule. Edge and directional arm corrections share their active normals with the length limit, which keeps most of each length correction tangent to the contact. The scabbard can oppose an arm correction on its side of the body. The subdivisions switch with descent and rotation. The raw descent signal sets the subdivisions while the airflow toggle controls the aerodynamic force.

At 60 Hz in a local headless sprint, the far geometry's solver time went from 48.97 ms to 21.01 ms at p95. A separate earlier near run of the first draft reached 58.28 ms. Sampled far fitted-transition strain stayed similar at p95 (1.262 to 1.294 times the rest edge length). The highest ratio during sprint fell from 2.043 to 1.792, while the highest ratio during reversal went from 2.078 to 2.185. Far sprint triangle pairs below 25 percent of rest area dropped from 161 to 68 out of 9,216. Use the same scene, rate, flags and machine load for timing comparisons.

At reversal tick 233, a sample of 300 lower-sleeve render triangles per LOD intersected the skin 17 and 5 times in far and near geometry in the first draft. The follow-up recorded zero in both samples, with 11 intersections with the hakama in far and one in near geometry. The same comparison reel around 4.80 seconds showed more of the forearm outside the sleeve opening. That exposure does not count as a triangle intersection. The walking pocket is still narrow, and folds and garment overlap remain during the reversal. On this evidence the follow-up stays PC-only and experimental.

The descent probe reads the simulated sleeve hem relative to the sewn edge and retains the existing limits for pressure effects and landing recovery:

```sh
godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- \
  --rounded --continuous-sleeve-study
```

Single and double jump keep the skirt response and player trajectory. In the measured double jump, sleeve recovery residual fell from 23.85 mm to 0.86 mm at the same 14 mm test limit. This is a local comparison and does not test every fall height. Full face contacts are still missing in the follow-up, and the current software timing leaves little budget for additional collision tests. A production candidate needs to preserve the sleeve opening around the forearm throughout the sweep, as well as test contact against the actual rendered garment and keep the folds visually stable.

## Sliding opening study

To compare the next prototype in a desktop debug build, pass both `--continuous-sleeve-study` and `--sleeve-opening-study`, then select Rounded hem in Motion Lab or Game test. Passing only the continuous-study flag still uses the #56 solver. The regular app keeps its existing profiles.

The current opening is oblique. Its marked vertices span roughly 152 and 168 mm along the two forearms in the evaluated rest pose. The exporter measures each route from the sewn line to that opening on both the original Blender surface and the reduced material graph. Shared axial movement of the opening is bounded to 44 mm toward the elbow and 14 mm toward the hand. When even that slide cannot respect the common available lengths, individual opening points yield to the material limits. The rest of the panel keeps its own gravity, momentum, material links and contact. The trial removes the wrist-relative downward guide and the arm-relative point tether from the loose material.

The straight-line support distance alone exceeded the full-resolution pattern allowance by about 108 mm at the worst measured jump pose. The sampled walking pose was within the allowance. These are geometry limits of the present character, pose and cloth, including the existing numerical allowance. They are separate from the apparent length of the silhouette on screen. Adding a tighter attachment without reworking the cut can move the deformation to the short edges next to the collar.

The full opening trial follows the forearm better in the reversal and the pocket falls more vertically during landing. The most stretched sampled proxy edge still grew from 39.8 to 145.1 mm. The desktop footage also shows the opening wrapping up over the forward hand and a brief shoulder gap. The trial remains a design comparison. An alternative that left the distal part of the rim unsupported increased the worst ratio to 4.28 and curled the lip into a visible pointed flap in the reversal.

Existing desktop and Android regression workflows exercise the ordinary profiles and the original continuous study. The new option is evaluated separately with the existing fabric and descent tests without relaxed assertions:

```sh
godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- \
  60 far 8 build/opening-study.jsonl --continuous-sleeve-study --sleeve-opening-study
godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- \
  --rounded --continuous-sleeve-study --sleeve-opening-study
```
