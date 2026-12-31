# Free sleeve comparison

Select **Traveler · Free sleeve** in Motion Lab. The same selection also offers **Game test · Free sleeve**. Traveler · Hanging is the comparison profile. The game and the six previous selections keep their existing behavior.

The body-side pocket sits on the simulated underarm seam introduced in Hanging. At the wrist side, the loose pocket reaches a slack tether defined by wrist and elbow positions. Auxiliary drape animation has no direct influence on this tether. The fitted cuff still uses wrist support and the existing finite hand contact. The sleeve panel receives the solved cage movement without the cuff-edge facing offset. Rest-space weights gradually move from fitted support on the wrist opening and seam to the four surrounding simulation points on the loose panel.

The editable cloth material and pin layout remain in `art/cloth/TravelerCloth.blend`. The Free sleeve profile reuses the Hanging export, `avatar/cloth/traveler-inertial-study.json`. Blender defines the topology, proxy weights and material. Godot evaluates the runtime support points, panel constraints, contacts and skin transfer. The garment meshes, both LODs, authored skeleton and animation data are shared.

## Reproduce the comparison

```sh
godot --headless --fixed-fps 60 --script tests/sleeve_rotation.gd -- 60 5 near
godot --headless --fixed-fps 60 --script tests/sleeve_rotation.gd -- 60 6 near
godot --headless --fixed-fps 60 --script tests/sleeve_hold.gd -- 60 5 near /tmp/hanging-hold.jsonl panel
godot --headless --fixed-fps 60 --script tests/sleeve_hold.gd -- 60 6 near /tmp/free-hold.jsonl panel
```

Use `far` for the far mesh, and use matching physics rate and frame-rate arguments for 30 or 90 Hz. The rotation test samples both sides at maximum backward swing from the existing Motion Lab walk. It holds the pose before rotating one joint while keeping the wrist position fixed. Results include the time control, fitted cuff, inner transition, lower panel, and noncontact-region displacement, triangle normal change and edge strain. The noncontact test uses clearance from the test hand and forearm centerlines. It measures response outside those capsules and allows for collisions with other body parts. The holding test releases the paused limb back to the same motion and reports the actual mesh's angle from vertical. The seam construction sources and Blender gravity reference are in [Hanging sleeve comparison](sleeve-hanging.md).
