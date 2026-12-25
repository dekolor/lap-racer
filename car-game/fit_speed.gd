extends RefCounted

const WINDOW := 2.0
const WANTED := 48.0
const STEP := 0.12
const SMALLEST := 0.45
const WORTH_IT := 1.07

var scale := 1.0

var _first := 1.0
var _time := 0.0
var _frames := 0
var _before := 0.0
var _useless := 0
var _settled := false


func _init(start: float) -> void:
	scale = start
	_first = start


func note(delta: float) -> bool:
	if _settled or delta > 0.3:
		return false
	_time += delta
	_frames += 1
	if _time < WINDOW:
		return false
	var rate := _frames / _time
	_time = 0.0
	_frames = 0
	if rate >= WANTED:
		_before = 0.0
		_useless = 0
		return false
	if _before > 0.0:
		_useless = _useless + 1 if rate < _before * WORTH_IT else 0
	if _useless == 2:
		_settled = true
		scale = _first
		return true
	if scale <= SMALLEST:
		return false
	_before = rate
	scale = maxf(scale - STEP, SMALLEST)
	return true
