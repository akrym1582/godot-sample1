# Blender cloth playback with a live sleeve solver

This developer experiment starts from the 0.35 91-bone master and the
same Tailored D point IDs, sleeve cut, cuffs, and near/far display mesh
transfer. The released app still uses live `panel-sweep-v1`. The comparison
loads no external code or file through the normal menu.

## Reproduce

Prepare the standard D checkout with `bash scripts/prepare-d.sh`. Use
Blender 4.3.2 and Godot 4.8 from the same shell.

```sh
bash tools/cloth/hybrid/run.sh /tmp/cloth-study
godot --headless --fixed-fps 60 --script tools/cloth/hybrid/replay.gd -- free /tmp/cloth-study/cache.json /tmp/cloth-study/free.json
godot --headless --fixed-fps 60 --script tools/cloth/hybrid/replay.gd -- terrain /tmp/cloth-study/cache.json /tmp/cloth-study/terrain.json
godot --headless --fixed-fps 60 --script tools/cloth/hybrid/replay.gd -- game /tmp/cloth-study/cache.json
```

`run.sh` records normal Motion Lab idle, ACCAD walking, running, turn and
running jump at 30 Hz. The recorded poses include the exact D seam and
cuff targets, the arm and torso proxy paths, and the hakama's waist and
leg paths. The Blender script verifies the authored sleeve point positions
against the master, builds moving capsules, and bakes a 330-site sleeve
and 216-site hakama. Open cuffs and the single waist ring remain open.
Blender uses the first worn frame as part of its rest setup. It does
not implement D's independent material-length, reach and fold metrics
or its swept finger and scabbard contacts.

The cache uses metres, fixed point IDs, 30 Hz and the Godot actor basis.
Its header records a master hash and the exact cloth data hash. Godot
interpolates the cloth centers at the motion phase and uses the ordinary
D render transfer. At 60 Hz the cached points reached that transfer
unchanged. The experiment evaluates positions on the CPU, as opposed to
a shader sampling a VAT. It does not package the cache. The five motions
occupied 7,643,727 bytes of text, or 2,866,864 bytes gzip, including both
garments. The skirt bake is present for offline inspection. The on-screen
comparison always uses the live Godot hakama while changing the sleeve mode.

An editable turn fixture and its evaluated point file can also be made
directly:

```sh
blender -b art/Traveler-Game-Master.blend -t 4 --disable-autoexec --python-exit-code 1 \
  -P tools/cloth/hybrid/bake.py -- /tmp/cloth-study/drivers.json /tmp/turn.json \
  --clip Female1Turn --blend /tmp/Traveler-Hybrid-Turn-Bake.blend
```

The hybrid contributes a capped acceleration before D projects its native
constraints. It leaves fixed sites entirely to the existing supports, fades
out distant goals, and targets only the free lower pocket in the more
restrictive comparison. The stress harness exercises changes in pose
speed and direction, a mid-clip restart, and clip switches. The Game test
harness uses actual touch input, offers an idle reference at low speed,
and disables it while the character is sprinting, changing state, or
airborne. The baked mode is a fixed reference view. It ignores the
external gust and does not solve contacts.

## Physika

