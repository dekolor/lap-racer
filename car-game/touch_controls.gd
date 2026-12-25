extends CanvasLayer

const BrowserLook := preload("res://browser_look.gd")
const Tilt := preload("res://tilt.gd")
const DriveHelp := preload("res://drive_help.gd")

const PRESS_RATE := 7.0
const REACH := 1.35
const FACE := Color(0.05, 0.055, 0.065, 0.42)
const EDGE := Color(1, 1, 1, 0.55)
const PRESSED := Color(0.85, 0.08, 0.07, 0.75)
const INK := Color(1, 1, 1, 0.92)

var steering := "touch"
var automatic_gas := true
var steering_help := true
var tilt := Tilt.new()
var shown := false
var started := false
var steer := 0.0

var _fingers := {}
var _pad := Rect2()
var _buttons := {}
var _insets := Vector4.ZERO
var _pixels_per_point := 0.0
var _help: DriveHelp
var _page: JavaScriptObject
var _listener: JavaScriptObject
var _drawing := Control.new()
var _speed := Label.new()

@onready var main: Node3D = get_parent()
@onready var car: VehicleBody3D = main.get_node("Car")
@onready var times: Label = main.get_node("HUD/Times")
@onready var message: Label = main.get_node("HUD/Message")


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -10
	_help = DriveHelp.new(main.get_node("Track"), main.get_node("Scenery"))
	_drawing.set_anchors_preset(Control.PRESET_FULL_RECT)
	_drawing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drawing.draw.connect(_draw_controls)
	add_child(_drawing)
	_speed.theme = times.theme
	_speed.add_theme_font_size_override("font_size", 38)
	_speed.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	_speed.add_theme_constant_override("shadow_offset_y", 2)
	_speed.add_theme_constant_override("shadow_outline_size", 3)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_speed)
	get_window().size_changed.connect(arrange)
	if OS.has_feature("web"):
		_page = JavaScriptBridge.get_interface("Phone")
	if _page:
		_listener = JavaScriptBridge.create_callback(_on_page)
		_page.listen(_listener)
	arrange()
	show_controls(BrowserLook.light())


func _on_page(news: Array) -> void:
	match news[0]:
		"choice":
			choose(news[1], news[2], news[3], news[4])
		"paused":
			pause(news[1])
		"tilt":
			tilt.read(news[1], news[2], int(news[3]))
		"screen":
			_insets = Vector4(news[1], news[2], news[3], news[4])
			_pixels_per_point = news[5]
			arrange()
		"note":
			main._show_message(news[1], 5.0)


func choose(steer_by: String, gas_is_automatic: bool, help: bool, sensitivity: String) -> void:
	steering = steer_by
	automatic_gas = gas_is_automatic
	steering_help = help
	tilt.sensitivity = sensitivity
	tilt.recentre()
	arrange()


func pause(stopped: bool) -> void:
	get_tree().paused = stopped
	_let_go()
	if not stopped:
		started = true
		tilt.recentre()


func show_controls(wanted: bool) -> void:
	shown = wanted
	visible = wanted
	main.get_node("HUD/Speed").visible = not wanted
	main.get_node("HUD/Keys").visible = not wanted
	if not wanted:
		_let_go()
	arrange()


func arrange() -> void:
	if not is_node_ready():
		return
	var window := get_window()
	if _pixels_per_point > 0.0 and BrowserLook.light():
		var size := Vector2(window.size)
		var points := size / _pixels_per_point
		var base := minf(size.x / window.content_scale_size.x, size.y / window.content_scale_size.y)
		var bigger := clampf(minf(points.x, points.y) / 390.0, 0.82, 1.5)
		var factor := _pixels_per_point * bigger / base
		if not is_equal_approx(window.content_scale_factor, factor):
			window.content_scale_factor = factor
	var units := get_viewport().get_visible_rect().size
	var unit := units.x * _pixels_per_point / maxf(window.size.x, 1.0) if _pixels_per_point > 0.0 else 1.0
	lay_out(units, _insets * unit)


