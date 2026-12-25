shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform float power;
uniform float clock;

void fragment() {
	float z = UV.y;
	float az = UV.x * 6.2831853;
	float filaments = pow(.5+.5*cos(24.0*az + .78*sin(z*31.0-clock*16.0) + .55*sin(11.*az+z*28.-clock*7.)),3.0);
	float ripples = .5+.5*cos(z*30.0-clock*4.0+.5*cos(az*12.0));
	float angle = abs(dot(NORMAL,VIEW));
	float tip = pow(max(1.-z,0.),2.0);
	vec3 spectrum = mix(vec3(.012,.15,1.),vec3(.22,.91,1.),tip);
	ALBEDO = spectrum * (2.1 + 3.0*power);
	float scatter = .6+.4*sin(9.*az+3.*sin(z*33.-clock*20.)+.6*sin(3.*az));
	ALPHA = tip * (.08+.13*filaments + .08*ripples + .18*angle + .11*scatter) * power;
}
