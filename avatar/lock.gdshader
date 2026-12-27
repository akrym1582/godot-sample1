shader_type spatial;
render_mode cull_disabled;
uniform sampler2D fiber : filter_linear_mipmap, repeat_enable;
varying vec3 axis;
void fragment() {
	vec3 f = texture(fiber,UV).rgb-.5;
	axis = BINORMAL;
	float root = smoothstep(0.,.42,UV.y);
	vec3 dye = mix(vec3(.079,.066,.09),vec3(.165,.126,.135),root);
	ALBEDO = (dye*.47+COLOR.rgb*.53)*(1.+1.58*f.r+.28*f.b);
	NORMAL = normalize(NORMAL+TANGENT*f.g*.24);
	ROUGHNESS = .68-.17*root+.19*f.r;
}
void light() {
	vec3 h = normalize(VIEW+LIGHT);
	float strand = dot(axis,h);
	float band = exp(-11.*strand*strand);
	float facing = max(dot(NORMAL,LIGHT),0.);
	DIFFUSE_LIGHT += LIGHT_COLOR*(.12+.88*facing)*ATTENUATION/PI;
	SPECULAR_LIGHT += LIGHT_COLOR*ATTENUATION*vec3(.021,.018,.019)*band*facing*(1.-ROUGHNESS);
}
