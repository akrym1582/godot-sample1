# Moving forearm and palm against the open pocket

This is desktop comparison D on C from [the wrist study](pocket-transfer.md).
Rebuild the Linux panel from this checkout. The ordinary character, C,
the 12-point cuff, its supports, the free pocket and the two render bindings
are unchanged. There is no new skin mask, grip or endpoint limit.

## Reproduce

Use a fresh prefix per rate, detail and variant. In a shell with Godot,
Blender 4.3.2 and the [native panel](../tools/cloth/native/README.md):

```bash
base=(--continuous-sleeve-study --sleeve-cut-study --intrinsic-study
 --local-folds --strain-rates --coupled-sleeve --swept-arm --arm-local
 --native-panel --sync-contact --fit-supports --jolt-folds --pocket-sleeves
 --surface-fit --rim-contact)
for version in C D; do
  flags=("${base[@]}")
  if [ "$version" = D ]; then flags+=(--face-sweep); fi
  godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- --rounded "${flags[@]}"
  for hz in 60 30 90; do
    for lod in near far; do
      prefix=build/face-$version-$lod-$hz
      cmd=(godot --headless --fixed-fps "$hz" --script tests/cloth_transfer.gd -- "$lod")
      "${cmd[@]}" "$prefix-perf" "$hz" "${flags[@]}"
      "${cmd[@]}" "$prefix" "$hz" "${flags[@]}" --face-audit
      blender -b -t 2 --factory-startup --disable-autoexec --python-exit-code 1 \
        -P tools/cloth/face_contacts.py -- "$prefix"
    done
  done
done
```

Use --face-audit separately from the earlier ray probes. The test retains
the real skin indices. For each sample Blender counts distinct outer fabric
triangles and distinct proxy triangles overlapping the posed forearm and
hand triangles. A body triangle needs the same dominant region at all three
corners. Boundary triangles are omitted. This test can miss fully submerged
surfaces and does not measure penetration depth. Seeing the wrist through
the opening need not produce any intersections. Compare lit frames, the
front/back shell IDs and the temporary opening depth test as well.

## Contact and limitations

C projects individual sites away from the hand and resolves edges against
the upper arm and forearm. During reversal hand intersections start before
the forearm breaks through. D samples the forearm and four tapered spans
from the wrist toward the posed middle, index, little finger and thumb
joints. The existing central hand capsule uses the actual middle joint.
The outer spans approximate palm width. They do not pull on the cloth.

At each solver substep the start and end positions of these segments and
the three cloth vertices share the same time interval. A swept box filters
pairs. At half and full time Jolt's closest triangle feature gives a material
point. Its relative linear motion gives an estimated first encounter with
the moving sphere. Keep the incoming normal during local projections so a
point that passes the center need not be pushed through to the opposite side.
Use one deepest active inequality per face and span, distribute by barycentric
gradient and inverse mass, and cap each individual update at 3.5 mm. Move
Verlet history equally. Refresh candidates twice in the main solve and once
before the final alternating length and contact passes.

The time and axis samples can miss a fast crossing. There is no persistent
friction constraint or general continuous self-collision. The cap applies
per correction, not to the sum over a vertex. Finger tips are not individually
simulated. All radii are design approximations. Small roundoff changes can
move a fold into a different contact sequence, so compare the actual final
binary at each rate. The normal native CI replay exercises the original
panel, not this optional topology. Require panel-sweep-v1 in D's own replay.
