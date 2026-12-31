# Traveler cloth profile

Open **TravelerCloth.blend** in Blender 4.3.2. The `traveler-default`, `traveler-soft-study` and `traveler-sleeve-study` collections each use the same 749 proxy vertices and the same six named regions. Enable a study collection in the Outliner to edit it. The actual Traveler body mesh, textures, skin and costume are still the existing project assets. This file shows their simulation proxies in the original bind frame.

## Editing

- Select a proxy and edit its points in **Edit Mode**. In **Object Properties → Custom Properties**, edit that region's mass ratio, damping, wind, inertia, bending or clearance as available. Metres are used for positions and clearance. The Blender axes convert to Godot as `(x, z, -y)`.
- **Anchor** and **Free** are complementary weights. The fully sewn points and each ordered constraint have stable IDs. Their membership and connectivity are fixed for this solver version. For the wrap, intermediate Free weights tune sliding along the seam. **Support** tunes local stiffness in the hakama and sleeve pockets. **Drape** blends a pinned sleeve point between the forearm and drape anchors. Edit the sleeve/pocket/ring/wrap rest geometry without renumbering points or adding, deleting, or reconnecting edges.
- In the sleeve pocket and underarm meshes, **Free** multiplied by **swing_release** determines how loosely the cloth follows the arm. The sleeve study grades the weights from the supported shoulder and mouth to the fully mobile bottom row. The simulation reduces the pull towards the arm and carries a bounded part of the underarm motion through to the skin. The baseline and wind study keep `swing_release` at zero. Capsule, palm, bodice, skirt and scabbard clearance remain in the solver.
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
```
