extends SceneTree

const Tilt := preload("res://tilt.gd")
const FitSpeed := preload("res://fit_speed.gd")
const TICKS := 120
const HOLD := 40.0
const SCREENS: Array[Vector2] = [Vector2(568, 320), Vector2(740, 360), Vector2(844, 390), Vector2(932, 430), Vector2(1180, 820), Vector2(390, 844), Vector2(320, 568)]
const DRIVING: Array[String] = ["steer_left", "steer_right", "accelerate", "brake", "handbrake"]

var main: Node3D
var controls: CanvasLayer
var checks := 0
var failures := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	main = load("res://main.tscn").instantiate()
	main.save_path = "user://test_%d.save" % OS.get_process_id()
	root.add_child(main)
	if not main.is_node_ready():
		await main.ready
	controls = main.touch
	await _ticks(30)
	match OS.get_cmdline_user_args()[0]:
		"controls":
			_tilting()
			_resolution()
			await _fingers()
			_layouts()
		"laps":
			controls.show_controls(true)
			await _lap("touch", true, true)
			await _lap("touch", true, false)
			await _lap("tilt", true, true)
			await _lap("tilt", true, false)
			await _lap("touch", false, true)
	if FileAccess.file_exists(main.save_path):
		DirAccess.remove_absolute(main.save_path)
	main.queue_free()
	await process_frame
	print("FINISHED %d checks, %d failed" % [checks, failures])
	quit(1 if failures or not checks else 0)


func _check(what: String, passed: bool, measured: Variant) -> void:
	checks += 1
	failures += int(not passed)
	print("%s  %s: %s" % ["ok  " if passed else "FAIL", what, measured])


func _ticks(count: int) -> void:
	for i in count:
		await physics_frame


