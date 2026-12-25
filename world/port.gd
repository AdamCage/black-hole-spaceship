extends Node3D
# All dimensions in metres. Major solids expose footprints for the flight solver.
const Terrain = preload("res://world/terrain.gd")
const FINISH = preload("res://world/industry.gdshader")
const DARK := Color("242e37")
const STEEL := Color("53616a")
const WHITE := Color("d3d4ca")
const GLASS := Color("184059")
const GOLD := Color("ef9a34")
const ICE := Color("b0fbff")
const RED := Color("ff3010")
const LIGHT := Color("ffce7b")
const BASE := -.65
const PADS := [Vector2(0,0),Vector2(-67,-62),Vector2(72,-82),Vector2(96,53),Vector2(-96,85)]
var air: bool = true
var _terrain = Terrain.new()
var _rng := RandomNumberGenerator.new()
var _obstacles: Array[Vector4] = []
var _tops: Array[float] = []
var _pieces := {}
var _material := ShaderMaterial.new()
var _accent := Color("b74821")
var _facade := Color("a6a6a0")
var _rock_cells := {}
var _rock_mesh := PackedVector3Array()

func _ready() -> void:
	_rng.seed = 63470 if air else 98529
	if not air:
		_accent = Color("327cb0")
		_facade = Color("bdc4cd")
	_terrain.build(self,air)
	_material.shader = FINISH
	_material.set_shader_parameter("grain", _terrain.grain)
	_box(Vector3(0,BASE-.11,0),Vector3(386,.22,334),Color("746f67") if air else Color("626970"),2,1.)
	for i in PADS.size():
		var p: Vector2 = PADS[i]
		_pad(Vector3(p.x,0,p.y),i+1)
	_roads()
	_tower(Vector3(-38,0,-41),17. if air else 15.,true)
	_tower(Vector3(81,0,-135),36.,true)
	_tower(Vector3(121,0,79),41.,false)
	_tower(Vector3(-135,0,36),39.,true)
	_mast(Vector3(36,0,-36),18. if air else 21.)
	_mast(Vector3(-44,0,-128),39.)
	_mast(Vector3(51,0,-117),29.)
	_mast(Vector3(39,0,46),21.)
	_mast(Vector3(-34,0,54),27.)
	_mast(Vector3(123,0,-27),50.)
	for p in [Vector3(-91,0,-135),Vector3(33,0,-143),Vector3(143,0,-108),Vector3(-142,0,-74),Vector3(146,0,17),Vector3(40,0,118),Vector3(-41,0,126),Vector3(-120,0,134)]:
		_hangar(p,_rng.randf_range(11.,18.))
	for p in [Vector3(42,0,-56),Vector3(-44,0,7),Vector3(-131,0,-121),Vector3(101,0,-13),Vector3(43,0,89)]:
		_depot(p)
	for p in [Vector3(28,0,-7),Vector3(-35,0,-11),Vector3(-48,0,-108),Vector3(90,0,-42),Vector3(51,0,26),Vector3(-79,0,51),Vector3(-143,0,87),Vector3(78,0,131)]:
		_freight(p)
	_service_lines()
	_rocks()
	_commit()

func ground(x: float,z: float) -> float:
	if absf(x)<=193. and absf(z)<=167.:
		var pos := Vector2(x,z)
		for p in PADS:
			var d2 := pos.distance_squared_to(p)
			if d2 > 23.*23.: continue
			# Match the 128-sided deck even at its circumference.
			var triangle_half := PI/128.
			var phi := fposmod((pos-p).angle(),triangle_half*2.)-triangle_half
			var radius := sqrt(d2)*cos(phi)/cos(triangle_half)
			if radius <= 22.: return 0.
			if radius <= 23.: return -.26
		return BASE
	var surface: float = _terrain.height(x,z)
	var key := Vector2i(floori(x/24.),floori(z/24.))
	if _rock_cells.has(key):
		for transform_rock: Transform3D in _rock_cells[key]:
			var ray := transform_rock * Vector3(x,surface,z)
			if absf(ray.x)>.7 or absf(ray.z)>.7: continue
			for j in range(0,_rock_mesh.size(),3):
				var hit = Geometry3D.ray_intersects_triangle(Vector3(ray.x,1.,ray.z),Vector3.DOWN,_rock_mesh[j],_rock_mesh[j+1],_rock_mesh[j+2])
				if hit != null:
					surface = maxf(surface,(transform_rock.affine_inverse() * hit).y)
	return surface

