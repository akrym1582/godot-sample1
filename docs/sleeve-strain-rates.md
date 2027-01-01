# Separating cloth strain rates from air drag

Desktop-only experiment stacked on [the 330-point cut](sleeve-local-folds.md).
The normal Woven registration stays unchanged. With these flags the Rounded
selection runs the study in Motion Lab and on the island. Remove only the
last flag to compare the same cut with #60.

```sh
base="--continuous-sleeve-study --sleeve-cut-study --intrinsic-study --local-folds"
flags="$base --strain-rates"
godot --headless --script tests/sleeve_rates.gd
godot --headless --fixed-fps 60 --script tests/sleeve_cut_lab.gd -- $flags
godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- --rounded $flags
for lod in near far; do
  godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 "$lod" 8 "/tmp/$lod.jsonl" $flags --paired-trace
  python3 tools/cloth/audit_local.py build/sleeve-source "$lod" "/tmp/$lod.jsonl.pairs"
done
godot -- $flags
```

The Python audit needs the matching Blender spread intermediates described
in the linked study. Near samples use original vertex IDs. Far material
lengths are estimates after decimation. Compare absolute lengths as well.

## Model

Work in a frame translated with the character for each tick. Rotate both
Verlet positions into the current orientation, retain inertial velocity
in the history, subtract root travel per substep before limiting relative
speed and restore it when writing history. Interpolate existing seam and
sliding opening targets over substeps. Contact capsules still use the
end pose. This is an approximation during rapid changes of direction.

Project relative displacements onto each material edge, then onto the
gradient of the signed angle of each pair of incident triangles. Use the
same inverse masses as the positional solver. Both projections cancel a
common translation and rigid angular velocity. Their per-link rates are
19 and 34 per second. Skip near-singular hinges below 1 mm altitude.
The unit probe checks a common boost, spin, free momentum, edge and
hinge relaxation, grazing flow and normal sign.

Air pressure uses the normal component of the point displacement relative
to still air in world space. Quadratic drag in displacement units already
includes the squared substep duration. The factor is 0.14 per metre,
bounded to 12% of the normal displacement. The descent control comparison
removes the descending root component only. This replaces the prior sleeve
lift term and leaves hakama airflow alone. These are design parameters,
not measured textile properties. There are no new position constraints,
rest-length changes, collision proxies or added pins.

The study disables the legacy extra crown advection. In the old path both
histories received a fraction of the instantaneous arm displacement before
any projection. Applying that in addition to the moving sleeve supports
made the prelanding shoulder-to-pocket transition fold more severely in
this comparison. All arm, hand, skirt and weapon contact constraints remain.

## Limits

A 60 Hz near check at tick 316 reduced the number of shell and lining
triangles below 4% material area from 23 to 18 of 37,132. At reversal tick
228 that count rose from 38 to 85. Fewer causes of spurious drag do not
guarantee less geometric strain. Dynamic contact between different parts
of the sleeve is not solved here. Examine motion and settling before any
adoption. This is not a trial build.

## Regression notes

The fall-airflow control suppresses the downward component only while the
descent signal is active. Tiny grounded vertical adjustments had otherwise
perturbed the comparison before takeoff. The unchanged descent check then
measured zero prior-ground difference and 12.97 mm settled difference for
the double jump. This test compares wind settings within a single solver.

30 and 60 Hz passes did not extend to 90 Hz. Both 90 Hz LODs exceeded the
existing 3.0 peak limit at 3.33. The island turns **after** the first braking
samples. At 60 Hz ticks 227, 228 and 229 yaw remains 180 degrees as speed
drops from 11 to 8.92 to 6.83 m/s. The near shell and lining already have
47, 85 and 153 triangles below 4% material area. Yaw transport alone cannot
explain the initial bunching. Do not merge based on a single landing pose.