func lay_out(size: Vector2, insets: Vector4) -> void:
	var left := insets.x + 24.0
	var top := insets.y + 14.0
	var right := size.x - insets.z - 24.0
	var bottom := size.y - insets.w - 22.0
	var narrow := size.x < 560.0
	var half := minf(125.0, (size.x * 0.52 - left) / 2.0)
	_pad = Rect2(left, bottom - 92.0, half * 2.0, 92.0) if steering == "touch" else Rect2()
	_buttons = {}
	var big := 46.0 if size.x < 640.0 else 54.0
	var small := 32.0 if narrow else 36.0
	if steering == "tilt" and not automatic_gas:
		_buttons.brake = [Vector2(left + big, bottom - big), big]
		_buttons.gas = [Vector2(right - big, bottom - big), big]
		_buttons.handbrake = [Vector2(left + small, bottom - big * 2.0 - small - 22.0), small]
	elif steering == "tilt":
		_buttons.brake = [Vector2(right - big, bottom - big), big]
		_buttons.handbrake = [Vector2(left + big, bottom - big), big * 0.85]
	elif automatic_gas:
		_buttons.brake = [Vector2(right - big, bottom - big), big]
		_buttons.handbrake = [Vector2(right - small, bottom - big * 2.0 - small - 22.0), small]
	else:
		_buttons.gas = [Vector2(right - big, bottom - big), big]
		_buttons.brake = [Vector2(right - big * 3.0 - 14.0 if not narrow else right - big, bottom - big if not narrow else bottom - big * 3.0 - 14.0), big]
		_buttons.handbrake = [Vector2(right - small, bottom - big * (2.0 if not narrow else 4.0) - small - (22.0 if not narrow else 36.0)), small]
	for name: String in ["menu", "sound", "reset"]:
		_buttons[name] = [Vector2(right - 20.0 - 54.0 * (_buttons.size() - 2 - int(not automatic_gas)), top + 20.0), 21.0]
	_speed.size = Vector2(200, 48)
	_speed.position = Vector2(size.x / 2.0 - 100.0, top - 8.0 if not narrow else top + 92.0)
	message.add_theme_font_size_override("font_size", (20 if narrow else 24) if shown else 30)
	message.offset_top = _speed.position.y + 52.0 if shown else 120.0
	times.position = Vector2(left, top - 4.0) if shown else Vector2(28, 20)
	times.scale = Vector2.ONE * (0.8 if shown else 1.0)
	_drawing.queue_redraw()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and shown:
		show_controls(false)
	elif event is InputEventScreenTouch:
		if not shown and event.pressed:
			show_controls(true)
		if event.pressed and not event.canceled:
			_press(event.index, event.position)
		else:
			_fingers.erase(event.index)
			_drawing.queue_redraw()
	elif event is InputEventScreenDrag and _fingers.has(event.index):
		var finger: Array = _fingers[event.index]
		finger[1] = event.position
		if finger[0] in ["gas", "brake", "handbrake"]:
			var over := _button_at(event.position)
			if over in ["gas", "brake", "handbrake"]:
				finger[0] = over
		_drawing.queue_redraw()


func _press(index: int, at: Vector2) -> void:
	if get_tree().paused or main.warming_up:
		return
	started = true
	var over := _button_at(at)
	match over:
		"menu":
			if _page:
				_page.openMenu()
		"sound":
			main.toggle_sound()
		"reset":
			main._reset_car()
		"":
			if steering == "touch" and at.x < get_viewport().get_visible_rect().size.x * 0.52 and at.y > _pad.position.y - 110.0:
				_fingers[index] = ["steer", at]
		_:
			_fingers[index] = [over, at]
	_drawing.queue_redraw()


func _button_at(at: Vector2) -> String:
	var found := ""
	var nearest := REACH
	for name: String in _buttons:
		var away: float = at.distance_to(_buttons[name][0]) / _buttons[name][1]
		if away < nearest:
			nearest = away
			found = name
	return found


func held(role: String) -> bool:
	return _fingers.values().any(func(finger: Array) -> bool: return finger[0] == role)


func wanted_steer(delta: float) -> float:
	if steering == "tilt":
		return tilt.step(delta)
	var wish := 0.0
	for finger: Array in _fingers.values():
		if finger[0] == "steer":
			wish = clampf((finger[1].x - _pad.get_center().x) / (_pad.size.x * 0.36), -1.0, 1.0)
	return move_toward(steer, wish, PRESS_RATE * delta)


func _physics_process(delta: float) -> void:
	if not shown or get_tree().paused or main.warming_up:
		return
	steer = wanted_steer(delta)
	var turn := _help.steer(steer, car) if steering_help else steer
	_hold("steer_left", -turn)
	_hold("steer_right", turn)
	var gas := float(held("gas"))
	var brake := float(held("brake"))
	if automatic_gas and started:
		var help := _help.pedals(car)
		gas = help.x
		brake = maxf(brake, help.y)
	_hold("accelerate", 0.0 if brake > 0.0 else gas)
	_hold("brake", brake)
	_hold("handbrake", float(held("handbrake")))