func track(_pos: Vector3) -> void:
	# Geometry is resident over this entire local flight zone.
	pass

func obstacle_height(x: float,z: float,clearance: float = 0.) -> float:
	var top := -INF
	if absf(x)>205.+clearance or absf(z)>185.+clearance: return top
	for i in _obstacles.size():
		var r := _obstacles[i]
		if absf(x-r.x)<=r.z+clearance and absf(z-r.y)<=r.w+clearance:
			top = maxf(top,_tops[i])
	return top

func _solid(p: Vector3,w: float,d: float,h: float) -> void:
	_obstacles.append(Vector4(p.x,p.z,w*.5,d*.5))
	_tops.append(h)

func _piece(key: String,t: Transform3D,c: Color,k: int,q: float) -> void:
	if not _pieces.has(key): _pieces[key]=[]
	_pieces[key].append([t,c.srgb_to_linear(),Color(float(k),q,0.,0.)])

func _box(p: Vector3,s: Vector3,c: Color,k: int=0,q: float=0.,rot: float=0.) -> void:
	_piece("Frames",Transform3D(Basis(Vector3.UP,rot).scaled_local(s),p),c,k,q)

func _cyl(p: Vector3,r: float,h: float,c: Color,k: int=0,q: float=0.) -> void:
	_piece("Decks" if r>=10. else ("Pylons" if r>.55 else "Tubes"),Transform3D(Basis.from_scale(Vector3(r,h,r)),p),c,k,q)

func _beam(a: Vector3,b: Vector3,d: float,c: Color,k: int=0) -> void:
	var basis := Basis(Quaternion(Vector3.UP,(b-a).normalized())).scaled_local(Vector3(d,a.distance_to(b),d))
	_piece("Frames",Transform3D(basis,(a+b)*.5),c,k,0.)

func _commit() -> void:
	for key in _pieces:
		var model: Mesh
		match key:
			"Frames":
				model = BoxMesh.new()
			"Rock":
				var rock := SphereMesh.new()
				rock.radius = .5
				rock.height = 1.
				rock.radial_segments = 8
				rock.rings = 4
				var source := rock.get_mesh_arrays()
				var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
				for i in points.size():
					var pt := points[i]
					var t := 1.+.22*sin(14.*pt.x+8.*pt.z)*cos(8.*pt.y+pt.x*4.)
					points[i] = pt*t
				source[Mesh.ARRAY_VERTEX] = points
				model=ArrayMesh.new()
				model.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,source)
				_rock_mesh = model.get_faces()
			_:
				var cyl := CylinderMesh.new()
				cyl.radial_segments = 128 if key=="Decks" else (24 if key=="Pylons" else 8)
				cyl.top_radius = 1.
				cyl.bottom_radius = 1.
				cyl.height = 1.
				cyl.rings = 0
				model = cyl
		var m := MultiMesh.new()
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.use_colors=true
		m.use_custom_data=true
		m.mesh=model
		m.instance_count=_pieces[key].size()
		for i in m.instance_count:
			var item: Array = _pieces[key][i]
			m.set_instance_transform(i,item[0])
			m.set_instance_color(i,item[1])
			m.set_instance_custom_data(i,item[2])
		var node := MultiMeshInstance3D.new()
		node.name = key
		node.multimesh=m
		node.material_override=_material
		add_child(node)
	_pieces.clear()

func _pad(p: Vector3,id: int) -> void:
	_cyl(p+Vector3.DOWN*.49,23.,.46,DARK)
	_cyl(p+Vector3.DOWN*.16,22.,.32,Color("5c6366") if air else Color("777b7e"),1)
	for i in 64:
		var angle := TAU*float(i)/64.
		var radial := Vector3(sin(angle),0,cos(angle))
		_box(p+radial*22.48+Vector3.DOWN*.169,Vector3(2.07,.17,.68),STEEL if i%4!=0 else _accent,0,0.,angle)
		_box(p+radial*22.48+Vector3.DOWN*.063,Vector3(.89,.053,.18),ICE if i%4 else LIGHT,3,6.,angle)
		if i%2==0:
			_box(p+radial*19.22+Vector3.UP*.011,Vector3(.88,.02,.10),ICE if i%8 else LIGHT,3,3.,angle)
		if i%8==4:
			var tp := p+radial*23.65
			_cyl(tp+Vector3.DOWN*.12,.16,1.05,DARK)
			_cyl(tp+Vector3.UP*.32,.121,.28,LIGHT,3,4.)
			_cyl(tp+Vector3.UP*.51,.17,.11,STEEL)
	_number(p+Vector3(0,.01,13.2),id,.72)

