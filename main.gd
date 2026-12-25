extends Node3D
const Body = preload("res://flight/flight.gd")
const Ship = preload("res://ship/ship.gd")
const Port = preload("res://world/port.gd")
const Wash = preload("res://world/wash.gd")
const AudioRig = preload("res://sound/mixer.gd")
const Instruments = preload("res://visual/panel.gd")
const STATIONS = ["ЭОС", "НОКС", "ГОРИЗОНТ"]
const VIEWS = ["За кораблём","Кабина","Свободная"]
const DEFAULTS = {
	"Вперёд":KEY_W,"Назад":KEY_S,"Влево":KEY_A,"Вправо":KEY_D,
	"Подъём":KEY_SPACE,"Снижение":KEY_CTRL,"Торможение":KEY_X,"Точная тяга":KEY_SHIFT,
	"Нос вверх":KEY_UP,"Нос вниз":KEY_DOWN,"Рыскание влево":KEY_LEFT,"Рыскание вправо":KEY_RIGHT,
	"Крен влево":KEY_Q,"Крен вправо":KEY_E,"Стабилизация":KEY_G,"Режим":KEY_F,
	"Камера":KEY_V,"Время":KEY_T,"Возврат на старт":KEY_R,"Приборы":KEY_H,"Музыка":KEY_M
}
var bindings := DEFAULTS.duplicate()
var sim := Body.new()
var ship := Ship.new()
var camera := Camera3D.new()
var port: Port
var wash: Wash
var rig := AudioRig.new()
var hud := Instruments.new()
var mat := ShaderMaterial.new()
var env := Environment.new()
var light := DirectionalLight3D.new()
var sun_dir := Vector3(-0.80,0.42,-0.5).normalized()
var zone := 0
var view := 0
var hold := false
var instruments := true
var warp := 1
var precise := false
var altitude := 0.0
var distance_home := 0.0
var elapsed := 0.0
var play_time := 0.0
var yaw := 0.0
var pitch := 0.0
var zoom := 1.0
var thrust_mouse := Vector2.ZERO
var vibration := 0.0
var message := ""
var message_time := 0.0
var lab_r := 12.0
var inclination := 0.16
var contrast := false
var kerr := false
var sound_saved := 0.6
var qa := ""
var frames := 0
var home_uv := Vector2.ZERO
var home_visible := false
var heading := 0.0
var area_alert := false
var home_direction := Vector2.ZERO
var benchmark: Node
var configs := ConfigFile.new()

