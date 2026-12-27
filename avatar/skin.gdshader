shader_type spatial;
render_mode cull_disabled;
uniform sampler2D complexion : filter_linear_mipmap, repeat_disable;
uniform sampler2D relief : filter_linear_mipmap, repeat_disable;
uniform float blink : hint_range(0.,1.) = 0.;
uniform vec2 gaze;
uniform float expression;
uniform vec3 up_axis = vec3(0.,1.,0.);
uniform vec3 forward_axis = vec3(0.,0.,1.);

void vertex() {
	if (UV.x > -5. && UV.x < -1.) {
		float slide = (UV.x+3.)/70.*blink;
		VERTEX += up_axis*slide+forward_axis*(abs(slide)*.093);
		NORMAL = normalize(NORMAL+up_axis*(slide*31.));
	} else if (UV.x>1.5 && UV.x<2.5) {
		VERTEX += up_axis*(expression*.0017*(UV.x-1.1)+gaze.y*.004);
	} else if (UV.x>=0. && UV.x<=1.) {
		vec2 q = (UV-vec2(.5,.7))*vec2(.2,.27);
		float corner = 1.-smoothstep(.002,.019,length(vec2(abs(q.x)-.021,q.y)));
		VERTEX += up_axis*corner*expression*(.0019+.026*q.x);
	}
}

void fragment() {
	vec3 tint = COLOR.rgb;
	ROUGHNESS = .72;
	if (UV.x < -5.) {
		vec2 p = vec2(UV.x+8.,UV.y);
		tint = vec3(.7843,.7373,.7098)*(1.-.26*pow(abs(p.x),4.));
		vec2 r = (p-gaze-vec2(0.,.027))*vec2(2.2,2.2);
		float d = length(r);
		float aa = clamp(fwidth(d),.04,.48);
		float fiber = sin(42.*atan(r.y,r.x)+sin(d*9.));
		vec3 iris = mix(vec3(.31,.157,.081),vec3(.115,.063,.049),smoothstep(-.9,.48,r.y));
		iris *= 1.+.09*fiber*(1.-smoothstep(.08,.22,aa));
		iris *= 1.-.55*smoothstep(.75,1.,d);
		iris = mix(vec3(.049,.03,.041),iris,smoothstep(.43-aa,.43+aa,d));
		tint = mix(iris,tint,smoothstep(1.-aa,1.+aa,d));
		tint *= .55+.45*(1.-smoothstep(.018,.39,p.y+blink*.43));
		float glint = 1.-smoothstep(.045,.195+aa*.25,length(r-vec2(-.27,.27)));
		tint += vec3(.86,.84,.78)*glint;
		tint = mix(tint,vec3(.79,.47,.37),smoothstep(.64,.94,blink));
		ROUGHNESS = .24;
	} else if (UV.x>=0. && UV.x<=1.) {
		vec3 skin = texture(complexion,UV).rgb;
		vec3 pore = texture(relief,UV).rgb-.5;
		tint *= (1.-.25*skin.g+.064*pore.b)*vec3(1.02,.999-.077*skin.r,1.-.088*skin.r);
		ROUGHNESS = skin.b;
		NORMAL = normalize(NORMAL+vec3(pore.xy*.095,0.));
	} else if (UV.x < -1.) {
		NORMAL = normalize(mix(NORMAL,VIEW,.14));
		float lash = 1.-smoothstep(.01,.14,UV.y);
		tint *= 1.-.29*lash;
	}
	ALBEDO = tint;
	EMISSION = tint*vec3(.036,.027,.023);
}
void light() {
	float wrap = max(0.,(dot(NORMAL,LIGHT)+.41)/1.41);
	DIFFUSE_LIGHT += LIGHT_COLOR*(wrap*(.29+.71*ATTENUATION))/PI;
	float gloss = max(0.,dot(normalize(LIGHT+VIEW),NORMAL));
	SPECULAR_LIGHT += LIGHT_COLOR*ATTENUATION*pow(gloss,46.)*.045*(1.-ROUGHNESS);
}
