shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 paint : source_color;
uniform float metal;
uniform float gloss;
varying vec3 model_position;
varying vec3 model_normal;

float hash_cell(vec3 p) {
	p = fract(p * vec3(.1031, .11369, .13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x+p.y)*p.z);
}

void vertex() {
	model_position = VERTEX;
	model_normal = NORMAL;
}

void fragment() {
	vec3 p = model_position;
	vec3 n = abs(model_normal);
	vec2 uv = n.x > max(n.y,n.z) ? p.yz : (n.y > n.z ? p.xz : p.xy);
	float px = max(length(dFdx(p)),length(dFdy(p)));
	float weave = hash_cell(floor(p*550.0))-.5;
	float grain = hash_cell(floor(vec3(uv*vec2(210.0,12.0),2.))) - .5;
	float wear = weave*(1.-smoothstep(.0007,.003,px)) + .5*grain*(1.-smoothstep(.003,.012,px));
	vec2 cells = uv*vec2(4.0,3.2);
	float variation = hash_cell(floor(vec3(cells,3.0))) - .5;
	vec2 edge = abs(fract(cells) - .5);
	float tile = smoothstep(.464,.499,max(edge.x,edge.y))*(1.-smoothstep(.012,.06,px));
	float panel = (1.0-smoothstep(.15,.34,gloss));
	float brushed = (hash_cell(floor(vec3(uv*vec2(52.0,2.1),1.0)))-.5)*(1.-smoothstep(.013,.05,px));
	float glaze = smoothstep(.16,.3,gloss);
	ALBEDO = paint*(1.0 + glaze*(.14*wear+.11*variation-.14*tile+.06*brushed));
	METALLIC = metal;
	ROUGHNESS = clamp(gloss+glaze*(.13*wear+.07*variation+.06*brushed),.08,1.0);
	CLEARCOAT = panel;
	CLEARCOAT_ROUGHNESS = .18;
}