func _number(p: Vector3,id: int,u: float) -> void:
	var pattern: String = ["1110111","0010010","1011101","1011011","0111010","1101011"][id]
	var locs := [Vector2(0,-1),Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(0,0),Vector2(-.5,.5),Vector2(.5,.5),Vector2(0,1)]
	for i in 7:
		if pattern[i]=="1":
			var pt: Vector2=locs[i]*u
			_box(p+Vector3(pt.x,0,pt.y),Vector3((1.14 if i%3==0 else .19)*u,.014,(.19 if i%3==0 else .84)*u),WHITE,5)

func _roads() -> void:
	for side in [-1,1]:
		for i in 23:
			var mount := Vector3((i-11)*16.,BASE+.09,side*164.)
			_box(mount,Vector3(1.61,.18,.79),DARK)
			_box(mount+Vector3.UP*.15,Vector3(.92,.17,.4),LIGHT,3,3.)
		for i in 20:
			var mount := Vector3(side*190.,BASE+.09,(i-9.5)*16.)
			_box(mount,Vector3(.79,.18,1.61),DARK)
			_box(mount+Vector3.UP*.15,Vector3(.4,.17,.92),ICE,3,3.)
	for x in [-18.0,18.0,-102.0,106.0]:
		_box(Vector3(x,BASE+.012,-69),Vector3(.24,.02,157.),GOLD,5)
		for j in 17:
			var p := Vector3(x,BASE+.025,-19.-j*8.)
			_box(p+Vector3(signf(x)*.68,0,0),Vector3(.19,.012,4.4),WHITE,5)
			_box(p+Vector3(-signf(x)*.66,.018,0),Vector3(.45,.065,.46),DARK)
			_box(p+Vector3(-signf(x)*.66,.08,0),Vector3(.28,.11,.29),ICE,3,4.)
	for z in [-22.,29.,68.,-111.]:
		for i in 55:
			var x := i*6.-162.
			if ground(x,z)<-.6:
				_box(Vector3(x,BASE+.02,z),Vector3(3.2,.018,.11),WHITE,5)
	for j in 31:
		var z := -27.-j*4.
		_box(Vector3(0,BASE+.018,z),Vector3(.16,.02,2.),GOLD,5)
		for s in [-1,1]:
			_box(Vector3(s*7,BASE+.019,z),Vector3(.15,.021,3.8),Color("313b41"),5)
			if j%2==0: _box(Vector3(s*7,BASE+.048,z),Vector3(.16,.066,.93),LIGHT,3,2.)

func _tower(p: Vector3,h: float,wide: bool) -> void:
	var r := 4.2 if wide else 3.2
	var u := Vector3.UP
	var head := p+u*h
	_solid(p,2.*r+2.,2.*r+2.,h+4.)
	_solid(p,1.3,1.3,h+12.)
	_cyl(p+u*1.15,r*1.1,3.55,DARK)
	_cyl(p+u*3.,r*1.12,.35,_accent)
	_cyl(p+u*h*.50,r*.68,h,_facade)
	for i in 12:
		var a := TAU*float(i)/12.
		var v := Vector3(sin(a),0,cos(a))
		_box(p+v*r*.655+u*h*.49,Vector3(.68,h*.94,.47),STEEL if i%3 else _accent,0,0.,a)
		if i%2==0:
			_beam(p+v*r*1.37+u*BASE,p+v*r*.68+u*8.,.65,STEEL)
			_beam(head+v*r*.66-u*7.,head+v*r*1.61-u*1.9,.45,STEEL)
		else:
			_box(p+v*r*.72+u*h*.56,Vector3(.17,h*.21,.19),ICE,3,1.8,a)
	for i in 6:
		_cyl(p+u*(h*(.2+.102*i)),r*.75,.25,DARK)
	_cyl(head-u*1.9,r*1.68,.7,DARK)
	_cyl(head-u*1.39,r*1.47,.36,_facade)
	_cyl(head-u*.96,r*1.5,.4,_accent)
	_cyl(head+u*.36,r*1.4,2.52,GLASS,4,.65)
	_cyl(head+u*1.76,r*1.54,.36,DARK)
	_cyl(head+u*2.17,r*1.62,.49,_facade)
	_cyl(head+u*2.52,r*1.47,.28,STEEL)
	_cyl(head+u*3.1,r*.76,1.,DARK)
	for i in 24:
		var a := TAU*float(i)/24.
		var v := Vector3(sin(a),0,cos(a))
		_box(head+v*r*1.4+u*.37,Vector3(.14,2.5,.18),STEEL,0,0.,a)
		if i%3==0:
			_box(head+v*r*1.53+u*1.72,Vector3(1.1,.12,.19),LIGHT,3,3.,a)
			_cyl(head+v*r*1.32+u*2.92,.109,.56,RED,6,i)
		if i%4==0:
			_cyl(head+v*r+u*3.3,.085,1.54,STEEL)
	_cyl(head+u*7.7,.175,8.5,STEEL)
	_cyl(head+u*11.94,.18,.4,RED,6,h)
	_box(head+u*6.4,Vector3(6.,1.4,.62),WHITE,0,0.,-.4)
	_box(head+u*6.4+Vector3(-.14,0,.33),Vector3(5.55,1.09,.12),DARK,0,0.,-.4)
	for s in [-1,1]:
		_cyl(head+Vector3(s*2.55,5.25,.1),.124,5.,_facade)
		_cyl(head+Vector3(s*2.55,7.88,.1),.13,.3,ICE,3,3.)

