extends Node3D

## Rigid assemblies are built once and batched by finish. Geometry and
## texture coordinates stay in metres even on long trips.
const FINISH = preload("res://ship/panels.gdshader")
const PLUME = preload("res://ship/exhaust.gdshader")
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK
enum { IVORY, ASH, CARBON, STEEL, BLACK, AMBER, GLASS, BRASS, RUBBER,
	BLUE, CYAN, GOLD, HOT, RED, GREEN, CORE, DISPLAY, INK }

var _materials: Array[Material] = []
var _tools: Dictionary = {}
var _exterior: Node3D
var _cabin: Node3D
var _jets: Dictionary = {}
var _bars: Array[MeshInstance3D] = []
var _bar_centers: Array[Vector3] = []
var _plasma: Dictionary = {}
var _nozzle_lights: Array[OmniLight3D] = []
var _lift_lights: Array[OmniLight3D] = []
var _throat := StandardMaterial3D.new()
var _cockpit := false
var _gear_arms: Array[Node3D] = []
var _gear_feet: Array[Node3D] = []
var _gear_stowed := 0.0

func _ready() -> void:
	_finishes()
	_exterior = Node3D.new()
	_exterior.name = "Orbiter"
	add_child(_exterior)
	_hull()
	for side in [-1, 1]:
		_wing(side)
		_engine(side)
	_batch(_exterior)
	for side in [-1, 1]:
		_gear(Vector3(2.15 * side, -.74, 2.85), side)
	_gear(Vector3(0, -.62, -3.55), 0)
	_cabin = Node3D.new()
	_cabin.name = "FlightDeck"
	add_child(_cabin)
	_flight_deck()
	_batch(_cabin)
	set_view(_cockpit)
	drive(Vector3.ZERO, 0)

func set_view(cockpit: bool) -> void:
	_cockpit = cockpit
	if _exterior:
		_exterior.visible = not cockpit
		_cabin.visible = cockpit

## Cosmetic only. Keep the struts down at 18 m and locked inside by 35 m.
## The moving bounds absorb altitude jitter without delaying either endpoint.
func update_gear(dt: float, agl: float) -> void:
	var target := smoothstep(18.0,35.0,agl)
	var filtered := lerpf(_gear_stowed,target,1.0-exp(-12.0*maxf(0,dt)))
	var phase := clampf(filtered,smoothstep(21.0,35.0,agl),smoothstep(18.0,32.0,agl))
	if phase == _gear_stowed:
		return
	_gear_stowed = phase
	for i in _gear_arms.size():
		var arm := _gear_arms[i]
		# Skids counter-rotate at the ankle as the bogies swing aft.
		var yaw_in := -signf(arm.position.x)*.337*phase
		arm.basis = Basis(X,-1.62*phase)*Basis(Z,yaw_in)
		_gear_feet[i].basis = arm.basis.transposed()
		arm.visible = phase < 1.0

func drive(thrust: Vector3, time: float) -> void:
	var burn := clampf(-thrust.z, 0, 1)
	var pulse := 1.0 + .022 * sin(29.0 * time) + .015 * sin(57.0 * time)
	_throat.emission_energy_multiplier = (.82 + burn * 4.8) * pulse
	for axis in _plasma:
		var power := clampf(-thrust.dot(axis), 0, 1)
		_plasma[axis].set_shader_parameter("power", power)
		_plasma[axis].set_shader_parameter("clock", fmod(time, 512.0))
		for jet in _jets[axis]:
			jet.visible = power > .005
			if jet.visible:
				jet.scale.z = (.15 + power * 3.8) * pulse
	for lamp in _nozzle_lights:
		lamp.light_energy = (.084+burn*.49)*pulse
	var lift := clampf(thrust.y,0.0,1.0)
	for lamp in _lift_lights:
		lamp.visible = lift > .005
		lamp.light_energy = lift*1.38*pulse
	for i in _bars.size():
		var amount := clampf(thrust[i],-1,1)
		_bars[i].scale.x = .015 + .485 * absf(amount)
		_bars[i].position = _bar_centers[i]+_bars[i].basis.x.normalized()*(.075*amount)

func _finishes() -> void:
	for spec in [["d7d1c3", .16, .40], ["928e85", .44, .47],
			["373d42", .56, .42], ["989e9f", .84, .28],
			["12171c", .39, .46], ["fc851c", .24, .33],
			["213c4d", .53, .115], ["a26d42", .76, .27],
			["202429", .04, .72]]:
		var m := ShaderMaterial.new()
		m.shader = FINISH
		m.set_shader_parameter("paint", Color(spec[0]))
		m.set_shader_parameter("metal", spec[1])
		m.set_shader_parameter("gloss", spec[2])
		_materials.append(m)
	for spec in [["2288ff", 1.95], ["7beaff", 2.6], ["ffa331", 2.1],
			["e5fcff", 2.7], ["ff3529", 2.4], ["23ffc4", 2.35],
			["44bbff", 1.6], ["172f38", .84], ["7298a1", .78]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(spec[0])
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = spec[1]
		_materials.append(m)
	_throat = _materials[CORE] as StandardMaterial3D

func _batch(parent: Node3D) -> void:
	var mesh := ArrayMesh.new()
	for key in _tools:
		var tool: SurfaceTool = _tools[key]
		tool.set_material(_materials[key])
		tool.commit(mesh)
	_tools.clear()
	var body := MeshInstance3D.new()
	body.mesh = mesh
	parent.add_child(body)

func _triangle(a: Vector3, b: Vector3, c: Vector3, mat: int, outward: Vector3) -> void:
	var normal := (b - a).cross(c - a)
	if normal.length_squared() < 1e-18:
		return
	if not _tools.has(mat):
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[mat] = surface
	var tool: SurfaceTool = _tools[mat]
	var reverse := normal.dot(outward) >= 0
	tool.set_normal(normal.normalized() * (1 if reverse else -1))
	tool.add_vertex(a)
	tool.add_vertex(c if reverse else b)
	tool.add_vertex(b if reverse else c)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, mat: int, out: Vector3) -> void:
	_triangle(a,b,c,mat,out)
	_triangle(a,c,d,mat,out)

