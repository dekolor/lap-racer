extends SceneTree

const TICKS := 120
const KEYS: Array[String] = ["accelerate", "brake", "steer_left", "steer_right", "handbrake"]
const TEST_STRIP := Vector3(400, 0.1, -800)
const GROUPS: Array[String] = ["files", "handling", "track-lap", "pit-lap", "crashes", "recovery", "sound"]

var main: Node3D
var car: VehicleBody3D
var track: Node3D
var checks := 0
var failures := 0


func _initialize() -> void:
	_run()


func _run() -> void:
	var group: String = OS.get_cmdline_user_args()[0]
	if group == "files":
		_files()
	elif group in GROUPS:
		await _start_game()
		match group:
			"handling":
				_heights()
				await _straight_line()
				await _full_lock()
			"track-lap":
				await _grass()
				await _lap(false)
			"pit-lap":
				_pit_lane_edges()
				await _lap(true)
			"crashes":
				await _crashes()
			"recovery":
				await _recovery()
			"sound":
				await _sound()
		if FileAccess.file_exists(main.save_path):
			DirAccess.remove_absolute(main.save_path)
		main.queue_free()
		await process_frame
	print("FINISHED %d checks, %d failed" % [checks, failures])
	quit(1 if failures or not checks else 0)


func _start_game() -> void:
	main = load("res://main.tscn").instantiate()
	main.save_path = "user://test_%d.save" % OS.get_process_id()
	root.add_child(main)
	if not main.is_node_ready():
		await main.ready
	car = main.car
	track = main.track
	await _wait(0.25)


func _check(what: String, passed: bool, measured: Variant) -> void:
	checks += 1
	failures += int(not passed)
	print("%s  %s: %s" % ["ok  " if passed else "FAIL", what, measured])


func _between(what: String, value: float, low: float, high: float) -> void:
	_check("%s (%s to %s)" % [what, low, high], value >= low and value <= high, snappedf(value, 0.001))


func _wait(seconds: float) -> void:
	for i in ceili(seconds * TICKS):
		await physics_frame


func _press(key: String, amount: float) -> void:
	if amount > 0.02:
		Input.action_press(key, amount)
	else:
		Input.action_release(key)


func _release_all() -> void:
	for key in KEYS:
		Input.action_release(key)


func _files() -> void:
	var paths := _find("res://", ["gd", "tscn", "gdshader", "glsl"])
	for path in paths:
		var file := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
		var usable := file != null
		if file is GDScript:
			usable = file.can_instantiate()
		elif file is PackedScene:
			usable = file.can_instantiate()
		elif file is Shader:
			usable = not file.get_shader_uniform_list().is_empty()
		elif file is RDShaderFile:
			usable = file.base_error.is_empty() and file.get_spirv().compile_error_compute.is_empty()
		_check("loads", usable, path)


func _find(folder: String, endings: Array[String]) -> PackedStringArray:
	var found := PackedStringArray()
	for name in DirAccess.get_files_at(folder):
		if name.get_extension() in endings:
			found.append(folder.path_join(name))
	for name in DirAccess.get_directories_at(folder):
		if not name.begins_with("."):
			found.append_array(_find(folder.path_join(name), endings))
	return found


func _heights() -> void:
	var road: ArrayMesh
	for child in track.get_children():
		if child is MeshInstance3D and child.mesh.surface_get_material(0).shader.resource_path == "res://road.gdshader":
			road = child.mesh
	var lowest := INF
	var highest := -INF
	if road:
		for point: Vector3 in road.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			lowest = minf(lowest, point.y)
			highest = maxf(highest, point.y)
	_between("lowest point of the road surface, m", lowest, 0.029, 0.031)
	_between("highest point of the road surface, m", highest, 0.029, 0.031)
	lowest = INF
	highest = -INF
	var space := main.get_world_3d().direct_space_state
	for i in 60:
		var over: Vector3 = track.pose_at(track.length * i / 60.0) * Vector3(0, 0.5, 0)
		var ray := PhysicsRayQueryParameters3D.create(over, over + Vector3.DOWN * 2.0)
		ray.exclude = [car.get_rid()]
		var hit := space.intersect_ray(ray)
		lowest = minf(lowest, hit.position.y if hit else -INF)
		highest = maxf(highest, hit.position.y if hit else INF)
	_between("lowest physics ground under the road, m", lowest, 0.029, 0.031)
	_between("highest physics ground under the road, m", highest, 0.029, 0.031)


