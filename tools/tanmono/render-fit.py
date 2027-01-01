import bpy,math,sys
from mathutils import Vector
from pathlib import Path
out=Path(sys.argv[-1])
s=bpy.context.scene
s.render.engine='CYCLES'
s.cycles.samples=8
s.cycles.use_denoising=False
s.render.resolution_x=430
s.render.resolution_y=550
s.render.resolution_percentage=100
s.render.image_settings.file_format='JPEG'
s.render.image_settings.quality=94
q=bpy.data.objects.new('Fitting review camera',bpy.data.cameras.new('Orthographic'))
s.collection.objects.link(q)
for marker in s.timeline_markers: marker.camera=None
s.camera=q
q.data.type='ORTHO'
q.data.ortho_scale=1.9
for f in (1,1081):
 s.frame_set(f)
 s.camera=q
 for a in (0,90,180):
  p=Vector((0,0,.91))
  b=math.radians(a)
  q.location=p+Vector((math.sin(b)*4,-math.cos(b)*4,.16))
  q.rotation_euler=(p-q.location).to_track_quat('-Z','Y').to_euler()
  s.render.filepath=str(out/f'cut-{f}-{a}.jpg')
  bpy.ops.render.render(write_still=True)
