# Hanging sleeve comparison

Traveler · Hanging uses the Drape costume and reduces the load that the cuff applies to the body-side return of the sleeve pocket. The existing five selections use their previous bindings. The new selection uses the same character, material profiles and motion catalog.

The inner pocket corner follows a simulated point on the underarm panel, sampled in the current skeleton frame from the previous physics step. This models an attachment between two cloth patches at the same front-to-back depth. The outer corner can move within 75 mm of the wrist-side support before the constraint becomes taut. The fitted cuff remains on the wrist. A finite hand capsule lets the fabric slide to either side instead of sending it to a fixed side of the palm. Lower rows retain their original rest lengths, gravity and airflow. The Godot cage represents the two rendered sides together. A complete sewing pattern, paired faces and self-collision across the opening would require a more detailed cloth mesh.

## Construction references

- The National Museum of Japanese History catalogs a women's lined kimono with a 35 cm open hanging edge, a 59 cm sleeve length and a *miyatsukuchi* side opening. These are measurements of that garment. They are a construction reference for the body-side opening and suspended fabric. [Collection F-148-1-7](https://khirin.rekihaku.ac.jp/en/pid/nmjh_collection/F-148-1-7.html)
- Ōhara's hand-sewing course separates making the sleeve from joining it to the body. 73canvas shows the sleeve opening, seam and rounded bottom in its yukata sleeve layout. [Ōhara sewing course](https://www.ohhara.ac.jp/course/sewing/) · [73canvas marking guide](https://73canvas.com/articles/yukata-sode/)
- The Blender manual distinguishes pin groups from sewing springs between pieces and describes the fixed cloth rest shape. The reference script uses a Blender Cloth modifier with two pinned supports and a joined bottom. [Blender 4.3 Cloth Shape](https://docs.blender.org/manual/en/4.3/physics/cloth/settings/shape.html)
- Position-based dynamics resolves attachments and contacts by projecting cloth particles. Godot's SoftBody3D tutorial demonstrates pinning vertices to nodes. The comparison uses the existing position-based Traveler lattice. [Müller et al., Position Based Dynamics](https://www.sciencedirect.com/science/article/pii/S1047320307000065) · [Godot SoftBody3D](https://docs.godotengine.org/en/stable/tutorials/physics/soft_body.html)

## Reproduce the hold experiment

Run Godot with the actual Motion Lab walk and pose both sides in turn at their maximum backward wrist position relative to the shoulder. The model faces positive Z in that scene. Each pose holds for 1.55 seconds and then resumes the original clip. The trace contains the rendered inner sleeve vertices' centers, rear and lower extrema, and their angles from vertical measured from the body-side seam. Add `panel` to include the simulated panel and support coordinates. Model 4 is Drape and model 5 is Hanging.

```sh
godot --headless --fixed-fps 60 --script tests/sleeve_hold.gd -- 60 4 near /tmp/drape-hold.jsonl panel
godot --headless --fixed-fps 60 --script tests/sleeve_hold.gd -- 60 5 near /tmp/hanging-hold.jsonl panel
blender -b -P tools/cloth/sleeve_reference.py -- --profile avatar/cloth/traveler-inertial-study.json --pose /tmp/drape-hold.jsonl --out /tmp/sleeve-reference
```

Run the Godot trace with `far` for the far mesh or with matching 30/90 tick and fixed-FPS values. `tests/underarm_probe.gd -- 60 hanging` records the animated island and Lab entries. The Blender experiment makes both cloth samples from the same Traveler pocket proxy points. It holds the captured supports with the inner anchor assigned to the cuff or the underarm sheet. It isolates gravity and support positions with external collision disabled. Its metrics indicate the direction of the change. Godot and Blender use different solvers and have different contact behavior.
