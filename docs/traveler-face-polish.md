# Traveler face study

This comparison starts from the 0.35 game master. The eyelid field softens
the outer corner and rounds the arch with both the open and closed eye
keys. The cheeks fill out under the cheekbone and blend into a softer jaw
outline. The nose tip is slightly softer and the external lip paint is less
saturated. The iris paint and the mouth rig retain their existing values. The supplied visual reference guided the expression and proportions.
No pixels or meshes from the reference are included.

The largest surface displacement is 3.94 mm for skin and 1.94 mm for the
closed eyelid. The exported joint order, parents, rest transforms, inverse
binds, skin weights, indices, hair, outfit, Tailored D files and eight
authored actions were checked against 0.35. A PC Godot comparison opened
both detail levels through Motion Lab and entered Game test with the native
sleeve active. Portraits use identical front, three-quarter and profile
cameras under the standard portrait key and a diffuse comparison light.
The Blink and 7° Jaw poses were viewed in both LODs. The difference is
clearest at close range. The gameplay distance checks use the ordinary Lab
and island cameras. No Android face candidate has been verified.

The candidate `art/Traveler-Game-Master.blend` can be opened for editing or
exported directly:

```sh
bash tools/single_humanoid/export-master.sh art/Traveler-Game-Master.blend /tmp/face-export
```

To regenerate the sculpt from the 0.35 game master in a separate staging
directory:

```sh
blender -b /path/to/0.35/Traveler-Game-Master.blend -t 3 --disable-autoexec \
  --python-exit-code 1 -P tools/single_humanoid/face_polish.py -- /tmp/Traveler-Face-Polish.blend
bash tools/single_humanoid/export-master.sh /tmp/Traveler-Face-Polish.blend /tmp/face-export
python3 tools/single_humanoid/check_face_polish.py /path/to/0.35/art/game-master /tmp/face-export
```

The span table addresses the stable near and far vertex IDs in the existing
master. Re-export and remeasure before using this script on a changed topology.
