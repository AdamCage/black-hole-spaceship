extends Node3D
## Surface ejecta from the landing engines. Only spawning runs on the CPU.
## Each particle keeps its launch point in the world as the ship moves away.

var air: bool = true

const CLOUDS := 192
const GRAINS := 1024
const GOLDEN_ANGLE := 2.39996323
const DRAW := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled;
uniform bool atmosphere;
uniform bool grains;
uniform float local_time;
uniform sampler2D turbulence : repeat_enable, filter_linear_mipmap;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
varying flat vec4 particle;
varying flat vec3 tint;
void vertex() {
	float t = local_time - INSTANCE_CUSTOM.x;
	float lifetime = max(.001, INSTANCE_CUSTOM.y);
	float age = clamp(t/lifetime,0.,1.);
	float power = INSTANCE_CUSTOM.z;
	float seed = INSTANCE_CUSTOM.w;
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 motion = MODEL_MATRIX[2].xyz;
	motion.y = MODEL_MATRIX[1].y;
	vec3 vel = motion;
	vec3 point = start;
	float size;
	float width;
	float opacity;
	if (atmosphere && !grains) {
		// Drag disperses the near-surface wave. The slower fraction rises.
		float drag = 1.57 + .62*seed;
		float dist = (1.-exp(-drag*t))/drag;
		point += motion * dist + vec3(.83,.43*seed,.22)*t;
		point.y += .14*sin(3.2*t+seed*62.)*age;
		vel = motion*exp(-drag*t)+vec3(.83,.43*seed,.22);
		size = (1.39+seed*1.99) * (1.+2.65*age);
		width = size*(.43+.4*age);
		opacity = power*(.67-.24*seed)*(1.-smoothstep(.07,1.,age));
	} else {
		// A grain or a packet of fine regolith follows a ballistic arc.
		float g = atmosphere ? 9.81 : 1.62;
		point += motion*t;
		point.y -= .5*g*t*t;
		vel.y -= g*t;
		if (grains) {
			size = (.036+.11*seed*seed) + length(motion)*.007;
			width = .018+.043*seed*seed;
			opacity = min(1.,.26+power*.85)*(1.-smoothstep(.76,1.,age));
		} else {
			size = (1.66+seed*1.65)*(1.+age*2.15);
			width = size*.29;
			opacity = power*(1.4-.5*seed)*(1.-smoothstep(.24,1.,age));
		}
	}
	vec3 from_eye = (VIEW_MATRIX*vec4(point,1.)).xyz;
	vec2 direction = (VIEW_MATRIX*vec4(vel,0.)).xy;
	direction /= max(.0001,length(direction));
	vec2 x = grains ? direction : vec2(1.,0.);
	vec2 y = vec2(-x.y,x.x);
	opacity *= smoothstep(.0,.075,age)*smoothstep(.8,2.4,-from_eye.z);
	if (power<=0. || t<0. || age>=1.) {
		VERTEX = vec3(0.,0.,1.);
	} else {
		VERTEX = from_eye + vec3(x*VERTEX.x*size+y*VERTEX.y*width,0.);
	}
	// Approximate back scattering with the same solar direction as the port.
	float facing = max(0.,dot(normalize(point-CAMERA_POSITION_WORLD),normalize(vec3(-.8,.42,-.5))));
	vec3 soil = atmosphere ? vec3(.60,.358,.177) : vec3(.19,.198,.215);
	vec3 sun = atmosphere ? vec3(1.,.79,.52) : vec3(.87,.90,1.);
	tint = mix(soil,sun,seed*.39+facing*facing*.46)*(grains ? (.32+seed*1.32) : 1.);
	particle = vec4(opacity,seed,age,t);
}
void fragment() {
	vec2 local = UV*2.-1.;
	float d2 = dot(local,local);
	float a = 1.-smoothstep(.05,.99,d2);
	if (!grains) {
		float seed = particle.y;
		float t = particle.w;
		vec2 p = local*vec2(.24,.18) + vec2(seed*5.9,seed*2.3);
		float billow = texture(turbulence,p+vec2(.0,.13*t)).r;
		float detail = texture(turbulence,p*2.72-vec2(.12*t,.16*t)).r;
		float density = smoothstep(.18,.88,billow*.71+detail*.29);
		a *= density*(1.-smoothstep(.03,1.,d2));
		// The edges fade against the deck, ship and rocks instead of cutting them.
		float depth = textureLod(depth_map,SCREEN_UV,0.).x;
		vec4 scene = INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
		float gap = VERTEX.z-scene.z/max(scene.w,1.e-7);
		a *= smoothstep(.0,atmosphere ? .32 : .10,gap);
		ALBEDO = tint*(.63+.59*billow);
	} else {
		ALBEDO = tint;
	}
	ALPHA = clamp(particle.x*a,0.,1.);
}
"""

var _random := RandomNumberGenerator.new()
var _pools: Array[MultiMesh] = []
var _materials: Array[ShaderMaterial] = []
var _next := [0,0]
var _carry := [0.,0.]
var _time := 0.
var _last := Vector3.ZERO
var _expires := -1.
var _phase := 0.

func _ready() -> void:
	_random.seed = 93185 if air else 4129
	var noise := FastNoiseLite.new()
	noise.seed = 4284
	noise.frequency = .046
	noise.fractal_octaves = 5
	var im := noise.get_seamless_image(192,192)
	im.generate_mipmaps()
	var pattern := ImageTexture.create_from_image(im)
	var shader := Shader.new()
	shader.code = DRAW
	for i in 2:
		var pool := MultiMesh.new()
		pool.mesh = QuadMesh.new()
		pool.transform_format = MultiMesh.TRANSFORM_3D
		pool.use_custom_data = true
		pool.instance_count = GRAINS if i else CLOUDS
		pool.visible_instance_count = 0
		_pools.append(pool)
		var material := ShaderMaterial.new()
		material.shader = shader
		material.set_shader_parameter("atmosphere",air)
		material.set_shader_parameter("grains",i==1)
		material.set_shader_parameter("turbulence",pattern)
		_materials.append(material)
		var batch := MultiMeshInstance3D.new()
		batch.name = "Grit" if i else "Dust"
		batch.multimesh = pool
		batch.material_override = material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.extra_cull_margin = 64.
		add_child(batch)
	visible = false

func _clear() -> void:
	visible = false
	for i in 2:
		_pools[i].visible_instance_count = 0
		_next[i] = 0
		_carry[i] = 0.
	_time = 0.
	_expires = -1.

func update_wash(dt: float, point: Vector3, thrust_up: float, agl: float, velocity: Vector3) -> void:
	if dt<=0. or point.distance_squared_to(_last)>22500.:
		_clear()
		_last = point
		if dt<=0.: return
	_time += dt
	var thrust := clampf(thrust_up,0.,1.)
	var strength := sqrt(thrust)*(1.-smoothstep(1.,14.+9.*thrust,agl))
	if strength>.025:
		if not visible:
			visible = true
			_last = point
		# Hardstand seams collect a little dust but the open ground is much looser.
		var terrain := smoothstep(-1.,4.,maxf(absf(point.x)-193.,absf(point.z)-167.))
		var density := lerpf(.38,1.,terrain)
		var drift := Vector3(velocity.x,0.,velocity.z).limit_length(56.)*.09
		var duration := minf(dt,.12)
		for i in 2:
			var rate := (326. if i else 79.) * (.28+.72*strength) * (.49+.51*density)
			if not air and not i: rate *= 1.65
			_carry[i] += duration*rate
			var count := int(_carry[i])
			_carry[i] -= count
			for j in count:
				var portion := (float(j)+.5)/float(count)
				var at := _last.lerp(point,portion)
				_emit(i,at,drift,agl,strength,density,_time-duration*(1.-portion))
	_last = point
	if not visible: return
	if _time >= _expires:
		_clear()
		return
	for mat in _materials: mat.set_shader_parameter("local_time",_time)

func _emit(i: int, point: Vector3, drift: Vector3, agl: float, power: float, density: float, birth: float) -> void:
	_phase = fmod(_phase+GOLDEN_ANGLE,TAU)
	var angle := _phase+_random.randf_range(-.12,.12)
	var out := Vector3(cos(angle),0.,sin(angle))
	var radius := _random.randf_range(1.7,3.8) + maxf(0.,agl)*.13
	var pos := point+out*radius+Vector3.UP*(.06 if i else .14)
	var lateral := out*_random.randf_range(7.,19.)*(.46+.76*power)+drift
	var vy := _random.randf_range(.65,2.55)
	var lifetime := _random.randf_range(1.3,2.15)
	if not air or i==1:
		if air: vy = _random.randf_range(.78,4.7)
		elif not i: vy = _random.randf_range(.33,1.15)
		vy *= .61+.39*power
		var g := 9.81 if air else 1.62
		lifetime = (vy+sqrt(vy*vy+2.*g*(pos.y-point.y)))/g
	var frame := Basis(Vector3.UP.cross(lateral).normalized(),Vector3.UP*vy,lateral)
	var pool := _pools[i]
	var slot: int = _next[i]
	pool.set_instance_transform(slot,Transform3D(frame,pos))
	pool.set_instance_custom_data(slot,Color(birth,lifetime,power*density,_random.randf()))
	if pool.visible_instance_count<=slot: pool.visible_instance_count=slot+1
	_next[i] = (slot+1)%pool.instance_count
	_expires = maxf(_expires,birth+lifetime)
