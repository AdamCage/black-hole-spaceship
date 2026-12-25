shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 w;
varying vec3 n;
varying vec3 local;
varying flat float kind;
varying flat float param;

void vertex() {
	local = VERTEX;
	w = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	n = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	kind = INSTANCE_CUSTOM.x;
	param = INSTANCE_CUSTOM.y;
}
float line(float d,float half_width) {
	float fw = max(.001,.65*fwidth(d));
	return 1.-smoothstep(half_width-fw,half_width+fw,abs(d));
}
float grid(vec2 p,float width) {
	vec2 dist = abs(fract(p+.5)-.5);
	vec2 aa = max(fwidth(p)*.65,vec2(.0001));
	vec2 edge = (1.-smoothstep(vec2(width)-aa,vec2(width)+aa,dist))*clamp(vec2(width*3.)/aa,0.,1.);
	return max(edge.x,edge.y);
}

void fragment() {
	vec3 base = COLOR.rgb;
	vec3 normal = normalize(n);
	vec2 p = (abs(normal.y)>.68)? w.xz : vec2((abs(normal.x)>.72)?w.z:w.x, w.y);
	float distance_to_view = length(VERTEX);
	float dust = texture(grain,p*.014).r;
	float patina = texture(grain,p*.11).r;
	float grit = texture(grain,p*1.02).r;
	float wear = (grit-.5)*.23 + (patina-.5)*.34 + (dust-.5)*.48;
	float metallic = .38;
	float rough = .60+wear;
	float height = .002*grit + .003*patina;
	vec3 lights = vec3(0.);
	if(kind < .5){
		float seam = grid(p/vec2(4.,2.),.004);
		float edge = grid((p+vec2(.042))/vec2(4.,2.),.0018);
		float streaks = texture(grain,p*vec2(.27,.015)).r;
		base *= max(.19,1.+wear+(.5-streaks)*.34-.50*seam+.22*edge);
		height -= seam*.009;
	} else if(kind < 2.5) {
		metallic = .16;
		rough = .8 + wear*.44;
		float joint = grid((p+vec2(3.))/6.,.0026);
		float groove = grid((p+vec2(3.04))/6.,.0018);
		float tile = texture(grain,(floor((p+vec2(3.))/6.)+.5)*.119).r;
		base *= max(.19,.8+wear*1.4+tile*.38-.63*joint+.37*groove);
		height += .007*grit+.015*patina-.012*joint;
		if(kind>1.5 && param>.5){
			// Perimeter service lane and crossing taxiways.
			vec2 outer = abs(p)-vec2(178.,152.);
			float perimeter = abs(max(outer.x,outer.y));
			float boulevard = min(abs(abs(p.x)-66.),min(abs(p.y-24.),abs(p.y+109.)));
			float zone = min(perimeter,boulevard);
			float tarmac = 1.-smoothstep(5.65,5.78,zone);
			float border = line(zone-5.31,.135);
			float dashes = line(zone,.12)*step(4.,mod(p.x+p.y,9.));
			float outer_line = line(max(outer.x,outer.y)-10.,.32);
			float grime = clamp(.76+wear*1.84,.12,1.);
			base *= 1.-tarmac*.53;
			base = mix(base,vec3(.8,.8,.75),clamp(border+dashes,0.,1.)*grime);
			base = mix(base,vec3(.88,.49,.038),outer_line*grime);
		}
		if(kind<1.5 && normal.y>.90) {
			vec2 uv = local.xz * 22.;
			float r = length(uv);
			float phi = atan(uv.y,uv.x);
			float panel = grid(vec2(r/2.5,phi*7.63944),.007);
			// Quarter panels and recessed tie-down rings used for service.
			vec2 coords = (p+1.5)/3.;
			vec2 offset = abs(fract(coords)-.5)*3.;
			float seam = grid(coords,.0038);
			float fixing = length(offset-1.355);
			float bolt = 1.-smoothstep(.021,.055,fixing);
			float handles = line(offset.x-1.26,.051)*line(offset.y,.22);
			float attachment = line(length(mod(p+3.,6.)-3.)-.095,.029);
			float insert = clamp(seam*.67+bolt+handles*.85+attachment,0.,1.);
			base *= 1.-(1.-smoothstep(20.,100.,distance_to_view))*insert*.88;
			base *= .82+.28*texture(grain,floor(coords)*.131).r;
			height -= insert*.026;
			float slots = line(r-19.2,.23)*step(.25,fract(phi*15.27887+.125));
			base *= 1.-.52*panel*smoothstep(9.,14.,r)-.69*slots;
			base *= 1.-.58*(1.-smoothstep(1.,11.,r+wear*7.));
			float white = line(r-14.9,.215)+line(r-20.9,.075)+line(r-11.2,.054);
			float dash = step(.36,fract(phi*5.092958+.18));
			white += dash*line(r-11.8,.135);
			white += line(abs(uv.x)-7.7,.135)*step(abs(uv.y),3.7);
			float ochre = line(r-17.8,.43)+line(r-16.85,.075);
			float hz = step(.57,fract(phi*15.27887+.18*r));
			ochre += hz*line(r-20.,.37);
			vec2 q = abs(uv);
			float along = max(q.x,q.y);
			float across = min(q.x,q.y);
			float guide = line(across-.59,.115)*step(9.,along)*step(along,20.5);
			white += guide*step(11.,along);
			ochre += line(across,.27)*step(8.,along)*step(along,17.1);
			ochre += line(abs(uv.y)-8.5,.20)*step(abs(uv.x),5.);
			float fade = clamp(.84 + wear*1.9 - insert*.45, .27,1.);
			base = mix(base,vec3(.88,.49,.038),clamp(ochre,0.,1.)*fade);
			base = mix(base,vec3(.85,.86,.81),clamp(white,0.,1.)*fade);
			float vents = line(r-13.45,.12)*step(.14,fract(phi*15.27887+.07));
			base *= 1.-vents*.72;
			float inset = line(r-13.45,.045)*step(.54,fract(phi*15.27887+.27));
			lights = vec3(.32,.68,.99)*inset*2.7;
			height -= panel*.013*smoothstep(9.,14.,r);
		}
	} else if (kind<3.5) {
		lights = base * param;
	} else if (kind<4.5) {
		metallic = .55;
		rough = .17;
		float blinds = grid(p/vec2(1.7,.41),.03);
		base *= .68+patina*.5-.46*blinds;
		lights = base * param*(1.-blinds*.8);
	} else if (kind<5.5) {
		base *= max(.32,1.+wear*1.7);
		metallic = .18;
	} else {
		lights = base*(1.4+7.*smoothstep(.76,.88,sin(TIME*3.25+param)));
	}
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy,NORMAL), r2 = cross(NORMAL,dx);
	float det = dot(dx,r1);
	vec3 grad = (dFdx(height)*r1+dFdy(height)*r2)*sign(det);
	NORMAL = normalize(NORMAL*max(abs(det),.0000001)-grad*(1.-smoothstep(75.,285.,distance_to_view)));
	ALBEDO = base;
	EMISSION = lights;
	METALLIC = metallic;
	ROUGHNESS = clamp(rough,.15,.96);
}
