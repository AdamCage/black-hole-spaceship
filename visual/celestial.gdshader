shader_type sky;
render_mode use_debanding;

uniform vec3 sun = vec3(-0.80,0.42,-0.5);
uniform vec3 target = vec3(0.28, 0.21, -1.0);
uniform float distance_rs = 253.3;
uniform float tilt = 0.12;
uniform float roll = -0.16;
uniform float density = 1.0;
uniform float clock_sec = 0.0;
uniform bool lab = false;
uniform bool false_color = false;
uniform float spin = 0.0;
uniform bool mask_test = false;
uniform bool kerr_test = false;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031,0.11369,0.13787));
	p += dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}
float noise3(vec3 p) {
	vec3 i=floor(p);
	vec3 u=fract(p);
	u=u*u*(3.0-2.0*u);
	return mix(mix(mix(hash(i),hash(i+vec3(1,0,0)),u.x),mix(hash(i+vec3(0,1,0)),hash(i+vec3(1,1,0)),u.x),u.y),
		mix(mix(hash(i+vec3(0,0,1)),hash(i+vec3(1,0,1)),u.x),mix(hash(i+vec3(0,1,1)),hash(i+vec3(1,1,1)),u.x),u.y),u.z);
}
float fbm(vec3 p) {
	float f=0.0;
	float a=0.5;
	for(int i=0;i<5;i++) {
		f+=noise3(p)*a;
		p=p.zxy*2.08+vec3(2.4,1.3,0.57);
		a*=0.51;
	}
	return f;
}
vec3 sparkle(vec3 ray, float s, float cutoff){
	vec3 pt=ray*s;
	vec3 cell=floor(pt);
	float v=hash(cell);
	float d=length(fract(pt)-0.5);
	float k=smoothstep(cutoff,1.0,v);
	float heat=hash(cell+21.41);
	vec3 tint=mix(vec3(0.47,0.71,1.0),vec3(1.0,0.73,0.45),heat);
	return tint*k*k*(3.0*exp(-d*d*49.0)+0.085*exp(-d*d*10.0));
}
vec3 space(vec3 ray){
	vec3 base=vec3(0.0015,0.0026,0.005);
	float latitude=dot(normalize(vec3(-0.31,0.85,0.26)),ray);
	float drift=noise3(ray*7.0)*0.115;
	float band=exp(-abs(latitude+drift)*6.5);
	if(band>0.015){
		float g=fbm(ray*5.7);
		float dust=fbm(ray*42.0+g*1.1);
		float threads=fbm(ray*91.0+dust*3.0);
		vec3 nebula=mix(vec3(0.09,0.21,0.42),vec3(0.52,0.24,0.135),smoothstep(0.25,0.8,g));
		base+=nebula*band*(0.05+g*g*0.68)*smoothstep(0.19,0.63,dust)*threads;
		base+=vec3(0.15,0.17,0.22)*band*band*pow(max(0.0,dust*threads*2.0),3.0);
	}
	return base+sparkle(ray,138.0,0.985)+sparkle(ray+4.0,296.0,0.958)*0.78+sparkle(ray-9.0,516.0,0.91)*(0.18+band*0.47);
}
// Thin emitting disc, radii in Schwarzschild units. Circular emitters orbit in
// the equatorial plane. The local frequency ratio includes observer redshift.
vec4 disc(float r, vec3 point, vec3 axis, vec3 basis_x, float proj_l, float uobs) {
	float isco=spin>0.89 ? 1.16044152 : 3.0;
	if(r<isco || r>15.0) return vec4(0.0);
	float az=atan(dot(point,cross(axis,basis_x)),dot(point,basis_x)+1e-8);
	float om=2.0/(pow(2.0*r,1.5)+spin);
	float ratio=clamp(sqrt(max(0.0,1.0-1.5/r+2.0*spin/pow(2.0*r,1.5))/(1.0-uobs))/(1.0+(spin-2.0*proj_l)/pow(2.0*r,1.5)),0.17,2.4);
	float turn=az-clock_sec*om*0.001015;
	vec3 q=vec3(sin(turn)*1.9,cos(turn)*1.9,r*2.65);
	float filaments=fbm(q*vec3(1.4,1.4,1.3));
	float ribbons=noise3(q*vec3(4.0,4.0,6.1)+filaments*1.7);
	float inner=smoothstep(isco,isco+0.55,r);
	float edge=1.0-smoothstep(7.5,15.0,r);
	float density_disc=inner*edge*(0.35+0.65*filaments);
	float heat=pow(3.0/r,0.75)*pow(max(0.0,1.0-sqrt(isco/r)),0.25)*ratio*2.05;
	vec3 col=mix(vec3(1.0,0.13,0.025),vec3(1.0,0.51,0.16),smoothstep(0.2,0.77,heat));
	col=mix(col,vec3(1.0,0.92,0.72),smoothstep(0.65,1.06,heat));
	float flux=(0.23+1.9*filaments*filaments)*(0.39+0.97*ribbons);
	float power=pow(3.6/r,2.35)*flux*pow(ratio,3.0)*4.0;
	if(false_color){
		col=mix(vec3(0.06,0.15,0.66),vec3(0.06,1.0,0.95),smoothstep(0.1,1.5,power));
		col=mix(col,vec3(1.0,0.86,0.09),smoothstep(1.0,5.0,power));
	}
	return vec4(col*power*density_disc,clamp(density_disc*1.3,0.0,0.99));
}
// The Kerr bench uses M=1 and a zero angular momentum observer (ZAMO).
// Use the separation of Kerr null geodesics in Mino time. The unit direction
// n lives in a frame with the radial part of frame dragging factored out.
// Unlike dphi/dtau = -lambda/sin(theta)^2 this stays regular at the poles.
vec4 geodesic_acc(vec4 q, vec3 axis, vec4 coeff, float a2){
	float u=q.x;
	float c=dot(q.yzw,axis);
	float acc=u*(coeff.x+u*(coeff.y+u*coeff.z));
	vec3 angular=a2*c*axis-(coeff.w+2.0*a2*c*c)*q.yzw;
	return vec4(acc,angular);
}
float drag_rate(float u, float a, float l){
	return -a*(2.0-a*l*u)*u/max(0.001,1.0-2.0*u+a*a*u*u);
}
vec3 rotate_axis(vec3 v,vec3 axis,float angle){
	return v*cos(angle)+cross(axis,v)*sin(angle)+axis*dot(axis,v)*(1.0-cos(angle));
}
vec3 spinning_lens(vec3 ray,vec3 radial,vec3 axis,vec3 disk_x){
	float a=spin;
	float a2=a*a;
	float r=2.0*distance_rs;
	float c=dot(radial,axis);
	float s=sqrt(max(0.00001,1.0-c*c));
	vec3 ep=normalize(cross(axis,radial));
	vec3 et=cross(ep,radial);
	float sigma=r*r+a2*c*c;
	float delta=r*r-2.0*r+a2;
	float aa=(r*r+a2)*(r*r+a2)-a2*delta*s*s;
	// Future photon momentum is opposite to the direction of view.
	float l=-s*sqrt(aa/sigma)*dot(ray,ep);
	float energy=sqrt(delta*sigma/aa)+2.0*r*a*l/aa;
	l/=energy;
	float t=sqrt(sigma)*dot(ray,et)/energy;
	float carter=t*t+c*c*(l*l/(s*s)-a2);
	float j2=l*l+carter;
	vec4 coeff=vec4(a2-j2,3.0*((l-a)*(l-a)+carter),-2.0*a2*carter,j2);
	vec4 q=vec4(1.0/r,radial);
	vec4 v=vec4(-dot(ray,radial)*sqrt(delta*sigma)/(energy*r*r),t*et-(l/s)*ep);
	float h=0.077*inversesqrt(max(10.0,j2+a2));
	float max_inv=1.0/(1.0+sqrt(1.0-a2));
	float az=0.0;
	vec3 col=vec3(0);
	float trans=1.0;
	bool escaped=false;
	for(int i=0;i<196;i++){
		vec4 k1=geodesic_acc(q,axis,coeff,a2);
		vec4 m=q+0.5*h*v;
		vec4 k2=geodesic_acc(m,axis,coeff,a2);
		vec4 n=m+0.25*h*h*k1;
		vec4 k3=geodesic_acc(n,axis,coeff,a2);
		vec4 p=q+h*v+0.5*h*h*k2;
		vec4 k4=geodesic_acc(p,axis,coeff,a2);
		vec4 next_q=q+h*(v+h*(k1+k2+k3)/6.0);
		v+=h*(k1+2.0*k2+2.0*k3+k4)/6.0;
		float da=h*(drag_rate(q.x,a,l)+4.0*drag_rate((n.x+m.x)*0.5,a,l)+drag_rate(next_q.x,a,l))/6.0;
		float nc=dot(next_q.yzw,axis);
		if(nc*c<0.0 && !mask_test){
			float f=c/(c-nc);
			vec4 pt=mix(q,next_q,f);
			if(pt.x>1.0/30.0 && pt.x<0.44){
				vec3 world=rotate_axis(normalize(pt.yzw),axis,az+f*da);
				vec4 tex=disc(0.5/pt.x,world,axis,disk_x,l*0.5,1.0-energy*energy);
				col+=trans*tex.rgb;
				trans*=1.0-tex.a;
			}
		}
		if(next_q.x<=0.0){
			float f=clamp(q.x/(q.x-next_q.x),0.0,1.0);
			az+=f*da;
			q=mix(q,next_q,f);
			escaped=true;
			break;
		}
		q=next_q;
		c=nc;
		az+=da;
		if(q.x>=max_inv || trans<0.01)break;
	}
	if(mask_test)return escaped ? vec3(1) : vec3(0);
	if(escaped)col+=trans*space(rotate_axis(normalize(q.yzw),axis,az));
	return col;
}
// A ray and centre span a plane. Integrate u=Rs/r with polar angle as
// independent variable: u'' = 3u^2/2 - u. Rotational symmetry removes 2 axes.
vec3 lens(vec3 ray) {
	vec3 dir=normalize(target);
	vec3 x=normalize(cross(dir,vec3(0,1,0)));
	vec3 up=cross(x,dir);
	vec3 disk_x=x*cos(roll)+up*sin(roll);
	vec3 axis=normalize((-x*sin(roll)+up*cos(roll))*cos(tilt)-dir*sin(tilt));
	if(spin>0.0 || kerr_test) return spinning_lens(ray,-dir,axis,disk_x);
	float mu=dot(ray,dir);
	float sn=length(cross(ray,dir));
	float u0=1.0/distance_rs;
	if((mu<0.0 && distance_rs>15.1) || (sn*distance_rs>16.5 && distance_rs>30.0)){
		float def=2.0*u0*(1.0+mu)*0.5/max(0.0001,sn);
		if(mu>0.0){
			float invb=u0*sqrt(1.0-u0)/max(0.0001,sn);
			def=tan(def+invb*(invb*(2.94524311+invb*(5.33333333+10.63049*invb))-u0));
		}
		return space(normalize(ray+(dir-ray*mu)*def/max(0.0001,sn)));
	}
	if(sn<0.00001) return mu>0.0 ? vec3(0.0) : space(ray);
	vec3 e0=-dir;
	vec3 e1=normalize(ray-mu*dir);
	float b=sn/(u0*sqrt(1.0-u0));
	float proj_l=-b*dot(cross(e0,e1),axis);
	float u=u0;
	float v=u0*sqrt(1.0-u0)*mu/sn;
	float theta=0.0;
	float y=dot(e0,axis);
	float inc=dot(e1,axis);
	vec3 color=vec3(0.0);
	float trans=1.0;
	bool escaped=false;
	for(int i=0;i<152;i++) {
		float h=0.080;
		float a1=u*(1.5*u-1.0);
		float m=u+0.5*h*v;
		float a2=m*(1.5*m-1.0);
		float n=u+0.5*h*(v+0.5*h*a1);
		float a3=n*(1.5*n-1.0);
		float p=u+h*(v+0.5*h*a2);
		float a4=p*(1.5*p-1.0);
		float du=h*(v+h*(a1+a2+a3)/6.0);
		v+=h*(a1+2.0*a2+2.0*a3+a4)/6.0;
		float yy=dot(e0,axis)*cos(theta+h)+inc*sin(theta+h);
		if(yy*y<0.0 && !mask_test) {
			float f=y/(y-yy);
			float invr=u+du*f;
			if(invr>0.0666666 && invr<=0.33333334){
				float t=theta+h*f;
				vec4 tex=disc(1.0/invr,e0*cos(t)+e1*sin(t),axis,disk_x,proj_l,u0);
				color+=trans*tex.rgb;
				trans*=1.0-tex.a;
			}
		}
		y=yy;
		if(u+du<=0.0){
			theta+=h*clamp(-u/du,0.0,1.0);
			escaped=true;
			break;
		}
		u+=du;
		theta+=h;
		if(u>=1.0 || trans<0.01) break;
	}
	if(mask_test)return escaped ? vec3(1) : vec3(0);
	if(escaped) color+=trans*space(e0*cos(theta)+e1*sin(theta));
	return color;
}
void sky(){
	vec3 ray=EYEDIR;
	vec3 light_dir=normalize(sun);
	float c=dot(ray,light_dir);
	float y=clamp(ray.y,0.0,1.0);
	vec3 zenith=vec3(0.022,0.102,0.245);
	vec3 horizon=vec3(0.82,0.51,0.315);
	vec3 air=mix(zenith,vec3(0.14,0.34,0.59),exp(-3.25*y));
	air=mix(air,horizon,exp(-8.2*y));
	air+=vec3(1.0,0.53,0.24)*(pow(max(0.0,c),8.0)*0.51+pow(max(c,0.0),50.0)*1.85);
	if(!AT_CUBEMAP_PASS) {
		vec3 extraterrestrial=vec3(0.0);
		if(density<0.97 || dot(ray,normalize(target))>0.994) extraterrestrial=lens(ray);
		vec3 col=air*density+extraterrestrial*(1.0-density*0.83);
		if(!lab) {
			col+=vec3(12.0,9.3,5.7)*smoothstep(0.99992,0.99996,c);
			col+=vec3(1.0,0.73,0.45)*pow(max(0.0,c),1100.0)*1.6;
			if(density>0.1 && y>0.0){
				vec3 q=ray*8.0/(0.08+y);
				q.y+=clock_sec*0.002;
				float streaks=fbm(q*vec3(0.27,0.46,0.78));
				float mist=smoothstep(0.49,0.81,streaks)*exp(-2.2*y)*smoothstep(0.0,0.07,y);
				col=mix(col,vec3(1.0,0.77,0.55)*(0.65+0.35*c),mist*0.52*density);
			}
		}
		COLOR=col;
	}else{
		COLOR=mix(vec3(0.025,0.035,0.06),air,density);
	}
}
