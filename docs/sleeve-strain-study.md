# Sleeve strain study

The Rounded profile continues to be selectable through the same lab menu. A debug Godot build can enable either study while using Rounded. Neither is enabled in the app's regular startup.

- `--sleeve-material-study` tightens the extension ceilings along the warp, weft and cell diagonals. Eight alternating passes spread tension, including a pass sequence after the underarm and palm contact projections. The material bounds limit extension and allow shortening for folds. They are tuning targets for a heavy woven fabric.
- `--sleeve-seam-study` also locates the two upper pocket corners in the same current sleeve frame. The free rows remain world-space cloth. A separate budget of four weights per driver keeps the fitted and simulated contributions at the intended ratio. The fitted wrist lip and previous contact code are retained.

## What the tests distinguish

The previous profile has one fixed pocket corner per sleeve. Its simulated underarm supplies that corner. The wrist-side tether fades when the allowed cloth length is exceeded. This works for a hanging pocket, but the draw mesh still blends skin at the fitted wrist with the trailing pocket across a narrow band. In a reproduction at 60 Hz late in the dash, the left cuff target and nearest pocket cage point were separated by about 1.22 m. The corresponding modeled top-edge path in the pocket is 286 mm. Four neighboring render influence positions straddled that separation. Their difference matched the actual proxy Skeleton3D poses. Giving more weight to a shared cage reduced the worst stretching below the band and made the band itself stretch more.

The material-only study reduces the actual pocket path elongation. The seam study has less visible rearward pull in the running and jump comparison. Stretched edges remain around the fitted transition, especially on the lighter mesh. Some triangles also collapse into narrow folds more often. This study is useful for diagnosis and is still below the visual standard for a trial APK. The next mesh change needs a sewn perimeter shared between the fitted and loose surfaces, with both faces of the pocket mapped continuously to that surface. Neither more projections on the pocket cage nor another abrupt change in skin weights can provide that perimeter.

## Reproduce on the island

```sh
for rate in 30 60 90; do
  for lod in near far; do
    godot --headless --fixed-fps "$rate" --script tests/sleeve_fabric.gd -- \
      "$rate" "$lod" 8 "/tmp/rounded-$rate-$lod.jsonl"
    godot --headless --fixed-fps "$rate" --script tests/sleeve_fabric.gd -- \
      "$rate" "$lod" 8 "/tmp/seam-$rate-$lod.jsonl" --sleeve-seam-study
  done
done
python tools/cloth/sleeve_strain.py avatar/cloth/traveler-woven-shaped.json \
  /tmp/rounded-60-near.jsonl /tmp/seam-60-near.jsonl

godot --headless --fixed-fps 60 --script tests/descent_cloth.gd -- --rounded --sleeve-seam-study
```

The touch sequence walks, accelerates to 11 m/s, reverses direction and submits three taps for a double jump. The trace reports fixed rest-mesh samples around the lower panel and around the fitted transition. It separately records low-area triangle pairs below 25% of their rest area and near-degenerate pairs below 4%. The analysis sums edge lengths along each shortest rest-mesh route from the sewn corner to the hem, then evaluates those same edges in the simulation. The cuff gap is a straight-line separation of two drivers with different support and does not by itself measure fabric strain. The Android workflow continues to test packaging and the ordinary app route.
