extends RefCounted

# Small tileable detail maps shared across all colors and variants.
static var tiles := {}

static func apply(mesh: ArrayMesh,kind: String) -> void:
	if not tiles.has(kind):
		var image := Image.create_empty(128,128,false,Image.FORMAT_RGB8)
		var normal := Image.create_empty(128,128,false,Image.FORMAT_RGB8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 4907
		for x in 128:
			var strand := rng.randf_range(.72,1.0)
			for y in 128:
				var warp := sin((x+y)*PI*.5)
				var weft := cos((x-y)*PI*.25)
				var value := .945+.027*warp+.022*weft
				if kind=="Hair":
					value = strand+.035*weft
				elif kind=="Face":
					value = rng.randf_range(.963,1.0)
				image.set_pixel(x,y,Color(value,value,value))
				normal.set_pixel(x,y,Color(.5+warp*.145,.5+weft*.12,1))
		image.generate_mipmaps()
		normal.generate_mipmaps()
		tiles[kind] = [ImageTexture.create_from_image(image),ImageTexture.create_from_image(normal)]
	var mat := mesh.surface_get_material(0) as StandardMaterial3D
	mat.albedo_texture = tiles[kind][0]
	mat.normal_enabled = true
	mat.normal_texture = tiles[kind][1]
	mat.normal_scale = .05 if kind=="Face" else .29
	mat.roughness = .55 if kind=="Hair" else .76
