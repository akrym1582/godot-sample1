# Sleeve backend comparison (isolated research, failed visual gate)

Run in a disposable Godot 4.8 editor checkout. No binary, engine override or
extension descriptor is part of the app. Start Motion Lab with the flags
below and select Rounded, or run the real HUD replay. Default Woven and the
other registrations do not enter this path. Do not distribute these studies.

```bash
study=(--continuous-sleeve-study --sleeve-cut-study --intrinsic-study --local-folds --strain-rates)
mode=(--coupled-sleeve)  # or empty for #61, or one of the two backends below
godot --headless --fixed-fps 60 --script tests/sleeve_cut_lab.gd -- "${study[@]}" "${mode[@]}"
godot --headless --fixed-fps 60 --script tests/cloth_transfer.gd -- near /tmp/near 60 "${study[@]}" "${mode[@]}"
python3 tools/cloth/inspect_transfer.py /tmp/near
godot --headless --fixed-fps 60 --script tests/sleeve_fabric.gd -- 60 near 8 /tmp/trace.jsonl "${study[@]}" "${mode[@]}" --paired-trace
godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- --rounded "${study[@]}" "${mode[@]}"
```

Repeat with far. Match both rate arguments at 30/60/90. Detailed snapshots
and paired traces are at 60 only. Use no mode plus --trace-309 at 90 Hz for
the original failing frame. Expect a failing peak check in that run.
PATCH compares both solves from the same post-contact state. Maximum residuals
are over the left panel, in mm, against slack-adjusted edge bounds, seam path
radii and frozen contact planes. Plane residual is not penetration depth.
The 36.87 mm edge 24–143 ended at 122.69 mm after the independent reach
projection vs 42.87 mm after eight alternating passes. These still leave
22.48 mm edge, 9.18 mm reach and 16.96 mm plane errors. Even perfectly
converged free points cannot shorten the 21 links with both endpoints
prescribed. Near tick 227, targets 166–170 span 97.83 mm for 76.19 mm of
material. The aperture and attachment need a compatible cut and skin path.

## Stock comparison

For this case only, select Jolt Physics explicitly in Project Settings and
restart, e.g. a temporary override.cfg with these contents in a clean copy.

```ini
[physics]
3d/physics_engine="Jolt Physics"
```

Use --stock-soft. Verify the backend line. A hidden indexed SoftBody3D
provides 330 points, 585 faces and 28 moving supports. Both backends share
seven isolated capsule targets (upper arms, forearms, hands and torso),
in a translating frame with world axes. Free particles receive the carrier
velocity change. Stock reads the completed prior step using the prior
orientation. Its bridge time excludes the physics server. It does not solve
the same-frame contact problem as the local version. Changing the project
backend can also change the player's motion. Stock collision is discrete
and the impulse is a body approximation. Neither Jolt arm probe includes
cloth self-collision, dynamic hakama, saya contact or the original sleeve
wind. Descent tests still require sleeve opening, and fail in both probes.

