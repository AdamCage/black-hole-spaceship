extends SceneTree

# Reproducible capture using the live scene, same physics and input path.
# Run with Godot --fixed-fps 30 --write-movie build/capture.avi --script res://tests/reel.gd
var game
var tick:=0
var loaded:=false

func _init() -> void:
	start.call_deferred()

func start() -> void:
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	game.bindings=game.DEFAULTS.duplicate()
	game.rig.music=0.73
	game.rig.effects=0.67
	game.open_menu(false)
	game.instruments=true
	game.qa=""
	game.yaw=-0.38
	physics_frame.connect(controls)
	loaded=true

func key(code:Key, down:bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func controls() -> void:
	if not loaded:return
	tick+=1
	var t:=tick/120.0
	if game.hold:game.open_menu(false)
	if t<=5.4:
		game.yaw=-0.57+0.113*t
		game.pitch=0.022+0.08*smoothstep(1.0,4.0,t)
	if tick==86:key(KEY_SPACE,true)
	if tick==263:
		key(KEY_SPACE,false)
		key(KEY_W,true)
	if tick==650:
		game.change_view(1)
		game.pitch=-0.22
	if tick==940:
		key(KEY_W,false)
		game.change_scene(1)
		game.instruments=false
	if t>=7.84 and t<13.0:
		game.yaw=0.26-0.09*(t-7.84)
		game.pitch=-0.07+0.064*(t-7.84)
	if tick==1000:key(KEY_SPACE,true)
	if tick==1160:
		key(KEY_SPACE,false)
		key(KEY_W,true)
	if tick==1560:
		key(KEY_W,false)
		game.change_scene(2)
		game.instruments=true
	if t>=13.0 and t<19.0:
		var s:=smoothstep(13.0,19.5,t)
		game.lab_r=lerpf(29,9.5,s)
		game.inclination=lerpf(0.39,0.085,s)
	if tick==2280:
		game.toggle_kerr()
		game.inclination=0.29
	if t>=19.0:
		game.inclination=0.29-0.16*smoothstep(19.0,25.0,t)
		game.lab_r=10.0+10.0*smoothstep(19.2,25.6,t)
	if tick==2500:game.instruments=false
	if tick==3000:
		loaded=false
		game.finish()
