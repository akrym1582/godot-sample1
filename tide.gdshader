shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec2 world;

void vertex() {
	world = VERTEX.xz;
	VERTEX.y += .042*sin(TIME*1.3+world.x*1.4+world.y*.7);
}

void fragment(){
	float wave = texture(grain,world*vec2(.021,.062)+vec2(TIME*.009,-TIME*.014)).r;
	float ripple = texture(grain,world*vec2(.074,.4)+vec2(TIME*.017,TIME*.03)).r;
	float d = -UV.y + (wave-.5)*2.6 + .36*sin(TIME*1.5);
	vec3 water = mix(vec3(.46,.78,.72),vec3(.08,.485,.54),smoothstep(0.,12.,d));
	water = mix(water,vec3(.075,.28,.43),smoothstep(8.,52.,d));
	float froth = (1.-smoothstep(.1,.68,abs(d-.65)))*smoothstep(.25,.58,ripple);
	float sun = smoothstep(.67,.8,ripple+.14*(wave-.5));
	float crest = 1.-smoothstep(.03,.22,abs(d-2.2-.49*wave+.28*sin(TIME*1.21+world.x*.28)));
	float horizon = smoothstep(55.,340.,length(VERTEX));
	float distant = smoothstep(12.,68.,d);
	float swell = sin(.71*world.y+.36*world.x+wave*5.+TIME*.79);
	water += vec3(.037,.061,.066)*swell*(1.-distant);
	water += vec3(.12,.14,.1)*smoothstep(.64,.8,wave)*smoothstep(.52,.71,ripple);
	water += vec3(.37,.44,.46)*crest*smoothstep(.39,.69,ripple);
	water = mix(water,vec3(.27,.57,.69),distant*.4);
	water = mix(water,vec3(.66,.785,.828),horizon*.9);
	ALBEDO = water + vec3(.36,.33,.31)*(wave*.46+ripple*.27-.35)+vec3(.55)*(froth+sun*.58);
}
