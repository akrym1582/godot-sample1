shader_type sky;

uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
void sky() {
	float y = max(EYEDIR.y,0.);
	vec3 blue = mix(vec3(.79,.866,.89),vec3(.15,.425,.704),pow(min(y*1.7,1.),.5));
	vec2 uv = EYEDIR.xz/(y+.045)*vec2(.034,.026);
	float cloud = texture(grain,uv).r*.68+texture(grain,uv*2.15).r*.32;
	float mask = smoothstep(.54,.721,cloud)*smoothstep(.022,.14,y);
	vec3 vapour = mix(vec3(.72,.79,.86),vec3(1.,.988,.95),smoothstep(.48,.72,cloud+.14*y));
	COLOR = mix(blue,vapour,mask);
}
