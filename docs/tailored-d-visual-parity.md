# Tailored D silhouette and gravity review

The same 91-bone Blender master variant, including the natural lip
paint and the rounded-eyelid proposal, supplies the near and far GLBs,
then the two verified PackedScenes. There are no sleeve-mesh edits in this
comparison. The sleeve data is the Tailored D contract embedded in that
master. The diagnostic loads the existing native extension and checks
`panel-sweep-v1` and both step counters. The normal play footage uses
the existing island scene, input events, camera, lighting and LOD logic.

## Comparison boundaries

- At rest compare the original skinned surface and Tailored D after two
  seconds, with the human skeleton at rest and with the same camera and
  actual island lights. Before physics, Blender and Godot use the same
  rig and camera composition. Lighting and color management are
  comparable across engines, but the Blender light implementation is
  approximate and the environment differs. The separate Godot light
  comparison changes only light energy and shading, then FOV, with the
  solved pose and meshes fixed. At 1.29 / 1.20 / 1.11 m, the projected
  full widths grow by about 23 / 38 / 33 pixels between the Godot
  skin-only and settled views (768×432, vertical FOV 36°). Thus the
  additional silhouette is real at the close angle. Wider framing
  and the normal camera make it much less conspicuous.
- In the held bend, the forearm direction is 90° from the upper-arm
  direction. The skeleton remains fixed while the two sleeves run
  at 60 Hz. The static skin points forward. The live pouch initially
  rises, then falls below the forearm. From the 0.20 s peak to 2 s,
  the lowest unpinned/non-cuff point descends by 193/159 mm, and the
  frontmost such point retreats by 209/295 mm (solver sides 0/1).
  Those are extrema of the whole free span, not matched point
  trajectories or its rest residual.
- In the ordinary island view the touch replay reached 11 m/s, reversed,
  accepted two jumps, rejected the third tap, landed and came to a stop.
  Both native panels had 723 steps at completion with the far LOD active.
  The final shot has naturally hanging sleeves and no persistent tangle
  visible at that viewing distance. This was one replay on desktop,
  not an Android or low-framerate guarantee.
- The flat-pattern shorter-attachment study is separate and is still
  rejected. See the separate `codex/tanmono-shorter-attachment` research branch. No APK or main change.

## Capture entry points

Pack the existing reviewed GLBs with `tools/single_humanoid/pack_bodies.gd`.
Use an isolated test copy with its Linux extension enabled and stage the
master's exact `tailored-d.json` as `res://panel/bag.json`; never replace
an existing packaged trial's files. Supply output directory, verified
PackedScene directory and extension path as the first three Godot user
arguments to `tools/single_humanoid/tailored_view.gd`. Use 768×432 fixed
60 Hz with `--bag-trial`. The optional `--stills-only` records the lighting
and FOV controls without repeating the gameplay replay. Use
`tools/single_humanoid/review_tailored_skin.py` with the same Blender master
and output directory for the corresponding Blender views. The Godot raw
streams contain one JPEG every three physical ticks, so encode at 20 fps.
