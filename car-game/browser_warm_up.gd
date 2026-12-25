extends CanvasLayer

signal finished

const BrowserLook := preload("res://browser_look.gd")
const STOPS := 12
const FRAMES := 120

var _bar := ProgressBar.new()


func _init() -> void:
	layer = 10
	var back := ColorRect.new()
	back.color = Color(0.055, 0.06, 0.07)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var middle := VBoxContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	middle.grow_horizontal = Control.GROW_DIRECTION_BOTH
	middle.add_theme_constant_override("separation", 14)
	add_child(middle)
	var title := Label.new()
	title.text = "Getting the track ready"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	middle.add_child(title)
	_bar.custom_minimum_size = Vector2(300 if BrowserLook.light() else 420, 6)
	_bar.max_value = FRAMES
	_bar.show_percentage = false
	for look: Array in [["background", Color(1, 1, 1, 0.15)], ["fill", Color(0.85, 0.08, 0.07)]]:
		var box := StyleBoxFlat.new()
		box.bg_color = look[1]
		_bar.add_theme_stylebox_override(look[0], box)
	middle.add_child(_bar)


func run(main: Node3D) -> void:
	var car: VehicleBody3D = main.car
	var effects: Node3D = car.get_node("TyreEffects")
	var particles := effects.find_children("*", "GPUParticles3D", false, false)
	main.set_process(false)
	main.set_physics_process(false)
	effects.set_physics_process(false)
	car.freeze = true
	for each: GPUParticles3D in particles:
		each.emitting = true
	for frame in FRAMES:
		var stop := frame % STOPS
		var pose: Transform3D = main.track.pose_at(main.track.length * stop / STOPS)
		if frame > STOPS and stop % 4 == 3 or frame > FRAMES - 10:
			pose = car.global_transform
		var eye := pose * Vector3(0, 2.2, -7.0)
		var look := Transform3D(Basis.looking_at(pose * Vector3(0, 0.8, 3.0) - eye), eye)
		main.camera.preview(look)
		_bar.value = frame + 1
		await get_tree().process_frame
	for each: GPUParticles3D in particles:
		each.restart()
		each.emitting = false
	car.freeze = false
	effects.set_physics_process(true)
	main.camera.snap()
	main.set_process(true)
	main.set_physics_process(true)
	finished.emit()
	queue_free()
