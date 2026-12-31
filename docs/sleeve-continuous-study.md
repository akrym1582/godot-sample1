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
