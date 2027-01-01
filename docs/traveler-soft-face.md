# Traveler soft facial planes comparison

This isolated 91-bone Blender study rounds the existing character's cheeks
and jaw transition and relaxes the brow ends. It keeps the established
black hair, red eyes, face features, matte natural lip paint and skin
texture. The user reference informs the softness of the expression.
No reference imagery or character assets are embedded.

The near and far edit moves only source Face and Brow vertices. Maximum
displacement is 2.33 mm in either LOD. Existing Paint, skin weights,
indices, bind transforms and all other geometry are unchanged. The Blink
mesh, shape key and Jaw bone are preserved, including the natural paint
on the mouth. Godot closeups were reviewed in neutral, profile,
three-quarter, Blink and 7° Jaw views. The normal-distance result is
intentionally subtle. No default assets changed.

With the original artist vertex spans produced by the `--contact-map` option
of scripts/traveler_glb.py, run from the project root:

    blender -b Traveler-Game-Master.blend -t 3 --disable-autoexec --python-exit-code 1 -P tools/single_humanoid/soft_face_study.py -- SPANS /tmp/Traveler-Soft-Face.blend
    bash tools/single_humanoid/export-master.sh /tmp/Traveler-Soft-Face.blend /tmp/soft-face-game
    python3 tools/single_humanoid/check_soft_face.py CANONICAL_PAINT_SEED /tmp/soft-face-game SPANS

For matched views, use tools/single_humanoid/portrait.gd with --face-study,
--wafuku, --stills=OUTPUT and --rig-dir=EXPORT. Use the same camera and
lighting for the unmodified natural-paint seed. The stock game and
Android are outside the tested scope of this visual candidate.
