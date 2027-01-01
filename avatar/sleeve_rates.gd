extends RefCounted
## Displacements per substep, in the current orientation. Dampen only the
## change in a chord's length. A common velocity or spin produces no impulse.
static func relax(points: PackedVector3Array, step: PackedVector3Array,
		mobility: PackedFloat32Array, links: PackedVector3Array, fraction: float) -> void:
	for link in links:
		var a := int(link.x)
		var b := int(link.y)
		var sum := mobility[a]+mobility[b]
		var d := points[b]-points[a]
		var ll := d.length_squared()
		if sum<=0. or ll<1e-10: continue
		var impulse := d*((step[b]-step[a]).dot(d)*fraction/(ll*sum))
		step[a]+=impulse*mobility[a]
		step[b]-=impulse*mobility[b]

# Two-sided quadratic pressure on the previous surface. The air is still
# in world space. A small bounded response also keeps grazing motion free.
static func pressure(relative_step: Vector3, normal: Vector3) -> Vector3:
	var through := relative_step.dot(normal)
	return -normal*through*minf(.12,absf(through)*.14)

# Signed rate of the angle between two triangles about their common edge.
# Each opposite vertex is measured against the interpolated edge velocity
# at its own projected foot. Rigid spin contributes equally to both rates.
static func flex(points: PackedVector3Array, step: PackedVector3Array,
		mass_inv: PackedFloat32Array, hinges: Array[Vector4i], fraction: float) -> void:
	for joint in hinges:
		var a := joint.x
		var b := joint.y
		var c := joint.z
		var d := joint.w
		var axis := points[b]-points[a]
		var ll := axis.length_squared()
		if ll<1e-9: continue
		var u := points[c]-points[a]
		var v := points[d]-points[a]
		var s := axis.dot(u)/ll
		var t := axis.dot(v)/ll
		var r := axis.cross(u)
		var q := axis.cross(v)
		if minf(r.length_squared(),q.length_squared())<ll*1e-6: continue
		# Common axis-length scale cancels in the projection.
		var gc := r/r.length_squared()
		var gd := -q/q.length_squared()
		var gb := -s*gc-t*gd
		var ga := -gc-gd-gb
		var denom := mass_inv[a]*ga.length_squared()+mass_inv[b]*gb.length_squared()+mass_inv[c]*gc.length_squared()+mass_inv[d]*gd.length_squared()
		if denom<=0.: continue
		var loss := (gc.dot(step[c]-step[a])+gd.dot(step[d]-step[a])+gb.dot(step[b]-step[a]))*fraction/denom
		step[a]-=ga*(loss*mass_inv[a])
		step[b]-=gb*(loss*mass_inv[b])
		step[c]-=gc*(loss*mass_inv[c])
		step[d]-=gd*(loss*mass_inv[d])
