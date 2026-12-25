extends Control

# Interface units follow the 1600 × 900 reference canvas, with expanded edges
# on different aspect ratios. No drawing or input callback changes the vehicle.
var game
var heading_font := SystemFont.new()
var body_font := SystemFont.new()
var digits := SystemFont.new()
const TXT := Color("edf6ff")
const DIM := Color("9ab1bd")
const MINT := Color("8bebdf")
const GOLD := Color("ffbc6e")
const LINE := Color(0.65,0.82,0.89,0.22)
const BASE := Color("0d1924")
const STRONG := Color(0.008,0.025,0.046,0.86)
const KEY_NAMES := {KEY_CTRL:"Ctrl",KEY_SPACE:"Пробел",KEY_SHIFT:"Shift",KEY_LEFT:"←",KEY_RIGHT:"→",KEY_DOWN:"↓",KEY_UP:"↑"}
var clicks:Dictionary={}
var binding:=""
var offset:=Vector2.ZERO
var fps:=0
var show_fps:=false
var shade:=GradientTexture2D.new()
var hint:=""
var session_time:=0.0

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	heading_font.font_names=PackedStringArray(["Bahnschrift","Segoe UI"])
	heading_font.font_weight=660
	body_font.font_names=PackedStringArray(["Segoe UI","Arial"])
	body_font.font_weight=540
	digits.font_names=PackedStringArray(["Cascadia Mono","Consolas"])
	digits.font_weight=520
	shade.gradient=Gradient.new()
	shade.gradient.offsets=PackedFloat32Array([0.0,0.18,0.67,1.0])
	shade.gradient.colors=PackedColorArray([Color(0,0.014,0.037,0.67),Color(0.01,0.016,0.022,0),Color(0,0.014,0.025,0),Color(0.002,0.014,0.029,0.84)])
	shade.fill_from=Vector2(0,0)
	shade.fill_to=Vector2(0,1)
	shade.width=8
	shade.height=256

func menu_state(_state:bool) -> void:
	binding=""
	hint=""
	clicks.clear()
	queue_redraw()

func accept_binding(code:int) -> void:
	if code==KEY_ESCAPE:
		binding=""
		hint=""
		return
	if code in [KEY_F1,KEY_F2,KEY_F3,KEY_F11,KEY_TAB,KEY_K,0]:
		hint="Эта клавиша зарезервирована"
		return
	var current:int=game.bindings[binding]
	for k in game.bindings:
		if game.bindings[k]==code:
			game.bindings[k]=current
			break
	game.bindings[binding]=code
	game.store_settings()
	binding=""
	hint="Назначения сохранены"

func key_for(act:String) -> String:
	var key:int=game.bindings[act]
	return KEY_NAMES.get(key,OS.get_keycode_string(key))

func box(x:float,y:float,w:float,h:float,col:Color) -> void:
	draw_rect(Rect2(x,y,w,h),col)

func line(a:Vector2,b:Vector2,c:Color,width:=1.0) -> void:
	draw_line(a,b,c,width,true)

func label(x:float,y:float,s:String,pt:=16,col:=TXT,align:=0,font:Font=null,shadow:=true) -> void:
	if not font:font=body_font
	var px:=x
	if align!=0: px-=font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt).x*(0.5 if align==1 else 1.0)
	var pos:=Vector2(roundf(px),roundf(y))
	if shadow:draw_string(font,pos+Vector2(1,1),s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,Color(0.005,0.016,0.035,0.88))
	draw_string(font,pos,s,HORIZONTAL_ALIGNMENT_LEFT,-1,pt,col)

func logo(at:Vector2) -> void:
	draw_arc(at,18,-2.36,0.49,36,MINT,2.4,true)
	draw_arc(at,18,0.78,3.54,36,MINT,2.4,true)
	line(at+Vector2(-24,10),at+Vector2(24,-10),MINT,2)
	draw_circle(at,6.0,MINT,true,-1,true)

