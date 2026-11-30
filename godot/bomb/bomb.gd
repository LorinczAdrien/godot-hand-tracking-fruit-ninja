extends Node3D

class_name Bomb

# Falls like a fruit, but can't be shot or cut: it has to be pinched briefly to defuse it.

# Fell through the bottom edge: costs HP
signal fell
# Pinched long enough
signal defused

const RADIUS: float = 1.2

const COLOR: Color = Color(0.12, 0.12, 0.14)
const RED_COLOR: Color = Color(0.85, 0.15, 0.1)
const HELD_COLOR: Color = Color(0.8156863, 0.8156863, 0.8156863)

var velocity: Vector3
# The bomb falls out once it is fully below this height (the bottom edge of the screen)
var bottom_y: float
# Stops the bomb in place (time stop)
var frozen: bool = false
# Being pinched: it stops falling and turns red
var held: bool = false:
	set(value):
		held = value
		if _material != null:
			_material.albedo_color = HELD_COLOR if held else COLOR

# Set once the bomb fell or was defused, so it is only counted once
var _done: bool = false
var _material: StandardMaterial3D

func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.albedo_color = COLOR
	var mesh := SphereMesh.new()
	mesh.radius = RADIUS
	mesh.height = RADIUS * 2.0
	mesh.material = _material
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	add_child(mesh_instance)

func _process(delta: float) -> void:
	if not held:
		# Shift the color from the default to red and back, so the bomb is more visible
		var t := (sin(Time.get_ticks_msec() * 0.01) + 1.0)	# [0, 2]
		t = t * 0.5	# [0, 1]
		if _material != null:
			_material.albedo_color = COLOR.lerp(RED_COLOR, t)

func _physics_process(delta: float) -> void:
	if _done or held or frozen:
		return
	global_position += velocity * delta
	if global_position.y < bottom_y - RADIUS:
		_finish(fell)

func defuse() -> void:
	_finish(defused)

func _finish(result: Signal) -> void:
	if _done:
		return
	_done = true
	result.emit()
	queue_free()
