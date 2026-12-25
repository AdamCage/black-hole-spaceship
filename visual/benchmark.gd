extends Node

# Run the same short scene sequence on a release build with -- --qa=benchmark.
# The first second of every scene (loading / pipeline warmup) is excluded.
var sim_game
var scene := 0
var frame_ms := PackedFloat64Array()
var start := 0
var previous := 0
var warmup := true
const LABELS := ["EOS","NOX","SCHWARZSCHILD","KERR"]

func _ready() -> void:
	sim_game=get_parent()
	# Keep the measured render target at exactly QHD even when the OS reserves
	# screen space for window borders or a taskbar.
	var root:=get_window()
	root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	root.content_scale_size=Vector2i(2560,1440)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	print("BENCH device=", RenderingServer.get_video_adapter_name())
	previous=Time.get_ticks_usec()
	start=previous

func command() -> Vector3:
	var t:float=sim_game.play_time
	if t<1.6:return Vector3.UP
	if t<3.6:return Vector3.FORWARD
	return Vector3.ZERO

func brake() -> bool:
	return sim_game.play_time>3.6

func _process(_dt:float) -> void:
	var stamp:=Time.get_ticks_usec()
	var t:float=(stamp-start)*0.000001
	if t>0.70 and warmup:
		warmup=false
		var check:=get_viewport().get_texture().get_image()
		print("FRAME ",LABELS[scene]," ",check.get_size(), " center=",check.get_pixel(check.get_width()/2,check.get_height()/2))
	if t>1.0:frame_ms.append((stamp-previous)*0.001)
	previous=stamp
	if scene>1:
		sim_game.inclination=0.12+0.12*sin(1.7*t)
		sim_game.lab_r=10.0+2.0*cos(t)
	if t<5.0 or frame_ms.size()<5: return
	frame_ms.sort()
	var count:=frame_ms.size()
	var ms:=0.0
	var slow:=0
	for delta in frame_ms:
		ms+=delta
		if delta>33.333:slow+=1
	print("BENCH %s | n %d | %.1f FPS | mean %.2f ms | p99 %.2f ms | >33ms %d | max %.2f ms"%[LABELS[scene],count,1000.0*count/ms,ms/count,frame_ms[floori(count*0.99)],slow,frame_ms[-1]])
	frame_ms.clear()
	warmup=true
	scene+=1
	if scene>=LABELS.size():
		set_process(false)
		sim_game.finish()
		return
	if scene<3:sim_game.change_scene(scene)
	else:sim_game.toggle_kerr()
	previous=Time.get_ticks_usec()
	start=previous
