extends RefCounted
const Craft = preload("res://craft.gd")

static func tree(id: int,mat: Material) -> ArrayMesh:
	var c := Craft.new(381+id)
	var bark := Color("76573f")
	var leaves := Color(["536b38","698443","355d43","657b45"][id])
	var conifer := id == 2
	c.beam(Vector3.DOWN*0.45,Vector3(0.16,8.8 if conifer else 5.8,0.12),0.32,0.055,bark,8)
	for i in (13 if conifer else 9):
		var a := i*2.4
		var dir := Vector3(sin(a),0,cos(a))
		var height := 2.3+i*(0.48 if conifer else 0.31)
		var reach := 2.15-0.125*i if conifer else c.rng.randf_range(1.25,2.5)*(1-i*0.055)
		var base := Vector3(0.09,height,0.05)
		var mid := base+dir*reach*0.47+Vector3.UP*0.25
		var tip := base+dir*reach+Vector3.UP*(0.14 if conifer else 1.0)
		c.beam(base,mid,0.14,0.08,bark,4)
		c.beam(mid,tip,0.08,0.025,bark,4)
		var shade := leaves.lightened(c.rng.randf()*0.14)
		var crown := base+Vector3.UP*0.65 if conifer else tip
		var width := reach*2.5 if conifer else 4.1
		var height_span := 2.5 if conifer else 3.7
		c.cluster(crown,Vector3(width*0.125,height_span*0.15,width*0.125),shade,0.18,5)
		# Broadside fans alternate instead of stacking a second full
		# transparent quad on every branch. Keep crossed sprays at the tip.
		c.spray(crown,width*.92,height_span*.92,shade.lightened(.1),a)
		if i%3==0:
			c.spray(crown,width*.82,height_span*.85,shade.lightened(.08),a+PI/2)
	return c.finish(mat)

static func rock(id: int,mat: Material) -> ArrayMesh:
	var c := Craft.new(id*148)
	c.cluster(Vector3.ZERO,Vector3(1.3,0.97,1.14),Color("958c7b"),0.3,9)
	c.cluster(Vector3(0.65,0.1,0.53),Vector3(0.8,0.63,0.72),Color("aca695"))
	# Smaller, broken outcrops and patches of moss on the sheltered face.
	for i in 3:
		var a := id+i*2.1
		var p := Vector3(cos(a)*.86,.19,sin(a)*.72)
		c.cluster(p,Vector3(.49,.44,.45),Color("807b64"),.24,6)
	c.cluster(Vector3(-.11,.79,.04),Vector3(.53,.16,.47),Color("757a4b"),.17,7)
	return c.finish(mat)

static func tuft(id: int,mat: Material) -> ArrayMesh:
	var c := Craft.new(id*395)
	for i in 12:
		var base := Vector3(c.rng.randf()-0.5,-0.095,c.rng.randf()-0.5)
		var tip := base+Vector3(c.rng.randf()*0.3,0.3+c.rng.randf()*0.38,0)
		var wing := Vector3(sin(i),0,cos(i))*0.055
		c.tri(base-wing,tip,base+wing,Color("849749").darkened(c.rng.randf()*0.25))
		if id>0 and i%2==0:
			var flower := Color(["ffffff","ffdf86","df9b88","b9a6dc","fffbea"][id])
			var petal := Vector3(0.067,0,0.058)
			c.quad(tip-petal,tip+Vector3(-0.047,0.034,0.068),tip+petal,tip+Vector3(0.043,0.032,-0.07),flower)
			c.tri(tip-petal,tip+Vector3.UP*0.071,tip+petal,flower)
	return c.finish(mat)

static func far_tree(id: int,mat: Material) -> ArrayMesh:
	var c := Craft.new(381+id)
	c.beam(Vector3.DOWN*0.45,Vector3.UP*4.4,0.32,0.12,Color("705744"),4)
	var col := Color(["536b38","698443","355d43","657b45"][id])
	# Offset intersecting crowns hide the trunk without a solid polygon cap.
	c.spray(Vector3(.32,5.14,-.28),4.45,4.22,col.lightened(.075),2.35)
	for j in 2:
		var a := j*PI/2
		if id == 2:
			c.spray(Vector3.UP*4.4,5.2,4.6,col,a)
			c.spray(Vector3.UP*7,3.2,4.7,col,a)
		else:
			c.spray(Vector3.UP*4.65,7.0,5.4,col,a)
			if j==0:
				c.spray(Vector3.UP*5.9,4.2,3.6,col,a+0.46)
	return c.finish(mat)

static func crown_texture() -> ImageTexture:
	var image := Image.create(192,192,false,Image.FORMAT_RGBA8)
	var random := RandomNumberGenerator.new()
	random.seed = 735
	for i in 50:
		var dir := Vector2.RIGHT.rotated(i*2.4)
		var center := Vector2(96,96)+dir*random.randf_range(12,75)
		for j in 53:
			var p := center+Vector2.RIGHT.rotated(random.randf()*TAU)*random.randf_range(0,20)
			var light := random.randf_range(0.53,1.0)
			var blade := dir.rotated(random.randf_range(-1.2,1.2))
			for x in range(-4,5):
				for y in range(-4,5):
					var pixel := Vector2i(p)+Vector2i(x,y)
					if pixel.x<0 or pixel.y<0 or pixel.x>=192 or pixel.y>=192:
						continue
					var along := blade.dot(Vector2(x,y))
					var across := blade.cross(Vector2(x,y))
					if absf(across)<2.05*(1.-along*along*.057):
						image.set_pixelv(pixel,Color(light,light,light,1))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
