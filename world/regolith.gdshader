shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool air = true;
varying vec3 pos;
varying vec3 up;

void vertex() {
	pos = VERTEX;
	up = NORMAL;
}

float noise(vec2 p) { return texture(grain,p).r; }
void fragment(){
	vec2 p = pos.xz+pos.y*vec2(.47,.69);
	float macro = noise(pos.xz * .00029);
	float warp = noise(p*.0025);
	float stone = noise(p*.023);
	float loam = noise(p*.135);
	float sand = noise(p*.87);
	float slope = clamp(1.0-normalize(up).y,0.,1.);
	float grainy = (warp-.5)*.24+(stone-.5)*.27+(loam-.5)*.17;
	float rock = smoothstep(.055,.25,slope+grainy);
	float beds = sin(pos.y*.64+pos.x*.016+pos.z*.008+warp*4.);
	float layers = smoothstep(.6,.95,beds)*.14;
	float dune = sin(p.x*19.+p.y*6.0+loam*8.+warp*45.);
	vec3 fine = air ? mix(vec3(.218,.102,.049),vec3(.53,.348,.193),macro) : mix(vec3(.098,.095,.105),vec3(.33,.315,.295),macro);
	vec3 coarse = air ? vec3(.145,.076,.049) : vec3(.068,.065,.066);
	float cut = 1.-smoothstep(25.,180.,length(VERTEX));
	float elevation = smoothstep(40.,430.,pos.y);
	vec3 base = mix(fine,coarse,clamp(rock*.82+elevation*.32+grainy*.7,.0,1.));
	base *= .63 + macro*.3 + grainy*2.2 + stone*.43 + sand*.19 - layers*rock;
	ALBEDO = max(base,vec3(.01));
	ROUGHNESS = clamp(.97-stone*.12-rock*.12,.63,1.);
	// Derivative-based relief perturbs light without displacing the surface.
	float ht = .018*loam+.005*sand+.12*stone+cut*.0009*dune*(air?1.:0.)+.055*beds*rock;
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy,NORMAL), r2 = cross(NORMAL,dx);
	float det = dot(dx,r1);
	vec3 grad = (dFdx(ht)*r1+dFdy(ht)*r2)*sign(det);
	NORMAL = normalize(NORMAL*max(abs(det),.0000001)-grad);
}
