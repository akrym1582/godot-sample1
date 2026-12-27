shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
uniform sampler2D leaves : filter_linear_mipmap;
uniform bool foliage = false;
varying vec3 world;
void vertex(){
	world = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	if (foliage) {
		float wind = sin(world.x*.48+world.z*.61+TIME*1.35) + .4*sin(TIME*2.6+world.z*1.7);
		VERTEX.x += wind*max(0.,VERTEX.y)*.014;
	}
}
void fragment(){
	vec2 uv = vec2(world.x+world.z*.73,world.y+world.z*.48);
	float grain1 = texture(grain,uv*.57).r;
	float grain2 = texture(grain,uv*3.15).r;
	if (foliage && UV.x>0.) {
		vec4 leaf = texture(leaves,UV);
		if (leaf.a<.42) {discard;}
		ALBEDO = COLOR.rgb * (leaf.r*.95+.32);
		NORMAL = normalize((VIEW_MATRIX * vec4(0.,1.,0.,0.)).xyz);
	} else {
		ALBEDO = COLOR.rgb * (1.0+.28*(grain1+grain2*.7-.85));
	}
}
