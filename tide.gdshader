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
	// Derivatives must be taken outside non-uniform control flow.
	vec2 dx = dFdx(world);
	vec2 dy = dFdy(world);
	vec2 macro = vec2(.012,.026);
	float wind = textureGrad(grain,world*macro+vec2(TIME*.005,-TIME*.009),dx*macro,dy*macro).r;
	float close = 1.-smoothstep(15.,94.,range);
	float wave = .5;
	float fine = 0.;
	float d = -UV.y + (wind-.5)*3.8;
	if (range < 94.) {
		mat2 skew = mat2(vec2(.026,-.17*.093),vec2(.41*.026,.093));
		wave = textureGrad(grain,skew*world+vec2(.013,-.023)*TIME,skew*dx,skew*dy).r;
		vec2 micro = vec2(.067,.323);
		float ripple = textureGrad(grain,world*micro+vec2(-.018,.037)*TIME,dx*micro,dy*micro).r;
		d += .4*sin(TIME*1.5+wave*3.)*close;
		float foam = (1.-smoothstep(.04,.85,abs(d-.51)))*smoothstep(.23,.61,ripple);
		float crest = 1.-smoothstep(.02,.36,abs(d-2.6+.54*sin(TIME*1.21+world.x*.28)+.7*wave));
		float sparkle = smoothstep(.66,.81,ripple+.41*(wave-.5));
		fine = (foam+.54*crest*smoothstep(.34,.7,ripple)+.49*sparkle)*close;
	}
	float shelf = d+10.*(wind-.5);
	vec3 water = mix(vec3(.43,.78,.72),vec3(.06,.52,.57),smoothstep(-1.,13.,shelf));
	water = mix(water,vec3(.075,.317,.47),smoothstep(9.,43.,shelf));
	water += vec3(.11,.185,.186)*(wind-.5);
	water += vec3(.33,.37,.37)*(wave-.5)*close;
	water += vec3(.66,.69,.68)*fine;
	// The wooden jetty occupies x +/-1.8, z 130..160.
	vec2 pier = abs(world-vec2(.615+(wave-.5)*.49*close,145.))-vec2(1.74,15.);
	water *= 1.-.36*(1.-smoothstep(-.3,1.,max(pier.x,pier.y)));
	float haze = smoothstep(43.,290.,range);
	ALBEDO = mix(water,vec3(.64,.776,.84),haze*.91);
}
