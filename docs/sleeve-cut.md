# Spread cut comparison

This is a **rejected desktop experiment** stacked on the sliding-opening study. The measured stretch exceeds the existing test limit. Woven stays the default. The 91-bone character, 72 motions, other selectable clothing profiles and hakama solver are unchanged. There is no phone build of the cut.

## Edit or recreate

In Blender 4.3.2 append the single collection from `art/cloth/SleeveCut.blend` alongside the original at frame 1081. Its only object is the evaluated middle surface of the kosode with a 0.94 mm Solidify lining. It retains the named point attributes Sodetsuke, Sodeguchi, Furi, Sodeshita and Sodeyama. It is an editable geometry reference without another rig or animation set. Set both ease keys to zero to see the original, then turn on just one. The stored choice is 92 mm.

The sleeve attachment is unchanged. 38% of the allowance develops over the shoulder-side area and 62% near the elbow. The lower panel receives 40% of the extension, and the inner bottom corner moves inwards. The cuff stays open, the return under the attachment is open and the bottom stays sewn. The left bottom spans 375 to 425 mm across the spread view, the right 378 to 428 mm. Sleeve drop remains about 588 mm. These are modeled dimensions, not fabric specifications.

First run the source and binding commands in [the original study](sleeve-continuous-study.md#rebuild-the-local-binding), including the binder, which now records the original shell IDs. From the project root:

```sh
w=build/sleeve-source
# Optional reconstruction from the original. Writes a separate collection to build.
blender -b --factory-startup --disable-autoexec art/Traveler.blend --python-exit-code 1 -P tools/cloth/cut_sleeve.py -- "$w"
# Substitute "$w/SleeveCut.blend" for a fresh reconstruction.
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/cloth/read_sleeve_cut.py -- art/cloth/SleeveCut.blend "$w"
godot --headless --fixed-fps 60 --script tests/sleeve_cut_routes.gd -- near "$w/routes.jsonl" --continuous-sleeve-study
for width in 0 55 92; do
  python3 tools/cloth/sleeve_cut_binding.py "$w" "$w/cut.json" --trace "$w/routes.jsonl" --ease "$width"
done
python3 tools/cloth/fit_sleeve_cut.py "$w" "$w/cut.json"
python3 tools/cloth/sleeve_cut_binding.py "$w" "$w/cut.json" --trace "$w/routes.jsonl" --check-fit
cmp "$w/cut.json" art/cloth/spread-cut.json
```

Use the generated binding in `art/cloth/spread-cut.json` for an edited key. The collection is outside the normal export. Blender file serialization can differ across saves. The comparison checks the JSON.

## What the measurements mean

For 107 poses the route probe estimates a path via a point 66 mm from the elbow axis toward the attachment. It compares that length against shortest distances on triangle edges. This is a fit diagnostic, not a skin geodesic or a collision guarantee. Positive values are shortages. With the original spread shape the upper left rim needed about 79 mm extra. With 55 mm ease it still needed 27 mm. With 92 mm ease the upper rim cleared the estimate by 8 mm or more. Forcing the whole rim to follow the forearm would still fall short by 47 mm on the right during a jump.

The existing authored standing shape and spread are not isometric. Some corresponding proxy chords differ by a factor of 5.4. The fitter transfers the relative cut change with an edge-length solve regularized toward the standing shape, its local curvature and its sub-2 mm detail edges. It keeps both sides of each shell pair together. Far samples use four neighboring original surface points. Both LODs retain their existing bindings and shading normals. The upper cuff has six and five sliding samples. The material over the arm receives a tapered transport based on spread height. The lower panel receives none. No new collision forces are added.

The fit loses much of the extra path when converted into the standing shape. At high reach the upper-right elbow estimate again exceeds the fitted full path by 64 mm and the reduced path by 101 mm. Even though the initial fit has no opposing triangle normals, the lower lip takes excess strain during motion. A single draped chord length cannot encode the reserve in a folded piece of fabric. A future rebuild would need the intrinsic panel metric and fold edges retained through remeshing and LOD generation.

## Inspect

Select Rounded hem in Motion Lab using both flags below. The entry probe switches to far detail and enters Game test. The normal workflow remains on the previously registered profiles. Run these experimental checks separately, including failing checks:

```sh
flags="--continuous-sleeve-study --sleeve-cut-study"
godot --headless --fixed-fps 60 --script tests/sleeve_cut_lab.gd -- $flags
godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- --rounded $flags
for lod in near far; do
  godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 "$lod" 8 "build/cut-$lod.jsonl" $flags
  godot --fixed-fps 60 --script tests/sleeve_surface_reel.gd -- "$lod" "build/cut-$lod" $flags
done
```

At 60 Hz both detail levels exceeded the existing 3.0 structural limit (5.13 peak). The fitted-transition draw samples use the old vertex identities and the new rest lengths. Near sprint p95 rose from 1.397 to 1.598. Near jump and landing low-area pairs below 25% rest fell only from 212 to 206 out of 10,752. A far sampled transition edge went from 40.75 mm to 207.21 mm in the jump. Standard CI results cannot certify this debug-only design.