func _ready() -> void:
	get_tree().auto_accept_quit=false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa=") and arg.trim_prefix("--qa=").is_valid_identifier():
			qa = arg.trim_prefix("--qa=")
			Engine.max_fps = 120
	if configs.load("user://controls.cfg") == OK:
		for action in bindings:
			bindings[action] = configs.get_value("keys",action,bindings[action])
		rig.music = configs.get_value("audio","music",rig.music)
		rig.effects = configs.get_value("audio","effects",rig.effects)
		if rig.music>0.0: sound_saved=rig.music
	var atmosphere := WorldEnvironment.new()
	var sk := Sky.new()
	mat.shader = preload("res://visual/celestial.gdshader")
	sk.sky_material = mat
	sk.process_mode = Sky.PROCESS_MODE_REALTIME
	sk.radiance_size = Sky.RADIANCE_SIZE_256
	env.sky = sk
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.tonemap_exposure = 1.04
	env.glow_enabled = true
	env.glow_intensity = 0.49
	env.glow_hdr_threshold = 1.3
	env.glow_bloom = 0.05
	env.ssao_enabled = true
	env.ssao_radius = 1.45
	env.ssao_intensity = 2.4
	env.ssao_power = 1.65
	env.fog_light_color = Color(0.82,0.72,0.64)
	env.fog_density = 0.00026
	env.fog_sky_affect = 0.08
	env.fog_sun_scatter = 0.19
	atmosphere.environment = env
	add_child(atmosphere)
	add_child(light)
	light.look_at(-sun_dir,Vector3.UP)
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 230.0
	light.directional_shadow_blend_splits = true
	light.shadow_bias=0.024
	light.shadow_normal_bias=0.75
	light.light_angular_distance = 0.55
	add_child(ship)
	add_child(camera)
	camera.current = true
	camera.far = 26000
	camera.near = 0.08
	add_child(rig)
	var layer:=CanvasLayer.new()
	add_child(layer)
	hud.game=self
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	change_scene(2 if qa.begins_with("lens") else (1 if qa.begins_with("nox") else 0))
	if qa=="cockpit": change_view(1)
	if qa=="menu": open_menu(true)
	if qa=="aerial":
		sim.pos=Vector3(24,166,290)
		sim.vel=Vector3(0,0,-45)
		sim.attitude=Quaternion(Vector3.FORWARD,-0.16)
		yaw=-0.48
		pitch=0.14
	if qa=="lens_color":switch_palette()
	if qa=="lens_low":lab_r=4.3
	if qa=="lens_top":inclination=1.28
	if qa.contains("kerr"):
		toggle_kerr()
	if qa.contains("_mask"):
		instruments=false
		inclination=0.0
		mat.set_shader_parameter("roll",0.0)
		mat.set_shader_parameter("mask_test",true)
		mat.set_shader_parameter("kerr_test",qa.ends_with("zero"))
		env.glow_enabled=false
	if qa=="benchmark":
		benchmark=preload("res://visual/benchmark.gd").new()
		add_child(benchmark)
	if qa=="plume":
		sim.pos=Vector3(0,14,0)
		yaw=-0.49
		pitch=0.11

func change_scene(idx: int) -> void:
	zone=idx
	if is_instance_valid(port):
		port.visible=false
		port.queue_free()
		port=null
		wash.visible=false
		wash.queue_free()
		wash=null
	var air:=zone==0
	ship.visible=zone!=2
	if zone!=2:
		port=Port.new()
		port.air=air
		add_child(port)
		wash=Wash.new()
		wash.air=air
		add_child(wash)
	light.visible=zone!=2
	light.light_color = Color("ffe1bc") if air else Color("f6f7ff")
	light.light_energy=2.15 if air else 2.32
	env.ambient_light_color=Color("acc8ee") if air else Color("9bb2da")
	env.ambient_light_energy=0.56 if air else 0.26
	env.fog_enabled=air
	env.tonemap_exposure=1.02 if air else 1.12
	mat.set_shader_parameter("density",1.0 if air else 0.0)
	mat.set_shader_parameter("lab",zone==2)
	mat.set_shader_parameter("target",Vector3.FORWARD if zone==2 else Vector3(0.23,0.175,-1.0))
	contrast=false
	kerr=false
	mat.set_shader_parameter("spin",0.0)
	mat.set_shader_parameter("false_color",false)
	mat.set_shader_parameter("sun",sun_dir)
	reset()
	open_menu(false)

func reset() -> void:
	var assist:=sim.assist
	var stable:=sim.stable
	sim=Body.new()
	sim.assist=assist
	sim.stable=stable
	sim.air=zone==0
	sim.gravity=9.81 if sim.air else 1.62
	lab_r=12.0
	inclination=0.16
	play_time=0
	warp=1
	vibration=0
	altitude=0
	area_alert=false
	distance_home=0.0
	message_time=0
	change_view(0)
	update_visual(0.0)

func store_settings() -> void:
	for action in bindings:
		configs.set_value("keys",action,bindings[action])
	configs.set_value("audio","music",rig.music)
	configs.set_value("audio","effects",rig.effects)
	configs.save("user://controls.cfg")

func toggle_music() -> void:
	if rig.music>0:
		sound_saved=rig.music
		rig.music=0
	else: rig.music=sound_saved
	store_settings()
	notify("Музыка выключена" if rig.music<=0 else "Музыка включена")

