extends Area3D

class_name Fruit

signal destroyed
signal escaped

# Must match the mesh and collision shape radius in fruit.tscn
const RADIUS: float = 1.5

# Random colours stay bright: strong saturation and brightness, any hue
const SATURATION_RANGE := Vector2(0.65, 1.0)
const BRIGHTNESS_RANGE := Vector2(0.85, 1.0)

@onready var _mesh: MeshInstance3D = $Mesh

var velocity: Vector3
# The fruit escapes once it is fully below this height (the bottom edge of the screen)
var bottom_y: float
# Stops the fruit in place (time stop); it can still be shot
var frozen: bool = false

# Set once the fruit was destroyed or escaped, so it is only counted once
var _done: bool = false

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.from_hsv(
		randf(),
		randf_range(SATURATION_RANGE.x, SATURATION_RANGE.y),
		randf_range(BRIGHTNESS_RANGE.x, BRIGHTNESS_RANGE.y))
	_mesh.material_override = material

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
