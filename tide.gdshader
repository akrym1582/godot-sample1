shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec2 world;

void vertex() {
	world = VERTEX.xz;
	VERTEX.y += .042*sin(TIME*1.3+world.x*1.4+world.y*.7);
}

void fragment(){
	// Cross currents at different scales. Reduce high frequencies with
	// distance before mip filtering can turn regular waves into stripes.
	float range = length(VERTEX);
	float wind = texture(grain,world*vec2(.012,.026)+vec2(TIME*.005,-TIME*.009)).r;
	vec2 skew = vec2(world.x+.41*world.y,world.y-.17*world.x);
	float wave = texture(grain,skew*vec2(.026,.093)+vec2(.013,-.023)*TIME).r;
	float ripple = texture(grain,world*vec2(.067,.323)+vec2(-.018,.037)*TIME).r;
	float d = -UV.y + (wind-.5)*3.8 + .4*sin(TIME*1.5+wave*3.);
	float close = 1.-smoothstep(15.,94.,range);
	float shelf = d+10.*(wind-.5);
	vec3 water = mix(vec3(.43,.78,.72),vec3(.06,.52,.57),smoothstep(-1.,13.,shelf));
	water = mix(water,vec3(.075,.317,.47),smoothstep(9.,43.,shelf));
	float foam = (1.-smoothstep(.04,.85,abs(d-.51)))*smoothstep(.23,.61,ripple);
	float crest = 1.-smoothstep(.02,.36,abs(d-2.6+.54*sin(TIME*1.21+world.x*.28)+.7*wave));
	float sparkle = smoothstep(.66,.81,ripple+.41*(wave-.5));
	water += vec3(.11,.185,.186)*(wind-.5);
	water += vec3(.33,.37,.37)*(wave-.5)*(.32+.68*close);
	water += vec3(.66,.69,.68)*(foam+.54*crest*smoothstep(.34,.7,ripple)+.49*sparkle)*close;
	// The wooden jetty occupies x +/-1.8, z 130..160.
	vec2 pier = abs(world-vec2(.37+wave*.49,145.))-vec2(1.74,15.);
	water *= 1.-.36*(1.-smoothstep(-.3,1.,max(pier.x,pier.y)));
	float haze = smoothstep(43.,290.,range);
	ALBEDO = mix(water,vec3(.64,.776,.84),haze*.91);
}
