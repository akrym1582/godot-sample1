# NeDO CPU cloth feasibility

This offline comparison uses pmorken/nedogodot commit
`174fce00f3ac2a2a6d6d58c1b5ad6a92991e0c44`. It reuses the original
NeDO-derived C++17 core and the checked-in NDTA-format checkpoint rather
than loading a PyTorch pickle. The source, weight and mesh stay local.
The upstream-derived code uses Apache-2.0. Its notices list training data
and an SMPL body model with non-commercial conditions. Distribution of
the checkpoint is outside this study and its redistribution permissions
have not been resolved. No third-party package code, weights, or assets
are carried in the game branch.

## Reproduce

Generate `drivers.json` on the separate `codex/hybrid-cloth-study` branch
from the staged Tailored D Motion Lab at 30 Hz. Use its cloth JSON with the
driver. Linux requires a C++17 compiler, Python 3, curl and tar.

```sh
bash tools/cloth/nedo/run.sh /path/to/drivers.json /path/to/panel/bag.json /tmp/nedo-run
```

The adapter uses the 330 D sleeve points and the 216 hakama points with
their original triangles and sewn pins. The sleeve model uses each
triangle's material-space dimensions independently of its initial drape.
The skirt uses its authored ring rest positions. A simple articulated
capsule envelope follows the recorded arm, torso or legs. A flat floor
is available in the CPU harness. This capsule setup does not replicate D's
swept finger faces, saya and hakama interactions. The NeDO wind test is
a uniform force test, not a match for the aerodynamic pressure in D.

## Measured result

Linux x86_64 on a shared development machine. NeDO ran 241 steps at 60 Hz
of the ACCAD turn. The sleeve comparison below uses the same 930 material
edges and samples all methods at 30 Hz. CPU timing covers NeDO step only
and excludes rendering. D samples come from the normal prepared game
Motion Lab. Lower is better for the listed stretch and residual motion.

| Case | Edges p95 / max ratio | Final half-second RMS |
| --- | --- | --- |
| Live D sleeve | 1.057 / 1.444 | 9.51 mm |
| Blender baked sleeve | 1.078 / 1.805 | 12.91 mm |
| NeDO CPU sleeve, 2 iterations, calm | 1.875 / 11.382 | 29.26 mm |
| Live Godot hakama | 1.185 / 1.840 | 0.05 mm |
| Blender baked hakama | 1.191 / 2.417 | 2.24 mm |
| NeDO CPU hakama, 2 iterations, calm | 1.314 / 2.211 | 53.98 mm |

Under concurrent CPU load, the two-iteration sleeves and hakama measured
182 and 85 ms p95. Five iterations with the wind force measured 398 ms
p95. The sleeve's worst 23.32 mm edge measured 265.40 mm in the calm
two-iteration take, around tick 212. The recorded sewn support could lag
the moving target by 478 mm, and the identical display transfer shows
skin exposed near the shoulder and distorted cloth. This is a failure of
this tested setup. The larger iteration budget in the wind test did not
make the sleeve stable. The skirt held its pins in the calm take and still
had excessive residual motion. The collider/calibration differences
prevent an inference about the method's best achievable quality.

Six targeted upstream fixture tests passed (573 assertions). The full
standalone build ran 129 test cases and passed 127. The deforming-mesh
contact-normal comparison exceeded its tolerance (0.000303 vs 0.0001)
and the sphere drape ended with four self-intersections (expected zero). The NeDO
positions were replayed through the normal near-detail D render mapping
in Godot, with no CPU inference in the game process. CPU GDExtension,
RenderingDevice, Android ABI and actual mobile performance remain open.
Current IslandLife uses Compatibility, so a compute backend would
introduce a renderer choice. The reported desktop GPU timings for other
meshes are not results for this project.

References: [NeDO project](https://zhoujingyu.com/nedo/),
[original implementation](https://github.com/zhojyu/nedo),
[community CPU/GPU port and weight notices](https://github.com/pmorken/nedogodot/blob/174fce00f3ac2a2a6d6d58c1b5ad6a92991e0c44/THIRD_PARTY_NOTICES.md),
[experimental GDScript GPU port](https://github.com/jacoballessio/NeDO-for-godot),
[separate Blender add-on](https://github.com/Ni-zav/nedo-blender).

## Contact and prescribed-pin diagnosis

The diagnostic sorts the same support IDs used by the core, interpolates
the 30 Hz trajectories to the end of each integration step, and can
align initial position to the frame-zero target. All inputs continue to
use metres and Godot Y-up. It starts with one sleeve held still, then
uses 15 percent of the recorded arm and seam trajectory, then repeats
the first half second of the unscaled two-sleeve turn. The small tests
use the upstream 1/300 s timestep and 10 iterations.

```sh
bash tools/cloth/nedo/diagnose.sh /path/to/drivers.json /path/to/panel/bag.json /tmp/nedo-run
```

| Condition | Pin error, one sleeve held | Pin error, one sleeve gentle | Pin error, two sleeves at 60 Hz |
| --- | ---: | ---: | ---: |
| No contacts | 0 mm | 0 mm | 0 mm |
| Self only | <0.001 mm | 4.44 mm | 230.34 mm |
| Body only | 0 mm | 0 mm | 0 mm |
| Body and self | <0.001 mm | 4.51 mm | 233.21 mm |

The first >1 mm deviation during the gentle move with both contacts was
point 95 at step 68, 0.227 seconds. Its target was 35.12 mm outside the
nearest forearm capsule. With self contact alone the same point first
missed at step 69. With both contacts, 37 vertices were truncated on
step 68. In the full turn at 60 Hz, the first affected point was 5 on
step 1. Its target was 8.82 mm inside the approximate torso capsule, but
the same deviation occurred when only self contact was active. Body
contact by itself followed the pins and still cannot replace the joint
contact test. Its no-self run allows folds to cross.

With both contacts, 300 Hz and ten iterations, the full turn still
missed by 240.88 mm, with a 6.82 maximum material edge ratio in the
first half second. The initial deviation was on step 1 at point 71,
whose target was 6.05 mm outside the nearest forearm capsule. The largest
two-sleeve error precedes the prior 478 mm full-take maximum. Fixing time
interpolation and beginning at the first target did not resolve it.
The CPU core applies pinned targets to a proposal before DAT truncates
the motion. The ablation identifies that interaction as the dominant
source of lost pin travel in this fixture. A body-only or post-projection
override is insufficient evidence of safe contact.

The full short-window run with both contacts measured about 420 ms p95
per 300 Hz step on this shared CPU. This is time spent inside the solver
and excludes mesh transfer and drawing. A Vulkan Mobile probe failed to
initialize `VK_KHR_surface` and fell back to OpenGL llvmpipe. No hardware
render node or NVIDIA device is present. The pinned community extension
descriptor provides Windows/Linux x86_64 and macOS framework entries,
with no Android ABI. GPU and Android results therefore remain unknown.
The replay of the CPU output through Traveler's ordinary display
mapping shows early creasing and a pulled sleeve during the turn.
