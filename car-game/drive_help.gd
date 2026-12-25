extends RefCounted

const STEP := 2.0
const CORNER_GRIP := 9.0
const BRAKING := 7.0
const STRAIGHT_SPEED := 40.0
const PIT_SPEED := 16.0
const STEERING_SHARE := 0.35

var track: Node3D
var scenery: Node3D

var _speeds := PackedFloat32Array()


func _init(on_track: Node3D, with_scenery: Node3D) -> void:
	track = on_track
	scenery = with_scenery
	var count := int(track.length / STEP)
	_speeds.resize(count)
	for i in count:
		var from: Transform3D = track.pose_at(i * STEP - 4.0)
		var to: Transform3D = track.pose_at(i * STEP + 4.0)
		var bend := from.basis.z.angle_to(to.basis.z) / 8.0
		_speeds[i] = minf(sqrt(CORNER_GRIP / maxf(bend, 0.0001)), STRAIGHT_SPEED)
	for i in range(count * 2 - 1, -1, -1):
		var next := _speeds[(i + 1) % count]
		_speeds[i % count] = minf(_speeds[i % count], sqrt(next * next + 2.0 * BRAKING * STEP))


func safe_speed(offset: float) -> float:
	return _speeds[int(fposmod(offset, track.length) / STEP) % _speeds.size()]


func pedals(car: VehicleBody3D) -> Vector2:
	var goal := PIT_SPEED
	if not scenery.trackside.in_pit_lane(car.global_position):
		goal = safe_speed(track.progress_of(car.global_position) + maxf(car.speed, 0.0) * 0.3)
	var over: float = car.speed - goal
	return Vector2(clampf(-over / 1.5, 0.0, 1.0), clampf((over - 1.0) / 5.0, 0.0, 0.8))


func steer(wanted: float, car: VehicleBody3D) -> float:
	if car.speed < 3.0 or scenery.trackside.in_pit_lane(car.global_position):
		return wanted
	var offset: float = track.progress_of(car.global_position)
	var aside: float = (track.pose_at(offset).affine_inverse() * car.global_position).x
	var lane := clampf(aside * 0.7, -4.0, 4.0)
	var ahead: float = 7.0 + car.speed * 0.35
	var goal: Vector3 = track.pose_at(offset + ahead) * Vector3(lane, 0, 0)
	var local := car.global_transform.affine_inverse() * goal
	var road := clampf(-atan2(local.x, local.z) * 2.2, -1.0, 1.0)
	var room := 1.0 - absf(wanted) * (1.0 if road * wanted > 0.0 else 0.7)
	return clampf(wanted + road * STEERING_SHARE * room, -1.0, 1.0)
