shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Strand groups follow the swept lock UVs. Fade fine strands before they alias.
void fragment() {
	float u = UV.x + 0.019 * sin(UV.y * 8.0 + UV.x * 3.0);
	float fade = 1.0 - smoothstep(.009, .055, fwidth(u));
	float strand = sin(111.0*u) + .6*sin(203.0*u+1.9);
	float band = pow(max(0.0,cos(10.0*UV.y + .81*sin(5.0*u))),8.0);
	float rim = pow(1.0 - abs(dot(NORMAL,VIEW)),3.0);
	ALBEDO = COLOR.rgb*(.96 + .16 * strand * fade) + vec3(.057,.047,.043)*band;
	ROUGHNESS = .58 - .16*band;
	SPECULAR = .25;
	EMISSION = vec3(.105,.078,.062)*rim;
}
