# Local contact and free-fold study

Tailored D remains the standard solver and model. The two diagnostic flags
are independent. Build the native libraries and prepare the project using
`bash scripts/prepare-d.sh` before using either flag.

- `godot -- --fitted-sleeve-arm` compares tapered upper-arm and forearm
  contacts. The taper follows the actual Traveler standing arm sections
  along the bones, with a conservative allowance around the shoulder and
  elbow. The same profile drives the capsule, cloth-edge contact, the
  upper-arm/forearm plane and the moving forearm sweep. The cuff, hand
  sweep, hakama and scabbard keep their existing contact rules.
- `godot -- --relaxed-sleeve-fold` reduces the rest-fold correction on
  fully mobile lower-pocket hinges and bend chords outside the cuff.
  Edge and shear rest lengths, area and reach limits, sewn supports and
  the closed pocket with its open cuff are unchanged. The radius study
  and the fold study can be run together.

Replay the actual island input with the following command. The replay
checks the native backend, sprint, reversal, the two jump impulses,
settling and the existing open-cuff/recovery limits. Add `--face-audit`
to save a skin/cloth contact sample and use `tools/cloth/face_contacts.py`
in Blender to count actual intersecting triangles.

```sh
godot --headless --fixed-fps 60 --script tests/cloth_transfer.gd -- \
  near build/sleeve-fold 60 --both-lods --relaxed-sleeve-fold
```

## PC comparison at 60 Hz

Both sleeves' rendered width at 1.20 m after two seconds in the fixed
standing pose was 644 mm in Tailored D, 637 mm with the arm-contact
change, 619 mm with the free-fold change, and 637 mm with both changes.
The crease study showed 516 / 619 / 742 / 813 mm at heights
1.29 / 1.20 / 1.11 / 1.02 m, compared with D's 524 / 644 / 750 /
812 mm. That narrowed the upper silhouette while preserving the lowest
measured cross-section. The arm-contact change narrowed the first-step
upper width from 502 to 468 mm at 1.29 m, but most of that difference
dissipated. The result still depends on the shape of the worn pocket.

In the same 19 near-view samples around run, reversal, double jump and
landing, the D / fold-only / arm-only / combined forearm intersection
totals were 8 / 0 / 5 / 0. Hand totals were 171 / 187 / 332 / 490.
The fold-only hand peak was 71 triangles compared with 46 in D.
Nine matched near-view samples gave 1,991 vs 1,699 intersecting
sleeve-triangle frames against the skinned hakama, with an increase at
the sampled double-jump frame. Counts include transient grazing and
do not measure depth or screen visibility.

The fold-only comparison passed near and far native runs and repeated
stop recovery. It raised the maximum material edge ratio from 1.51 to
1.56 in the replay. In the separate descent check, the most responsive sleeve rose 7.72 mm
in the single-jump far-view run, below the existing 8 mm requirement.
The stock run gave 13.25 mm. Both produced the same 19.67 mm hakama lift
and 7.46 mm width response. A gentler local 55% bend trial instead
exceeded the post-landing residual limit (20.34 mm vs 14 mm). The
35% flag remains useful as an isolated comparison candidate;
the ARM skin patch and combined version showed substantially more hand
contact. None of these alternatives is a replacement for the standard
configuration. Android, performance under matched load, and penetration
depth against the scabbard have not been measured in this study.
