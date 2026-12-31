# Default Traveler resources

`Traveler.scn` and `TravelFar.scn` are generated PackedScenes for the same 91-bone rig used by the 0.21 rig trial. These resources are checked in so the editor, game, and ordinary Android build work from a clean checkout without a Blender or Python install. The original body GLBs remain the source of bind-space compatibility and the `--legacy-rig` comparison.

`Female1Walk.res` is an adapted animation with 16 local rotation/position tracks. No donor skeleton, skin, or raw motion recording is included.

- Motion: `Female1_B03_Walk1.bvh`, Open Motion Project / Female 1, ACCAD / The Ohio State University. [Official dataset](https://accad.osu.edu/research/motion-lab/mocap-system-and-data) · [CC BY 3.0 Unported](https://creativecommons.org/licenses/by/3.0/)
- Source SHA-256: `10acc687217a734ed2cb06e4f8d8e842a86a0f5f6946c03db7a93f07eba5edd3`. [Source manifest](../../tools/humanoid_study/sources.json)
- Changes: source frames 93–131, retargeted in Blender to Traveler, rebaked at 60 Hz, calibrated wrists, removed travel and initial heading, eased the seam into heel strike, reduced pelvis travel for the original contact solver. The physics body controls forward motion. Grounded heel/toe and support positions use the existing IK, and the donor's leg keys shape the swing between contacts.
- The donor traveled about 1.61 m in 1.267 s (1.27 m/s) after retarget scaling. Normal walking uses up to 1.35 m/s and about 0.9 cycles/s at full stick. `--authored-walk` compares the old Walk action on the current skeleton at the same control speed. `--legacy-rig` runs the old skeleton and the original 2.15 m/s walk.
- Source `Female1_C03_Run.bvh` was evaluated as a separate donor. At its measured 5.47 m/s and 0.733 s cycle, it is far from the 11 m/s dash. Its prior retarget lifted the soles by about 94 mm and the cycle had over 100 mm ankle seam error. The authored Dash action remains at 11 m/s. KayKit `Running_A` also has no root travel to fit to that speed and would require 2.32× its original cadence at the existing stride.

`Female1Flight.res` and `Female1Touchdown.res` use `Female1_C20_RunToJumpToWalk.bvh` from the same dataset, author and CC BY 3.0 license. The [source manifest](../../tools/humanoid_study/sources.json) records the source hash and exact cuts. These are the airborne and early touchdown portions, retargeted and wrist-corrected at 60 Hz. Capsule physics supplies all root travel. Existing takeoff, fall, and landing poses blend with the C20 rotations. The second jump blends from its current pose into the new flight phase. The gameplay trajectory, two-impulse limit, and ground contact solver are shared by both paths. Use `--authored-air` for the same-speed comparison.

The jump wrist adjustment runs after the final arm pose has been sampled and blended. The wrist-to-knuckle direction and palm plane come from the Traveler's bind pose. The adjustment eases inward flex toward the forearm, and slightly relaxes an inward-facing raised palm inside the jump. It applies to gameplay jumps and the selected unarmed jump previews in Motion Lab. It changes only wrist rotations. Use `--original-jump-hands` to compare the earlier pose with the same clip and input.

On descent, the character's vertical movement drives vented airflow at the lower hakama pleats and the free sleeve pockets. The waistband, sewn sleeve edges, existing collision projections, and gameplay trajectory still use their ordinary solver paths. Use `--calm-cloth` to compare the previous airflow response on the same animation and controls.

To reproduce, install Godot 4.8, Blender 4.3.2, NumPy 2.3.5 and SciPy 1.17.0. Retrieve the BVH from the linked dataset and run from this checkout. The script validates the source hash and emits the intermediate and final resources outside the tracked assets. The runtime never downloads any material.

```sh
bash tools/single_humanoid/rebuild_default.sh /local/Female1_B03_Walk1.bvh /tmp/humanoid-output /local/Female1_C20_RunToJumpToWalk.bvh
godot --headless --fixed-fps 60 --script tests/default_humanoid.gd
godot --headless --fixed-fps 60 --script tests/default_humanoid.gd -- --authored-walk
```
