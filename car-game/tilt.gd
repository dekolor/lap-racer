extends RefCounted

const DEAD_ZONE := 2.0
const FULL_TURN := {"low": 34.0, "normal": 25.0, "high": 17.0}
const SMOOTHING := 14.0
const LARGEST_REST := 25.0
const UPSIDE_DOWN := -0.35

var sensitivity := "normal"
var steer := 0.0

var _lean := 0.0
var _rest := 0.0
var _screen_angle := 0
var _flipped := false
var _needs_rest := true


static func up_on_screen(beta: float, gamma: float, screen_angle: float) -> Vector3:
	var b := deg_to_rad(beta)
	var g := deg_to_rad(gamma)
	var a := deg_to_rad(screen_angle)
	var up := Vector3(-cos(b) * sin(g), sin(b), cos(b) * cos(g))
	return Vector3(up.x * cos(a) - up.y * sin(a), up.x * sin(a) + up.y * cos(a), up.z)


func read(beta: float, gamma: float, screen_angle: int) -> void:
	if screen_angle != _screen_angle:
		_screen_angle = screen_angle
		_flipped = false
		_needs_rest = true
	var up := up_on_screen(beta, gamma, screen_angle)
	if (up.y < UPSIDE_DOWN) != _flipped and absf(up.y) > absf(UPSIDE_DOWN):
		_flipped = not _flipped
		_needs_rest = true
	_lean = rad_to_deg(asin(clampf(up.x if _flipped else -up.x, -1.0, 1.0)))
	if _needs_rest:
		_needs_rest = false
		_rest = clampf(_lean, -LARGEST_REST, LARGEST_REST)
		steer = 0.0


func recentre() -> void:
	_needs_rest = true


func step(delta: float) -> float:
	var turned := _lean - _rest
	var part := clampf((absf(turned) - DEAD_ZONE) / (FULL_TURN[sensitivity] - DEAD_ZONE), 0.0, 1.0)
	steer = lerpf(steer, signf(turned) * part ** 1.25, 1.0 - exp(-SMOOTHING * delta))
	return steer