func _straight_line() -> void:
	main.set_physics_process(false)
	car.off_road = false
	car.place_at(Transform3D(Basis(), TEST_STRIP))
	await _wait(0.5)
	var hundred := INF
	Input.action_press("accelerate")
	var after_12 := 0.0
	for i in 40 * TICKS:
		await physics_frame
		if i == 12 * TICKS:
			after_12 = car.speed * 3.6
		if car.speed * 3.6 >= 100.0:
			hundred = minf(hundred, (i + 1.0) / TICKS)
	_between("0-100 km/h, s", hundred, 6.0, 6.6)
	_between("speed after 12 s flat out, km/h", after_12, 120.0, 126.0)
	_between("highest speed after 40 s flat out, km/h", car.speed * 3.6, 120.0, 135.0)
	_between("sideways drift at full speed, m", absf(car.position.x - TEST_STRIP.x), 0.0, 1.0)
	Input.action_release("accelerate")
	var from := car.position.z
	Input.action_press("brake")
	for i in 10 * TICKS:
		await physics_frame
		if car.speed < 1.0:
			break
	_between("braking distance from top speed, m", car.position.z - from, 10.0, 80.0)
	_release_all()


func _full_lock() -> void:
	for kmh: float in [40.0, 80.0, 120.0]:
		for side: String in ["steer_left", "steer_right"]:
			for extra: String in ["accelerate", "handbrake", "brake"]:
				car.place_at(Transform3D(Basis(), TEST_STRIP))
				await _wait(0.25)
				car.linear_velocity = car.global_basis.z * kmh / 3.6
				Input.action_press(side)
				Input.action_press(extra)
				var lowest := 1.0
				var turned := 0.0
				var heading := car.global_basis.z
				for i in 3 * TICKS:
					await physics_frame
					lowest = minf(lowest, car.global_basis.y.y)
					turned += absf(heading.signed_angle_to(car.global_basis.z, Vector3.UP))
					heading = car.global_basis.z
				_release_all()
				_check("stays upright and turns at %d km/h with %s and %s" % [kmh, side, extra],
					lowest > 0.95 and turned > 0.1, "upright %.3f, turned %.1f rad" % [lowest, turned])
	main.set_physics_process(true)


func _grass() -> void:
	for x: float in [0.0, 7.0, -7.0, 9.2, -9.2]:
		car.place_at(track.pose_at(120.0).translated_local(Vector3(x, 0.1, 0)))
		await _wait(0.15)
		_check("grass %.1f m from the middle of the track" % x, car.off_road == (absf(x) > 8.0), car.off_road)


func _pit_lane_edges() -> void:
	var spots := {
		"middle of the lane": [track.pose_at(0.0) * Vector3(15, 0, 0), true],
		"entry by the kerb": [track.pose_at(-48.0) * Vector3(8, 0, 0), true],
		"exit by the kerb": [track.pose_at(48.0) * Vector3(8, 0, 0), true],
		"inside a garage": [Vector3(-34, 0, -4), true],
		"grass on the other side": [track.pose_at(0.0) * Vector3(-9, 0, 0), false],
		"infield": [track.pose_at(150.0) * Vector3(15, 0, 0), false],
	}
	for spot: String in spots:
		var found: bool = main.scenery.trackside.in_pit_lane(spots[spot][0])
		_check("pit lane or not, " + spot, found == spots[spot][1], found)


func _lap(by_pits: bool) -> void:
	car.place_at(track.pose_at(-10.0).translated(Vector3.UP * 0.1))
	var grass := 0
	var pit_ticks := 0
	var lowest := 1.0
	var going_in := false
	for i in 80 * TICKS:
		going_in = going_in or (by_pits and main.lap > 0 and _from_line(car.global_position) < -70.0)
		_steer_round(going_in)
		await physics_frame
		grass += int(car.off_road)
		lowest = minf(lowest, car.global_basis.y.y)
		pit_ticks += int(main.scenery.trackside.in_pit_lane(car.global_position))
		if main.lap == 2:
			break
	_release_all()
	_check("the lap is counted", main.lap == 2, main.lap)
	_between("lap time, s", main.last_time, 31.5, 35.0)
	_check("the best time is kept", main.best_time == main.last_time and main.best_time > 0.0, main.best_time)
	_check("no part of the lap counts as grass", grass == 0, "%d ticks" % grass)
	_between("seconds in the pit lane", pit_ticks / float(TICKS), 2.0 if by_pits else 0.0, 12.0 if by_pits else 0.0)
	_between("how upright the car stays", lowest, 0.97, 1.0)


func _from_line(point: Vector3) -> float:
	var offset: float = track.progress_of(point)
	return offset if offset < track.length / 2.0 else offset - track.length


