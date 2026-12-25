extends Node

const CUES = {
	"horizon": preload("res://sound/horizon.ogg"),
	"pressure": preload("res://sound/pressure.ogg"),
	"jet": preload("res://sound/jet.ogg"),
	"airflow": preload("res://sound/airflow.ogg"),
	"turbine": preload("res://sound/turbine.ogg"),
	"contact": preload("res://sound/contact.ogg"),
}
var tracks: Dictionary = {}
var music := 0.6
var effects := 0.85
var contact_level := 0.0
var intensity := 0.0
var release := 0.0
var hit_time := 0.0

func _ready() -> void:
	for name_id in CUES:
		var voice := AudioStreamPlayer.new()
		voice.stream = CUES[name_id]
		voice.stream.loop = name_id != "contact"
		voice.volume_db = -72
		add_child(voice)
		tracks[name_id] = voice
		if name_id != "contact":
			voice.play()

func _gain(key: String, gain: float, dt: float, lag: float) -> void:
	var a: AudioStreamPlayer = tracks[key]
	a.volume_linear = lerpf(a.volume_linear, gain, 1.0-exp(-dt/lag))
	if gain <= 0.0 and a.volume_linear < 0.00015:
		a.volume_db = -100

func impact(speed: float) -> void:
	if speed < 0.4 or hit_time > 0.0:
		return
	hit_time = 0.32
	tracks.contact.pitch_scale = clampf(1.13-speed*0.014,0.65,1.12)
	tracks.contact.volume_linear = contact_level * clampf(0.16 + speed*0.063,0.17,0.96)
	tracks.contact.play()

func mix_frame(dt: float, sim, eye: int, camera: Camera3D, lab: bool, hold: bool) -> void:
	hit_time -= dt
	var power: float = minf(sim.thrust.length(),1.0)
	var speed: float = sim.vel.length()
	var cabin := eye == 1
	var atm: float = exp(-maxf(sim.pos.y,0.0)/8500.0) if sim.air else 0.0
	var to_view: Vector3 = camera.position - sim.pos
	var falloff := minf(1.0, 20.0/maxf(1.0,to_view.length()))
	var vol := effects * (0.25 if hold else 1.0) * (0.0 if lab else 1.0)
	contact_level = vol * (0.87 if cabin else falloff*atm)
	if contact_level < 0.001:
		tracks.contact.stop()
	var wind := clampf(speed/205.0,0.0,1.0)
	var engine := sqrt(power)
	_gain("jet",vol * falloff * atm * (0.055+engine*0.60) * (0.14 if cabin else 1.0),dt,0.105)
	_gain("turbine",vol * (0.14+0.78*engine) * (1.0 if cabin else 0.38*atm*falloff),dt,0.105)
	_gain("airflow",vol * atm * (0.1+wind*1.6) * (0.7 if cabin else falloff),dt,0.28)
	var pitch := 1.0
	if eye == 2 and not lab:
		pitch = clampf(343.0/maxf(100.0,343.0-sim.vel.dot(to_view.normalized())),0.6,1.8)
	tracks.jet.pitch_scale = lerpf(tracks.jet.pitch_scale,(0.73+power*0.46)*pitch,1.0-exp(-dt*5.0))
	tracks.turbine.pitch_scale = lerpf(tracks.turbine.pitch_scale,0.8+power*0.55,1.0-exp(-dt*3.0))
	tracks.airflow.pitch_scale = 0.74+0.5*wind
	var tension := 1.0 if lab else smoothstep(70.0,240.0,speed)*0.82
	intensity = lerpf(intensity,tension,1.0-exp(-dt/2.5))
	var score := music * (0.34 if hold else 1.0)
	_gain("horizon",0.48*score*cos(intensity*PI/2.0),dt,0.32)
	_gain("pressure",2.65*score*sin(intensity*PI/2.0),dt,0.32)
