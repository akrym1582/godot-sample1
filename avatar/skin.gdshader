shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Preserve painted blush and a warmer grazing response on skin. The sclera,
// jewellery and iris highlights are separate geometry on the same draw.
uniform sampler2D pores : filter_linear_mipmap, repeat_enable;
void fragment() {
	float tissue = smoothstep(.04,.17,COLOR.r-COLOR.b);
	float rim = 1.0-clamp(abs(dot(NORMAL,VIEW)),0.,1.);
	ALBEDO = COLOR.rgb * mix(1.,texture(pores,UV).r,tissue);
	ROUGHNESS = mix(.31,.69,tissue);
	SPECULAR = mix(.47,.21,tissue);
	EMISSION = COLOR.rgb * vec3(.085,.044,.038)*tissue*(.4+rim*rim);
}
