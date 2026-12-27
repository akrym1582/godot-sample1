extends RefCounted
const Craft = preload("res://craft.gd")
const TRIM := Color("ede3cb")
const WOOD := Color("86664c")
const STEP_CENTER := Vector3(0,-0.015,3.32)
const STEP_SIZE := Vector3(2.6,0.12,1.56)
const GLASS := Color("364b4e")

static func cottage(id: int,material: Material) -> ArrayMesh:
	var c := Craft.new(564+id)
	var wall := Color(["ebd8b0","ccd9ce","b2c5c2","e9cb9e","d6c3a6","cdb3a1"][id%6])
	var roof := Color(["91513b","495b5a","6a635a","ac6347","685846","4a5552"][id%6])
	var paint := Color(["44655b","486276","824736"][id%3])
	var h := 3.15+0.23*(id%3)
	var rise := 1.7+0.38*(id%2)
	c.box(Vector3(0,0.1,0),Vector3(7.2,0.5,5.6),Color("817b71"))
	c.box(Vector3(0,h*0.5,0),Vector3(7,h,5.4),wall)
	for i in 17:
		var dy := (h-0.32)/17.0
		c.box(Vector3(0,0.32+dy*(i+0.5),0),Vector3(7.02,dy*0.94,5.44),wall.darkened(.14*pow(absf(i-8.)/8.,4.)+c.rng.randf()*.043))
	for side in [-1,1]:
		var z: float = 2.7*side
		c.tri(Vector3(-3.5*side,h,z),Vector3(0,h+rise,z),Vector3(3.5*side,h,z),wall)
		var rot := Basis(Vector3.BACK,-side*atan(rise/3.5))
		var length := sqrt(3.5*3.5+rise*rise)*1.14
		var center := Vector3(side*1.95,h+rise*0.445,0)
		c.box(center,Vector3(length,0.19,6.45),roof,rot)
		for i in 16:
			var p := center+rot*Vector3((i-7.5)*length/16,0.105,0)
			c.box(p,Vector3(length/16*0.97,0.06,6.5),roof.lightened(c.rng.randf()*0.065),rot)
		for front in [-1,1]:
			c.box(center+Vector3(0,-0.05,3.25*front),Vector3(length,0.19,0.1),TRIM,rot)
			c.box(Vector3(side*3.49,h*0.5,front*2.7),Vector3(0.14,h,0.14),TRIM)
		window(c,Vector3(2.16*side,1.77,2.8),paint)
	c.box(Vector3(0,h+rise+0.1,0),Vector3(0.21,0.16,6.57),roof)
	c.box(Vector3(-2.2,h+rise-0.55,-1.5),Vector3(0.68,2.7,0.62),Color("945943"))
	c.box(Vector3(-2.2,h+rise+0.82,-1.5),Vector3(0.8,0.18,0.75),Color("64554a"))
	c.box(Vector3(0,1.25,2.79),Vector3(1.52,2.5,0.15),TRIM)
	c.box(Vector3(0,1.18,2.9),Vector3(1.25,2.36,0.12),paint)
	c.box(Vector3(0,1.81,2.98),Vector3(0.96,0.65,0.05),GLASS)
	c.box(Vector3(0.46,1.02,3),Vector3(0.12,0.08,0.15),Color("dbb264"))
	c.box(Vector3(0,2.72,3.2),Vector3(2.6,0.16,1.44),roof,Basis(Vector3.RIGHT,0.16))
	for x in [-1,1]:
		c.box(Vector3(x,1.27,3.7),Vector3(0.13,2.54,0.13),TRIM)
	# Recessed panel and lintel, louvres under the roof and side windows.
	for side in [-1,1]:
		c.box(Vector3(.27*side,.79,2.975),Vector3(.44,.95,.036),paint.darkened(.19))
		c.box(Vector3(.27*side,.79,2.996),Vector3(.365,.85,.029),paint.lightened(.07))
		var x: float = 3.535*side
		c.box(Vector3(x,1.79,0),Vector3(.09,1.4,1.86),TRIM)
		c.box(Vector3(x+.055*side,1.79,0),Vector3(.043,1.23,1.68),GLASS)
		c.box(Vector3(x+.094*side,1.79,0),Vector3(.045,1.27,.068),TRIM)
		c.box(Vector3(x+.094*side,1.83,0),Vector3(.045,.066,1.73),TRIM)
	c.box(Vector3(0,h+.47,2.731),Vector3(.92,.64,.105),TRIM)
	for i in 4:
		c.box(Vector3(0,h+.277+i*.13,2.796),Vector3(.79,.089,.048),paint)
	c.box(Vector3(0,2.608,3.855),Vector3(2.67,.111,.082),TRIM)
	c.box(STEP_CENTER,STEP_SIZE,WOOD)
	return c.finish(material)