func _mast(p: Vector3,h: float) -> void:
	var up := Vector3.UP
	var r := 1.53
	_solid(p,3.7,3.7,h+5.)
	_box(p+up*.7,Vector3(5.3,2.7,5.3),DARK)
	_box(p+up*h*.43,Vector3(1.4,h*.85,1.6),_facade)
	for s in [-1.,1.]:
		for t in [-1.,1.]:
			_box(p+Vector3(s*r,h*.49,t*r),Vector3(.39,h,.39),STEEL)
	var step := h/7.
	for i in 7:
		var bottom := p+up*i*step
		_box(bottom,Vector3(3.85,.3,3.85),_accent if i%3==0 else STEEL)
		for s in [-1.,1.]:
			var sign_a := (1. if i%2 else -1.)*r
			_beam(bottom+Vector3(s*r,0,sign_a),bottom+Vector3(s*r,step,-sign_a),.22,WHITE)
			_beam(bottom+Vector3(sign_a,0,s*r),bottom+Vector3(-sign_a,step,s*r),.22,WHITE)
		if i%2:
			_box(bottom+Vector3(0,.35,r+.2),Vector3(2.4,.18,.13),LIGHT,3,3.)
	var top := p+up*h
	_box(top,Vector3(5.3,.95,5.3),DARK)
	_box(top+up*.63,Vector3(4.5,.4,4.2),_accent)
	_cyl(top+up*2.95,.16,4.35,STEEL)
	_cyl(top+up*5.31,.2,.39,RED,6,h)
	for s in [-1.,1.]:
		_box(top+Vector3(s*1.3,1.4,0),Vector3(1.94,1.23,.93),DARK)
		for j in 3:
			_box(top+Vector3(s*1.3,1.+.4*j,.49),Vector3(1.72,.23,.115),ICE,3,5.)
		_box(top+Vector3(s*2.25,1.12,-1.7),Vector3(.15,2.1,.15),WHITE)
		_box(top+Vector3(s*2.25,2.12,-1.7),Vector3(.2,.37,.22),RED,6,h)

func _hangar(p: Vector3,h: float) -> void:
	var up := Vector3.UP
	_solid(p,44.,31.,h+1.)
	_box(p+up*(h*.5-.4),Vector3(42.,h+.8,28.),_facade)
	_box(p+up*(h-.66),Vector3(44.,1.45,30.),STEEL)
	_box(p+up*(h-.24),Vector3(44.6,.47,30.5),_accent)
	_box(p+up*1.05,Vector3(42.6,3.4,28.6),STEEL)
	_box(p+Vector3(0,h*.36,14.4),Vector3(30.,h*.75,1.),DARK)
	for j in 11:
		_box(p+Vector3(0,h*.062*j+.35,14.94),Vector3(27.5,h*.055,.08),Color("424950"))
	for i in 8:
		_box(p+Vector3(-12.15+i*3.47,h*.72,15.),Vector3(3.17,.77,.24),GLASS,4,.6)
		_box(p+Vector3(-12.15+i*3.47,h*.79,15.16),Vector3(2.4,.115,.22),LIGHT,3,3.)
	for s in [-1.,1.]:
		for j in 6:
			_box(p+Vector3(s*21.18,h*.5,j*5.-12.5),Vector3(.97,h,1.3),STEEL)
			_box(p+Vector3(s*21.75,h*.73,j*5.-12.5),Vector3(.36,h*.33,.79),_accent)
			_box(p+Vector3(s*21.15,h*.69,j*5.-10.1),Vector3(.25,h*.13,3.55),GLASS,4,.5)
		_box(p+Vector3(s*14.77,h*.42,15.03),Vector3(1.58,h*.9,1.27),_accent)
		_box(p+Vector3(s*14.72,h*.42,15.71),Vector3(.25,h*.71,.16),WHITE)
		_box(p+Vector3(s*19.,h*.48,14.2),Vector3(2.36,h,1.52),STEEL)
		_cyl(p+Vector3(s*18,h+.26,12.),.22,.85,RED,6,h)
		for j in 3:
			var vent := p+Vector3(s*12.,h+.75,6.*j-6.)
			_box(vent,Vector3(4.6,1.51,4.48),STEEL)
			_cyl(vent+up*.83,1.8,.22,DARK)
			for k in 6:
				_box(vent+up+Vector3(k*.52-1.3,0,0),Vector3(.07,.1,2.77),_facade)

