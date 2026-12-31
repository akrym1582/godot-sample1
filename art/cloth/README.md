# Traveler cloth profile

Open **TravelerCloth.blend** in Blender 4.3.2. The four collections each use the same 749 proxy vertices and six named regions. Enable a study collection in the Outliner to edit its simulation proxies in the original bind frame.

## Editing

- Select a proxy and edit its points in **Edit Mode**. In **Object Properties → Custom Properties**, edit that region's mass ratio, damping, wind, inertia, bending or clearance as available. Metres are used for positions and clearance. The Blender axes convert to Godot as `(x, z, -y)`.
- **Anchor** and **Free** are complementary weights. The fully sewn points and each ordered constraint have stable IDs. Their membership and connectivity are fixed for this solver version. For the wrap, intermediate Free weights tune sliding along the seam. **Support** tunes local stiffness in the hakama and sleeve pockets. **Drape** blends a pinned sleeve point between the forearm and drape anchors. Edit the sleeve/pocket/ring/wrap rest geometry without renumbering points or adding, deleting, or reconnecting edges.
- In the fitted sleeve solver, **Free** multiplied by **swing_release** determines how loosely the cloth follows the arm. The baseline and wind study keep `swing_release` at zero. The Sleeve study grades it toward the bottom of the pocket.
- The Inertial collection exports `sleeve_solver: inertial`. The pocket mouth ends and the shoulder and cuff ends of the underarm rail are the moving seams. The remaining points carry world-space history and receive arm motion through fabric constraints and contact. The solver retains the collar, cuff, torso, skirt and scabbard support, limits sudden inversion along gravity, and passes a bounded fore-aft underarm displacement to the skin. The simulation adds no sagittal wrist-velocity force or sleeve goal tied to the current arm pose.
- For the hakama ring, sleeve pockets and wrap, the Mesh **Edge** attribute **stiffness** is the strength of each ordered spring. The shoulder, cuff and underarm grids use solver-defined constraints with editable region responses and clearance. The first row of the underarm proxy defines the suspension rail; the remaining rows supply the seed shape.
- **mass_ratio** is an effective response relative to the existing solver calibration. It modifies spring or wind response while gravity remains an acceleration. Damping is per second. These values target IslandLife's position-based cloth solver; they are not calibrated Blender Cloth modifier settings or measured fabric kilograms.

Re-export from the project root:

```sh
blender -b --factory-startup --disable-autoexec art/cloth/TravelerCloth.blend \
  --python-exit-code 1 -P tools/cloth/export_profile.py -- avatar/cloth
```

The exporter reads the named proxy, stable vertex/edge IDs, coordinates, vertex groups, material and collider roles. Both the exporter and the runtime reject unknown versions, units, missing or non-finite/out-of-range properties, collapsed links, changed pin groups or mismatched topology. Godot loads the JSON, integrates cloth and owns skin transfer, collision and stability. No simulation cache or Blender script is required by the app. The source `.blend` is excluded from exported packages.

The wind study changes only relative mass to 0.78, damping to 80%, and wind response to 1.25 on the hakama, sleeve pockets and underarm. The sleeve study keeps those settings and changes the free-side sleeve response. The paired test uses the same inputs for one- and two-stage jumps and for walking, reversal and stopping in both LODs.

```sh
godot --headless --fixed-fps 60 --script tests/cloth_profiles.gd
godot --headless --fixed-fps 120 --script tests/sleeve_inertia.gd -- --sleeve-matrix
```