func change_view(idx:int) -> void:
	yaw=0
	pitch=0
	zoom=1
	view=idx
	thrust_mouse=Vector2.ZERO
	ship.set_view(view==1)
	if idx==2:
		camera.position=sim.pos+ship.basis*Vector3(12,5,14)
		camera.position.y=maxf(ground(camera.position.x,camera.position.z)+1.2,camera.position.y)
		camera.look_at(sim.pos,Vector3.UP)
		var e:=camera.rotation
		yaw=e.y
		pitch=e.x

func open_menu(state:bool) -> void:
	hold=state
	thrust_mouse=Vector2.ZERO
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if hold or not qa.is_empty() else Input.MOUSE_MODE_CAPTURED
	hud.menu_state(state)

func down(action:String) -> float:
	return 1.0 if Input.is_physical_key_pressed(bindings[action]) else 0.0

func notify(txt:String) -> void:
	message=txt
	message_time=2.5

func switch_palette() -> void:
	contrast=not contrast
	mat.set_shader_parameter("false_color",contrast)

func toggle_kerr() -> void:
	kerr=not kerr
	mat.set_shader_parameter("spin",0.90 if kerr else 0.0)

func _input(event:InputEvent) -> void:
	if not is_node_ready(): return
	if hold and hud.binding!="":
		if event is InputEventKey and event.pressed and not event.echo:
			hud.accept_binding(event.physical_keycode)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int=event.physical_keycode
		if key==KEY_ESCAPE:
			open_menu(not hold)
			return
		if key==KEY_F11:
			var full:=DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		if hold: return
		if key in [KEY_F1,KEY_F2,KEY_F3]:
			change_scene([KEY_F1,KEY_F2,KEY_F3].find(key))
			return
		if key==bindings["Приборы"]: instruments=not instruments
		if key==bindings["Музыка"]: toggle_music()
		if key==bindings["Возврат на старт"]:reset()
		if zone==2:
			if key==KEY_TAB:switch_palette()
			if key==KEY_K:toggle_kerr()
			return
		if key==bindings["Камера"]:
			change_view((view+1)%3)
			notify(VIEWS[view])
		if key==bindings["Режим"]:
			sim.assist=not sim.assist
			notify("Компенсация гравитации включена" if sim.assist else "Свободный полёт")
		if key==bindings["Стабилизация"]:
			sim.stable=not sim.stable
			notify("Стабилизация включена" if sim.stable else "Свободное вращение")
		if key==bindings["Время"]:
			warp=2 if warp==1 else (4 if warp==2 else 1)
			if not safe_for_warp():
				warp=1
				notify("Для ускорения наберите высоту")
			else: notify("Ход времени  ×%d"%warp)
	if hold:return
	if event is InputEventMouseMotion:
		var m:=event.relative as Vector2
		if view==2 or zone==2 or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			yaw-=m.x*0.003
			pitch=clampf(pitch-m.y*0.003,-1.42,1.42)
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			thrust_mouse+=Vector2(-m.y,-m.x)*0.073
			thrust_mouse=thrust_mouse.limit_length(1.0)
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT and not event.pressed and view!=2 and zone!=2:
			yaw=0
			pitch=0
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var factor:=0.90 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.11111
			if zone==2:lab_r=clampf(lab_r*factor,1.52,253.3)
			else: zoom=clampf(zoom*factor,0.7,3.8) if view==0 else clampf(zoom*factor,0.35,1.15)

func ground(x:float,z:float) -> float:
	return maxf(port.ground(x,z),port.obstacle_height(x,z,2.4))

# The native solver takes a scalar clearance field with a two-metre offset.
# Use the lowest support point of the rotated ship over the local surface.
const SUPPORTS := [
	Vector3(-2.15,-2.0,2.85),Vector3(2.15,-2.0,2.85),Vector3(0,-2.0,-3.55),
	Vector3(-6.07,-0.27,3.8),Vector3(6.07,-0.27,3.8),Vector3(0,-0.46,-6.8),
	Vector3(-2.12,-1.05,6.6),Vector3(2.12,-1.05,6.6),Vector3(0,1.66,-2.0),
	Vector3(-3.7,2.33,4.7),Vector3(3.7,2.33,4.7)]