func _depot(p: Vector3) -> void:
	for i in 3:
		var o := p+Vector3(i*5.,0,0)
		var h := _rng.randf_range(8.,13.)
		_solid(o,4.5,4.5,h+1.)
		_cyl(o+Vector3.UP*(h*.5-.3),2.1,h+.6,WHITE)
		for part in [.08,.32,.64,.93]:
			_cyl(o+Vector3.UP*h*part,2.16,.22,STEEL)
		_cyl(o+Vector3.UP*h*.82,2.12,.77,_accent)
		_cyl(o+Vector3.UP*(h+.2),1.85,.49,_facade)
		_cyl(o+Vector3.UP*(h+.68),.66,.53,DARK)
		_cyl(o+Vector3(0,h+1.,0),.15,.42,RED,6,h)
		for s in [-1.,1.]:
			_cyl(o+Vector3(s*1.95,h*.44,1.19),.14,h*.87,STEEL)
	for j in 3:
		_beam(p+Vector3(-2,.17,j*.49+2.7),p+Vector3(15.,.17,j*.49+2.7),.33,STEEL)
	_box(p+Vector3(15.,1.2,0),Vector3(4.22,3.62,8.),STEEL)
	_solid(p+Vector3(15.,0,0),4.3,8.,3.)

func _freight(p: Vector3) -> void:
	for i in 4:
		var base := p+Vector3((i%2)*6.52,BASE,floorf(i*.5)*3.3)
		var count := _rng.randi_range(1,2)
		_solid(base,6.1,2.5,count*2.52+BASE)
		for j in count:
			var ct := base+Vector3.UP*(1.26+j*2.52)
			var col: Color = [_accent,STEEL,_facade,DARK][(j+i)%4]
			_box(ct,Vector3(6.,2.46,2.46),col)
			for s in [-1.,1.]:
				_box(ct+Vector3(0,s*1.17,0),Vector3(6.08,.14,2.5),DARK)
				_box(ct+Vector3(s*2.97,0,0),Vector3(.13,2.51,2.52),DARK)
				for k in 15:
					_box(ct+Vector3(k*.37-2.59,0,s*1.23),Vector3(.13,2.19,.084),col)
				_box(ct+Vector3(s*3.05,.05,-.38),Vector3(.09,2.16,.061),WHITE)
				_box(ct+Vector3(s*3.05,.05,.38),Vector3(.09,2.16,.061),WHITE)
			_box(ct+Vector3(-1.88,.63,1.28),Vector3(.67,.46,.05),GOLD,5)

func _rocks() -> void:
	for i in 3800:
		var theta := _rng.randf_range(0.,TAU)
		var r := 182.+pow(_rng.randf(),1.72)*3200.
		var x := r*cos(theta)
		var z := r*sin(theta)
		if absf(x)<196. and absf(z)<170.: continue
		var sz := _rng.randf_range(.35,2.1)*(1.+r/460.)
		var dark := Color("755540") if air else Color("626167")
		var pos := Vector3(x,_terrain.height(x,z),z)
		var scale_xyz := Vector3(sz,sz*_rng.randf_range(.42,1.33),sz*1.38)
		var placed := Transform3D(Basis(Vector3.UP,theta).scaled_local(scale_xyz),pos)
		for xi in range(floori((x-sz)/24.),floori((x+sz)/24.)+1):
			for zi in range(floori((z-sz)/24.),floori((z+sz)/24.)+1):
				var key := Vector2i(xi,zi)
				if not _rock_cells.has(key): _rock_cells[key] = []
				_rock_cells[key].append(placed.affine_inverse())
		_piece("Rock",placed,dark.lightened(_rng.randf()*.18),2,0.)

