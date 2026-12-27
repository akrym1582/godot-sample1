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
	// Pale compacted footpaths with a darker hollow at the verge.
	float track = smoothstep(.58,.81,specks+.15*(patches-.5));
	float grit = smoothstep(.56,.73,specks+detail*.16);
	float border = smoothstep(.91,1.53,UV.x);
	earth = mix(earth,vec3(.46,.36,.25),border*grit*.55);
	earth *= .93 + .18*track + .08*(1.-smoothstep(.1,1.5,UV.x));
	grass *= .92+.17*smoothstep(.32,.74,patches+.19*(specks-.5));
	vec3 ground = mix(earth,grass,verge) * (1.-.28*verge*(1.-verge));
	float wet = 1.-smoothstep(.0,2.8,UV.y+detail*1.4+patches*.5);
	float ripple = sin(world.x*1.7+world.y*6.+detail*7.);
	sand *= 1.+.032*ripple-.13*wet;
	sand += vec3(.035,.044,.049)*wet;
	float dune = smoothstep(9.,19.,UV.y+6.*(patches-.5)+detail);
	ALBEDO = COLOR.rgb * mix(sand,ground,dune) * (.89+.13*specks+.08*detail);
}
