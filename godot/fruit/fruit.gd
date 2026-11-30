extends Area3D

class_name Fruit

signal destroyed
signal escaped

# Must match the mesh and collision shape radius in fruit.tscn
const RADIUS: float = 1.5

var velocity: Vector3
# The fruit escapes once it is fully below this height (the bottom edge of the screen)
var bottom_y: float
# Stops the fruit in place (time stop); it can still be shot
var frozen: bool = false

# Set once the fruit was destroyed or escaped, so it is only counted once
var _done: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func destroy() -> void:
	if _done:
		return
	_done = true
	destroyed.emit()
	queue_free()

func _physics_process(delta: float) -> void:
	if frozen:
		return
	global_position += velocity * delta
	if not _done and global_position.y < bottom_y - RADIUS:
		_done = true
		escaped.emit()
		queue_free()

func _on_body_entered(body: Node3D) -> void:
	if _done or not body is Bullet:
		return
	body.queue_free()
	destroy()