func _draw() -> void:
	if not game or not game.is_node_ready():return
	if game.hold:
		draw_menu()
		return
	if not game.instruments:return
	var w:=size.x
	var h:=size.y
	var center:=size*0.5
	var lens:bool=game.zone==2
	draw_texture_rect(shade,Rect2(Vector2.ZERO,size),false)
	logo(Vector2(62,55))
	label(103,51,"Г О Р И З О Н Т",21,TXT,0,heading_font)
	label(103,73,"ОПТИЧЕСКИЙ СТЕНД" if lens else ("ПОЛИГОН   /   "+game.STATIONS[game.zone]),13,MINT,0,heading_font)
	var model:String="КЕРР   /   a* 0.90" if game.kerr else "ШВАРЦШИЛЬД"
	label(w-40,49,(model if lens else game.VIEWS[game.view].to_upper()),17,TXT,2,heading_font)
	if lens:
		label(w-40,73,"100 МЛН  M☉",15,MINT,2,digits)
		label(42,h-148,"РАДИУС НАБЛЮДАТЕЛЯ",14,MINT,0,heading_font)
		label(40,h-104,"%.2f  Rs"%game.lab_r,37,TXT,0,digits)
		label(42,h-78,"%.2f а.е."%(game.lab_r*1.9741),17,TXT)
		label(w-42,h-148,"УГОЛ НАД ДИСКОМ",14,MINT,2,heading_font)
		label(w-40,h-104,"%+.1f°"%rad_to_deg(game.inclination),37,TXT,2,digits)
		label(w-42,h-78,"Условная палитра" if game.contrast else "Видимый свет  /  модель",17,TXT,2)
		draw_keys([[key_for("Вперёд")+" "+key_for("Назад"),"Радиус"],[key_for("Влево")+" "+key_for("Вправо"),"Наклон"],["Мышь","Взгляд"],["K","Модель"],["Tab","Палитра"],[key_for("Возврат на старт"),"Сброс"],["Esc","Меню"]])
	else:
		var s=game.sim
		var mode:String="КОМПЕНСАЦИЯ" if s.assist else "РУЧНОЙ"
		label(w-40,73,mode+("   /   СТАБ" if s.stable else "   /   БЕЗ СТАБ")+"   ×%d"%game.warp,14,MINT if s.stable else GOLD,2,heading_font)
		if game.view!=2:
			var deg:int=roundi(game.heading)
			for i in range(-10,11):
				var fx:float=center.x+(i+deg-game.heading)*15
				var mark:=posmod(i+deg,360)
				var long:bool=mark%5==0
				if absf(fx-center.x)>36:
					box(fx,51,1.0,11 if long else 5,Color(0.91,0.97,1.0,0.8 if long else 0.53))
					if long:label(fx,44,"%03d"%mark,13,TXT,1,digits)
			box(center.x-33,29,66,34,STRONG)
			label(center.x,53,"%03d°"%posmod(deg,360),20,MINT,1,digits)
			draw_colored_polygon(PackedVector2Array([Vector2(center.x-5,66),Vector2(center.x+5,66),Vector2(center.x,72)]),MINT)
			var r:Vector2=center if game.view==1 else game.camera.unproject_position(s.pos-game.ship.basis.z*800.0)
			if not s.landed or game.view==1:
				if absf(game.pitch)<0.6 and absf(game.yaw)<0.6:
					for side in [-1,1]:
						line(r+Vector2(side*10,0),r+Vector2(side*27,0),MINT,1.5)
						line(r+Vector2(side*10,0),r+Vector2(side*5,5),MINT,1.5)
					draw_circle(r,2,MINT)
			if s.vel.length()>3.5:
				var p:Vector3=game.camera.position+s.vel.normalized()*900
				if not game.camera.is_position_behind(p):
					var uv:Vector2=game.camera.unproject_position(p)
					draw_arc(uv,8,0,TAU,32,MINT,1.8,true)
					for side in [-1,1]:line(uv+Vector2(side*8,0),uv+Vector2(side*18,0),MINT,1.7)
					line(uv+Vector2(0,-8),uv+Vector2(0,-14),MINT,1.7)
			if game.distance_home>85:
				var pos:Vector2=game.home_uv
				if not game.home_visible or not Rect2(Vector2(95,150),size-Vector2(190,375)).has_point(pos):
					var dir:Vector2=game.home_direction
					pos=center+dir*minf((center.x-115)/maxf(0.001,absf(dir.x)),(center.y-217)/maxf(0.001,absf(dir.y)))
				var points:=PackedVector2Array([pos+Vector2(-9,0),pos+Vector2(0,-9),pos+Vector2(9,0),pos+Vector2(0,9),pos+Vector2(-9,0)])
				draw_polyline(points,GOLD,2,true)
				label(pos.x,pos.y+30,"01  /  %d м"%game.distance_home,15,GOLD,1,digits)
		var bar:=h-94
		var xx:=42.0
		label(xx,bar-65,"СКОРОСТЬ",14,MINT,0,heading_font)
		metric(xx,bar-23,s.vel.length(),"м/с")
		var lift:float=s.vel.y
		label(xx,bar+9,"Вертикальная    %+.1f м/с"%lift,16,TXT if lift>=-8.0 else GOLD)
		label(w-42,bar-65,"ВЫСОТА НАД ПОВЕРХНОСТЬЮ",14,MINT,2,heading_font)
		metric(w-42,bar-23,game.altitude,"м",true)
		var throttle:float=s.thrust.length()
		label(w-42,bar+9,"Тяга  %3d%%"%roundi(throttle*100),16,TXT,2)
		for i in 20:
			box(w-301+i*9,bar,6,9,MINT if float(i)<throttle*20.0 else LINE)
		var state:="НА ПЛОЩАДКЕ" if s.landed and game.distance_home<22 else ("ПОСАДКА" if s.landed else "В ПОЛЁТЕ")
		if game.view==2:state="СВОБОДНАЯ КАМЕРА"
		elif game.precise:state="ТОЧНАЯ ТЯГА"
		var danger:bool=not s.landed and lift < -4 and game.altitude < lift*lift/(2.0*(29.43-s.gravity))+absf(lift)*1.25
		if danger:state="ГАСИТЕ СНИЖЕНИЕ"
		if game.area_alert:state="ГРАНИЦА ПОЛИГОНА"
		if game.message_time>0 and not danger:state=game.message.to_upper()
		var status_col:=GOLD if danger or game.area_alert else MINT
		var width:=maxf(178.0,heading_font.get_string_size(state,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+48)
		box(center.x-width*0.5,bar-32,width,39,STRONG)
		box(center.x-width*0.5,bar-32,3,39,status_col)
		label(center.x,bar-6,state,16,status_col,1,heading_font)
		if game.view==2:
			draw_keys([["WASD","Движение"],["Мышь","Взгляд"],[key_for("Точная тяга"),"Быстрее"],[key_for("Камера"),"К кораблю"],["Esc","Меню"]])
		else:
			draw_keys([[key_for("Подъём"),"Взлёт" if s.landed else "Подъём"],[key_for("Снижение"),"Снижение"],[key_for("Торможение"),"Торможение"],[key_for("Камера"),"Камера"],["F3","Чёрная дыра"],["Esc","Меню"]])
	if show_fps:label(w-42,104,"%d FPS"%Engine.get_frames_per_second(),15,TXT,2,digits)
	if lens and game.message_time>0:label(center.x,h-100,game.message,19,MINT,1,heading_font)

func metric(x:float,y:float,value:float,unit:String,right:=false) -> void:
	var number:="%.1f"%value if value<1000.0 else "%d"%roundi(value)
	var tw:=digits.get_string_size(number,HORIZONTAL_ALIGNMENT_LEFT,-1,40).x
	var left:=x-tw-25 if right else x
	label(left,y,number,40,TXT,0,digits)
	label(left+tw+9,y,unit,18,TXT)

func draw_keys(pairs:Array) -> void:
	var widths:=[]
	var total:=0.0
	for pair in pairs:
		var tw:=body_font.get_string_size(pair[1],HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		var kw:=maxf(27.0,body_font.get_string_size(pair[0],HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+18.0)
		widths.append(kw)
		total+=kw+tw+36
	var left:=(size.x-total+26)*0.5
	var y:=size.y-34
	for i in pairs.size():
		var pair:Array=pairs[i]
		var tw:=body_font.get_string_size(pair[1],HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
		var kw:float=widths[i]
		box(left,y-15,kw,26,Color(0.035,0.075,0.10,0.89))
		draw_rect(Rect2(left,y-15,kw,26),Color(0.8,0.92,1.0,0.55),false,1)
		label(left+kw/2,y+3,pair[0],14,TXT,1,body_font)
		label(left+kw+10,y+4,pair[1],15,TXT)
		left+=kw+tw+36

func button(rect:Rect2,title:String,action:String,active:=false) -> void:
	var lit:=rect.has_point(get_local_mouse_position())
	clicks[action]=rect
	draw_rect(rect,MINT if lit else (Color("174648") if active else Color("1b2c38")))
	if active:box(rect.position.x,rect.position.y,3,rect.size.y,MINT)
	label(rect.get_center().x,rect.get_center().y+6,title,16,BASE if lit else TXT,1,body_font,false)

func draw_menu() -> void:
	clicks.clear()
	offset=(size-Vector2(1140,768))*0.5
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.002,0.008,0.014,0.76))
	var x:=offset.x
	var y:=offset.y
	box(x,y,1140,768,Color(0.025,0.054,0.083,0.973))
	box(x,y,1140,3,MINT)
	logo(Vector2(x+56,y+57))
	label(x+94,y+66,"ГОРИЗОНТ    /    ПАУЗА",26,TXT,0,heading_font,false)
	label(x+1104,y+62,"ПОЛЁТНЫЙ СТЕНД     0.1",15,DIM,2,digits,false)
	box(x+35,y+100,1070,1,LINE)
	label(x+36,y+144,"Место старта",21,TXT,0,heading_font,false)
	for i in 3:
		button(Rect2(x+36,y+163+i*53,342,44),["F1     Эос  ·  атмосфера","F2     Нокс  ·  вакуум","F3     Чёрная дыра  ·  оптика"][i],"station"+str(i),game.zone==i)
	label(x+36,y+349,"Звук",21,TXT,0,heading_font,false)
	for i in 2:
		var level:float=game.rig.music if i==0 else game.rig.effects
		var yy:=y+367+i*46
		label(x+36,yy+24,"Музыка" if i==0 else "Эффекты",17,DIM,0,body_font,false)
		button(Rect2(x+185,yy,40,36),"−","dec"+str(i))
		label(x+280,yy+24,"%d%%"%roundi(level*100),17,TXT,1,digits,false)
		button(Rect2(x+338,yy,40,36),"+","inc"+str(i))
	button(Rect2(x+36,y+476,342,40),"Счётчик FPS    "+("ВКЛ" if show_fps else "ВЫКЛ"),"fps",show_fps)
	label(x+36,y+553,"F11     Полный экран",16,DIM)
	label(x+36,y+585,"ЛКМ    Поворот корабля мышью",16,DIM)
	label(x+36,y+617,"ПКМ    Осмотр   ·   Колесо    Масштаб",16,DIM)
	box(x+414,y+126,1,514,LINE)
	label(x+450,y+144,"Назначение клавиш",21,TXT,0,heading_font,false)
	label(x+1104,y+144,"Выберите клавишу для замены",15,DIM,2,body_font,false)
	var i:=0
	for act in game.bindings:
		var xx:=x+450+(i/11)*342
		var yy:=y+163+(i%11)*40
		var area:=Rect2(xx+198,yy,110,33)
		label(xx,yy+22,act,16,TXT if act==binding else DIM,0,body_font,false)
		button(area,"…" if binding==act else key_for(act),"key/"+act,binding==act)
		i+=1
	button(Rect2(x+792,y+563,308,33),"По умолчанию","defaults")
	label(x+450,y+632,hint if hint!="" else "F3     W / S  радиус     A / D  наклон     Tab  палитра",16,MINT if hint!="" else DIM)
	box(x+35,y+660,1070,1,LINE)
	button(Rect2(x+36,y+688,343,46),"Продолжить     Esc","resume",true)
	button(Rect2(x+450,y+688,308,46),"Вернуться на старт","reset")
	button(Rect2(x+792,y+688,308,46),"Выйти из игры","exit")

func _input(e:InputEvent) -> void:
	if not game or not game.hold:return
	if not (e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT):return
	var act:=""
	for id in clicks:
		if clicks[id].has_point(get_local_mouse_position()):
			act=id
			break
	binding=""
	hint=""
	if act.begins_with("key/"):
		binding=act.substr(4)
		hint="Нажмите новую клавишу   ·   Esc для отмены"
	elif act.begins_with("station"):
		game.change_scene(int(act.right(1)))
	elif act.begins_with("inc") or act.begins_with("dec"):
		var step:=0.1 if act.begins_with("inc") else -0.1
		if act.ends_with("0"):game.rig.music=clampf(snappedf(game.rig.music+step,0.1),0,1)
		else:game.rig.effects=clampf(snappedf(game.rig.effects+step,0.1),0,1)
		game.store_settings()
	elif act=="resume":game.open_menu(false)
	elif act=="fps":show_fps=not show_fps
	elif act=="exit":game.finish()
	elif act=="reset":
		game.reset()
		game.open_menu(false)
	elif act=="defaults":
		game.bindings=game.DEFAULTS.duplicate()
		game.store_settings()
		hint="Восстановлены исходные назначения"
