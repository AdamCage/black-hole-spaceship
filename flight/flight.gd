extends RefCounted

## SI units in the local tangent frame. The native body retains double-precision
## position and velocity even when rendering uses single-precision vectors.
var _body: RefCounted = _make_body()

var pos: Vector3:
	get: return _body.get_pos()
	set(value): _body.set_pos(value)
var vel: Vector3:
	get: return _body.get_vel()
	set(value): _body.set_vel(value)
var attitude: Quaternion:
	get: return _body.get_attitude()
	set(value): _body.set_attitude(value)
var omega: Vector3:
	get: return _body.get_omega()
	set(value): _body.set_omega(value)
var thrust: Vector3:
	get: return _body.get_thrust()
var landed: bool:
	get: return _body.get_landed()
	set(value): _body.set_landed(value)
var impact: float:
	get: return _body.get_impact()

var gravity: float = 9.81
var air: bool = true
var assist: bool = true
var stable: bool = true


static func _make_body() -> RefCounted:
	# Direct --script execution is possible before the editor scans the project.
	if not ClassDB.class_exists(&"FlightDynamics"):
		GDExtensionManager.load_extension("res://flight/flight.gdextension")
	return ClassDB.instantiate(&"FlightDynamics")


func step(dt: float, translation: Vector3, rotation: Vector3, brake: bool, ground: Callable) -> void:
	_body.step(dt, translation, rotation, brake, ground, gravity, air, assist, stable)
