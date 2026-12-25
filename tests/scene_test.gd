extends SceneTree

var game
var errors := 0
var checks := 0
const STEP = 1.0/120.0

func _init() -> void:
	exercise.call_deferred()

func verify(ok:bool, message:String) -> void:
	checks+=1
	if not ok:
		errors+=1
		push_error(message)

func send(code:Key,pressed:bool) -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=code
	event.keycode=code
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func press(code:Key) -> void:
	send(code,true)
	send(code,false)

func drive(action:String, ticks:int) -> void:
	if action!="":send(game.bindings[action],true)
	for i in ticks:game._physics_process(STEP)
	if action!="":send(game.bindings[action],false)

func exercise() -> void:
	game=load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game.set_process(false)
	game.bindings=game.DEFAULTS.duplicate()
	for index in 2:
		if index==1:press(KEY_F2)
		verify(game.zone==index and game.sim.air==(index==0),"station")
		press(KEY_T)
		verify(game.warp==1,"warp must be unavailable at ground")
		drive("Подъём",120)
		verify(game.altitude>8.0 and game.sim.vel.y>17,"input to lift")
		drive("Торможение",200)
		verify(game.sim.vel.length()<0.01,"brake at hover")
		var pos:Vector3=game.sim.pos
		for i in 3:
			press(KEY_V)
			game.update_visual(STEP)
			verify(game.view==((i+1)%3) and game.sim.pos==pos,"switch camera")
		press(KEY_ESCAPE)
		drive("Подъём",60)
		verify(game.hold and game.sim.pos==pos,"pause does not move ship")
		press(KEY_ESCAPE)
		drive("Снижение",210)
		verify(game.sim.landed and game.altitude<0.01,"landing with CTRL")
		drive("Подъём",336)
		drive("Торможение",370)
		verify(game.altitude>110,"second takeoff")
		press(KEY_T)
		verify(game.warp==2,"manual warp")
		drive("Снижение",165)
		verify(game.warp==1,"automatic warp cancellation")
		press(KEY_R)
		verify(game.sim.landed and game.sim.pos==Vector3(0,2,0),"reset")
		press(KEY_G)
		press(KEY_F)
		verify(not game.sim.assist and not game.sim.stable,"manual switches")
		drive("Подъём",35)
		drive("",1400)
		verify(game.sim.landed and game.sim.vel.length()<0.01,"manual return")
		press(KEY_G)
		press(KEY_F)
	press(KEY_F3)
	verify(game.zone==2 and not game.kerr,"Schwarzschild")
	press(KEY_K)
	verify(game.kerr and game.mat.get_shader_parameter("spin")>0.89,"Kerr")
	press(KEY_TAB)
	verify(game.contrast,"diagnostic palette")
	drive("Вперёд",2000)
	verify(is_equal_approx(game.lab_r,1.52),"observer bound")
	press(KEY_F1)
	verify(game.zone==0 and not game.contrast and not game.kerr,"return")
	print("Scene: %d checks, %d failures."%[checks,errors])
	for track in game.rig.tracks.values():
		track.stop()
		track.stream=null
	await create_timer(0.25).timeout
	quit(1 if errors else 0)
