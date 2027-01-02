# Motion Lab

The app opens in the motion library. Choose a category and an animation, or use **Next**. Open **Find** to search names and descriptions within the category and filter by source pack. Pause, replay, switch **Loop / Once**, and choose 0.25×, 0.5×, 1× or 1.5×. The camera button rotates through four views, and the detail button switches the actual near/far garment and body meshes. Select the source label for the author, exact archive member and action, and license. **Compare with authored pose** switches matching categories at the same normalized time. **Game test** opens the island. From the island, **Motion Lab** suspends the island in place and **Back to game** returns to the same scene.

Eight authored poses, three compiled gameplay cuts and the offline library are listed in [catalog.json](catalog.json). Its archive records pin the official free export, license member and SHA-256. The source and clip records pin the exact member, action or recording, trim, loop choice and stage adjustment. The phone loads only the transformed animation tracks. To add a clip, register a verified input, bake it, measure the feet in both LODs and review the pose on Traveler.

The same 91-bone Traveler, outfit, equipped scabbard and both LODs are used. The lab pose player runs the sleeve and hakama solvers after sampling the pose. An in-place clip on this stage keeps its vertical motion while the stage locks horizontal travel. A root-motion clip in a game would use its extracted travel to move the body through the world. A single fixed stage height adjustment is applied where needed after checking the boot mesh. Foot sliding, absent props and sleeve or scabbard overlap can occur in these studies. Combat clips show poses with the sword sheathed. **Game test** uses the gameplay contact solver, jump impulses and descent wind. The **Licenses** panel credits the source material.

## Rebuild the offline library

Use Godot 4.8 and Blender 4.3.2. Supply the original catalog inputs, both Quaternius Standard ZIPs and the KayKit Character Animations Free 1.1 ZIP. The build validates the free archives and exact member SHA-256 before retargeting. Select only the free downloads on the project pages linked in the catalog. The retargeter resamples in Traveler's bind space at 60 Hz with horizontal travel locked. ACCAD wrist studies use the wrist guard. The packer keeps fifteen body rotations and pelvis position per entry. For the Quaternius and KinemIQ exports with all thirty finger channels, the importer aligns each palm using the wrist and index/little knuckles, and the packer retains those finger tracks. Sources without articulated fingers continue to use the model's rest hands. The origin rigs and Traveler's original skin weights are unchanged. The deployed gameplay resources have separate provenance in the [humanoid resources guide](../avatar/humanoid/README.md).

```sh
godot --headless --import
python3 tools/motion/build_lab.py --accad /local/Female1_bvh.zip \
  --kaykit /local/Knight.glb --quaternius /local/Walk_forwards.fbx \
  --archive ual1=/local/UAL1-Standard.zip --archive ual2=/local/UAL2-Standard.zip \
  --archive kaykit11=/local/KayKit-Free-1.1.zip \
  --output /tmp/ExternalMotions.res
cmp motion_lab/ExternalMotions.res /tmp/ExternalMotions.res
godot --headless --fixed-fps 60 --script tests/motion_fingers.gd
godot --headless --fixed-fps 60 --script tests/tailored_bag_ui.gd
```

## Registered models and cloth

Tap the displayed model name to switch registrations while holding the selected motion, playback phase, camera and detail. Traveler, Traveler · Soft, Traveler · Sleeve and Traveler · Inertial share the same body and outfit. Try ACCAD Female 1 Walk with a side camera. **Game test · Inertial** from the startup Lab launches the island with the comparison solver. With the other cards, **Game test** launches the baseline outfit. **Back to game** returns to the active island and keeps its solver.

A compatible variant is added in [models.json](models.json) with an ID, near/far PackedScenes, cloth profile, collision binding and capabilities. The Traveler adapter validates the 56+35 hierarchy, canonical local bone rest transforms, named roles, LOD topology and paired skin transforms. A different topology or rest frame needs another adapter. Runtime loading is confined to packaged assets.

See the [Blender cloth source guide](../art/cloth/README.md) for proxy editing and deterministic export.

### Finger pose and sleeve contact

The regular Motion Lab test plays Forward roll, Ready a spell and Open a
chest with the standard native sleeve on both display LODs. It holds each
last pose for two seconds to exercise the hand collider and reports
whether the cuff stays open and the cloth settles. The solver may take
additional substeps during fast wrist motion.

In a 60 Hz comparison using the same Tailored D setup before and after
the palm and finger transfer change, Blender BVH checks sampled the
actual posed arm and rendered sleeve (16 roll, 9 spell and 15 chest
frames per LOD). The table sums intersecting sleeve-triangle occurrences
across those frames.

| Render LOD | Forearm before → after | Hand before → after | Hand away from the rim before → after |
| --- | ---: | ---: | ---: |
| Near | 176 → 118 | 3,671 → 217 | 2,766 → 56 |
| Far | 60 → 48 | 1,154 → 32 | 779 → 11 |

The last column counts a face only if its vertices and center are all more
than 25 mm from either physical cuff ring. This is a spatial heuristic,
with no measurement of intersection depth or unsampled contact. Visibility
through the opening alone does not register as a cloth-face intersection.
At the end of the two-second holds, the new clips had zero sampled hand
or forearm triangle intersections on both LODs. The roll still had
transient forearm intersections in motion. No garment parameters were
changed between the two comparisons.

### KayKit short jump wrists

`Jump_Full_Short` in the pinned Knight GLB has two wrist rotation tracks
and no articulated finger tracks. Its wrists stay in bind pose. Relative
to the lower arm, the donor's wrist-to-hand direction is about 3.1° at
landing. The released 0.34 and 0.35 clips instead gave the Traveler about
82°/81° of bend in the held landing. The source hand axes had been carried
through the global retarget while its forearm had been direction-aligned.
This clip now bakes the Traveler's local wrist rest beneath the same
animated forearms. The offline bake refuses this mode if either source
wrist departs its bind rotation by over 0.25° or finger transfer is enabled.
No other clip opts in. The model's finger rest pose remains unchanged.

For the existing animation bank, rebake the named source with
`--neutral-static-wrists` and update the two existing rotation tracks
only, preserving the existing key times and every non-wrist track.
The general bank builder reads the same option from this clip's catalog
entry. Run the normal UI gate to check 71 sampled poses in both LODs.

In the shipped 0.35 package, the sleeve data and the shared animation
bank both passed their expected hashes. The jump intentionally ends with
the upper arms held out. The visible sleeve comparison at this pose is
small, with an upper cage width of about 984 → 960 mm around 1.20 m high
after an additional two seconds of forced simulation. In normal Once
playback, clip playback and costume simulation stop together at the last
pose. The extra hold was for diagnosis. The hand correction does not
change the physics, cloth data or locked end-pose behavior.
