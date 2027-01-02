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
