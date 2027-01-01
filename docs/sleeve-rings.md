# Folded pocket comparison

Desktop research on top of the optional native panel. Keep Woven, Rounded,
the original spread material and local-fold mesh available unchanged.
The two flags below are mutually exclusive study inputs. No trial build.

Each transverse section is one loop from the sleeve mountain, down into
the hanging pocket and back up around the arm. Longitudinal edges sweep
the loop from the garment to the wrist. On the last loop alone, the two
traversals below the wrist use the same five seam sites. The open wrist
and the body-side vent remain boundary edges. There are no cross-pocket
ties. Nonadjacent contact pairs are unilateral. The two render layers
continue to use the same sampled material surface and thickness offsets.

* Uniform uses ten loops of 17. The last loop leaves seven wrist samples.
* Pocket uses seven loops of 18 and two of 22. Four cells transition to a
  finer cuff with local triangles. Twelve samples remain at the opening.
  A -1 entry in the stored ring table denotes an unused refinement slot.
* Both use 165 sites per sleeve, nine/eight root pins and six/five upper
  wrist supports. The **locations** of supports and collision candidates
  change with sampling. The same Blender spread and worn surfaces supply
  positions. This is a resampling of the original pattern, not an exact
  isometry. The coarse surface area and area-weighted masses change.
* Grid cells use alternating diagonals except along the terminal return
  to avoid duplicated edges. The existing native kernel uses triangulated
  edge limits, additional Jolt shear links and signed bend constraints.
  The diagonal in each triangle is also length constrained. This study
  does not implement an orthotropic constitutive law.

Prepare the original spread-92 and paired render data from
[sleeve-local-folds](sleeve-local-folds.md), then reproduce both assets.

```bash
for kind in uniform pocket; do
  file=rings
  if [ "$kind" = pocket ]; then file=pocket; fi
  python3 tools/cloth/bind_sleeve_surface.py "$w" "$w/$file.json" --folds --rings "$kind"
  python3 tools/cloth/intrinsic_sleeve.py --folds "$w" "$w/$file.json"
  cmp "$w/$file.json" "art/cloth/$file.json"
done
```

Use the [native panel checkout](../tools/cloth/native/README.md).
Select Rounded in Motion Lab or run the actual control replay.

```bash
flags=(--continuous-sleeve-study --sleeve-cut-study --intrinsic-study --local-folds
  --strain-rates --coupled-sleeve --swept-arm --arm-local --native-panel
  --sync-contact --fit-supports --jolt-folds)
for variant in --ring-sleeves --pocket-sleeves; do
  for lod in near far; do
    prefix="build/$lod$variant"
    godot --headless --fixed-fps 60 --script tests/cloth_transfer.gd -- "$lod" "$prefix" 60 "${flags[@]}" "$variant" --coverage --run-coverage
    blender -b -t 2 --factory-startup --disable-autoexec --python-exit-code 1 -P tools/cloth/arm_coverage.py -- --run-hz=60 "$prefix"
    godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 "$lod" 8 "$prefix.jsonl" "${flags[@]}" "$variant" --paired-trace
    python3 tools/cloth/audit_local.py "$w" "$lod" "$prefix.jsonl.pairs"
  done
  godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- --rounded "${flags[@]}" "$variant"
done
```

The 60 Hz peak edge ratios fall from 2.123 to 1.378 and 1.501.
In near view, peak uncovered forearm rays in reversal rise from 52 to
174 and 72. This fails the coverage goal despite the cleaner pattern.
The descent test is an independent quality gate and can fail.
