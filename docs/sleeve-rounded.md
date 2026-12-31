# Woven sleeve with rounded hem

Tap the model name once from the default **Traveler · Free sleeve (Woven)** to choose **Traveler · Woven (Rounded hem)**. Then select **Game test · Rounded** to use the same cloth on the island. Both presets use the same 91-bone character, motion library, gravity, wind, hakama and controls.

The 0.32 pocket can be pulled between the sewn body-side corner and its wrist-side guide even when the distance exceeds the length of the fabric between them. At one running sample that support gap was about 497 mm against 286 mm of fabric. One neighboring edge reached 673 mm against a 46 mm rest length. This is actual stretch in the simulated cloth. The softer original fold motion still needs tension to travel through the panel at running speed.

The Rounded solver fades out the wrist-side guide as it moves beyond the sewn edge's reach. The cuff and the actual contact retain their existing support. Two opposing passes limit extension over neighboring spans using lengths measured along the rest grid. They limit stretching without requiring bent spans to stay as long as straight ones. The body collision projection carries its correction into the stored position to avoid adding a second velocity impulse. The hip, arms and scabbard still act through the existing sewn points or contacts.

The lower panel's two visible faces use rotations estimated from neighboring cloth points and a broader cloth span. The rotations apply to the existing transfer offsets and replace the waist rotation for the free panel away from degenerate patches. A localized rest transfer broadens and rounds the lower tip, preserving the cuff seam, topology, original skin weights and both LOD layouts. Its normal correction follows the same change of shape. Lighting and materials stay shared for comparisons.

The original Blender Kosode mesh contains the outer, return and lining surfaces. In selected lower regions, the authoring mesh had no very thin triangles or overlaps away from shared boundaries in the rest audit. The lighter source had 47 narrow triangles across 8,325 sampled triangles, with no collapsed triangle in the sample. Both sources taper from about 216 mm front-to-back around 0.88 m to about 26 mm near 0.52 m, so some pointed shape comes from the source silhouette. The adjustment broadens that local end without replacing the original sewn mesh. The references for sleeve construction and the approximate two-sided cloth representation are in [Hanging sleeve comparison](sleeve-hanging.md).

## Reproduce a comparison

Open the `traveler-woven-shaped` collection in `art/cloth/TravelerCloth.blend` to inspect the authored seam, proxy shape and material properties. It exports the `woven-shaped` preset for the Godot adapter. The pocket wind gain is 0.36 so the thicker panel still opens in descent and settles after landing. The Woven profile uses 0.55. The hakama and the remaining garment regions use the same coefficients as Woven. These are solver values for somewhat heavy woven fabric, with no material measurement assumed. The renderer's rounded silhouette adjustment belongs to the adapter. The original five collections still produce identical JSON.

```sh
blender -b --factory-startup --disable-autoexec art/cloth/TravelerCloth.blend \
  --python-exit-code 1 -P tools/cloth/export_profile.py -- /tmp/cloth-profiles
godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 near 7 /tmp/woven.jsonl
godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 near 8 /tmp/rounded.jsonl
```

Use `far` or matching 30/90 physics and frame rates to compare other conditions. The traces include the pocket cage vertices in waist space, cage cells and 256 paired render triangle samples per region. Each render sample includes the shared edge's current-to-rest ratio, its vertical component as a fraction of its rest length, and the rest length itself. For a material-path comparison, find a shortest route from each sewn corner to each hem point along adjacent rest edges. Sum the lengths of those same edges in the posed cage, and compare that ratio separately from the direct distance between the endpoints. The latter can increase when a sleeve merely trails backward.
