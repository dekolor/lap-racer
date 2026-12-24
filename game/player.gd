extends CharacterBody3D

const SPEED := 8.0
const ACCELERATION := 40.0
const JUMP_VELOCITY := 8.0
const GRAVITY := 20.0
const RADIUS := 0.5

var active := false

@onready var ball: Node3D = $Ball


func reset(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO


func _physics_process(delta: float) -> void:
	if not active:
		return
	var input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	velocity.x = move_toward(velocity.x, input.x * SPEED, ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, input.y * SPEED, ACCELERATION * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY
	move_and_slide()

	# Roll the visible ball to match the distance travelled.
	var flat := Vector3(velocity.x, 0, velocity.z)
	if flat.length() > 0.05:
		ball.global_rotate(Vector3.UP.cross(flat).normalized(), flat.length() * delta / RADIUS)
