# Traveler 91-bone Blender master

Blender 4.3.2 authoring stage for the existing game character. The separate
original 51-bone studio project and the Tailored D gameplay experiment
remain available. The master is bootstrapped once from the canonical game
seed, then exports directly from its editable Blender geometry, armature,
weights, Paint layer, Blink shape key and Action curves. The production
game and export presets are unchanged.

## Master contents

- One scene armature, containing the official 56 humanoid joints and 35
  auxiliary joints. The contract stores the exact game hierarchy, TRS
  and inverse binds. The export verifies the editable armature first
  and preserves the exact canonical bytes for those transforms. Blender
  reconstructs short bone rolls with small numerical differences.
- Each near/far collection has independent editable Silk, Locks, Skin
  and Blink meshes on the same rig. The established D collar, hair,
  equipment and the natural lip vertex palette come from the original
  geometry and the approved-color seed. Editing Paint selects the
  specific surface, not a shader override on the whole face.
- The hidden closed measurement shell has its own mesh and weights on
  the same rig. Blender verification found one connected manifold
  surface, 24,501 vertices and 48,917 faces, and verified deformation
  with Walk. It is a technical envelope including the modeled waist
  bridge and fitted feet. It stays out of game assets.
- Tailored D has two visible-on-demand simulated cages, with stable
  material point IDs, pin and cuff markers, and material positions.
  The Text block provides the native solver's material/rest/reach data,
  ring connectivity and render bindings for the near/far transfer.
  Its export checks the cages against the corresponding tables before
  writing the cloth JSON. Editing that topology or material lengths
  requires regenerating the dependent sewing, reach and transfer data.
  The Godot/C++ solver remains separate.
- The independent tanmono reference is kept in a hidden collection of
  editable flat pieces. It is not the source of the current Tailored
  simulation. The sewn trial's 51-bone study and comparison are kept
  in their own branch. The target is its slimmer standing outline,
  with enough diagonal length at elbow flexion and no visible arm or
  hakama breakthrough. Before adopting it, complete the collar return,
  thickness and bodice seam, and review collar coverage, bent arms and
  the sleeves' clearance against the hakama from the back.

## One command to export

From the repository root in an imported Godot 4.8 checkout:

```sh
bash tools/single_humanoid/export-master.sh /path/to/Traveler-Game-Master.blend /tmp/traveler-staging
```

The command writes both GLBs and corresponding PackedScenes, the
standalone `Actions.glb`, the `tailored-d.json` cloth data and a manifest
with the master SHA-256, bind order, units, axes and portable content
hashes. Positions, Paint, mesh weights and animation key values are
read from the Blender data. Edit geometry at its stable vertex IDs in
object-local coordinates. Use the existing slot channels and
`GameNormal` for compatible vertex changes. The export rejects changed
bone rests, changed vertex IDs, transforms on mesh objects and cloth
layout changes that would invalidate the runtime contract.

Bootstrap a new master if needed with the staged canonical seed from
the lip-paint recipe in [traveler-lip-paint.md](traveler-lip-paint.md)
(`build.py`'s GLB directory, not the packed scene directory). The fit
source is `base.blend` from `tools/tanmono/study.py`.

```sh
blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
  -P tools/single_humanoid/create_master.py -- \
  /tmp/seed/rig /tmp/fitting/base.blend /tmp/Traveler-Game-Master.blend \
  --pattern /tmp/tanmono-outer/cut/pattern.json
```

## Verified in the desktop staging project

The direct export retained mesh indices, positions, quantized color,
normals and skin slot weights in both LODs. The Blink target round-trip
was within 0.13 micrometres. All 1,280 channels of the eight canonical
authored Actions retained identical sample times, with maximum
difference 2.39e-7 per component. This exports the editable canonical
animation library; the production sampler still uses its existing
legacy adapter and licensed Motion Lab assets. No external catalog
clips were copied into the master.

Both PackedScenes validated in Godot with a single registered human
skeleton, named inverse binds, matching geometry and Blink. The
desktop native touch replay with the staged PackedScenes went
through 11 m/s sprint, reversal, two accepted jumps, rejected third tap,
landing and two further recovery cycles in each LOD. It ran Tailored
D for 550 measured main replay steps per sleeve and retained the
catalog's normal gameplay motion. Rebuild checks matched the two GLBs,
both PackedScenes, motion GLB and cloth JSON byte for byte.

For a repeat without changing the default app, use the native
debug extension and the Tailored D flags described in
[../tools/cloth/native/README.md](../tools/cloth/native/README.md) and
[cuff-fit.md](cuff-fit.md). Use `tools/single_humanoid/master_runtime.gd`
as the replay script in place of `tests/cloth_transfer.gd`, with
`--master-export=/tmp/traveler-staging` appended.

Android and arbitrary newly edited cloth topology are outside this
verified stage. Paired transfer and skin checks must be rerun whenever
the pattern is changed.
