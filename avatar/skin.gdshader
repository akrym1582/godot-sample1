shader_type spatial;
render_mode cull_disabled;
uniform sampler2D pores : filter_linear_mipmap, repeat_enable;
uniform float blink : hint_range(0.,1.) = 0.;

void fragment() {
	vec3 tint = COLOR.rgb;
	if (UV.x < -5.) {
		float x = UV.x+8.;
		float aperture = max(0.,1.-x*x);
		float lower = -.288*aperture + x*.094;
		float upper = mix(.316*aperture + x*.094 + .035,lower,blink);
		float edge = max(.014,min(.05,fwidth(UV.y)*.44));
		float lid = smoothstep(upper-edge,upper+edge,UV.y);
		float waterline = 1.-smoothstep(lower-edge,lower+edge,UV.y);
		NORMAL = normalize(mix(NORMAL,VIEW,.79*max(lid,waterline)));
		tint *= .74+.26*smoothstep(0.,.22,upper-UV.y);
		tint = mix(tint,vec3(.837,.58,.467),max(lid,waterline));
		float lash = (1.-smoothstep(.036,.091+edge,abs(UV.y-upper)))*smoothstep(0.,.28,aperture);
		tint = mix(tint,vec3(.14,.076,.076),lash);
	} else {
		tint *= texture(pores,UV).r;
	}
	ALBEDO = tint;
	EMISSION = tint*vec3(.061,.042,.038);
}
void light() {
	// Wrap direct light at grazing angles, retaining the shadow under the jaw.
	float wrap = max(0.,(dot(NORMAL,LIGHT)+.34)/1.34);
	DIFFUSE_LIGHT += LIGHT_COLOR*(wrap*(.27+.73*ATTENUATION))/PI;
}