func _steer_round(through_pits: bool) -> void:
	var ahead: float = 7.0 + absf(car.speed) * 0.35
	var offset: float = _from_line(car.global_position) + ahead
	var x := 17.0 * smoothstep(-58.0, -36.0, offset) * (1.0 - smoothstep(32.0, 54.0, offset)) if through_pits else 0.0
	var goal: Vector3 = car.global_transform.affine_inverse() * (track.pose_at(offset) * Vector3(x, 0, 0))
	var turn := clampf(atan2(goal.x, goal.z) * 2.2, -1.0, 1.0)
	var wanted := 19.0 - 9.0 * absf(turn)
	_press("steer_left", turn)
	_press("steer_right", -turn)
	_press("accelerate", 1.0 if car.speed < wanted else 0.0)
	_press("brake", 0.6 if car.speed > wanted + 3.0 else 0.0)


func _crashes() -> void:
	var line: Transform3D = track.pose_at(0.9)
	var bridge: Transform3D = track.pose_at(398.0)
	var approach := Vector3(-6.5, 0, 5)
	var targets := {
		"gantry leg": [line * Vector3(15.5, 0, -14), line * Vector3(12.3, 0, 0)],
		"bridge leg": [bridge * Vector3(11, 0, -16), bridge * Vector3(14, 0, 0)],
		"timing stand": [Vector3(-45.5, 0, -14), Vector3(-47.4, 0, -1)],
		"pit wall": [line * Vector3(14.5, 0, -6), line * Vector3(10.8, 0, 6)],
		"garage pier": [Vector3(-39.3, 0, -1) + approach, Vector3(-39.3, 0, -1)],
		"open garage": [Vector3(-34, 0, -4) + approach, Vector3(-34, 0, -4)],
		"garage shutter": [Vector3(-39, 0, 8) + approach, Vector3(-39, 0, 8)],
		"tower corner": [Vector3(-39, 0, 24) + approach, Vector3(-39, 0, 24)],
	}
	for name: String in targets:
		var from: Vector3 = targets[name][0]
		var goal: Vector3 = targets[name][1]
		var start := Transform3D(Basis(Vector3.UP, atan2(goal.x - from.x, goal.z - from.z)), from + Vector3.UP * 0.1)
		car.place_at(start)
		car.linear_velocity = start.basis.z * 25.0
		var lowest := 1.0
		Input.action_press("accelerate")
		for i in TICKS:
			await physics_frame
			lowest = minf(lowest, car.global_basis.y.y)
		Input.action_release("accelerate")
		var stopped := car.global_position
		var past := (stopped - from).dot(start.basis.z) - from.distance_to(goal)
		Input.action_press("brake")
		for i in 1.5 * TICKS:
			await physics_frame
			lowest = minf(lowest, car.global_basis.y.y)
		_release_all()
		var backed := stopped.distance_to(car.global_position)
		var measured := "upright %.3f, %.1f m past, backed off %.1f m" % [lowest, past, backed]
		_check("hits the %s, stays upright and backs off" % name, lowest > 0.8 and past < 8.0 and backed > 1.0, measured)


func _recovery() -> void:
	car.place_at(Transform3D(Basis(Vector3.BACK, PI), track.pose_at(30.0) * Vector3(0, 1.5, 0)))
	await _wait(1.0)
	_check("the car lies on its roof", car.global_basis.y.y < -0.9, snappedf(car.global_basis.y.y, 0.001))
	await _wait(2.0)
	_check("it is put back on its wheels", car.global_basis.y.y > 0.99, snappedf(car.global_basis.y.y, 0.001))
	car.place_at(Transform3D(Basis(), track.pose_at(120.0) * Vector3(-12, 0.1, 0)))
	await _wait(0.5)
	var before: float = track.distance_from_centre(car.global_position)
	Input.action_press("reset_car")
	await _wait(0.1)
	Input.action_release("reset_car")
	await _wait(0.5)
	var after: float = track.distance_from_centre(car.global_position)
	_check("R puts the car back on the track", before > 8.0 and after < 1.0, "%.1f m from the middle, then %.1f m" % [before, after])


func _sound() -> void:
	_check("starts muted", AudioServer.is_bus_mute(0), AudioServer.is_bus_mute(0))
	_check("the engine sound is playing", car.engine_sound.playing, car.engine_sound.playing)
	for muted: bool in [false, true]:
		for pressed: bool in [true, false]:
			var event := InputEventKey.new()
			event.physical_keycode = KEY_M
			event.pressed = pressed
			Input.parse_input_event(event)
			await _wait(0.1)
		_check("M turns the sound %s" % ("off" if muted else "on"), AudioServer.is_bus_mute(0) == muted, AudioServer.is_bus_mute(0))
