shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D locks : filter_linear_mipmap,repeat_disable;
void fragment() {
	vec4 strand = texture(locks,UV);
	ALPHA = strand.a;
	ALPHA_SCISSOR_THRESHOLD = .36;
	float glint = .5+.5*cos((strand.r-.5)*6.+UV.y*2.);
	ALBEDO = mix(vec3(.17,.134,.145),vec3(.082,.068,.089),strand.g)*(.7+.52*strand.b+.16*glint);
	EMISSION = vec3(.102,.095,.115)*(.84+.29*strand.b);
	ROUGHNESS = .68-.17*glint;
	SPECULAR = .13;
}
