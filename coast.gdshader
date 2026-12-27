shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec2 world;

void vertex() {
	world = VERTEX.xz;
}

void fragment() {
	float detail = texture(grain,world * 0.19).r;
	float patches = texture(grain,world * 0.025).r;
	float specks = texture(grain,world * 1.25).r;
	float cover = clamp(patches*1.35 + detail*.65 - .55,0.,1.);
	vec3 grass = mix(vec3(.265,.35,.165),vec3(.51,.57,.31),cover);
	vec3 earth = mix(vec3(.565,.462,.346),vec3(.706,.604,.466),detail);
	vec3 sand = mix(vec3(.51,.445,.36),vec3(.885,.805,.65),smoothstep(-1.,5.,UV.y+patches));
	float verge = smoothstep(1.2,2.65,UV.x + (detail-.5)*1.4 + patches*.65);
	vec3 ground = mix(earth,grass,verge);
	float dune = smoothstep(9.,19.,UV.y+6.*(patches-.5)+detail);
	ALBEDO = mix(sand,ground,dune) * (.89+.13*specks+.08*detail);
}
