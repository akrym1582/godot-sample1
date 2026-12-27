shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D leaves : filter_linear_mipmap;
uniform float far_start = 0.;
uniform float far_end = 220.;
uniform bool foliage = false;
varying vec3 world;
void vertex(){
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if (foliage) {
		float wind = sin(world.x*.48+world.z*.61+TIME*1.35) + .4*sin(TIME*2.6+world.z*1.7);
		VERTEX.x += wind*max(0.,VERTEX.y)*.014;
		if (far_start > 0.) {
			// Collapse whole silhouettes outside their original tile range.
			float dist = distance(INSTANCE_CUSTOM.xyz,CAMERA_POSITION_WORLD);
			if (dist < far_start || dist >= far_end) {
				VERTEX = vec3(0.);
			}
		}
	}
}
void fragment(){
	vec2 uv = vec2(world.x+world.z*.73,world.y+world.z*.48);
	if (foliage && UV.x>0.) {
		vec4 leaf = texture(leaves,UV);
		if (leaf.a<.46) {discard;}
		// Shade the undersides and the overlapping twig interiors. Cutout
		// leaves need no blended pass or extra grain texture fetches.
		float edge = smoothstep(.18,.55,length(UV-.5));
		float light = clamp(.68+.14*edge+.22*(1.-UV.y)+.10*sin(world.x*.86+world.y),.58,1.1);
		ALBEDO = COLOR.rgb * (leaf.r*.91+.33)*light + vec3(.04,.032,.005)*edge;
		NORMAL = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	} else {
		float grain1 = texture(grain,uv*.57).r;
		float grain2 = texture(grain,uv*3.15).r;
		ALBEDO = COLOR.rgb * (1.0+.28*(grain1+grain2*.7-.85));
	}
}
