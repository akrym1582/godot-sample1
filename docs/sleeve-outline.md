# Traveler outer sleeve contour study

The marked contour is the facing-camera side of the shoulder-to-wrist
outline. It includes the elbow and outer forearm where the free panel
curves back to the cuff. A change confined to the very top of the
sleeve misses part of this outline.

At the matched standing pose in a 980 × 640 render, the character's
right sleeve sits 30, 50 and 60 pixels outside the skin outline
(median of seven profile heights each, upper arm, elbow and forearm).
Its draw outline is within 1, 6 and 2 pixels, respectively, of
the projected physical mesh envelope. The dominant draw weights
trace from the grid's column 10 at ranks 1–3 down to columns 8–9 at
ranks 5–7. The open cuff itself starts on rank 8. Moving the transfer
weights alone would change the rendered cloth relative to its actual
contact surface.

Two trials keep Tailored's flat pattern, seam and cuff data. Trial A
changes the outer fold in the initial worn mesh, moving 30 sites per
sleeve by more than 1 mm and 24 mm at the peak. The material edge
lengths, area, reach, supports, cuff ring and lower pouch positions
are untouched. Trial B uses the same fold and reduces the auxiliary
outer forearm plane padding by up to 10 mm. The point capsule, edge
capsule and swept face contact remain in force. The plane change
fades in and out away from the elbow and wrist and does not act on
the inner half of the arm.

| Inward shift in pixels at right-side outline | Upper arm | Elbow | Forearm |
|---|---:|---:|---:|
| A, folded shape | 3.9 | 0.4 | 1.8 |
| B, with reduced forearm plane padding | 3.9 | 0.5 | 1.8 |

The folds look similar head-on and at the side. The wearer can bend the
arm, but the fabric keeps almost the same spare width after settling.
Changing the initial fold or removing a small extra contact margin
does not resolve the persistent outer contour. Keep Tailored as the
comparison. A new pattern can redistribute transverse ease at the
outside upper arm and forearm while preserving longitudinal and
diagonal reserve across the bent elbow and keeping the original opening.
Confirm the new pattern in the worn poses before changing collision.

## Reproduce

Run the D desktop debug setup in tools/cloth/native/README.md. Add
`--fit-upper-shaft --fit-skirt-clearance-slow --cuff-fit-tailored` for
the comparison. Generate A with:

    python3 tools/cloth/fit_outline.py art/cloth/pocket-cuff-tailored.json art/cloth/pocket-cuff-outline.json

Select A with `--cuff-fit-outline`. For B, build the updated Linux
extension and add `--fit-outline-contact`. The measured contour comes
from `tests/sleeve_fit_sections.gd` at 980 × 640 with both ordinary
study flags and `--sleeve-outline`. Omit `--bag-trial` for that script's
direct existing model registration. The binary projection records
contain the camera-space joints, skin, draw mesh and physical mesh.
For native motion steps and triangle intersections, use the recipe
from docs/cuff-fit.md with `--both-lods --face-audit --cuff-audit` on the
60 Hz run. Enable `--bag-trial` for the ordinary D entry point of that
replay.

## Motion checks

At 60 Hz both trials pass the near and far native touch replays, each
with 550 solve steps per sleeve for the main sequence. The 19 sampled
frames in each LOD have no forearm/sleeve face intersections in either
trial. The opening's projected perimeter median is 386.3 mm in Tailored,
388.5 mm in A and 389.5 mm in B. The final mean drop of the two pouches
after three reversal and double-jump sequences was 305/284 mm in
Tailored, 297/285 mm in A and 302/281 mm in B. Native peak edge/rest
ratios were 1.506, 1.543 and 1.532. This check does not certify identical
folds. Both trials remain optional desktop experiments.

The descent airflow test adds a separate limit. In the far single jump
test, B's residual after settling was 16.1 mm against a 14 mm cap
(Tailored 4.9 mm), even though the trajectory and ground motion were
identical. The near double jump residual was 4.9 mm (Tailored 7.1 mm).
The hakama's near double-jump airflow changes stayed at 17.4 mm of lift
and 8.0 mm of spread in both. The older sleeve-cut Lab assertion
recognizes the dihedral and material backends only; it rejects the D
backend by ID. The actual app video test loads D in Motion Lab, switches
both LODs, enters the island and completes two stress sequences at
11 m/s with four accepted jumps and a grounded stop each time.