func _loft(a: Array, b: Array, mat: int, ends := true) -> void:
	var ca := Vector3.ZERO
	var cb := Vector3.ZERO
	for i in a.size():
		ca += a[i]
		cb += b[i]
	ca /= a.size()
	cb /= b.size()
	for i in a.size():
		var j := (i+1) % a.size()
		var out: Vector3 = (a[i]+a[j]+b[i]+b[j])*.25 - (ca+cb)*.5
		_quad(a[i],a[j],b[j],b[i],mat,out)
		if ends:
			_triangle(ca,a[i],a[j],mat,ca-cb)
			_triangle(cb,b[i],b[j],mat,cb-ca)

func _slab(points: Array, height: Vector3, mat: int, bevel := .0) -> void:
	var upper := []
	var lower := []
	var low_edge := []
	var high_edge := []
	var h := height * .5
	var mid := Vector3.ZERO
	for p in points:
		mid += p
	mid /= points.size()
	for p in points:
		var delta: Vector3 = (mid-p).normalized() * bevel * 1.6
		upper.append(p+h+delta)
		lower.append(p-h+delta)
		if bevel > 0:
			low_edge.append(p-h+height.normalized()*bevel)
			high_edge.append(p+h-height.normalized()*bevel)
	if bevel <= 0:
		_loft(lower, upper, mat)
	else:
		_loft(low_edge,high_edge,mat,false)
		_loft(lower,low_edge,mat,false)
		_loft(high_edge,upper,mat,false)
		for i in points.size():
			var j := (i+1) % points.size()
			_triangle(mid-h,lower[i],lower[j],mat,-h)
			_triangle(mid+h,upper[i],upper[j],mat,h)

func _box(p: Vector3, size: Vector3, mat: int, chamfer := .0, basis := Basis.IDENTITY) -> void:
	var a := size.x * .5
	var b := size.z * .5
	var e := minf(chamfer, minf(a,b)*.72)
	var v := []
	for pt in [Vector2(-a+e,-b), Vector2(a-e,-b), Vector2(a,-b+e), Vector2(a,b-e),
			Vector2(a-e,b),Vector2(-a+e,b),Vector2(-a,b-e),Vector2(-a,-b+e)]:
		if e == 0 and not v.is_empty() and v[-1] == p + basis*Vector3(pt.x,0,pt.y):
			continue
		v.append(p + basis*Vector3(pt.x,0,pt.y))
	if v[0] == v[-1]:
		v.pop_back()
	_slab(v,basis.y*size.y,mat,minf(e*.34,size.y*.24))

func _axes(direction: Vector3) -> Basis:
	var axis := direction.normalized()
	var u := (Y if absf(axis.y)<.96 else Z).cross(axis).normalized()
	return Basis(u,axis.cross(u),axis)

func _rod(a: Vector3, b: Vector3, radius: float, mat: int, sides := 10, end_radius := -1.0) -> void:
	var lower := []
	var upper := []
	var basis := _axes(b-a)
	for i in sides:
		var theta := TAU*i/sides
		var v := basis.x*cos(theta)+basis.y*sin(theta)
		lower.append(a+radius*v)
		upper.append(b+(radius if end_radius<0.0 else end_radius)*v)
	_loft(lower,upper,mat)

func _beam(a: Vector3, b: Vector3, w: float, h: float, mat: int, bevel := .0) -> void:
	_box((a+b)*.5,Vector3(w,h,a.distance_to(b)),mat,bevel,_axes(b-a))


# Stations are longitudinal distance, half beam, keel, roof.
func _station(s: Vector4, crown: float) -> Array:
	var w := s.y
	var h := s.w-s.z
	var result := []
	for uv in [Vector2(-crown,1),Vector2(crown,1),Vector2(1,.70),Vector2(1,.27),
			Vector2(.68,0),Vector2(-.68,0),Vector2(-1,.27),Vector2(-1,.70)]:
		result.append(Vector3(uv.x*w,s.z+uv.y*h,s.x))
	return result

func _shell(a: Vector4, b: Vector4, mat: int, crown := .63) -> void:
	_loft(_station(a,crown),_station(b,crown),mat)

func _fuselage(stations: Array, finishes: Array, crown := .63) -> void:
	for i in finishes.size():
		var a: Vector4 = stations[i]
		var b: Vector4 = stations[i+1]
		var seam := Vector4(0,-.038,.029,-.028)
		var f := minf(.018/(b.x-a.x),.08)
		_shell(a+seam,b+seam,BLACK,crown)
		_shell(a.lerp(b,f),b.lerp(a,f),finishes[i],crown)

