# Local sleeve fold study

Desktop experiment on the 92 mm spread cut. Do not ship. The normal Woven startup, registrations, Blender source collection, authored animations, character and skirt are unchanged. Launch a debug checkout with the flags below and select Rounded in Motion Lab. Switch LOD or enter Game test. Other registrations keep their original behavior.

## Geometry

The continuous surface in #55 removed the split drivers across the bag. #56 added arm edge contacts. #57 exposed an opening reach shortage. #58 widened the separate Blender cut. #59 retained spread lengths separately from placement, yet a single spatial triangle could swallow a whole crease.

Keep the original 125 sites per side. Insert 40 free sites in the shoulder, elbow, wrist and upper return band by maximum distance along actual Blender edges measured jointly in spread and standing positions. Reassign only cells nearer a new site on the standing graph. The 585 physical triangles replace 431. The low pocket stays coarse. Both draw LODs share this physical state to avoid a reset or new attachment during camera changes. This is a cost trade-off. Far geometry does not reduce the simulation cost.

All 80 added sites carry velocity, material area and inverse mass. Preserve the 17 sewn sites and the sliding 6/5 crown sites. No new rig bones or wrist pins. Use the same spread cut for structural lengths, areas and shortest paths. Each free point gets one unilateral reach bound from the nearest existing support. It does not pull slack fabric toward the wrist. The last projection keeps a tangent displacement if the material ball intersects the contact plane. When infeasible it prioritizes material reach and can allow contact overlap.

A dressed bend diagonal can exceed both adjacent material edges together. Bake the dressed dihedral onto the two spread triangles, retaining shorter folded chords. This bounds the requested extension. It is a chord model, not a full signed hinge or a guarantee against inversion. Assign mass proportional to each vertex's share of triangle area. Preserve the substep and sweep counts. Local broad-phase rejection checks the body, live skirt width and existing scabbard envelope.

Regularize barycentric assignments on the original fine edge graph offline (22 mm scale in joint coordinates). This does not create extra visible geometry. Keep the sampled opening and sewn line interpolatory. Transfer each normalized assignment to up to eight existing mesh slots and use identical weights for shell and lining. The physical nodes still determine the folds.

## Rebuild and check

Complete [the spread source preparation](sleeve-cut.md#edit-or-recreate) through fitted.npy first. Use the same Blender files, shell order and original 125-site route capture. Generate a separate file.

```sh
w=build/sleeve-source
export OPENBLAS_NUM_THREADS=1
python3 tools/cloth/bind_sleeve_surface.py "$w" "$w/local.json" --folds
python3 tools/cloth/intrinsic_sleeve.py "$w" "$w/local.json" "$w/routes.jsonl" --folds
cmp "$w/local.json" art/cloth/local-folds.json
base="--continuous-sleeve-study --sleeve-cut-study --intrinsic-study"
flags="$base --local-folds"
godot --headless --fixed-fps 60 --script tests/sleeve_cut_lab.gd -- $flags
godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- --rounded $flags
for lod in near far; do
  for study in prior local; do
    mode="$base"
    if [ "$study" = local ]; then mode="$flags"; fi
    out="$w/$study-$lod.jsonl"
    godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 "$lod" 8 "$out" $mode --paired-trace
    python3 tools/cloth/audit_local.py "$w" "$lod" "$out.pairs"
  done
done
godot -- $flags
```

Use matching 30 or 90 Hz arguments without the optional paired trace for rate tests. The 60 Hz audit reconstructs both actual skins at 15 selected ticks. Near uses Blender vertex IDs. Far uses estimates from four nearest samples in the standing pose and can misidentify closely folded layers. Report directional projections on spread X/Y as geometric proxies only. Actual weave and fabric constants are unknown. The area counts cover both faces. They differ from the separate 256-pair fitted strip test, which uses dressed lengths and measures angles only above 4% area.

## Decision

The same 40.75 mm far draw edge at tick 255 went from 140.05 to 51.92 mm. Near at that instant, the p95 stretch for all sampled material edges over 5 mm dropped from 1.743 to 1.392. The short-edge maximum is still substantial. At tick 419 the near count below 25% area fell from 1,784 to 1,647 out of 37,132, but the count below 4% grew from 22 to 47. The cuff can bunch on reversal and the rear corner still protrudes on landing. A shorter single edge does not justify a mobile build. This is a comparison for further physical modeling.
