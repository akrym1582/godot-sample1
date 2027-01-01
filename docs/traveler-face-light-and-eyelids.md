# Traveler cheek lighting and eyelid study

The existing face and the earlier Soft Face study were rendered in the same
Godot portrait stage and cameras. The stage key exaggerates the shadow
below the cheekbone. At the same angle the shadow is much softer under
diffuse light, including with a neutral matte skin override. Neither
diagnostic changes the game's lighting.

Four vertical sections of each near/far mesh were sampled from the front.
The sampled cheekbone-to-cheek transitions were outward at the intermediate
point. For example at x = 59 mm on the near Soft Face, the forward depths
were 39.02, 59.49 and 74.51 mm at heights about 1539, 1562 and 1583 mm.
The surface normals turn down below the cheekbone. This diagnosis is local
to the sampled sections, so the study leaves cheek geometry as authored.

The separate eyelid candidate eases the outer corner and rounds the lid
arch with a local warp shared by skin, the visible eye perimeter and
makeup, and both positions of the Blink key. Maximum vertex displacement
is 1.589 mm in both LODs. The eye color, weight and index streams, bone
transforms, and existing mouth and Jaw geometry are preserved. Matched
Godot stills cover neutral front/three-quarter/side, both closed-Blink and
7-degree Jaw poses, and full-figure distance for both LODs. This is a visual
candidate staged independently of the default game assets.

With the artist span data described in traveler-soft-face.md, run:

    blender -b /tmp/Traveler-Soft-Face.blend -t 3 --disable-autoexec --python-exit-code 1 -P tools/single_humanoid/round_eye_study.py -- SPANS /tmp/Traveler-Rounded-Eyelids.blend
    bash tools/single_humanoid/export-master.sh /tmp/Traveler-Rounded-Eyelids.blend /tmp/rounded-eye-game
    python3 tools/single_humanoid/check_round_eye.py /tmp/soft-face-game /tmp/rounded-eye-game
    blender -b /tmp/Traveler-Soft-Face.blend -t 3 --disable-autoexec --python-exit-code 1 -P tools/single_humanoid/read_cheek.py -- /tmp/soft-cheek-sections.json

See traveler-soft-face.md for the Godot portrait entry point. The additional
switches are `--light-matrix` for the three matched views, and
`--portrait-light=soft` or `--portrait-light=matte` for illumination
diagnostics. Omit both to capture the expression probes under the stage key.