[Godot 4.8 backend](https://github.com/godotengine/godot/blob/6b1d9928d/modules/jolt_physics/objects/jolt_soft_body_3d.cpp#L125-L226)
uses the first surface, welds coincident positions and generates edges with
shared stretch/shear compliance, no dihedral bends or geodesic LRA. The
[public API](https://docs.godotengine.org/en/stable/classes/class_softbody3d.html)
offers pins, mass, stiffness, damping, pressure, precision and collision
filters. Separate render mapping is supplied by this project. Remove the
override for all other cases.

## Native comparison

The optional Linux x86_64 GDExtension runs its own single-threaded Jolt
world via CustomUpdate. It shares no internal engine pointers, objects or
ABI. The bridge passes packed arrays only. It uses 24 iterations, separate
shear, dihedral bends and geodesic long range attachments generated on the
spread cut before changing the initial pose. The native API also offers
skinned constraints, unused here. Capsule lengths are initialized once and
poses updated as static transforms, without swept velocity or friction
matching. No background updates or settings sharing are safe for this probe.
The two optional ablations are --native-rates (axial loss plus velocity cap)
and --native-folds (worn bend angles and a bounded chord interval sampled
once per tick). Neither enforces a unilateral bound inside Jolt iterations.

Build outside the game using [Jolt 5.6.0](https://github.com/jrouwe/JoltPhysics/tree/e77f175595e64cb44218cc9d9d56fc365ad0e36a)
and [godot-cpp](https://github.com/godotengine/godot-cpp/tree/7d69bf214ce5f4bd2a75ce9047f606bdd536e679)
as Jolt/ and cpp/ respectively. Both are MIT. Keep both copyright notices
and licenses with any build. Linux commands tested with GCC and SCons 4.9.1,
single precision. Set PROJECT to the absolute checkout path.

```bash
mkdir -p obj
find Jolt -name '*.cpp' -print0 | xargs -0 -P3 -n1 bash -c 'g++ -I. -DJPH_OBJECT_STREAM -DNDEBUG -fvisibility=hidden -fPIC -std=c++17 -O2 -ffp-contract=off -pthread -c "$1" -o "obj/${1//\//_}.o"' _
ar rcs libJolt.a obj/*.o
echo '{"enabled_classes":["RefCounted","OS"]}' >profile.json
(cd cpp && scons api_version=4.8 platform=linux target=template_debug arch=x86_64 build_profile="$PWD/../profile.json" -j3)
g++ -Icpp/include -Icpp/gen/include -Icpp/gdextension -I. -DJPH_OBJECT_STREAM -DNDEBUG -DDEBUG_ENABLED -DDEBUG_METHODS_ENABLED -fvisibility=hidden -fPIC -std=c++17 -O2 -ffp-contract=off -pthread -shared "$PROJECT/tools/cloth/native/sleeve.cpp" cpp/bin/libgodot-cpp.linux.template_debug.x86_64.a libJolt.a -Wl,--exclude-libs,ALL -o sleeve.so
```

Only in the disposable test checkout, put the locally built sleeve.so
and the following sleeve.gdextension side by side under res://study/ and
run godot --headless --import. Use --native-sleeve. No runtime downloads.

```ini
[configuration]
entry_symbol = "sleeve_init"
compatibility_minimum = "4.8"
[libraries]
linux.debug.x86_64 = "res://study/sleeve.so"
```

The earlier #62 proof would require separate NDK arm64-v8a and x86_64 builds of both
libraries and matching bindings, consistent precision, STL and CPU flags,
16 KB page support, verified packaging and on-device profiling. There is
no supported route through Godot's private Jolt objects. This is not an
Android implementation of the original comparison. See the new portable panel section below.

## Physical mesh audit

art/cloth/SleeveCut.blend contains the 11,530-vertex spread source with
Sodetsuke, Sodeguchi, Furi, Sodeshita and Sodeyama groups per side. The
reduced surface has 915 unique edges, 75 open boundary edges, 17 sewn and
11 upper cuff supports. All 80 extra vertices are free. They touch 346
triangles. Some material chords exceed the worn spacing by 6.22x, which
a single equality spring cannot represent without unfolding. Near and far
share the solver. Each outer/lining pair shares up to eight weights. The
9,522 near and 1,547 far pairs retain separate rest positions. Check
tools/cloth/audit_local.py against the spread source. Far material lengths
are estimates, and matching weights alone do not guarantee thickness.

art/cloth/TravelerCloth.blend hakama_ring has 216 sites and 1,128 links,
zero faces. The first 24 sites follow the waist. The other 192 respond
to gravity, airflow, return springs, two one-sided thigh planes, hip
pressure and scabbard correction. The cyclic 24 by 9 network wraps both
legs. There is no split between front and rear or left and right legs.
Pleats, thickness, and inside/outside are in the displayed mesh. Four
ring offsets drive each vertex, with no thigh bones. The draw surface has
7,199 / 1,007 vertices and 14,398 / 2,014 triangles near / far. Retain the
skirt network. A direct SoftBody3D conversion would need triangulation,
rest pleat support, independent bending and the existing descent response.
The mesh probe measures a 15 mm rest hem band in belt coordinates. Compare
each LOD with itself because their decimated hem samples differ.

## Arm coverage during hard braking

With the same base flags, use both --coupled-sleeve and --swept-arm.
This study uses the original arm contact band and previous surface locations
in the current coordinate frame. Relative normal approach consumes the free
gap first. Only the remaining inward step can generate tangential friction.
No skin is culled, no additional pin is introduced and the free hem receives
no such contact. The detector uses horizontal carrier acceleration evaluated
as a change in displacement at a reference 60 Hz. Blend from 16 to 24 mm
(about one third to one half of the forearm radius). Subdivide at 120 Hz
during the risk interval. These are design thresholds, not measured textile
properties. This is a predictive tangent plane, not continuous triangle CCD.
Pure local arm movements without carrier acceleration can still penetrate.

```bash
for lod in near far; do
  for variant in paired impact; do
    mode=(--coupled-sleeve)
    if [ "$variant" = impact ]; then mode+=(--swept-arm); fi
    prefix="/tmp/arm-$variant-$lod"
    godot --headless --fixed-fps 60 --script tests/cloth_transfer.gd -- "$lod" "$prefix" 60 "${study[@]}" "${mode[@]}" --coverage
    blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/cloth/arm_coverage.py -- "$prefix"
  done
done
```

This samples all 21 reversal ticks (218–238) plus seven other poses. Cast
from real skinned vertices with more than 70% weight on one upper/lower arm
along the posed normal against the two-sided, transferred sleeve for 200 mm.
A miss may be an intentional opening or an exposed surface. A hit does not
test backface culling or guarantee camera occlusion. Evaluate by segment
and within each LOD, then check the actual rendered sequence. The two skin
LODs have different samples. Coverage traces include expensive readback,
so do not benchmark whole tick time with --coverage.

### Guard result and limits

In the two-sided normal-ray audit at 60 Hz, ticks 218–238, misses fall
from 9701 to 5884 of 44079 near samples and from 438 to 278 of 1785 far
samples. At 232 near, the forearm subtotal falls from 789 to 40, upper
arms from 571 to 226. The large arm breakthrough disappears in both
side views at 229–233. The hand still catches folds. This is experimental.
At 255 the 40.75 mm edge still reaches 50.54 mm (50.36 before). The
near sample mean of per-pose p95 for edges above 5 mm only changes from
1.379 to 1.364. Triangle counts under 4% area fall from 762 to 646 but
the broader low-area count rises from 26347 to 26487. The 30/60/90 Hz
peak ratios remain about 2.23/2.30/2.44. Do not promote this profile.

### One-leg isolation on the unchanged tube

    godot --headless --fixed-fps 60 --script tests/hakama_lift.gd -- /tmp/lift.csv

For diagnostic images use a graphical Godot session without --headless,
adding --pictures after the CSV path. This loads the default Lab model
and holds its pelvis, gear, other leg and initial sleeve pose fixed. After
one second of warm-up the selected thigh flexes to 55 degrees and returns
with opposite knee rotation. This is a synthetic stress pose, not an
authored clip. The live, frozen-plane, selected-thigh-disabled and
rear-sector-disabled cases use independent tubes. Active counts are
unique sites moved more than one micrometre by the selected projection
during that tick. Sector labels use rest normal z above .45 or below
-.45. Coordinates are in the belt frame with the rest hip origin added.

From tick 0 to 72 the front/rear hem moves forward 144.39/26.17 mm
(left) and 161.84/23.56 mm (right). Seven front hem sites are directly
projected at hold and zero rear hem sites, although two rear hem sites
are active on the left at neutral. At hold one left rear site above the
hem is active. Dropping all rear projections for that thigh changes
absolute rear hem z by less than .01 mm at 72. The frozen-plane and
disabled controls have no appreciable lift response. Rear motion persists
through the coupled ring. It is not direct leg skinning. The large front
lift and visible thigh at this extreme angle merit separate review of the
contact planes and available skirt length before increasing mesh density.

### Repeated forearm breakthrough during sustained running

The braking detector misses a second failure. In the rear view during
constant running, left forearm normal misses rise from 14 to 196 in
one step (166–167, near). The arm can pass through the vent or a folded
panel while the character origin is not accelerating. Compare a second
debug flag, --arm-local, on top of --coupled-sleeve --swept-arm. This
tracks wrist travel relative to the translating character in common
axes. Predict contact over half to one forearm radius per reference tick.
Above one radius, subdivide the step as in hard braking. The normal impulse
still requires closing speed greater than the available gap. There is no
wrist carry or new pin. This can increase solver cost substantially.

For each of 30, 60 and 90 set hz, using separate prefixes for both modes
and LODs. Capture extra samples only for diagnosis, not timing.

```bash
hz=60
p=/tmp/arm-run-near
godot --headless --fixed-fps "$hz" --script tests/cloth_transfer.gd -- near "$p" "$hz" "${study[@]}" --coupled-sleeve --swept-arm --arm-local --coverage --run-coverage
blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P tools/cloth/arm_coverage.py -- --run-hz="$hz" "$p"
```

The run sample is 138–217 at 60 Hz, then 218–238 around the turn. Peak
combined forearm misses in the initial near run fall from 365 to 67 of
1142. This is a coverage proxy, not proof of no visible skin. A simple
per-vertex closing-speed gate alone reduced that peak only to 244 and
worsened the 228–238 window from 53 to 150. Keep all variants out of
the default player. Stretched segments and runtime cost remain blockers.

## Portable panel experiment on top of #64

This is **opt-in research**, not a release profile. No binaries or active
descriptors in the tree. Work in a fresh disposable checkout of the PR
with the official Godot 4.8 standard-precision editor, Linux x86_64, C++17,
GNU binutils and SCons 4.9.1. Use a new private directory outside the project.
Each build verifies the archives for Jolt 5.6.0 and godot-cpp (4.8 API)
at the revisions in build-panel.sh. Do not reuse another user's build cache.

```bash
out=$(mktemp -d)
bash tools/cloth/native/build-panel.sh linux "$out"
mkdir panel
cp "$out/linux/libpanel.so" panel/
cat >panel/sleeve.gdextension <<'DESC'
[configuration]
entry_symbol = "sleeve_init"
compatibility_minimum = "4.8"
[libraries]
linux.debug.x86_64 = "res://panel/libpanel.so"
DESC
godot --headless --import
opts=(--continuous-sleeve-study --sleeve-cut-study --intrinsic-study --local-folds
      --strain-rates --coupled-sleeve --swept-arm --arm-local --native-panel
      --sync-contact --fit-supports --jolt-folds)
godot --headless --fixed-fps 60 --script tests/sleeve_cut_lab.gd -- "${opts[@]}"
for hz in 30 60 90; do
  for lod in near far; do
    godot --headless --fixed-fps "$hz" --script tests/cloth_transfer.gd -- "$lod" "$out/$lod-$hz" "$hz" "${opts[@]}"
  done
done
python3 tools/cloth/inspect_transfer.py "$out/near-60"
godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- --rounded "${opts[@]}"
```

The last command currently fails the double-jump settling limit. Do not
relax that gate. For the on-screen comparison run `godot -- "${opts[@]}"`
and switch from Woven to Rounded. The touch replay checks both C++ instance
identities and completed substeps. Removing all flags from --native-panel
onward gives #64. Adding those flags one at a time compares the material
port, synchronized contact, fitted supports and finally Jolt fold graph.
The additional --reconcile-history experiment reduces blocked velocity,
but worsens the double landing and is not part of the candidate.

* Godot sends 330 material points in two panels, the worn reference, blade
  samples, arm and belt frames, per-point skirt envelope and material bounds.
  The 216-point hakama stays on the normal solver. Render transfer is unchanged.
* Both endpoint targets on each overconstrained fixed link may slide by
  half the excess per iteration. The 21 links have no free inverse mass.
  This changes the boundary, not the rest lengths. A small link residual
  does not prove a good fit. At 60 Hz, the largest support shift was 21.86 mm.
* C++ handles relative damping, separate aerodynamic pressure, integration,
  signed bend and length limits, reach, area ceilings and point/edge contact.
  The hybrid uses Jolt SoftBodySharedSettings::CreateConstraints on the spread
  cut, then calculates only bend references in the worn pose. It reuses Jolt
  geometry and the signed dihedral gradient with bounded corrections in the
  garment loop. It does not run a second rigid world or call Jolt CustomUpdate.
  The #62 --native-sleeve option remains the full independent Jolt comparator.
  Its missing garment contacts and air model make timings non-equivalent.
* The solver uses local unilateral projections, not full continuous collision
  or general self-contact. It cannot guarantee fabric length or thickness.
  In 15 near poses the mean of per-pose rendered p95 lengths for edges above
  5 mm was 1.359 times the cut. Turn frame 228 still has 24.21 to 58.91 mm.
  The result is not suitable for default use.

### Android installation check only

Set ANDROID_HOME, install NDK 27.3.13750724 (r27d), build-tools 36.1.0
and the normal 4.8 debug template, then from a clean tracked tree run

```bash
for abi in arm64-v8a x86_64; do
    bash tools/cloth/native/build-panel.sh "$abi" "$out"
done
bash tools/cloth/native/check-export.sh "$out"
```

The validation harness exports the actual Android and Android CI presets
in an isolated copy with separate app IDs, test scripts and a disposable
verification key. It assembles a test runner, not an update or a trial APK.
It verifies both packages and their single ABI, registration, MIT notices,
SHA-identical payload, 16 KiB ELF LOAD segments and ZIP alignment. Jolt and
the binding are statically linked with hidden visibility. Only sleeve_init
is exported. No access to Godot's private C++ ABI. The independent CI job
runs the packaged x86_64 replay on API 35. Its result says nothing about
ARM64 handset frame time. Normal game CI runs separately. Never distribute
the validation builds. Retain THIRD_PARTY.txt with any derivative extension.

### First measurements (Linux, software renderer for pictures)

At 60 physics ticks/s, the 420-tick far touch replay without ray logging
gave the following p95 in milliseconds. Sleeve time includes GDScript pose
and transfer work for both sides. The interval column also includes the
game, testing and dump overhead. These are single sequential desktop trials,
not frame rates on a device or estimates of individual constraint costs.

| Solver | Sleeve | Tick interval | Peak material edge ratio |
|---|---:|---:|---:|
| #64 GDScript | 42.60 | 77.74 | 2.099 |
| Material port | 10.29 | 69.46 | 2.162 |
| Plus sync | 9.99 | 59.41 | 2.468 |
| Plus fitting | 9.63 | 61.97 | 2.332 |
| Plus Jolt graph | 8.21 | 47.33 | 2.123 |
| #62 independent Jolt world, missing garment features | 6.63 | 50.61 | 3.455 (fails) |

For the hybrid graph the near 60 Hz run gave 7.81 / 49.04 ms.
Both LODs advanced each panel 540, 550 and 779 substeps in seven seconds
at 30, 60 and 90 Hz respectively. Maximum lattice ratios were 2.242, 2.123,
1.804. At 60 Hz the same 18 saved poses on both LODs matched to 0.001 mm.
The hakama samples also matched #64. Distinct numeric/contact paths can
diverge despite implementing the same features. A diagnostic that fed
both material-only implementations the same input at each of 1100 panel
substeps saw a p95 maximum point difference of 0.00012 mm for prediction
and 0.641 mm after projection, with an outlier of 16.24 mm. These are
not interchangeable replay states.

Peak uncovered forearm samples at 30/60/90 Hz in the 40/80/120-sample
near run window were 145/67/47 → 58/59/59 of 1142. In the 11/21/31-sample
turn window, 88/50/53 → 54/52/59. Openings count as misses. Five
300-sample lower-sleeve checks against skin went from 7 to 7 near and
5 to 20 far. A visual check shows a forward hook below the hand at
229–233 and bunching near the sword after takeoff. The improvement is
not consistent, particularly at 90 Hz. The release gate remains closed.

The Android template starts a project-local MainLoop only in the validation
copy. An earlier device check counted 420 native solves but stayed still:
the lab HUD's local coordinates were being injected as viewport coordinates.
The replay now transforms touches through the real HUD canvas. Native
counters alone cannot pass. The test must observe Auto run via the button,
11 m/s, reversal, exactly two upward launches with air charge consumed,
and a stationary grounded character at the end. PC portrait results at
30/60/90 Hz reached 11 m/s with two launches at each rate.

## D bag trial on the stock template

Use the existing native extension installation above in a clean desktop worktree.
The following debug launch registers Bag sleeve D as an additional choice and
starts on it. The original Woven and Rounded entries stay independent. No wrist
limit, pin, cut, solver parameter, or skin visibility change accompanies this
trial. Production exports have neither the flags nor the extension.

```bash
bag=(--continuous-sleeve-study --sleeve-cut-study --intrinsic-study
 --local-folds --strain-rates --coupled-sleeve --swept-arm --arm-local
 --native-panel --fit-supports --sync-contact --jolt-folds --pocket-sleeves
 --surface-fit --rim-contact --face-sweep --bag-trial)
godot -- "${bag[@]}"
godot --headless --resolution 540x960 --fixed-fps 60 --script tests/cloth_transfer.gd -- near /tmp/d 60 "${bag[@]}" --both-lods
for fps in 20 60; do
    godot --headless --fixed-fps "$fps" --script tests/descent_cloth.gd -- "${bag[@]}"
done
```

The physics tick rate is 60 Hz. The last two invocations change the frame
schedule only. They test the response to descent airflow, not the ability to
maintain wall-clock framerate on a device. Each LOD replay checks both native
identities and substep deltas before retaining the same simulation through
two further reversals with double jumps. BAG_REST reports differences from the
first recovery in the character frame, mean hem drop relative to the material
anchors, oriented cuff area vector and maximum grid edge ratio. The idle clip
keeps breathing. The guards catch gross inversions and divergence, not every
possible intersection or crease.

The bag job sets PANEL_VARIANT=bag for check-export.sh and avd-panel.sh.
Both exports use throwaway verification identities, never an owner key. One
boots the replay directly. The other restores Motion Lab and uses the normal
render clock. The ARM64 application is inspected only. An x86_64 API 35 AVD
runs the export, then checks the UI and both HOME patterns with D and Woven on
the same device. Failures in any comparison are retained. The original
dihedral replay has its own matrix entry.

## Owner trial and source assets

The private 0.34 export contains one registration. In a clean staging copy,
run stage-bag.py with the directory built by build-panel.sh for both Android
ABIs and Linux. Copy art/cloth/{pocket,pocket-oriented,spread-cut}.json into
the copy before staging, or start with the full checkout. The exporter
assembles the verified D transfer data, strips the other sleeve entries and
checks the signed APK. See check-bag.sh for the unsigned-to-signed workflow
with a disposable CI key. An owner build uses its existing local signing
key and verifies the certificate before sharing the ARM64 package.

The Blender sources and source generators stay in the checkout. The
tanmono-fit branch contains the separate 2D fitting checkpoint. Before
promoting a new Blender master, regenerate both LODs and cloth data from it.
Check hierarchy and rest signatures with model_registry.gd, mapped weights
and LOD bindings, Blink and motion playback, seam/transfer correspondence and
recovery. The current stock art master has 51 joints. The game canonical
rig has 91. The next authoring pass must replace the master together with
its conversion and export path. Native solver code is built independently.

The #69 comparison confirmed 550 native sleeve steps per side in both LODs
on API 35. D and Woven each passed three ordinary HOME cycles. Rapid HOME
can stop rendering with EGL_BAD_SURFACE on both. For the standing upper arm,
the outward median cloth clearance was 26.5 mm in Woven and 52.5 mm in D.
The rendered surface and the physical lattice differed by less than 1 mm
in the median at the measured upper-arm sections. Both pattern ease and
contact geometry should be checked before changing that fit.
