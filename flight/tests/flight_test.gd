extends SceneTree

const Flight = preload("res://flight/flight.gd")
const DT := 1.0 / 120.0
const ZERO := Vector3.ZERO
var failures := 0
var checks := 0


func _init() -> void:
	_test_launch_and_contact()
	_test_coast_and_brake()
	_test_rotation()
	_test_drag_and_lift()
	_test_slope()
	_test_skid_and_ridge()
	print("FlightDynamics: %d checks, %d failures." % [checks, failures])
	quit(1 if failures else 0)


func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)


func flat(_x: float, _z: float) -> float:
	return 0.0


func ramp(x: float, _z: float) -> float:
	return 12.0 + x * 0.05


func ridge(x: float, _z: float) -> float:
	return maxf(0.0, 3.0 - absf(x - 4.0) * 1.5)


func _test_launch_and_contact() -> void:
	var f := Flight.new()
	f.air = false
	check(f.pos == Vector3(0, 2, 0) and f.landed, "Resting position")
	f.step(DT, ZERO, ZERO, false, flat)
	check(f.thrust == ZERO and f.impact == 0.0, "Resting supports require no thrust")
	for i in 120:
		f.step(DT, Vector3.UP, ZERO, false, flat)
	check(absf(f.vel.y - 19.62) < 0.0001, "Full lift gives 2 g net")
	check(absf(f.pos.y - 11.81) < 0.0001 and not f.landed, "Uniform acceleration")
	f.assist = false
	f.pos.y = 5
	f.vel = Vector3(0, -900, 0)
	f.step(DT, ZERO, ZERO, false, flat)
	check(f.landed and f.pos.y == 2.0 and f.vel == ZERO, "No tunnelling on hard impact")
	check(f.impact > 900.0, "Collision speed is reported")
	f.step(DT, ZERO, ZERO, false, flat)
	check(f.impact == 0.0, "Impact pulse clears")
	f.step(DT, Vector3.UP, ZERO, false, flat)
	check(not f.landed and f.vel.y > 0.0, "Vehicle can launch again")


func _test_coast_and_brake() -> void:
	var f := Flight.new()
	f.air = false
	f.assist = false
	f.gravity = 1.62
	f.pos = Vector3(0, 100, 0)
	f.vel = Vector3(1, 0, -50)
	f.step(2.0, ZERO, ZERO, false, flat)
	check(absf(f.pos.y - 96.76) < 0.0001 and absf(f.vel.y + 3.24) < 0.0001, "Ballistic arc")
	check(f.pos.z == -100.0 and f.vel.z == -50.0, "Horizontal momentum in vacuum")
	f.assist = true
	var cruise := f.vel
	f.step(1.0, ZERO, ZERO, false, flat)
	check(f.vel == cruise, "Assisted flight cancels gravity without cancelling drift")
	f.step(3.0, ZERO, ZERO, true, flat)
	check(f.vel.length() < 0.0001, "Active braking stops without oscillation")
	f.pos.x = 1000000.0
	f.vel = Vector3.RIGHT
	f.step(1.0, ZERO, ZERO, false, flat)
	check(f.pos.x == 1000001.0, "Internal position retains sub-frame increments")


func _test_rotation() -> void:
	var f := Flight.new()
	f.air = false
	f.pos.y = 100
	f.step(0.5, ZERO, Vector3.RIGHT, false, flat)
	check((f.attitude * Vector3.FORWARD).y > 0, "Positive pitch raises nose")
	var rate := f.omega.x
	f.step(DT, ZERO, ZERO, false, flat)
	check(f.omega.x < rate and f.omega.x > 0, "Stabilisation is acceleration-limited")
	f.step(0.5, ZERO, ZERO, false, flat)
	check(f.omega == ZERO, "Stabiliser reaches rest")
	f.stable = false
	f.attitude = Quaternion.IDENTITY
	f.step(0.25, ZERO, Vector3.UP, false, flat)
	check((f.attitude * Vector3.FORWARD).x < 0, "Positive yaw turns left")
	var spin := f.omega
	f.step(2.0, ZERO, ZERO, false, flat)
	check(f.omega == spin and f.attitude.is_normalized(), "Free spin conserves angular rate")
	f.omega = ZERO
	f.attitude = Quaternion.IDENTITY
	f.step(0.1, ZERO, Vector3.BACK, false, flat)
	check((f.attitude * Vector3.RIGHT).y > 0, "Positive roll raises the right wing")
	f.omega = ZERO
	f.attitude = Quaternion(Vector3.UP, PI / 2.0)
	f.step(0.5, Vector3.FORWARD, ZERO, false, flat)
	check(f.vel.x < -13.0 and absf(f.vel.z) < 0.0001, "Thrust follows the body")


func _test_drag_and_lift() -> void:
	var f := Flight.new()
	f.pos.y = 100.0
	f.vel = Vector3(0, 0, -200)
	f.step(1.0, ZERO, ZERO, false, flat)
	check(f.vel.z > -200.0 and f.vel.z < -190.0, "Atmospheric drag dissipates energy")
	f.air = false
	f.step(0.25, Vector3.FORWARD, ZERO, false, flat)
	check(absf(f.vel.y) < 0.0001, "Assisted forward input reserves lift")
	f.step(DT, Vector3.ONE, ZERO, false, flat)
	check(f.thrust.length() <= 1.00001, "Combined thrust cannot exceed 3 g")


func _test_slope() -> void:
	var f := Flight.new()
	f.air = false
	f.assist = false
	f.pos = Vector3(4, 15, 0)
	f.vel = Vector3.DOWN * 5.0
	f.step(1.0, ZERO, ZERO, false, ramp)
	check(f.landed and absf(f.pos.y - 14.2) < 0.0001, "Support on uneven terrain")
	f.step(0.25, Vector3.UP, ZERO, false, ramp)
	check(not f.landed and f.vel.y > 0.0, "Launch after sloped touchdown")


func _test_skid_and_ridge() -> void:
	var f := Flight.new()
	f.air = false
	f.pos.y = 2.01
	f.vel = Vector3(12, -2, 0)
	f.step(DT, ZERO, ZERO, false, flat)
	check(f.impact > 1.99 and not f.landed, "First contact is distinct from stopping")
	f.step(2.0, ZERO, ZERO, false, flat)
	check(f.landed and f.vel == ZERO, "Sliding slows under load even with flight assist")
	check(f.impact == 0.0, "No repeated impact signals while skidding")
	f.pos = Vector3(0, 3, 0)
	f.vel = Vector3.RIGHT * 960.0
	f.step(DT, ZERO, ZERO, false, ridge)
	check(f.impact > 0.0 and f.vel.x < 960.0, "High-speed motion samples the ridge between endpoints")