func _touch(finger: int, at: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = at
	event.pressed = down
	root.push_input(event, true)


func _slide(finger: int, at: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = at
	root.push_input(event, true)


func _sensor(roll: float, pitch: float, screen: int) -> Vector2:
	var r := deg_to_rad(roll)
	var p := deg_to_rad(pitch)
	var s := deg_to_rad(screen)
	var up := Vector3(-sin(r) * cos(p), cos(r) * cos(p), sin(p))
	var device := Vector3(up.x * cos(s) + up.y * sin(s), -up.x * sin(s) + up.y * cos(s), up.z)
	return Vector2(rad_to_deg(asin(clampf(device.y, -1.0, 1.0))), rad_to_deg(atan2(-device.x, device.z)))


func _steer_after(roll: float, pitch: float, screen: int, held_at := 0.0) -> float:
	var tilt := Tilt.new()
	for lean: float in [held_at, roll]:
		var angles := _sensor(lean, pitch, screen)
		tilt.read(angles.x, angles.y, screen)
	for i in 120:
		tilt.step(1.0 / 60.0)
	return snappedf(tilt.steer, 0.01)


func _tilting() -> void:
	for screen: int in [90, -90, 270, 0]:
		for pitch: float in [0.0, 35.0, 60.0]:
			var steer := [-20.0, -1.5, 1.5, 20.0].map(func(roll: float) -> float: return _steer_after(roll, pitch, screen))
			_check("tilt left, straight and right, screen at %d, held at %d degrees" % [screen, pitch],
				steer[0] < -0.2 and steer[1] == 0.0 and steer[2] == 0.0 and steer[3] > 0.2, steer)
	var crooked := _steer_after(10.0, HOLD, 90, 10.0)
	_check("a phone held crooked drives straight", crooked == 0.0, crooked)


func _resolution() -> void:
	var results := {}
	for rate: String in ["fast", "limited to 30", "slow"]:
		var fit := FitSpeed.new(0.8)
		for i in 3000:
			var seconds: float = {"fast": 1.0 / 60.0, "limited to 30": 1.0 / 30.0, "slow": (fit.scale / 0.8) ** 2 / 25.0}[rate]
			fit.note(seconds)
		results[rate] = snappedf(fit.scale, 0.01)
	_check("only a slow phone gets a lower resolution",
		results["fast"] == 0.8 and results["limited to 30"] == 0.8 and results["slow"] < 0.8, results)


func _fingers() -> void:
	_check("hidden on a computer", not controls.visible, controls.visible)
	controls.choose("touch", false, false, "normal")
	var middle: Vector2 = controls._pad.get_center()
	_touch(0, middle - Vector2(100, 0), true)
	_check("a touch shows the controls", controls.visible, controls.visible)
	_touch(1, controls._buttons.gas[0], true)
	_touch(2, controls._buttons.handbrake[0], true)
	await _ticks(60)
	_check("three fingers steer, give gas and pull the handbrake",
		Input.get_action_strength("steer_left") > 0.9 and Input.is_action_pressed("accelerate") and Input.is_action_pressed("handbrake"), _pressed())
	_slide(0, middle + Vector2(45, 0))
	_slide(1, controls._buttons.brake[0])
	await _ticks(60)
	var part := Input.get_action_strength("steer_right")
	_check("sliding a finger steers part of the way", absf(part - 0.5) < 0.1, snappedf(part, 0.01))
	_check("sliding from the gas to the brake", Input.is_action_pressed("brake") and not Input.is_action_pressed("accelerate"), _pressed())
	for finger in 3:
		_touch(finger, Vector2.ZERO, false)
	await _ticks(40)
	_check("lifting the fingers lets go of everything", _pressed().is_empty(), _pressed())
	_touch(3, controls._buttons.gas[0], true)
	await _ticks(3)
	controls.pause(true)
	_check("a pause stops the game and lets go", paused and _pressed().is_empty(), _pressed())
	controls.pause(false)
	var muted := AudioServer.is_bus_mute(0)
	_touch(4, controls._buttons.sound[0], true)
	_check("starts muted, and the sound button works", muted and not AudioServer.is_bus_mute(0), AudioServer.is_bus_mute(0))
	var key := InputEventKey.new()
	key.physical_keycode = KEY_W
	key.pressed = true
	root.push_input(key, true)
	_check("a key hides the controls", not controls.visible, controls.visible)


func _pressed() -> Array:
	return DRIVING.filter(func(action: String) -> bool: return Input.is_action_pressed(action))


func _layouts() -> void:
	for screen in SCREENS:
		var notch := Vector4(47, 0, 47, 21) if screen.x > screen.y else Vector4(0, 47, 0, 34)
		var safe := Rect2(notch.x, notch.y, screen.x - notch.x - notch.z, screen.y - notch.y - notch.w)
		var problems := []
		for steering: String in ["touch", "tilt"]:
			for automatic: bool in [true, false]:
				controls.steering = steering
				controls.automatic_gas = automatic
				controls.lay_out(screen, notch)
				problems.append_array(_overlaps(safe).map(func(name: String) -> String: return "%s %s" % [steering, name]))
		_check("buttons fit a screen of %d x %d" % [screen.x, screen.y], problems.is_empty(), problems)


func _overlaps(safe: Rect2) -> Array:
	var found := []
	var names: Array = controls._buttons.keys()
	for i in names.size():
		var middle: Vector2 = controls._buttons[names[i]][0]
		var radius: float = controls._buttons[names[i]][1]
		var fits := safe.encloses(Rect2(middle, Vector2.ZERO).grow(radius))
		fits = fits and not (controls._pad.has_area() and controls._pad.grow(radius).has_point(middle))
		for j in i:
			var other: Array = controls._buttons[names[j]]
			fits = fits and middle.distance_to(other[0]) > radius + other[1] + 4.0
		if not fits:
			found.append(names[i])
	return found


func _lap(steering: String, automatic: bool, help: bool) -> void:
	var car: VehicleBody3D = main.car
	var track: Node3D = main.track
	controls.choose(steering, automatic, help, "normal")
	controls.pause(false)
	main.lap = 0
	main.next_sector = 0
	main.lap_time = 0.0
	car.place_at(track.pose_at(-10.0).translated(Vector3.UP * 0.1))
	var straight := _sensor(0.0, HOLD, 90)
	controls.tilt.read(straight.x, straight.y, 90)
	_touch(1, controls._pad.get_center(), true)
	var grass := 0
	var lowest := 1.0
	var gas_down := false
	for i in 60 * TICKS:
		if i % 12 == 0:
			var ahead: float = track.progress_of(car.global_position) + 8.0 + car.speed * 0.4
			var goal: Vector3 = car.global_transform.affine_inverse() * track.pose_at(ahead).origin
			var turn := clampf(-atan2(goal.x, goal.z) * 2.2, -1.0, 1.0)
			var angles := _sensor(turn * 23.0, HOLD, 90)
			controls.tilt.read(angles.x, angles.y, 90)
			_slide(1, controls._pad.get_center() + Vector2(turn * controls._pad.size.x * 0.36, 0))
			if not automatic and gas_down != (car.speed < 19.0 - 9.0 * absf(turn)):
				gas_down = not gas_down
				_touch(2, controls._buttons.gas[0], gas_down)
		await physics_frame
		grass += int(car.off_road)
		lowest = minf(lowest, car.global_basis.y.y)
		if main.lap == 2:
			break
	_touch(1, Vector2.ZERO, false)
	_touch(2, Vector2.ZERO, false)
	_check("a lap by %s, %s, steering help %s" % [steering, "automatic gas" if automatic else "gas pedal", "on" if help else "off"],
		main.lap == 2 and grass == 0 and lowest > 0.95, "%.2f s, %d ticks on grass, upright %.3f" % [main.last_time, grass, lowest])
