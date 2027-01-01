# Traveler lip paint

The natural makeup candidate adjusts only the Paint vertex color on
the Blender object `Lips  /  rouge`. It reduces red in linear light and
adds a little green and blue to keep visible color. Artist shading
and opacity, the smile line, palate, teeth, tongue, face and eyes
are retained. The game shares a Skin surface between these pieces.
Changing the Skin material would change the surrounding skin too.

## Reproduce the Blender source and game assets

Use Blender 4.3.2 and run from the project root. Supply a new scratch
directory with space for the editable copy, two export stages and packed
scenes. The game assets can be reviewed as a separate copy.

```bash
out=$(mktemp -d /tmp/traveler-lips.XXXXXXXX)
blender -b --factory-startup --disable-autoexec --python-exit-code 1 \
  -P scripts/traveler_glb.py -- \
  --natural-lips-copy "$out/Traveler-natural-lips.blend" --body-output "$out/raw"
godot --headless --script tools/single_humanoid/profile_dump.gd | tail -n +3 > "$out/profile.json"
python3 tools/single_humanoid/build.py --profile "$out/profile.json" \
  --body-source "$out/raw" --out "$out/rig"
mkdir "$out/packed"
godot --headless --script tools/single_humanoid/pack_bodies.gd -- "$out/rig" "$out/packed"
godot --script tools/single_humanoid/portrait.gd -- \
  --wafuku --packed --full-figure --rig-dir="$out/packed" --stills="$out/stills"
```

The rig baker compares an alternate paint export to the pinned source.
The GLB JSON and binary ranges outside Skin RGBA must match exactly.
The packed Godot verification compared both 91-bone scenes against the
unchanged pack, using the Motion Lab body registry and inverse bind
comparison. Mesh buffers, including positions, indices, weights,
and blend shapes, match. 3,162 near and 432 far Skin vertex colors
changed. The output was visually checked at game distance and in
fixed-camera neutral and 7° Jaw views for both LODs. The staged files
have yet to be installed in an Android build.