func _process(_delta: float) -> void:
	if shown:
		_speed.text = "%d km/h" % roundi(absf(car.speed) * 3.6)
		if steering == "tilt" or not is_zero_approx(steer):
			_drawing.queue_redraw()


func _hold(action: String, amount: float) -> void:
	if amount > 0.01:
		Input.action_press(action, amount)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


func _let_go() -> void:
	_fingers.clear()
	steer = 0.0
	for action: String in ["steer_left", "steer_right", "accelerate", "brake", "handbrake"]:
		Input.action_release(action)
	_drawing.queue_redraw()


func _draw_controls() -> void:
	if steering == "touch":
		_draw_pad()
	else:
		_draw_tilt()
	for name: String in _buttons:
		var middle: Vector2 = _buttons[name][0]
		var radius: float = _buttons[name][1]
		_drawing.draw_circle(middle, radius, PRESSED if held(name) else FACE)
		_drawing.draw_arc(middle, radius, 0.0, TAU, 48, EDGE, 1.5, true)
		match name:
			"menu":
				for row: float in [-6.0, 0.0, 6.0]:
					_drawing.draw_line(middle + Vector2(-8, row), middle + Vector2(8, row), INK, 2.5)
			"sound":
				_draw_speaker(middle)
			"reset":
				_drawing.draw_arc(middle, 8.5, 0.0, 1.5 * PI, 24, INK, 2.5, true)
				_drawing.draw_colored_polygon([middle + Vector2(7, -8.5), middle + Vector2(-1, -14.5), middle + Vector2(-1, -2.5)], INK)
			"gas":
				_write(middle, "GAS", 18)
			"brake":
				_write(middle, "BRAKE", 17)
			"handbrake":
				_write(middle + Vector2(0, -7), "HAND", 12)
				_write(middle + Vector2(0, 7), "BRAKE", 12)


func _draw_pad() -> void:
	var middle := _pad.get_center()
	for side: float in [-1.0, 1.0]:
		var pushed := steer * side > 0.05 and held("steer")
		var half := Rect2(_pad.position + Vector2(_pad.size.x * 0.5 * maxf(side, 0.0), 0), _pad.size * Vector2(0.5, 1))
		var box := StyleBoxFlat.new()
		box.bg_color = PRESSED if pushed else FACE
		box.border_color = EDGE
		box.set_border_width_all(1)
		box.set_corner_radius_all(18)
		_drawing.draw_style_box(box, half.grow(-3.0))
		var at := half.get_center()
		_drawing.draw_colored_polygon([at + Vector2(17 * side, 0), at + Vector2(-11 * side, -19), at + Vector2(-11 * side, 19)], INK)
	if held("steer"):
		_drawing.draw_circle(middle + Vector2(steer * _pad.size.x * 0.36, _pad.size.y / 2.0 + 8.0), 5.0, INK)


func _draw_tilt() -> void:
	var size := get_viewport().get_visible_rect().size
	var middle := Vector2(size.x / 2.0, size.y - _insets.w - 34.0)
	var half := minf(90.0, size.x * 0.14)
	_drawing.draw_line(middle - Vector2(half, 0), middle + Vector2(half, 0), EDGE, 4.0)
	_drawing.draw_line(middle - Vector2(0, 7), middle + Vector2(0, 7), EDGE, 2.0)
	_drawing.draw_circle(middle + Vector2(steer * half, 0), 9.0, PRESSED.lightened(0.1))


func _draw_speaker(middle: Vector2) -> void:
	_drawing.draw_colored_polygon([middle + Vector2(-10, -3.5), middle + Vector2(-6, -3.5), middle + Vector2(0, -9),
		middle + Vector2(0, 9), middle + Vector2(-6, 3.5), middle + Vector2(-10, 3.5)], INK)
	if AudioServer.is_bus_mute(0):
		_drawing.draw_line(middle + Vector2(4, -4), middle + Vector2(11, 4), INK, 2.5)
		_drawing.draw_line(middle + Vector2(11, -4), middle + Vector2(4, 4), INK, 2.5)
	else:
		_drawing.draw_arc(middle + Vector2(1, 0), 6.0, -0.9, 0.9, 12, INK, 2.0, true)
		_drawing.draw_arc(middle + Vector2(1, 0), 10.5, -0.9, 0.9, 12, INK, 2.0, true)


func _write(middle: Vector2, text: String, size: int) -> void:
	var font := ThemeDB.fallback_font
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	var at := middle + Vector2(-wide.x / 2.0, (font.get_ascent(size) - font.get_descent(size)) / 2.0)
	_drawing.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, INK)