Reviewed [Physika](https://github.com/voyager-so/physika/tree/45bb95d3294d7770b04d9fcbb96c154c32f08d44)
and its [Blender Cloth](https://github.com/voyager-so/physika/blob/45bb95d3294d7770b04d9fcbb96c154c32f08d44/docs/cloth.md),
[Godot and VAT](https://github.com/voyager-so/physika/blob/45bb95d3294d7770b04d9fcbb96c154c32f08d44/docs/game-engines.md)
and [standalone](https://github.com/voyager-so/physika/blob/45bb95d3294d7770b04d9fcbb96c154c32f08d44/docs/standalone.md)
guides. The native engine, cloth library, and Python package are MIT or
Apache-2.0. The Blender add-on is GPL-3.0-or-later. Physika's documented
Blender bake targets Blender 4.5+ and supported NVIDIA or Apple hardware.
The project uses 4.3.2 and this PC has no supported GPU for the add-on.

On the same x86_64 PC, the official Physika 0.6.0 standalone wheel did
run on the CPU. It baked its four-point example and exported position
and direction EXRs, a mesh and a VAT manifest. The same CPU runtime
also exported the actual 330-point Traveler sleeve cage to a 24-frame
30 Hz VAT with moving seams in a body-contact-omitted diagnosis:

```sh
python3 -m pip install physika==0.6.0
python3 tools/cloth/hybrid/bake_physika.py /tmp/cloth-study/drivers.json /tmp/sleeve.vsim \
  --frames 24 --omit-colliders --vat /tmp/sleeve.vat
```

With the moving arm and torso capsule meshes present, the real sleeve
test stopped at frame 9 with `pin_conflict: Prescribed surfaces cross`.
That take is not a working body-contact bake. Its failure may involve
overlapping approximate capsules and hard kinematic supports. The
official VAT shader was not tested in this build. The Godot visual
comparison uses the independently baked Blender Cloth proxy data.

## PC results

Matched near/far Motion Lab frames, 60 Hz simulation, with 4 m/s lateral
and 2 m/s forward gust components. The maximum arm overlap is a
capsule-to-free-cage-point diagnostic, not a rendered skin-face depth.
The sleeve time includes prediction, contact and display transfer for
the three alternatives. Timing fluctuated with concurrent work on
this shared PC.

| Near-detail test | Live D | Blender-only replay | Weak guide | Free-pocket guide |
| --- | ---: | ---: | ---: | ---: |
| Turn gust response, RMS | 46.1 mm | 0 | 40.8 mm | 37.3 mm |
| Turn arm proxy overlap, max | 6.6 mm | 30.8 mm | 16.0 mm | 18.0 mm |
| Turn edge length, max/rest | 1.447 | 1.805 | 1.446 | 1.437 |
| Jump edge length, max/rest | 1.524 | 2.947 | 1.491 | 1.487 |
| Jump final half-second RMS | 24.8 mm | 25.0 mm | 29.9 mm | 17.4 mm |

In the same turn run, p95 sleeve step was 16.95 ms live, 5.46 ms replay
and 30.30 ms weak guide. The point-trajectory cache does not make the
hybrid cheaper because it still solves D. The free-pocket guide timing
was recorded separately. Guide variants preserved the main shape and
gust response, but they still worsened arm clearance during the turn.
A sloped diagnostic surface at sleeve height was tested with a bounded
projection ahead of the native solve. It left 80.2 mm peak overlap for live D,
84.1 mm for the weak guide, and 70.0 mm during playback. The
standalone projection is not suitable for terrain integration. No claim is made
about the island terrain or a terrain-aware final solver.

The decoded comparison shows a backward cuff projection and arm exposure
during parts of the Blender-only jump. The weak hybrid is visibly closer
to live D. The existing two LODs and the 72-motion normal PC application
smoke passed with native D. The touch-controlled game replay reached
11 m/s, reversed, accepted exactly two of three jump taps, and returned
to the floor in both LODs. Both runs recorded 684 native steps per sleeve,
211 ticks with an active idle guide and 73 airborne ticks without a guide. The hybrid remains a comparison candidate.
A thin baked reference is useful for authored shots or as a confidence
gated idle guide. These results do not support replacing the normal
sleeve solver. Android, game-physics rate changes, arbitrary live terrain,
and a Godot VAT renderer were not evaluated here.

### One-time relaxed start and VAT verification

The one-time start places free sites at the final relaxed Blender pose,
with equal current and previous positions. It accepts the pose per sleeve
only when the sewn and cuff supports match within a 20 mm RMS gate, and
then clears the reference. Fixed sites still come from the current rig.
There is no ongoing pose guide. On both display LODs, live D kept the
pins precisely on target and ran through the subsequent gust. The first
displayed step reduced the longest material-edge ratio from 1.485 to
1.320 and the sampled arm proxy overlap from 1.28 to 0 mm. The two cloth
histories still differed by 34.1 mm RMS after 2.5 seconds. Matched images
show a softer initial lower fold and only a modest visual difference
after the gust. This is an idle initialization result rather than a
validated production spawn, turn, equipment contact or terrain change.

```sh
godot --headless --fixed-fps 60 --script tools/cloth/hybrid/replay.gd -- seed /tmp/cloth-study/cache.json /tmp
```

The real 330-point Physika sleeve VAT for the no-body diagnostic was
also played with Physika's [official Godot sample](https://github.com/voyager-so/physika/tree/45bb95d3294d7770b04d9fcbb96c154c32f08d44/examples/vat/godot).
Its readback shader matched 330 of 330 positions within 0.1 mm at each
of frames 0, 12 and 23. The renderer was desktop Mesa llvmpipe using
Compatibility. This verifies the position playback format without
demonstrating runtime collision, mobile performance, or physical
normal fidelity. Generate reference frames directly from the take and
run the official sample at the pinned revision:

```sh
python3 tools/cloth/hybrid/verify_physika_vat.py /tmp/sleeve.vsim /tmp/sleeve.vat /tmp/sleeve-reference
godot --resolution 256x256 --path /path/to/physika/examples/vat/godot -- /tmp/sleeve.vat /tmp/sleeve-reference
```

The capsule geometry diagnostic found pins 0 and 5 inside the actual
triangulated torso envelope in frame 9 by 7.89 and 1.30 mm. Neither
arm envelope enclosed those pins at that frame. This is an identified
inconsistency in the approximation. Removing the torso envelope still
failed at frame 9, so those two enclosed pins are not sufficient to
explain the abort. Removing all body colliders passed. Physika reports
a prescribed-surface conflict and does not identify the exact failing pair.