func _hull() -> void:
	_fuselage([Vector4(-7,.24,-.27,.065),Vector4(-6.19,.55,-.39,.23),
		Vector4(-5.65,.71,-.46,.32),Vector4(-4.42,.97,-.61,.48),
		Vector4(-2.87,1.21,-.76,.66),Vector4(-1.22,1.43,-.86,.89),
		Vector4(.25,1.6,-.92,.98),Vector4(1.81,1.69,-.93,.99),
		Vector4(3.35,1.63,-.88,.88),Vector4(4.62,1.25,-.73,.69),
		Vector4(5.58,.99,-.53,.55)],
		[CARBON,AMBER,IVORY,IVORY,IVORY,ASH,IVORY,IVORY,CARBON,ASH])
	# Canopy and the spine above the attitude-control bus.
	_fuselage([Vector4(-4.88,.61,.26,.48),Vector4(-3.55,.86,.27,1.13),
		Vector4(-2.47,.96,.29,1.49),Vector4(-1.26,.98,.44,1.55),
		Vector4(-.95,.99,.47,1.54),Vector4(.17,1.04,.59,1.43),
		Vector4(.43,1.04,.60,1.40),Vector4(1.49,.94,.71,1.29),
		Vector4(1.95,.80,.72,1.21),Vector4(3.78,.66,.54,.91)],
		[GLASS,GLASS,GLASS,CARBON,IVORY,AMBER,IVORY,CARBON,IVORY],.50)
	_box(Vector3(0,1.32,.93),Vector3(.68,.12,.87),CARBON,.08)
	for i in 8:
		_box(Vector3(0,1.392-i*.008,.58+i*.10),Vector3(.54,.034,.054),STEEL,.008)
	for sign_x in [-1,1]:
		var s := float(sign_x)
		_beam(Vector3(.34*s,.49,-4.87),Vector3(.44*s,1.124,-3.56),.05,.05,CARBON)
		_beam(Vector3(.44*s,1.124,-3.56),Vector3(.48*s,1.50,-2.46),.065,.044,CARBON)
		_beam(Vector3(.48*s,1.50,-2.46),Vector3(.49*s,1.55,-1.23),.065,.044,CARBON)
		_beam(Vector3(.99*s,.77,-1.38),Vector3(.49*s,1.55,-1.38),.085,.06,STEEL)
		_beam(Vector3(.65*s,.37,-4.84),Vector3(1.03*s,.62,-1.18),.109,.115,CARBON)
		_beam(Vector3(.63*s,.41,-4.72),Vector3(1.02*s,.65,-1.20),.065,.101,AMBER)
		_box(Vector3(s*.32,.0,-6.45),Vector3(.135,.119,.69),STEEL,.046)
		_rod(Vector3(s*.32,.0,-6.72),Vector3(s*.32,.0,-7.21),.029,STEEL,8,.014)
		for j in 3:
			_box(Vector3(s*1.04,-.23,-2.89+j*.47),Vector3(.28,.29,.43),CARBON,.07)
		# Service trenches and cables between reactor and flight spine.
		_beam(Vector3(.58*s,.99,3.43),Vector3(.51*s,.7,4.91),.54,.20,BLACK,.055)
		for i in 4:
			var start := Vector3((.38+i*.12)*s,1.07,3.42)
			var end := start+Vector3(-.06*s,-.30,1.49)
			_rod(start,end,.051,BRASS if i%2 else STEEL,9)
			for t in [.14,.18,.72,.76]:
				var at := start.lerp(end,t)
				_rod(at,at+Vector3(0,-.007,.036),.063,CARBON,9)
		_beam(Vector3(.89*s,.85,3.39),Vector3(.82*s,.63,5.17),.25,.25,IVORY,.053)
		_beam(Vector3(.93*s,.71,4.23),Vector3(.91*s,.68,4.58),.25,.34,AMBER,.04)
		_rod(Vector3(.39*s,.0,5.52),Vector3(.39*s,.0,5.85),.32,CARBON,16,.255)
		_rod(Vector3(.39*s,.0,5.84),Vector3(.39*s,.0,5.87),.18,BLACK,16)
		_rod(Vector3(.39*s,.0,5.865),Vector3(.39*s,.0,5.875),.107,BLUE,14)
	_box(Vector3(0,.66,4.51),Vector3(.52,.27,1.91),IVORY,.09,Basis(X,.155))
	_box(Vector3(0,.75,4.89),Vector3(.25,.05,.32),AMBER,.05,Basis(X,.155))
	_box(Vector3(0,.44,5.60),Vector3(1.24,.155,.14),CARBON,.03)
	# Flush maintenance cover above the power feed.
	var cover := Basis(X,.162)
	_box(Vector3(0,1.083,2.786),Vector3(.854,.068,1.33),CARBON,.094,cover)
	_box(Vector3(0,1.112,2.79),Vector3(.796,.036,1.26),ASH,.087,cover)
	_box(Vector3(0,1.134,2.79),Vector3(.71,.035,1.16),IVORY,.083,cover)
	for i in 4:
		var p := Vector3(0,1.148,2.79) + cover*Vector3(0,.005,-.405+i*.115)
		_box(p,Vector3(.566,.021,.061),CARBON,.008,cover)
		_box(p+cover.y*.012,Vector3(.48,.015,.022),STEEL,.003,cover)
	_box(Vector3(0,1.116,3.069),Vector3(.39,.012,.162),AMBER,.007,cover)
	for j in 3:
		_box(Vector3(-.084+.089*j,1.128,3.069),Vector3(.033,.014,.134),BLACK,.003,cover*Basis(Y,.49))
	for i in 7:
		_box(Vector3((i-3)*.153,.45,5.68),Vector3(.119,.038,.033),GOLD)
	# Chin sensor head.
	_box(Vector3(0,-.14,-7),Vector3(.41,.165,.086),BLACK,.024)
	_box(Vector3(0,-.12,-7.048),Vector3(.28,.043,.018),CYAN)
	_box(Vector3(0,-.869,.78),Vector3(1.75,.245,4.89),CARBON,.18)
	for s in [-1,1]:
		_box(Vector3(s*.47,-.992,.48),Vector3(.78,.083,3.98),ASH,.087)
		_box(Vector3(s*.47,-1.027,.48),Vector3(.71,.053,3.83),CARBON,.067)
		for i in 6:
			_box(Vector3(s*.47,-1.064,1.30+i*.16),Vector3(.56,.031,.083),BLACK,.013)
		var rail := Vector3(s*.892,-.034,-4.88)
		var rail_basis := Basis(Y,.146*s)
		_box(rail,Vector3(.116,.179,.769),BLACK,.036,rail_basis)
		for i in 5:
			_box(rail + rail_basis*Vector3(.056*s,0,-.258+.123*i),Vector3(.018,.133,.036),ASH,.004,rail_basis)
		_box(rail + rail_basis*Vector3(.057*s,0,.273),Vector3(.018,.125,.099),AMBER,.004,rail_basis)