func _service_lines() -> void:
	for s in [-1.,1.]:
		for i in 4:
			var start := Vector3(s*(23.+i*.65),BASE+.12,-45.)
			_box(start+Vector3(0,0,-55.),Vector3(.32,.23,110.),DARK)
			for j in 35:
				_box(start+Vector3(0,.14,-j*3.2),Vector3(.26,.061,2.95),STEEL)
		for j in 14:
			var z := -31.-j*9.
			var p := Vector3(14.5*s,BASE+.04,z)
			for step in 3:
				_box(p+Vector3(0.,0.,step*.64),Vector3(2.4,.025,.31),WHITE if j%3 else GOLD,5,0.,s*.54)
			if j%2==0:
				_box(p+Vector3(s*5.,.53,0),Vector3(.53,1.31,.53),DARK)
				_box(p+Vector3(s*5.,1.25,0),Vector3(.45,.22,.46),LIGHT,3,6.)
		for j in 4:
			var p := Vector3(s*(23.8+j*.96),0.,-27.)
			_box(p+Vector3(0,0,-7.),Vector3(.36,.8,14.),STEEL)
			_box(p+Vector3(0,.41,-7.),Vector3(.25,.06,14.),GOLD if j==2 else _facade)
			for k in 6:
				_box(p+Vector3(0,.02,-k*2.7),Vector3(.51,.91,.29),DARK)
		_solid(Vector3(25.24*s,0,-34.),3.8,14.4,.49)
		for j in 4:
			var p := Vector3(s*(24.85+j*.93),.8,-28.)
			_cyl(p,.26,2.93,STEEL)
			_cyl(p+Vector3.UP*.85,.275,.47,_accent)
			_cyl(p+Vector3.UP*1.52,.194,.22,LIGHT,3,2.)
		_solid(Vector3(26.25*s,0,-28.),3.43,.57,2.47)
	for i in 3:
		var x := 31. if i==0 else (-33. if i==1 else 64.)
		var p := Vector3(x,0.,[-86.,-72.,-21.][i])
		_box(p+Vector3.UP*1.72,Vector3(15.,4.7,9.3),_facade)
		_box(p+Vector3.UP*3.08,Vector3(15.15,1.61,9.5),GLASS,4,.72)
		_box(p+Vector3.UP*4.3,Vector3(15.7,.76,9.9),STEEL)
		_box(p+Vector3.UP*4.7,Vector3(15.85,.29,10.05),_accent)
		for s in [-1,1]:
			for j in 7:
				_box(p+Vector3(2.24*j-6.72,1.83,s*4.77),Vector3(.23,4.91,.37),DARK)
			_cyl(p+Vector3(s*5.,5.2,-2.),1.65,.85,DARK)
			_cyl(p+Vector3(s*5.,5.87,-2.),1.73,.54,_facade)
		_solid(p,15.9,10.1,5.)
		var mast := p+Vector3(0,8.35,0)
		_cyl(mast,.33,7.,STEEL)
		_solid(p,.91,.91,12.)
		var dish := mast+Vector3.UP*3.75
		var b := Basis(Vector3.UP,float(i)*.78-.57)*Basis(Vector3.RIGHT,-.87)
		for j in 20:
			var phi := TAU*float(j)/20.
			var arc := b*Vector3(3.83*sin(phi),.97,3.83*cos(phi))
			var next := b*Vector3(3.83*sin(phi+TAU/20.),.97,3.83*cos(phi+TAU/20.))
			var arm := (arc+next)*.5
			_beam(dish+arc,dish+next,.13,WHITE)
			_beam(dish,dish+arc,.13,STEEL)
			var plate := Basis((next-arc).normalized(),arm.normalized(),(next-arc).normalized().cross(arm.normalized()))
			_piece("Frames",Transform3D(plate.scaled_local(Vector3(.99,2.44,.14)),dish+arm*.705),_facade,0,0.)
			if j%5==0:
				_beam(dish+arc,dish+b*Vector3.UP*3.12,.071,DARK)
		_cyl(dish,.89,1.12,WHITE)
		_box(dish+b*Vector3.UP*3.15,Vector3(.42,.52,.45),RED,6,i)
