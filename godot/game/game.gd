extends Node3D

class_name Game

const FRUIT_SCENE: PackedScene = preload("res://fruit/fruit.tscn")

# Depth of the plane the game is played in: the hands, and so the bullets, are at about z = 1
# (see Hand.parse_hand_landmarks_from_data)
const PLAY_PLANE_Z: float = 1.0

@export var max_hp: int = 10
@export var spawn_interval_min: float = 0.8
@export var spawn_interval_max: float = 1.6
@export var spawn_interval_decrease_per_score: float = 0.01
@export var fall_speed_min: float = 4.0
@export var fall_speed_max: float = 8.0
@export var fall_speed_increase_per_score: float = 0.1

@export var hand_tracking: HandTracking
# Time stop: both hands raised and open for time_stop_hold seconds freezes the fruits
@export var time_stop_duration: float = 3.0
@export var time_stop_cooldown: float = 15.0
@export var time_stop_hold: float = 0.3

@onready var _stats_label: Label = $HUD/Stats
@onready var _time_stop_label: Label = $HUD/TimeStop/Label
@onready var _time_stop_bar: ProgressBar = $HUD/TimeStop/Bar
@onready var _game_over_screen: Control = $HUD/GameOver
@onready var _final_score_label: Label = $HUD/GameOver/Panel/Margin/VBox/FinalScore
@onready var _restart_button: Button = $HUD/GameOver/Panel/Margin/VBox/Restart

var hp: int
var score: int
var is_game_over: bool = false

var _fruits: Node3D
var _spawn_timer: float = 0.0

# Seconds left of the current time stop, of the cooldown after it, and how long the pose has been held
var _time_stop_left: float = 0.0
var _cooldown_left: float = 0.0
var _pose_held: float = 0.0

func _ready() -> void:
	_fruits = Node3D.new()
	_fruits.name = "Fruits"
	add_child(_fruits)
	_restart_button.pressed.connect(start_game)
	start_game()

func start_game() -> void:
	_clear_fruits()
	hp = max_hp
	score = 0
	is_game_over = false
	_spawn_timer = 0.0
	_time_stop_left = 0.0
	_cooldown_left = 0.0
	_pose_held = 0.0
	_game_over_screen.hide()
	_update_stats()
	_update_time_stop_bar()

func _process(delta: float) -> void:
	if is_game_over:
		return
	_update_time_stop(delta)
	# No new fruits while time is stopped
	if _time_stop_left > 0.0:
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		_spawn_fruit()
		_spawn_timer = randf_range(spawn_interval_min, spawn_interval_max)

func _spawn_fruit() -> void:
	var corners := _play_area_corners()
	var top_left: Vector3 = corners[0]
	var bottom_right: Vector3 = corners[1]

	var fruit: Fruit = FRUIT_SCENE.instantiate()
	_fruits.add_child(fruit)
	# Start just above the top edge, fully inside the screen horizontally
	var x = randf_range(top_left.x + Fruit.RADIUS, bottom_right.x - Fruit.RADIUS)
	fruit.global_position = Vector3(x, top_left.y + Fruit.RADIUS, PLAY_PLANE_Z)
	fruit.velocity = Vector3.DOWN * randf_range(fall_speed_min, fall_speed_max)
	fruit.bottom_y = bottom_right.y
	fruit.shot.connect(_on_fruit_shot)
	fruit.escaped.connect(_on_fruit_escaped)

func _update_time_stop(delta: float) -> void:
	if _time_stop_left > 0.0:
		_time_stop_left -= delta
		if _time_stop_left <= 0.0:
			_time_stop_left = 0.0
			_set_fruits_frozen(false)
			_cooldown_left = time_stop_cooldown
	elif _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
	else:
		# Ready: wait for the pose to be held long enough
		_pose_held = _pose_held + delta if _is_time_stop_pose() else 0.0
		if _pose_held >= time_stop_hold:
			_pose_held = 0.0
			_time_stop_left = time_stop_duration
			_set_fruits_frozen(true)
	_update_time_stop_bar()

# Both hands tracked, raised and open
func _is_time_stop_pose() -> bool:
	if hand_tracking == null:
		return false
	for hand: Hand in [hand_tracking.left_hand, hand_tracking.right_hand]:
		if hand == null or not hand.is_tracked() or not hand.is_open():
			return false
	return true

func _set_fruits_frozen(frozen: bool) -> void:
	for fruit: Fruit in _fruits.get_children():
		fruit.frozen = frozen

func _update_time_stop_bar() -> void:
	if _time_stop_left > 0.0:
		_time_stop_label.text = "Time stopped"
		_time_stop_bar.value = _time_stop_left / time_stop_duration
	elif _cooldown_left > 0.0:
		_time_stop_label.text = "Time stop: recharging"
		_time_stop_bar.value = 1.0 - _cooldown_left / time_stop_cooldown
	else:
		_time_stop_label.text = "Time stop: ready (show both open hands)"
		_time_stop_bar.value = 1.0

# World positions of the screen's top-left and bottom-right corners on the play plane
func _play_area_corners() -> Array:
	var camera := get_viewport().get_camera_3d()
	var depth := camera.global_position.z - PLAY_PLANE_Z
	var screen_size := get_viewport().get_visible_rect().size
	return [camera.project_position(Vector2.ZERO, depth), camera.project_position(screen_size, depth)]

func _on_fruit_shot() -> void:
	if is_game_over:
		return
	score += 1
	spawn_interval_min -= spawn_interval_decrease_per_score
	spawn_interval_max -= spawn_interval_decrease_per_score
	fall_speed_min += fall_speed_increase_per_score
	fall_speed_max += fall_speed_increase_per_score
	_update_stats()

func _on_fruit_escaped() -> void:
	if is_game_over:
		return
	hp = maxi(hp - 1, 0)
	_update_stats()
	if hp == 0:
		_end_game()

func _end_game() -> void:
	is_game_over = true
	_clear_fruits()
	_final_score_label.text = "Score: %d" % score
	_game_over_screen.show()

func _clear_fruits() -> void:
	for fruit in _fruits.get_children():
		fruit.queue_free()

func _update_stats() -> void:
	_stats_label.text = "HP: %d    Score: %d" % [hp, score]
