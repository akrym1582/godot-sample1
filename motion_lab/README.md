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

### KayKit wrist and hand chain

All seventeen catalog clips from the Knight and the five KayKit
Rig Medium animation bundles use forearm → wrist pivot → weighted hand.
The equipment socket is downstream and the rig has no articulated finger
tracks. The KayKit profile now declares the weighted end of each chain.
The retargeter validates both direct chains and combines their rotations
in the donor forearm frame before conversion. The target wrist pivot
and finger rest are preserved. Missing rotation keys use the donor bind
transform through Blender pose evaluation. Quaternius and KinemIQ use
their articulated hand chains and retain the existing finger mapper.

An audit sampled both hands at 81 normalized times for each KayKit
clip. Donor and converted relative hand motion agreed within 0.01° in
angular distance from the first sample. The 0.35 bank versus this
update differed only in the 34 KayKit hand rotation tracks. The exact
short-jump landing changes from about 82°/81° to 46°/51° of forearm-to-hand
bend. The donor weighted hand is about 47°/48° at landing. The normal UI
test selects all KayKit clips in both LODs, switches from an articulated
clip, and holds the short jump for two seconds with live native sleeves.

The shipped 0.35 APK contained the new sleeve assets. For the arms-out
short-jump landing, cage width around 1.20 m high after an additional
two seconds of simulation changed from about 984 to 960 mm in the
0.34/0.35 comparison. Normal Once playback freezes costume simulation
with the held pose. The extra hold was only for diagnosis. The KayKit
update changes no cloth assets, capture phase or physics parameters.

### Passive wrists on stylized motion

The approved 0.36 motion bank preserves KayKit's source wrist and palm
rotations. The donor is stylized. Its short jump ends with approximately
45°/50° of palm-side flex in the Traveler's forearm frame, while the
mid-clip wrist bends much farther. Motion Lab marks eight unsupported
hand poses in the KayKit jump, running and dodge clips for a separate
soft adjustment. The raw bank, floor alignment, garment, arms, 91-bone
master and finger weights are unchanged. The policy is independent of
playback speed and remains active on the Once endpoint.

The correction calibrates both forearms from the bind wrist and knuckles,
and measures flexion/extension, thumb-side deviation and palm twist
about the hand. Smooth compression starts above the smaller working
ranges, with no correction to finger joints. The values are a visual
fit to a relaxed unladen hand. They are not clinical joint limits. The
catalog leaves roll and its supporting hand, combat and intentional
gesture poses alone. It also leaves KayKit Sneaking alone. An attempted
passive treatment for Sneaking produced more sleeve/hand intersections
at both display LODs.

A matched 61-phase audit covered all 72 clips, including all 17 from
KayKit. The eight policy clips differ only in the wrist correction.
The other 64 gave identical measured wrist rotations at the sampled
poses. The 0.36 short jump and this candidate produce about 46°/51°
and 27°/26° total forearm-to-hand bend at landing. Direct anatomical
measurement of palm-side flex changes from 44.5°/49.8° to 23.9°/24.0°.
The native cuff replay still animates both hands through landing and
allows the sleeve to settle. The visible spread of the upper sleeve
also depends on the donor's arm pose, which remains unchanged.

Five clips at two matched points each had no sampled forearm-face
intersection in either LOD. The short jump's outer-sleeve triangles
intersecting the hand at the sampled midpoint and landing changed
from 99 to 23 near and 33 to 11 far. This sampled check measures
intersecting faces and does not measure depth or detect every frame.