func contact_floor(x:float,z:float) -> float:
	var center:=ground(x,z)
	if sim.pos.y>maxf(88.0,center+64.0):return center
	var floor_y:=center-0.8
	var rotation_body:=Basis(sim.attitude)
	for support in SUPPORTS:
		var offset:Vector3=rotation_body*support
		var px:=x+offset.x
		var pz:=z+offset.z
		var surface:=maxf(port.ground(px,pz),port.obstacle_height(px,pz,0.2))
		floor_y=maxf(floor_y,surface-offset.y-2.0)
	return floor_y

func safe_for_warp() -> bool:
	if altitude < 85.0 or sim.landed or distance_home>6400: return false
	var p:=sim.pos
	var v:=sim.vel
	var stop_time:=maxf(2.0,v.length()/19.62+1.5)
	if p.y<110 and distance_home<330: return false
	for i in range(1,11):
		var t:=stop_time*float(i)*0.10
		var f:=p+v*t
		if not sim.assist:f.y-=0.5*sim.gravity*t*t
		if f.y<ground(f.x,f.z)+40.0 or maxf(absf(f.x),absf(f.z))>7700:return false
	return true

func _physics_process(dt:float) -> void:
	if hold:return
	if zone==2:
		var travel:=down("Назад")-down("Вперёд")
		lab_r=clampf(lab_r*exp(travel*dt*0.65),1.52,253.3)
		inclination=clampf(inclination+(down("Вправо")-down("Влево"))*dt*0.55,-1.53,1.53)
		return
	var tr:=Vector3(down("Вправо")-down("Влево"),down("Подъём")-down("Снижение"),down("Назад")-down("Вперёд"))
	var turn:=Vector3(down("Нос вверх")-down("Нос вниз")+thrust_mouse.x,down("Рыскание влево")-down("Рыскание вправо")+thrust_mouse.y,down("Крен влево")-down("Крен вправо"))
	thrust_mouse*=exp(-dt*12.0)
	precise=down("Точная тяга")>0.0
	if view==2:
		camera.position+=camera.basis*tr*dt*(120.0 if precise else 14.0)
		camera.position.y=maxf(ground(camera.position.x,camera.position.z)+0.4,camera.position.y)
		tr=Vector3.ZERO
		turn=Vector3.ZERO
	elif precise:
		tr*=0.18
		turn*=0.32
	var braking:=down("Торможение")>0.0
	if qa=="flight":
		tr=Vector3.UP if play_time<2.0 else (Vector3.FORWARD if play_time<4.0 else Vector3.ZERO)
		braking=play_time>4.0
	elif qa=="plume":
		tr=Vector3.FORWARD
	elif benchmark:
		tr=benchmark.command()
		braking=benchmark.brake()
	if warp>1 and not safe_for_warp():
		warp=1
		notify("Сближение  •  время ×1")
	for i in warp:
		play_time+=dt
		sim.step(dt,tr,turn,braking,contact_floor)
		if sim.impact>0.4:
			rig.impact(sim.impact)
			vibration=clampf(sim.impact*0.004,0.015,0.3)
		distance_home=Vector2(sim.pos.x,sim.pos.z).length()
		altitude=maxf(0,sim.pos.y-2.0-contact_floor(sim.pos.x,sim.pos.z))
		area_alert=distance_home>6500.0 or sim.pos.y>4150
		if distance_home>7900 or sim.pos.y>5000:
			reset()
			notify("Граница полигона  •  возврат на старт")
			break