func _wing(s: float) -> void:
	# Undercut, swept lifting body. Separate removable skins expose spars.
	var a := Vector3(s*.82,-.18,-4.32)
	var b := Vector3(s*6.06,.0,2.88)
	var c := Vector3(s*5.96,.0,4.65)
	var d := Vector3(s*.91,-.17,4.29)
	_slab([a,b,c,d],Y*.32,CARBON,.069)
	_slab([a+Y*.165,b+Y*.165,c+Y*.165,d+Y*.165],Y*.073,BLACK)
	for k in 5:
		var near := .006 + k*.20
		var far := .194 + k*.20
		var v0 := a.lerp(b,near) + Y*.23
		var v1 := a.lerp(b,far) + Y*.23
		var v2 := d.lerp(c,far) + Y*.23
		var v3 := d.lerp(c,near) + Y*.23
		_slab([v0.lerp(v3,.015),v1.lerp(v2,.015),v1.lerp(v2,.16),v0.lerp(v3,.16)],Y*.103,ASH if k!=4 else AMBER,.02)
		_slab([v0.lerp(v3,.17),v1.lerp(v2,.17),v1.lerp(v2,.72),v0.lerp(v3,.72)],Y*.087,IVORY if k!=3 else AMBER,.016)
		_slab([v0.lerp(v3,.74),v1.lerp(v2,.74),v1.lerp(v2,.99),v0.lerp(v3,.99)],Y*.062,ASH if k<4 else IVORY,.014)
		if k>=2:
			_skin_details(k,s,v0,v1,v2,v3)
		var e := v3.lerp(v2,.16)
		var f := v3.lerp(v2,.84)
		_beam(e+Y*.066-Z*.21,f+Y*.066-Z*.21,.074,.067,CARBON)
		_beam(e+Y*.070-Z*.21,f+Y*.070-Z*.21,.077,.034,STEEL)
		_beam(e-Z*.02,f-Z*.02,.39,.30,CARBON,.05)
	# Spreader fairings.
	_beam(Vector3(s*1.11,.05,-2.93),Vector3(s*2.35,.49,1.74),.54,.54,IVORY,.094)
	_beam(Vector3(s*1.15,.36,-2.89),Vector3(s*1.84,.61,-.36),.28,.092,BLACK,.038)
	for i in 6:
		_box(Vector3(s*(1.46+i*.058),.56+i*.019,-1.74+i*.207),Vector3(.27,.055,.092),STEEL,.01,Basis(Y,.265*s))
	# Outboard vernier nacelles and nav beacons.
	var n := Vector3(5.81*s,.07,0)
	_rod(n+Z*2.18,n+Z*2.82,.094,CARBON,12,.256)
	_rod(n+Z*2.82,n+Z*3.25,.256,AMBER,12)
	_rod(n+Z*3.25,n+Z*4.55,.253,IVORY,12)
	_rod(n+Z*4.55,n+Z*4.81,.27,CARBON,12,.22)
	_rod(n+Z*4.81,n+Z*4.84,.157,BLACK,12)
	_rod(n+Z*4.84,n+Z*4.85,.068,CYAN)
	_box(n+Vector3(.25*s,0,3.66),Vector3(.075,.085,.41),GREEN if s>0 else RED,.026)
	_rcs(n+Z*4.12+X*s*.212,X*s,.116)
	_rcs(n+Z*3.47+Y*.204,Y,.136)
	_rcs(n+Z*3.47-Y*.204,-Y,.136)
	_rcs(Vector3(s*.975,-.138,-3.66),X*s,.133)
	_rcs(Vector3(s*.74,.411,-3.69),Y,.137)
	_rcs(Vector3(s*.74,-.61,-3.69),-Y,.177)
	# Canted tail fins with ribbed graphite control surfaces.
	var p := Vector3(s*2.76,.51,-.14)
	var q := Vector3(s*3.92,2.29,3.60)
	var r := Vector3(s*3.96,2.34,4.94)
	var t := Vector3(s*2.83,.56,4.25)
	var h := Vector3(s*.17,-.10,0)
	_slab([p,q,r,t],h,CARBON,.042)
	_slab([p.lerp(q,.06).lerp(t,.016),p.lerp(q,.77),t.lerp(r,.77)-Z*.38,t-Z*.60],h*1.18,IVORY,.027)
	_slab([p.lerp(q,.795),p.lerp(q,.93),t.lerp(r,.93)-Z*.035,t.lerp(r,.795)-Z*.06],h*1.12,AMBER,.019)
	_beam(q,r,.174,.095,BLACK,.021)
	_beam(r-Z*.46,r-Z*.048,.185,.054,GOLD,.013)
	_beam(t-Z*.24,r-Z*.25,.23,.124,STEEL,.029)
	_beam(Vector3(2.78*s,.49,.43),Vector3(2.84*s,.69,4.36),.36,.35,CARBON,.076)
	for i in 3:
		var edge := p.lerp(q,.33+i*.084)
		_beam(edge+Vector3(-.108*s,.068,.40),edge+Vector3(-.108*s,.068,1.04),.064,.04,CARBON)
	var rise := Vector3(s*.539,.842,0)
	var mark := p.lerp(q,.46).lerp(t.lerp(r,.46),.57)+h*.69
	_registration(mark,-s*Z,rise,h)

