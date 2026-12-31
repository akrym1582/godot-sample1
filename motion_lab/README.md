# Motion Lab

The app opens in the motion library. Choose a category and an animation, or use **Next**. Pause, replay, switch **Loop / Once**, and choose 0.25×, 0.5×, 1× or 1.5×. The camera button rotates through four views, and the detail button switches the actual near/far garment and body meshes. Select the source label for the author, exact source member or action, and license. **Compare with authored pose** switches matching categories at the same normalized time. **Game test** opens the existing island. From the island, **Motion Lab** suspends the island in place and **Back to game** returns to the same scene.

The catalog contains eight authored poses and sixteen external clips. It includes the three compiled gameplay cuts, plus thirteen motion-only entries in `ExternalMotions.res`. The catalog is the list of approved source files, clip ranges, source digests, attribution and static stage height adjustments. Adding an external clip needs a verified source, one catalog entry, a fresh bake and pose review. No donor mesh or raw recording is loaded on the phone.

The same 91-bone Traveler, outfit, equipped scabbard and both LODs are used. The lab pose player uses the compatible bind space and runs the existing sleeve and hakama solvers after applying the sampled pose. Hair has a small head-motion response in the lab. The stage locks horizontal translation and uses a single fixed height adjustment per clip after checking the boot mesh. It keeps the sampled vertical motion. Foot contact, slides, floor clearance and the seams of study clips can differ from actual movement. Combat clips are pose demonstrations with the sword still sheathed. For the gameplay ground solver, the two jump impulses and descent wind, use **Game test**. Credits are also included in the in-game **Licenses** panel.

## Rebuild the offline library

Use Godot 4.8 and Blender 4.3.2. Supply the checked official Female 1 ZIP, KayKit Knight GLB and Quaternius/KinemIQ FBX member from the links in [the catalog](catalog.json). The build validates source SHA-256 before retargeting. The existing retargeter resamples in Traveler's bind space at 60 Hz with horizontal root locked. ACCAD wrist studies are guarded, the left turn keeps its yaw, and listed loop clips are seam-smoothed. The packer keeps only fifteen body rotations and pelvis position per entry. The usual game resources are reused, with their own provenance documented in [the humanoid resources guide](../avatar/humanoid/README.md).

```sh
godot --headless --import
python3 tools/motion/build_lab.py --accad /local/Female1_bvh.zip \
  --kaykit /local/Knight.glb --quaternius /local/Walk_forwards.fbx \
  --output /tmp/ExternalMotions.res
cmp motion_lab/ExternalMotions.res /tmp/ExternalMotions.res
godot --headless --fixed-fps 60 --script tests/motion_lab.gd
```

## Registered models and cloth

Tap the displayed model name to switch registrations while holding the selected motion, playback phase, camera and detail. The cloth card names the active Blender-authored profile. Traveler, Traveler · Soft and Traveler · Sleeve share the same body and outfit. Try ACCAD Female 1 Walk with a side camera to compare how the lower sleeve follows the arm. The island uses Traveler's baseline.

A compatible variant is added in [models.json](models.json) with a unique ID, near/far PackedScenes, cloth profile, collision binding and capabilities. This release's adapter expects the same Traveler bind transforms and hierarchy (56 humanoid + 35 auxiliary bones), dye/cloth mesh layout, and near/far skin bind order. Names alone are insufficient. The registry validates the supported version, roles, skeleton, LOD topology and paired bind transforms. A different topology or bind frame needs another adapter. Runtime loading is confined to packaged assets.

See the [Blender cloth source guide](../art/cloth/README.md) for proxy editing and deterministic export.
