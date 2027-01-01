# Wrist opening and paired surface transport (desktop experiment)

Follow the [B pocket replay](sleeve-rings.md) with a freshly built native
panel. Keep B by passing only --pocket-sleeves after the common flags.
C adds two independent switches. No change to the standard game or trial.

* --rim-contact uses the ordered open boundary of 12 sites per sleeve.
  Project each approaching segment onto the plane perpendicular to the
  forearm at the wrist. Correct a signed clearance deficit by the gradients
  of the projected oriented area minus clearance times chord length.
  Limit each endpoint update to 6 mm and move history by the same delta.
  This is a local unilateral guard with a 37 mm design radius and 55 mm
  neighborhood. It does not constrain sliding along the forearm, fix new
  sites, close the opening, or guarantee nonpenetration at the palm.
* --surface-fit estimates a proper rotation per site by fitting its incident
  edges to the worn bind positions using Horn's quaternion method. Use the
  original basis for ambiguous fits. The two render layers share a single
  fit and retain their rest offsets. For the far LOD, five pairs use a nearby
  similarly oriented source sample on the same sleeve. Rebuild the sparse
  table from the original paired bake directory with
  `python3 tools/cloth/oriented_transfer.py "$w" art/cloth/pocket-oriented.json`.
  This uses unthickened surface normals, not a map of semantic seams.

After defining the common flags in the B replay:

```bash
study=("${flags[@]}" --pocket-sleeves --rim-contact --surface-fit)
for lod in near far; do
  p="build/cuff-$lod"
  godot --headless --fixed-fps 60 --script tests/cloth_transfer.gd -- "$lod" "$p" 60 "${study[@]}" --coverage --run-coverage
  for probe in arm_coverage cuff_probe; do
    args=("$p")
    if [ "$probe" = arm_coverage ]; then args=(--run-hz=60 "$p"); fi
    blender -b -t 2 --factory-startup --disable-autoexec --python-exit-code 1 -P "tools/cloth/$probe.py" -- "${args[@]}"
  done
done
```

Use the paired-trace and descent checks from B with the same extra switches.
Repeat the no-coverage replay at 30/60/90 Hz, setting both fixed fps and the
positional sample rate. The transfer test checks native step counts, the
five pair edits, invalid input and recovery of a known rigid rotation.

## Limits observed at 60 Hz

In B the projected opening lost its winding around the forearm at samples
165, 221 and 227. C enclosed the axis there. At 230 and 233 the affected
side's closest rim site went from 5 and 7 mm to 43 and 44 mm. This measures
nodes, not entire edges. A projected loop can still bunch around a hand.

Far edge 1353–1369 (estimated material length 49.90 mm) at 228 went from
122.21 to 53.33 mm with transfer alone and 47.84 mm with both changes.
Over 15 paired poses the near count below 4% material area fell from
734 to 252 of 556980. Another far edge still reaches 96.13 mm from 38.77 mm
at 255. Near peak turn forearm misses out of 1142 went from 72 to 63,
but at 233 misses increased from 30 to 33. A missed outward ray can pass
through an intentional opening. The virtual cap and 15 mm reverse probes
are diagnostic only, can overlap and do not measure visible skin.
The axial sliding limit tested separately increased peak misses to 74
and was discarded. Do not ship this as a fix for exposure.
