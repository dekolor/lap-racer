extends Area3D

signal collected

@onready var gem: Node3D = $Gem

var _time := 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time += delta
	gem.rotation.y += 2.0 * delta
	gem.position.y = 0.15 * sin(_time * 3.0)


func _on_body_entered(_body: Node3D) -> void:
	collected.emit()
