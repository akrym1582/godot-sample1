extends "res://avatar/loft.gd"

var hair_uv := false
var strands := {}
var flow := {}

func prepare_uv(uv: PackedVector2Array) -> void:
	if hair_uv:
		for i in vertices.size():
			var dir: Vector3 = flow.get(i,Vector3(0.,.66,-.75))
			var across := normals[i].cross(dir).normalized()
			if across.is_zero_approx():
				across = Vector3.RIGHT
			fibers.append_array(PackedFloat32Array([across.x,across.y,across.z,1.]))
			if not strands.has(i):
				uv[i] = Vector2(vertices[i].x*3.+vertices[i].y*4.,.18)
	for key: int in strands:
		uv[key] = strands[key]

# Sweep a tapered elliptical section along a cubic centreline. Flat sections
# model embroidered ribbons or locks. The local axes follow the curve.
func sweep(points: Array, width: float, depth: float, color: Color, taper: float = .06, segments: int = 12, facing: Vector3 = Vector3.BACK, fine: bool = false) -> void:
	var start: Vector3 = points[0]
	var seed := fposmod(vertices.size()*.27644,1.)
	for i in segments+1:
		var t := float(i)/segments
		var center := start.bezier_interpolate(points[1],points[2],points[3],t)
		var tangent := start.bezier_derivative(points[1],points[2],points[3],t).normalized()
		var along := tangent.cross(facing).normalized()
		var out := along.cross(tangent)
		var r := lerpf(1,taper,pow(t,1.48 if hair_uv else 2.3))
		var first := vertices.size()
		for j in 8:
			var a := TAU*j/8
			var p := center+(along*width*sin(a)+out*depth*cos(a))*r
			if hair_uv:
				flow[vertices.size()] = tangent
				strands[vertices.size()] = Vector2(.145*sin(a)+seed,t*.98+.01)
			vertices.append(p-anchor)
			normals.append((along*sin(a)*depth+out*cos(a)*width).normalized())
			colors.append(color)
			var w := smoothstep(pivot-radius,pivot+radius,p.y) if parent_joint>=0 else 0.0
			bones.append_array(PackedInt32Array([joint,maxi(parent_joint,0),0,0]))
			weights.append_array(PackedFloat32Array([1-w,w,0,0]))
		if i>0:
			strip(indices,first-8,8,1)
		if not fine and i>0 and i%2==0:
			strip(distant,first-16,16,2)

func strip(buffer: PackedInt32Array, first: int, stride: int, step: int) -> void:
	for j in range(0,8,step):
		var a := first+j
		var b := first+(j+step)%8
		buffer.append_array(PackedInt32Array([a,a+stride,b,b,a+stride,b+stride]))

# Radial compression produces distinct raised pleats and deeper shadowed seams.
func folds(rows: Array, color: Color, sides: int, count: int, amplitude: float, phase: float = 0.0) -> void:
	var first := vertices.size()
	loft(rows,color,sides)
	for j in rows.size():
		var t := float(j)/(rows.size()-1)
		for k in sides:
			var a := TAU*k/sides
			var angle := count*a+phase+.67*sin(t*4+a*3)+.87*t
			var valley := pow(.5+.5*cos(angle),3.0)
			var offset := amplitude*(.79+.21*sin(a*3+t*5))*(.25-valley)
			var idx := first+j*sides+k
			vertices[idx] += Vector3(sin(a)*offset,.22*offset*cos(angle),cos(a)*offset)
			colors[idx] = color.darkened(.155*valley+.028*sin(2*a+t*6))
	relight(first,sides)

# Recompute normals after shaping the cloth, including the returned hem.
func relight(first: int, sides: int) -> void:
	var count := floori((vertices.size()-first)/float(sides))
	for j in count:
		for k in sides:
			var start := first+j*sides
			var du := vertices[start+(k+1)%sides]-vertices[start+(k+sides-1)%sides]
			var dv := vertices[start+k+(sides if j<count-1 else 0)]-vertices[start+k-(sides if j else 0)]
			normals[start+k] = du.cross(dv).normalized()
