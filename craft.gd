extends RefCounted
# One indexed surface per design, shared by every instance.
var st := SurfaceTool.new()
var rng := RandomNumberGenerator.new()

func _init(seed_value: int = 0) -> void:
	rng.seed = seed_value
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_uv(Vector2.ZERO)

func tri(a: Vector3,b: Vector3,c: Vector3,color: Color) -> void:
	var n := (c-a).cross(b-a).normalized()
	st.set_normal(n)
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	tri(a,b,c,color)
	tri(a,c,d,color)

func beam(start: Vector3,end: Vector3,r: float,t: float,col: Color,sides: int = 6) -> void:
	var axis := (end-start).normalized()
	var u := axis.cross(Vector3.RIGHT if absf(axis.x)<0.8 else Vector3.BACK).normalized()
	var v := u.cross(axis)
	for i in sides:
		var a := TAU*i/sides
		var b := TAU*(i+1)/sides
		var p := u*cos(a)+v*sin(a)
		var q := u*cos(b)+v*sin(b)
		quad(start+p*r,start+q*r,end+q*t,end+p*t,col.darkened(rng.randf()*0.09))
		tri(end,end+p*t,end+q*t,col)

func box(p: Vector3,size: Vector3,col: Color,rot: Basis = Basis.IDENTITY) -> void:
	var s := size*0.5
	var axes := [rot.x*s.x,rot.y*s.y,rot.z*s.z]
	for i in 3:
		for side in [-1,1]:
			var center: Vector3 = p+axes[i]*side
			var a: Vector3 = axes[(i+1)%3]
			var b: Vector3 = axes[(i+2)%3]*side
			quad(center-a-b,center-a+b,center+a+b,center+a-b,col)

func cluster(center: Vector3,size: Vector3,col: Color,roughness: float = 0.24,sides: int = 7) -> void:
	var prev := PackedVector3Array()
	for j in 4:
		var ring := PackedVector3Array()
		var angle := j*PI/3.0
		for i in sides:
			var a := TAU*(i+0.34*j)/sides
			var point := Vector3(sin(a)*sin(angle),-cos(angle),cos(a)*sin(angle))
			var r := 1.0+rng.randf_range(-roughness,roughness) if j in [1,2] else 1.0
			ring.append(center+size*point*r)
		if j>0:
			for i in sides:
				var k := (i+1)%sides
				var shade := col.darkened((3-j)*0.12+rng.randf()*0.11)
				if j<3:
					tri(prev[i],ring[i],ring[k],shade)
				if j>1:
					tri(prev[i],ring[k],prev[k],shade)
		prev = ring

func finish(material: Material) -> ArrayMesh:
	st.index()
	var result := st.commit()
	result.surface_set_material(0,material)
	return result

# Intersecting sprays with varied pitch break up the outline without modelling every leaf.
func spray(center: Vector3,width: float,height: float,color: Color,angle: float) -> void:
	var up := Vector3.UP*height
	var right := Vector3(cos(angle),0,sin(angle))*width
	var normal := Vector3(sin(angle),0.52,-cos(angle)).normalized()
	st.set_color(color)
	for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
		st.set_uv(uv)
		st.set_normal((normal+Vector3.UP*(1-uv.y)).normalized())
		st.add_vertex(center+(uv.x-0.5)*right+(0.5-uv.y)*up)
	st.set_uv(Vector2.ZERO)