func update_visual(dt:float) -> void:
	mat.set_shader_parameter("clock_sec",elapsed)
	mat.set_shader_parameter("distance_rs",lab_r if zone==2 else 253.3)
	mat.set_shader_parameter("tilt",inclination if zone==2 else 0.16)
	if zone==2:
		camera.position=Vector3.ZERO
		camera.rotation=Vector3(pitch,yaw,0)
		camera.fov=58
		return
	ship.transform=Transform3D(Basis(sim.attitude),sim.pos)
	ship.drive(sim.thrust,elapsed)
	ship.update_gear(dt,altitude)
	var point:=Vector3(sim.pos.x,ground(sim.pos.x,sim.pos.z),sim.pos.z)
	wash.update_wash(dt*warp,point,(ship.basis*sim.thrust).y,altitude,sim.vel)
	port.track(sim.pos)
	var aim:=Basis.from_euler(Vector3(pitch,yaw,0))
	var orient:=ship.basis
	heading=fposmod(rad_to_deg(atan2(-orient.z.x,orient.z.z)),360.0)
	var jolt:=Vector3(sin(elapsed*87.0),sin(elapsed*95.0),0)*vibration
	if view==0:
		var cam_axis:=orient*aim
		var d:=cam_axis*Vector3(0,5.25,17.5)*zoom
		var pos:=sim.pos+d
		pos.y=maxf(ground(pos.x,pos.z)+0.9,pos.y)
		var focus:=sim.pos-orient.z*4.5+orient.y*0.78
		if pos.distance_squared_to(focus)>0.1:
			camera.transform=Transform3D(Basis.looking_at(focus-pos,cam_axis.y),pos+jolt)
		camera.fov=55
	elif view==1:
		camera.transform=Transform3D(orient*aim,sim.pos+orient*(Vector3(0,1.05,-2)+jolt*0.2))
		camera.fov=74*zoom
	else:
		camera.basis=aim
		camera.fov=65*zoom
	vibration*=exp(-dt*8.0)
	var home:=Vector3(0,1.25,0)
	home_visible=not camera.is_position_behind(home)
	if home_visible:home_uv=camera.unproject_position(home)
	var local:=camera.basis.inverse()*(home-camera.position)
	home_direction=Vector2(local.x,-local.y).normalized()
	if not home_visible:home_direction=Vector2(signf(local.x) if absf(local.x)>0.1 else 1.0,0.4).normalized()

func _process(dt:float) -> void:
	if not hold:
		elapsed+=dt
		message_time=maxf(0,message_time-dt)
		update_visual(dt)
	rig.mix_frame(dt,sim,view,camera,zone==2,hold)
	hud.queue_redraw()
	frames+=1
	if not qa.is_empty() and not benchmark:
		if frames==35 or (qa=="flight" and frames==560):
			capture.call_deferred()

func capture() -> void:
	await RenderingServer.frame_post_draw
	var img:=get_viewport().get_texture().get_image()
	var loc:=ProjectSettings.globalize_path("res://build/") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()+"/"
	img.save_png(loc+qa+".png")
	if qa.contains("_mask"):
		var row:=img.get_height()/2
		var center:=img.get_width()/2
		var left:=center
		var right:=center
		while left>0 and img.get_pixel(left-1,row).r<0.44:left-=1
		while right<img.get_width() and img.get_pixel(right,row).r<0.44:right+=1
		var k:=tan(deg_to_rad(camera.fov*0.5))/row
		print("GPU_EDGE ",qa," ",rad_to_deg(atan((left-center)*k))," ",rad_to_deg(atan((right-center)*k)))
	print("CAPTURE ",qa," ",sim.pos," ",sim.vel," FPS ",Engine.get_frames_per_second())
	if qa!="flight" or frames>=550:
		finish()

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST:
		finish()
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and qa.is_empty():
		open_menu(true)

func finish() -> void:
	if not is_inside_tree() or not is_processing():return
	set_process(false)
	set_physics_process(false)
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	for track in rig.tracks.values():
		track.stop()
		track.stream=null
	await get_tree().create_timer(0.16).timeout
	get_tree().quit()