func _skin_details(index: int, s: float, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	# All fasteners follow the slope of the wing. Chordwise joints and
	# exposed seams are wide enough to survive the normal chase-camera view.
	var axis := Basis(Z,.034*s)
	var lead := a.lerp(d,.089)+Y*.052
	var tip := b.lerp(c,.089)+Y*.052
	_beam(lead.lerp(tip,.04),lead.lerp(tip,.96),.034,.018,CARBON)
	for i in 5:
		var screw := lead.lerp(tip,.09+i*.203)+Z*.072
		_rod(screw,screw+Y*.014,.024,STEEL,8)
		_rod(screw+Y*.014,screw+Y*.016,.011,BLACK,6)
	var cut := .487 if index==3 else .407
	var inner := a.lerp(d,cut)+Y*.044
	var outer := b.lerp(c,cut)+Y*.044
	var elbow := Vector3(outer.x-.29*s,outer.y-.01,outer.z-.04)
	_beam(inner,elbow,.026,.014,CARBON)
	_beam(elbow,outer,.026,.014,CARBON)
	for i in 2:
		var joint := inner.lerp(outer,.08+.84*i)
		for offset in [-.071,.074]:
			var screw: Vector3 = joint+Z*offset
			_rod(screw,screw+Y*.009,.019,CARBON,6)
	if index==3:
		for i in 2:
			var t := .16+i*.138
			var p := a.lerp(b,t)
			var q := d.lerp(c,t)
			_beam(p.lerp(q,.174)+Y*.046,p.lerp(q,.715)+Y*.046,.068,.017,BLACK)
	# Small flush-recessed inspection covers, independent of the aileron.
	var hatch := a.lerp(b,.63).lerp(d.lerp(c,.63),.607)+Y*.047
	_box(hatch,Vector3(.392,.027,.293),CARBON,.049,axis)
	_box(hatch+Y*.015,Vector3(.348,.018,.246),ASH if index!=3 else AMBER,.036,axis)
	_box(hatch+Y*.025+Z*.057,Vector3(.19,.012,.042),BLACK,.005,axis)
	for i in 2:
		var pin := hatch+Vector3((i-.5)*.241,.023,-.067)
		_rod(pin,pin+Y*.012,.019,STEEL,8)
	var flap := d.lerp(c,.5)+Y*.037-Z*.503
	for i in 4:
		var mark := flap+axis.x*((i-1.5)*.134)
		_beam(mark,mark+Vector3(.058*s,0,.107),.058,.026,BLACK)
	# The lower skin also reads as separately removable radiator panels.
	var f := a.lerp(d,.094)-Y*.395
	var g := b.lerp(c,.094)-Y*.395
	var h := b.lerp(c,.865)-Y*.395
	var k := a.lerp(d,.865)-Y*.395
	_slab([f,g,h,k],Y*.043,ASH if index==4 else RUBBER,.009)
	_beam(f.lerp(k,.35)-Y*.021,g.lerp(h,.35)-Y*.021,.055,.025,STEEL)
	for i in 5:
		var left := f.lerp(k,.59+.067*i)-Y*.028
		var right := g.lerp(h,.59+.067*i)-Y*.028
		_beam(left.lerp(right,.16),left.lerp(right,.84),.067,.021,CARBON)

func _registration(center: Vector3, right: Vector3, up: Vector3, out: Vector3) -> void:
	# Stencilled 01 identification. Keep the markings on the metal even
	# when the instrument overlay is hidden for screenshots.
	for segment in [Vector4(-.44,.19,.32,.073),Vector4(-.44,-.26,.32,.073),
			Vector4(-.44,-.197,.084,.368),Vector4(-.204,-.197,.084,.368),
			Vector4(.067,-.26,.088,.523),Vector4(-.028,.19,.174,.073),
			Vector4(.253,-.26,.071,.523),Vector4(.367,-.26,.028,.523)]:
		var a: Vector3 = center + right*segment.x+up*segment.y
		var u: Vector3 = right*segment.z
		var v: Vector3 = up*segment.w
		_quad(a,a+u,a+u+v,a+v,AMBER if segment.x>.2 else CARBON,out)

func _gear(pos: Vector3, side: float) -> void:
	var arm := Node3D.new()
	arm.position = pos
	_exterior.add_child(arm)
	_gear_arms.append(arm)
	var ankle := Vector3(side*.36,-1.77-pos.y,.29)
	_rod(Vector3.ZERO,ankle,.13,STEEL,12)
	_rod(Vector3.ZERO,ankle*.58,.184,CARBON,12)
	_rod(ankle*.58,ankle*.65,.21,AMBER,12)
	_rod(ankle,Z*.85,.062,STEEL)
	_rod(ankle,Y*.16-Z*.1,.066,CARBON)
	_rod(ankle-X*.23,ankle+X*.23,.142,STEEL,12)
	_batch(arm)
	var skid := Node3D.new()
	skid.position = ankle
	arm.add_child(skid)
	_gear_feet.append(skid)
	_box(-Y*.10,Vector3(.61,.179,.96),CARBON,.09)
	_box(-Y*.19,Vector3(.58,.08,.92),RUBBER,.078)
	for s in [-1.0,1.0]:
		_box(Vector3(.295*s,-.104,0),Vector3(.032,.067,.51),AMBER,.013)
		_rod(Vector3(.224*s,0,0),Vector3(.25*s,0,0),.086,CARBON,8)
	_batch(skid)


func _ring(center: Vector3, r0: float, r1: float, z0: float, z1: float,
		mat: int, inside := false, count := 48) -> void:
	for i in count:
		var u := TAU*i/count
		var v := TAU*(i+1)/count
		var a := Vector3(cos(u),sin(u),0)
		var b := Vector3(cos(v),sin(v),0)
		_quad(center+a*r0+Z*z0,center+b*r0+Z*z0,center+b*r1+Z*z1,center+a*r1+Z*z1,
			mat,((a+b)*.5*(z1-z0)+Z*(r0-r1))*(-1 if inside else 1))

func _engine(s: float) -> void:
	var p := Vector3(s*2.00,.015,0)
	# Ceramic ram scoops close in vacuum. A layered fairing opens onto an
	# unpainted heat exchanger and the final magnetic accelerator.
	_rod(p-Z*2.22,p-Z*1.72,.24,CARBON,16,.47)
	_rcs(p-Z*2.17,-Z,.214)
	_rod(p-Z*1.72,p-Z*.62,.46,IVORY,16,.71)
	_rod(p-Z*.62,p-Z*.23,.73,AMBER,16,.78)
	_rod(p-Z*.23,p+Z*3.86,.75,CARBON,24,.92)
	for section in [[-.205,.95,.79,.875,IVORY],[1.00,2.38,.877,.96,IVORY],
			[2.43,2.94,.96,.96,AMBER],[2.99,3.54,.961,.973,IVORY]]:
		var z0: float = section[0]
		var z1: float = section[1]
		var rr: float = section[2]
		var re: float = section[3]
		_ring(p,rr,re,z0,z1,section[4],false,24)
		_ring(p,rr-.06,rr,z0-.023,z0,ASH,false,24)
		_ring(p,re,re-.065,z1,z1+.02,ASH,false,24)
	for i in 12:
		var angle := TAU*(i+.50)/12
		var radial := Vector3(cos(angle),sin(angle),0)
		var basis := Basis(Z,angle-PI*.5)
		_box(p+radial*.931+Z*2.05,Vector3(.028,.027,2.03),CARBON,.004,basis)
		_box(p+radial*.876+Z*.936,Vector3(.063,.036,.153),STEEL,.013,basis)
		_box(p+radial*.954+Z*2.165,Vector3(.218,.033,.078),CARBON,.016,basis)
		_box(p+radial*.986+Z*3.32,Vector3(.065,.067,.40),STEEL,.012,basis)
	_rod(p+Z*3.55,p+Z*4.29,.965,BLACK,28,.865)
	for i in 8:
		_rod(p+Z*(3.62+i*.076),p+Z*(3.646+i*.076),.984-i*.008,STEEL if i in [0,7] else CARBON,32)
	_rod(p+Z*4.23,p+Z*5.45,.798,CARBON,32,.675)
	for i in 20:
		var angle := TAU*i/20
		var radial := Vector3(cos(angle),sin(angle),0)
		var a := p+radial*.847+Z*4.21
		var b := p+radial*.745+Z*5.30
		_rod(a,b,.055,BRASS if i%2 else STEEL,8)
		_rod(a.lerp(b,.39),a.lerp(b,.62),.075,BLACK,8)
		_rod(a.lerp(b,.82),a.lerp(b,.876),.071,ASH,8)
	for i in 6:
		var angle := TAU*i/6+PI*.5
		var radial := Vector3(cos(angle),sin(angle),0)
		var basis := Basis(Z,angle-PI*.5)
		_box(p+radial*.977+Z*3.81,Vector3(.39,.118,1.31),CARBON,.064,basis)
		_box(p+radial*1.041+Z*3.75,Vector3(.32,.058,1.17),IVORY,.041,basis)
		for j in 3:
			_box(p+radial*1.075+Z*(3.64+j*.118),Vector3(.225,.024,.057),BLACK,.008,basis)
		_box(p+radial*1.07+Z*4.18,Vector3(.285,.034,.083),AMBER,.012,basis)
	_rod(p+Z*5.05,p+Z*5.34,.813,STEEL,32,.88)
	_rod(p+Z*5.34,p+Z*5.41,.91,CARBON,32)
	_rod(p+Z*5.41,p+Z*5.59,.881,BLUE,32)
	_rod(p+Z*5.59,p+Z*5.74,.918,STEEL,32)
	_rod(p+Z*5.74,p+Z*6.02,.894,BLACK,32,.839)
	# Overlapping petals sit outside the black refractory liner.
	_ring(p,.839,.957,6.01,6.81,CARBON,false,32)
	_ring(p,.957,.826,6.81,6.81,STEEL,false,32)
	_ring(p,.627,.826,6.02,6.81,BLACK,true,32)
	for i in 16:
		var angle := TAU*i/16
		var ta := angle-PI/16*.914
		var tb := angle+PI/16*.914
		var a := Vector3(cos(ta),sin(ta),0)
		var b := Vector3(cos(tb),sin(tb),0)
		var dir := Vector3(cos(angle),sin(angle),0)
		var basis := Basis(Z,angle-PI*.5)
		_slab([p+a*.895+Z*5.72,p+b*.895+Z*5.72,p+b*.989+Z*6.77,p+a*.989+Z*6.77],
			dir*.09,ASH if i%2 else STEEL,.019)
		_box(p+dir*.94+Z*5.885,Vector3(.073,.092,.259),CARBON,.021,basis)
		_box(p+dir*1.013+Z*6.644,Vector3(.215,.045,.080),BRASS,.014,basis)
		_box(p+dir*.845+Z*6.825,Vector3(.063,.028,.029),BLUE,.009,basis)
	for j in 4:
		var z := 6.12+j*.16
		var r := .626+j*.04
		_ring(p,r,r+.012,z,z+.034,BLUE if j!=0 else CYAN,true)
	_rod(p+Z*6.01,p+Z*6.10,.673,CORE,40)
	_rod(p+Z*6.10,p+Z*6.13,.554,BLUE,36)
	_rod(p+Z*6.13,p+Z*6.16,.473,CORE,32)
	_rod(p+Z*6.16,p+Z*6.36,.27,CARBON,24,.185)
	_rod(p+Z*6.36,p+Z*6.41,.185,STEEL,24,.141)
	_rod(p+Z*6.41,p+Z*6.42,.111,HOT,20)
	_jet(p+Z*6.48,.665)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color("57caff")
	lamp.omni_range = 1.53
	lamp.shadow_enabled = false
	lamp.position = p+Z*7.31
	_exterior.add_child(lamp)
	_nozzle_lights.append(lamp)
	# Recessed VTOL swivel.
	_rod(p+Z*1.41-Y*.72,p+Z*1.41-Y*1.06,.40,CARBON,16,.50)
	_rod(p+Z*1.41-Y*1.055,p+Z*1.41-Y*1.074,.44,STEEL,16)
	_rod(p+Z*1.41-Y*1.074,p+Z*1.41-Y*1.082,.36,BLACK,16)
	_rod(p+Z*1.41-Y*1.083,p+Z*1.41-Y*1.085,.27,BLUE,16)
	_jet(p+Z*1.41-Y*1.086,.266,-Y)
	var lift := OmniLight3D.new()
	lift.position = p+Z*1.41-Y*1.38
	lift.light_color = Color("57caff")
	lift.omni_range = 2.37
	lift.shadow_enabled = false
	_exterior.add_child(lift)
	_lift_lights.append(lift)

func _rcs(origin: Vector3, axis: Vector3, radius: float) -> void:
	var d := axis*radius
	_rod(origin-d*.35,origin+d*.37,radius*1.11,CARBON,12,radius)
	_rod(origin+d*.37,origin+d*.56,radius,STEEL,12,radius*.91)
	_rod(origin+d*.56,origin+d*.57,radius*.73,BLACK,12)
	_rod(origin+d*.57,origin+d*.58,radius*.36,BLUE,12)
	_jet(origin+d*.56,radius*.54,axis)

func _jet(origin: Vector3, radius: float, axis := Z) -> void:
	if not _plasma.has(axis):
		var emitter := ShaderMaterial.new()
		emitter.shader = PLUME
		_plasma[axis] = emitter
		_jets[axis] = []
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Vertical jets have a narrower, longer core than the main engines.
	var length_scale := 3.45 if axis == Vector3.DOWN else 1.0
	for i in 48:
		for v in [Vector2(0,0),Vector2(0,1),Vector2(1,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)]:
			var u: float = (i+v.x)/48.0
			var n := Vector3(cos(u*TAU),sin(u*TAU),0)
			mesh.set_uv(Vector2(u,v.y))
			mesh.set_normal(n)
			mesh.add_vertex(n*radius*(1.0-v.y*.92)+Z*v.y*radius*length_scale/.665)
	var jet := MeshInstance3D.new()
	jet.transform = Transform3D(_axes(axis),origin)
	jet.mesh = mesh.commit()
	jet.material_override = _plasma[axis]
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exterior.add_child(jet)
	_jets[axis].append(jet)


const EYE := Vector3(0,1.05,-2.0)

func _flight_deck() -> void:
	_pressure_shell()
	# Splayed multi-piece canopy bows. There is deliberately no screen-space
	# glass overlay: solar glare and the actual sky are supplied by the world.
	for side in [-1,1]:
		var s := float(side)
		var anchors := [Vector3(.32*s,.391,-.465),Vector3(.536*s,.37,-.497),
			Vector3(.657*s,.253,-.568),Vector3(.830*s,-.123,-.727),
			Vector3(1.02*s,-.416,-.835),Vector3(1.07*s,-.662,-.93)]
		for j in anchors.size()-1:
			var a: Vector3 = EYE+anchors[j]
			var b: Vector3 = EYE+anchors[j+1]
			_rod(a,b,.042,BLACK,8)
			_rod(a+Z*.022,b+Z*.022,.028,CARBON,8)
			_rod(a+Z*.019-X*s*.026,b+Z*.019-X*s*.026,.006,ASH,7)
			_rod(a+Z*.036+X*s*.012,b+Z*.036+X*s*.012,.013,RUBBER,7)
			for k in 2:
				var p := a.lerp(b,.25+.5*k)+Z*.052
				_rod(p,p+Z*.005,.008,STEEL,8)
				_rod(p+Z*.005,p+Z*.006,.0044,BLACK,6)
		var top: Vector3 = EYE+anchors[1]
		var grip: Vector3 = EYE+anchors[3]
		_beam(top,top+Vector3(.29*s,.028,.41),.084,.11,CARBON,.014)
		_beam(grip,grip+Vector3(.056*s,.02,.56),.05,.10,RUBBER,.014)
		_rod(grip+Y*.036,grip+Vector3(.018*s,.049,.213),.009,AMBER,8)
		for j in 3:
			var p := grip+Vector3(-.018*s,.035*j,.037)
			_box(p,Vector3(.022,.016,.018),CYAN if j==2 else INK,.004)
		var post := EYE+Vector3(1.031*s,-.47,-.82)
		_beam(post,post+Vector3(.037*s,.053,.49),.145,.106,BLACK,.027)
		_beam(post+Y*.077,post+Vector3(.037*s,.13,.49),.091,.060,CARBON,.023)
		_console(s)
		_beam(EYE+Vector3(.19*s,-.84,-1.10),EYE+Vector3(.71*s,-.57,-1.19),.14,.095,RUBBER,.015)
		_beam(EYE+Vector3(.19*s,-.805,-1.10),EYE+Vector3(.70*s,-.541,-1.19),.039,.028,STEEL)
	_box(EYE+Vector3(0,.447,-.49),Vector3(.89,.104,.21),BLACK,.043)
	_box(EYE+Vector3(0,-.789,-.978),Vector3(1.62,.242,.232),RUBBER,.042)
	_box(EYE+Vector3(0,-.687,-.975),Vector3(1.32,.066,.235),CARBON,.027)
	_box(EYE+Vector3(0,-.66,-.881),Vector3(.49,.044,.094),BLACK,.016)
	_box(EYE+Vector3(0,-.644,-.876),Vector3(.261,.004,.046),AMBER,.001)
	for j in 17:
		_box(EYE+Vector3((j-8)*.023,-.63,-.965),Vector3(.009,.013,.046),RUBBER,.002)
	for side in [-1,1]:
		var s := float(side)
		_box(EYE+Vector3(.335*s,-.654,-.937),Vector3(.12,.046,.138),BLACK,.014)
		_box(EYE+Vector3(.335*s,-.631,-.937),Vector3(.096,.006,.025),INK,.002)
	# Backlight for the metalwork in the absence of a local star.
	var lamp := OmniLight3D.new()
	lamp.position = EYE + Vector3(0,.04,-.04)
	lamp.light_color = Color("98c6ff")
	lamp.light_energy = .41
	lamp.omni_range = 1.89
	lamp.light_specular = .45
	lamp.shadow_enabled = false
	_cabin.add_child(lamp)

func _pressure_shell() -> void:
	# Interior structure also encloses the pilot during a free-look turn.
	_box(EYE+Y*(-1.217),Vector3(1.86,.13,2.77),BLACK,.056)
	_box(EYE+Z*.83-Y*.32,Vector3(1.89,1.88,.18),CARBON,.115)
	_box(EYE+Z*.71-Y*.18,Vector3(1.27,1.44,.108),RUBBER,.074)
	_box(EYE+Z*.64-Y*.18,Vector3(.98,1.19,.079),ASH,.083)
	_box(EYE+Z*.583-Y*.31,Vector3(.83,1.36,.091),BLACK,.091)
	_box(EYE+Z*.484-Y*.014,Vector3(.48,.58,.164),RUBBER,.065)
	_box(EYE+Z*.392-Y*.014,Vector3(.416,.487,.067),CARBON,.075)
	_box(EYE+Z*.33-Y*.746,Vector3(.63,.924,.25),RUBBER,.094)
	for i in 7:
		_box(EYE+Z*.354+Y*(.143-i*.054),Vector3(.316,.022,.021),RUBBER,.005)
	_box(EYE+Z*.61+Y*.48,Vector3(1.25,.134,.37),BLACK,.03)
	_box(EYE+Z*.57+Y*.417,Vector3(.39,.025,.104),CARBON,.011)
	_box(EYE+Z*.57+Y*.403,Vector3(.35,.008,.072),INK,.003)
	_box(EYE+Y*.511-Z*.03,Vector3(.095,.064,1.053),BLACK,.02)
	for s in [-1.0,1.0]:
		var arch := EYE+Vector3(.61*s,.42,.49)
		var corner := EYE+Vector3(.837*s,.132,.52)
		_beam(arch,EYE+Vector3(.536*s,.37,-.497),.115,.096,BLACK,.019)
		_beam(arch,corner,.119,.122,CARBON,.026)
		_beam(corner,corner-Y*.84,.126,.118,BLACK,.022)
		var rail := EYE+Vector3(.935*s,-.218,.108)
		_box(rail-Y*.503,Vector3(.188,.978,1.62),RUBBER,.061)
		_box(rail,Vector3(.198,.112,1.56),CARBON,.031)
		_box(rail+Y*.06,Vector3(.122,.023,1.46),BLACK,.01)
		_box(rail-Y*.467-X*(s*.17),Vector3(.294,.38,1.4),CARBON,.045)
		_box(rail-Y*.263-X*(s*.158),Vector3(.234,.063,1.28),BLACK,.02)
		for i in 7:
			var p: Vector3 = rail-X*(s*.143)-Y*.228+Z*(.107*i-.36)
			_box(p,Vector3(.104,.025,.073),RUBBER,.008)
			_box(p+Y*.015,Vector3(.058,.009,.038),GOLD if i==4 else INK,.003)
		_box(EYE+Vector3(.222*s,-.656,.18),Vector3(.102,.701,.08),ASH,.021)
		_box(EYE+Vector3(.222*s,-.523,.119),Vector3(.132,.156,.06),AMBER,.02)
		for i in 5:
			var p := EYE+Vector3(.566*s,.269-i*.157,.566)
			_box(p,Vector3(.11,.116,.16),BLACK,.015)
			_rod(p-Z*.074,p-Z*.091,.041,STEEL,8)
			_rod(p-Z*.091,p-Z*.093,.024,CARBON,6)
	_box(EYE+Vector3(0,-.974,-1.053),Vector3(1.78,.53,.144),BLACK,.037)
	_box(EYE+Vector3(0,-.914,-.404),Vector3(.264,.51,1.02),RUBBER,.027)
	for i in 8:
		var p := EYE+Vector3(0,-.65,-.746+i*.067)
		_box(p,Vector3(.154,.018,.036),ASH if i==0 else CARBON,.003)
		_box(p+Y*.012,Vector3(.043,.008,.014),INK,.003)

func _legend(pos: Vector3, basis: Basis, txt: String, height: float, color: String) -> void:
	var l := Label3D.new()
	l.text = txt
	l.font_size = 56
	l.pixel_size = height / 56.0
	l.modulate = Color(color)
	l.outline_size = 0
	l.double_sided = false
	l.transform = Transform3D(basis,pos)
	_cabin.add_child(l)

func _console(s: float) -> void:
	var pos := EYE+Vector3(.842*s,-.535,-1.085)
	var axes := Basis(Y,-s*.41)*Basis(X,-.28)
	var u := axes.x
	var v := axes.y
	var n := axes.z
	_box(pos-n*.052,Vector3(.542,.42,.18),BLACK,.032,axes)
	_box(pos+n*.04,Vector3(.504,.370,.023),CARBON,.019,axes)
	_box(pos+v*.035+n*.055,Vector3(.453,.249,.018),BLACK,.016,axes)
	_box(pos+v*.035+n*.065,Vector3(.422,.221,.005),DISPLAY,.008,axes)
	_box(pos+v*.194+n*.041,Vector3(.538,.033,.105),RUBBER,.013,axes)
	_box(pos+v*.185+n*.088,Vector3(.406,.011,.014),CARBON,.003,axes)
	for i in [-1,1]:
		var cap: Vector3 = pos+u*i*.229+v*.164+n*.048
		_rod(cap,cap+n*.011,.009,STEEL,8)
		_rod(cap+n*.011,cap+n*.012,.004,BLACK,6)
	for i in 6:
		var b := pos+v*(-.113)+u*((i-2.5)*.068)+n*.06
		_box(b,Vector3(.056,.034,.023),RUBBER,.006,axes)
		_box(b+n*.009,Vector3(.04,.023,.012),ASH,.003,axes)
		_box(b+n*.016,Vector3(.025,.005,.002),GOLD if i==3 else INK,.0,axes)
	var ctr := pos+n*.069
	_box(ctr+v*.097,Vector3(.378,.0015,.001),INK,0,axes)
	for i in 9:
		_box(ctr+u*(.128+i*.008)+v*.121,Vector3(.004,.012,.001),GOLD if i<4 else INK,0,axes)
	if s<0:
		_legend(ctr+v*.119-u*.115,axes,"ТЯГА   /   ОСИ",.024,"bdedf2")
		for i in 3:
			var row := ctr+v*(.065-i*.048)
			_legend(row-u*.173,axes,["X","Y","Z"][i],.027,"b4dce4")
			_box(row+u*.026,Vector3(.311,.014,.001),GLASS,0,axes)
			for j in 11:
				_box(row+u*(j*.031-.128)+v*.013,Vector3(.001,.006,.001),INK,0,axes)
			var strip := MeshInstance3D.new()
			var shape := BoxMesh.new()
			shape.size = Vector3(.311,.016,.001)
			strip.mesh = shape
			strip.material_override = _materials[CYAN if i<2 else GOLD]
			strip.transform = Transform3D(axes,row+u*.026+n*.002)
			strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_cabin.add_child(strip)
			_bars.append(strip)
			_bar_centers.append(strip.position)
	else:
		_legend(ctr+v*.119-u*.102,axes,"БОРТ   /   01",.024,"bdedf2")
		var icon := ctr-u*.108+v*.012
		for i in 28:
			var a := i*TAU/28.0
			var heading := u*cos(a)+v*sin(a)
			_rod(icon+heading*.058,icon+heading*(.066 if i%7 else .078),.0014,INK if i%7 else CYAN,5)
		for j in [-1,1]:
			var edge: Vector3 = icon+u*.036*j-v*.022
			_beam(edge,icon+v*.049,.0024,.0024,CYAN)
			_beam(edge,icon-v*.009,.0024,.0024,CYAN)
		_beam(icon,icon-v*.04,.002,.002,INK)
		for i in 3:
			var row := ctr+v*(.058-i*.046)+u*.075
			_legend(row,axes,["КОРПУС","ТЯГА","ПИТАНИЕ"][i],.019,"82baca")
			_box(row+u*.092,Vector3(.029,.006,.001),GREEN,0,axes)