static func window(c: RefCounted,p: Vector3,paint: Color) -> void:
	c.box(p,Vector3(1.56,1.52,0.18),TRIM)
	c.box(p+Vector3.BACK*0.11,Vector3(1.35,1.32,0.07),GLASS)
	# Cool reflected sky above the warm lower panes and slim glazing bars.
	c.box(p+Vector3(0,.34,.153),Vector3(1.33,.63,.018),Color("648792"))
	for side in [-1,1]:
		c.box(p+Vector3(.34*side,0,.169),Vector3(.024,1.32,.036),TRIM)
	c.box(p+Vector3.BACK*0.16,Vector3(1.38,0.06,0.05),TRIM)
	c.box(p+Vector3.BACK*0.16,Vector3(0.06,1.35,0.05),TRIM)
	c.box(p+Vector3(0,-0.78,0.1),Vector3(1.85,0.12,0.38),TRIM)
	for x in [-1,1]:
		c.box(p+Vector3(x*1.04,0,0),Vector3(0.46,1.48,0.15),paint)
		for y in [-.54,.54]:
			c.box(p+Vector3(x*1.04,y,.09),Vector3(.44,.08,.04),paint.lightened(.15))
		c.box(p+Vector3(x*1.04,0,.083),Vector3(.34,.89,.026),paint.darkened(.18))

static func pier(mat: Material) -> ArrayMesh:
	var c := Craft.new(312)
	for i in 100:
		c.box(Vector3(0,-0.11,0.15+i*0.3),Vector3(3.6,0.22,0.292),WOOD.lightened(c.rng.randf()*0.17))
	for x in [-1.58,1.58]:
		for i in 11:
			c.beam(Vector3(x,-5,i*2.94),Vector3(x,0.69,i*2.94),0.14,0.14,WOOD,9)
			for h in [0.43,0.53]:
				c.beam(Vector3(x,h,i*2.94),Vector3(x,h+0.08,i*2.94),0.16,0.16,TRIM,9)
	return c.finish(mat)

static func bench(mat: Material) -> ArrayMesh:
	var c := Craft.new()
	for x in [-0.87,0.87]:
		c.box(Vector3(x,0.2,0),Vector3(0.14,0.52,0.61),GLASS)
		c.box(Vector3(x,0.7,-0.25),Vector3(0.1,0.69,0.1),GLASS)
	for i in 3:
		c.box(Vector3(0,0.49,i*0.21-0.21),Vector3(2.15,0.08,0.19),WOOD)
		c.box(Vector3(0,0.69+i*0.15,-0.185),Vector3(2.15,0.13,0.07),WOOD)
	return c.finish(mat)

static func garden(mat: Material) -> ArrayMesh:
	var c := Craft.new(808)
	for side in [-1,1]:
		for i in 7:
			var x: float = side*(1.57+i*0.41)
			var h := c.rng.randf_range(0.63,0.96)
			c.box(Vector3(x,h/2,4.47),Vector3(0.13,h,0.105),TRIM)
			var p := Vector3(x,0.22,3.62)
			c.cluster(p,Vector3(0.54,h*0.7,0.56),Color("54723f"),0.34)
			for j in 3:
				var tip := p+Vector3(c.rng.randf_range(-0.2,0.2),h*0.66,c.rng.randf_range(-0.23,0.24))
				c.cluster(tip,Vector3.ONE*0.13,Color(["d7967b","e0bb6c","ebe6ce"][j]),0.22,4)
		for y in [0.24,0.58]:
			c.box(Vector3(2.8*side,y,4.39),Vector3(2.72,0.095,0.1),WOOD)
	return c.finish(mat)

static func lantern(mat: Material) -> ArrayMesh:
	var c := Craft.new()
	var iron := Color("324443")
	c.beam(Vector3.ZERO,Vector3.UP*2.35,0.098,0.063,iron)
	c.beam(Vector3.ZERO,Vector3.UP*0.32,0.2,0.155,iron)
	c.box(Vector3.UP*2.55,Vector3(0.34,0.44,0.34),Color("fce0a4"))
	for x in [-0.17,0.17]:
		for z in [-0.17,0.17]:
			c.box(Vector3(x,2.56,z),Vector3(0.04,0.5,0.04),iron)
	c.box(Vector3.UP*2.31,Vector3(0.46,0.07,0.46),iron)
	c.beam(Vector3.UP*2.77,Vector3.UP*3.04,0.38,0.045,iron,8)
	return c.finish(mat)
