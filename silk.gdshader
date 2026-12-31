shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float fold_lighting = .72;
void fragment() {
	// The closed sleeve has its own inner facing. Do not light the reverse
	// of a folded triangle through it. Keep open trims double-sided.
	if (!FRONT_FACING && COLOR.a > .999) { discard; }
	vec3 area = cross(dFdx(VERTEX),dFdy(VERTEX));
	vec3 folded = area * inversesqrt(max(dot(area,area), 1.e-20));
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	if (dot(folded,VIEW)<0.) folded=-folded;
	if (dot(n,folded)<0.) n=-n;
	vec3 lit=normalize(mix(n,folded,fold_lighting));
	NORMAL=normalize(mix(n,mix(lit,VIEW,.38),COLOR.a));
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.68+.24*COLOR.a;
	SPECULAR=.50-.40*COLOR.a;
}
