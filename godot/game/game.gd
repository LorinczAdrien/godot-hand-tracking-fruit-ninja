extends Node3D

class_name Game

const FRUIT_SCENE: PackedScene = preload("res://fruit/fruit.tscn")

# Thickness of the laser beam; fruits it touches are cut
const LASER_THICKNESS: float = 0.4
# A pinch grabs a bomb whose center is closer than this to the pinch point
const GRAB_DISTANCE: float = 2.5

@export var max_hp: int = 10
# Difficulty at score 0; it grows with the score (see _next_spawn_interval and _next_fall_speed)
@export var spawn_interval_min: float = 0.8
@export var spawn_interval_max: float = 1.6
@export var spawn_interval_decrease_per_score: float = 0.01
# The spawn interval never gets shorter than this
@export var spawn_interval_lowest: float = 0.3
@export var fall_speed_min: float = 4.0
@export var fall_speed_max: float = 8.0
@export var fall_speed_increase_per_score: float = 0.1
# Chance that a spawn is a bomb instead of a fruit, and the HP lost when a bomb falls through the bottom
@export var bomb_chance: float = 0.15
@export var bomb_damage: int = 3
# How long a bomb must be pinched to defuse it
@export var bomb_hold_time: float = 0.3

@export var hand_tracking: HandTracking
# Time stop: both hands open for time_stop_hold seconds freezes the fruits
@export var time_stop_duration: float = 3.0
@export var time_stop_cooldown: float = 15.0
@export var time_stop_hold: float = 0.3
# Laser: both hands in a V (index and middle finger out) connects them with a beam that cuts fruits,
# for as long as the pose is held, at most laser_max_duration seconds
@export var laser_max_duration: float = 3.0
@export var laser_cooldown: float = 10.0

@onready var _stats_label: Label = $HUD/Stats
@onready var _time_stop_label: Label = $HUD/TimeStop/Label
@onready var _time_stop_bar: ProgressBar = $HUD/TimeStop/Bar
@onready var _laser_label: Label = $HUD/Laser/Label
@onready var _laser_bar: ProgressBar = $HUD/Laser/Bar
@onready var _game_over_screen: Control = $HUD/GameOver
@onready var _final_score_label: Label = $HUD/GameOver/Panel/Margin/VBox/FinalScore
@onready var _restart_button: Button = $HUD/GameOver/Panel/Margin/VBox/Restart

var hp: int
var score: int
var is_game_over: bool = false

var _fruits: Node3D
var _bombs: Node3D
var _spawn_timer: float = 0.0

# Per hand, while it pinches a bomb: the bomb, and how long it has been held
var _held_bombs: Dictionary[Hand, Bomb] = {}
var _hold_time: Dictionary[Hand, float] = {}

var _time_stop: Ability
var _laser: Ability
var _laser_beam: MeshInstance3D

func _ready() -> void:
	_fruits = Node3D.new()
	_fruits.name = "Fruits"
	add_child(_fruits)
	_bombs = Node3D.new()
	_bombs.name = "Bombs"
	add_child(_bombs)

	_time_stop = Ability.new(time_stop_duration, time_stop_cooldown, time_stop_hold)
	_time_stop.started.connect(_set_fruits_frozen.bind(true))
	_time_stop.ended.connect(_set_fruits_frozen.bind(false))
	_laser = Ability.new(laser_max_duration, laser_cooldown, 0.0, true)
	_create_laser_beam()

	_restart_button.pressed.connect(start_game)
	start_game()

func start_game() -> void:
	_clear_objects()
	hp = max_hp
	score = 0
	is_game_over = false
	_spawn_timer = 0.0
	_time_stop.reset()
	_laser.reset()
	_laser_beam.hide()
	_game_over_screen.hide()
	_update_stats()
	_update_ability_bars()

func _process(delta: float) -> void:
	if is_game_over:
		return
	_time_stop.update(delta, _both_hands_show(GestureRecognizer.Gesture.OPEN))
	_laser.update(delta, _both_hands_show(GestureRecognizer.Gesture.V))
	_update_laser_beam()
	_update_ability_bars()
	_update_grabbing(delta)
	# No new fruits or bombs while time is stopped
	if _time_stop.is_active():
		return
	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		if randf() < bomb_chance:
			_spawn_bomb()
		else:
			_spawn_fruit()
		_spawn_timer = _next_spawn_interval()

func _spawn_fruit() -> void:
	var corners := _play_area_corners()
	var top_left: Vector3 = corners[0]
	var bottom_right: Vector3 = corners[1]

	var fruit: Fruit = FRUIT_SCENE.instantiate()
	_fruits.add_child(fruit)
	# Start just above the top edge, fully inside the screen horizontally
	var x = randf_range(top_left.x + Fruit.RADIUS, bottom_right.x - Fruit.RADIUS)
	fruit.global_position = Vector3(x, top_left.y + Fruit.RADIUS, PlayPlane.Z)
	fruit.velocity = Vector3.DOWN * _next_fall_speed()
	fruit.bottom_y = bottom_right.y
	fruit.destroyed.connect(_on_fruit_destroyed)
	fruit.escaped.connect(_on_fruit_escaped)

func _spawn_bomb() -> void:
	var corners := _play_area_corners()
	var top_left: Vector3 = corners[0]
	var bottom_right: Vector3 = corners[1]

	var bomb := Bomb.new()
	_bombs.add_child(bomb)
	# Start just above the top edge, fully inside the middle of the screen (outside the side margins)
	var margin := (bottom_right.x - top_left.x) * 0.2 + Bomb.RADIUS
	var x = randf_range(top_left.x + margin, bottom_right.x - margin)
	bomb.global_position = Vector3(x, top_left.y + Bomb.RADIUS, PlayPlane.Z)
	bomb.velocity = Vector3.DOWN * _next_fall_speed()
	bomb.bottom_y = bottom_right.y
	bomb.frozen = _time_stop.is_active()
	bomb.fell.connect(_lose_hp.bind(bomb_damage))

# Difficulty is derived from the score, so it starts over when the score is reset
func _next_spawn_interval() -> float:
	var decrease := score * spawn_interval_decrease_per_score
	var low := maxf(spawn_interval_min - decrease, spawn_interval_lowest)
	var high := maxf(spawn_interval_max - decrease, spawn_interval_lowest)
	return randf_range(low, high)

func _next_fall_speed() -> float:
	var increase := score * fall_speed_increase_per_score
	return randf_range(fall_speed_min + increase, fall_speed_max + increase)

# Both hands are tracked and show this gesture (a lost hand has no gesture)
func _both_hands_show(gesture: GestureRecognizer.Gesture) -> bool:
	if hand_tracking == null:
		return false
	for hand: Hand in [hand_tracking.left_hand, hand_tracking.right_hand]:
		if hand == null or hand.gesture != gesture:
			return false
	return true

func _set_fruits_frozen(frozen: bool) -> void:
	for fruit: Fruit in _fruits.get_children():
		fruit.frozen = frozen
	for bomb: Bomb in _bombs.get_children():
		bomb.frozen = frozen

# A pinching hand grabs the nearest free bomb in reach; held for bomb_hold_time, the bomb is defused.
# Letting go earlier releases it and it keeps falling
func _update_grabbing(delta: float) -> void:
	if hand_tracking == null:
		return
	for hand: Hand in [hand_tracking.left_hand, hand_tracking.right_hand]:
		if hand == null:
			continue
		var bomb: Bomb = _held_bombs.get(hand)

		if hand.gesture != GestureRecognizer.Gesture.PINCH:
			if bomb != null:
				bomb.held = false
			_held_bombs.erase(hand)
			_hold_time.erase(hand)
			continue

		if bomb == null:
			bomb = _free_bomb_near(_pinch_point(hand))
			if bomb == null:
				continue
			bomb.held = true
			_held_bombs[hand] = bomb
			_hold_time[hand] = 0.0

		_hold_time[hand] += delta
		if _hold_time[hand] >= bomb_hold_time:
			bomb.defuse()
			_held_bombs.erase(hand)
			_hold_time.erase(hand)

# Between the thumb and index fingertips, on the play plane where it appears on screen
func _pinch_point(hand: Hand) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var thumb_tip := hand.hand_landmarks[Hand.Landmark.THUMB_TIP].global_position
	var index_tip := hand.hand_landmarks[Hand.Landmark.INDEX_TIP].global_position
	return PlayPlane.project(camera, (thumb_tip + index_tip) / 2.0)

func _free_bomb_near(point: Vector3) -> Bomb:
	var nearest: Bomb = null
	var nearest_distance := GRAB_DISTANCE
	for bomb: Bomb in _bombs.get_children():
		var distance := bomb.global_position.distance_to(point)
		if not bomb.held and not bomb.is_queued_for_deletion() and distance < nearest_distance:
			nearest = bomb
			nearest_distance = distance
	return nearest

func _create_laser_beam() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(1.0, 0.25, 0.2)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, LASER_THICKNESS, LASER_THICKNESS)
	mesh.material = material
	_laser_beam = MeshInstance3D.new()
	_laser_beam.mesh = mesh
	_laser_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser_beam.visible = false
	add_child(_laser_beam)

func _update_laser_beam() -> void:
	_laser_beam.visible = _laser.is_active()
	if not _laser.is_active():
		return
	var a := _laser_end(hand_tracking.left_hand)
	var b := _laser_end(hand_tracking.right_hand)
	# Stretch the unit box along x from a to b
	var along := b - a
	var beam_basis := Basis(Vector3.BACK, atan2(along.y, along.x)) * Basis.from_scale(Vector3(maxf(along.length(), 0.001), 1.0, 1.0))
	_laser_beam.global_transform = Transform3D(beam_basis, (a + b) / 2.0)

	for fruit: Fruit in _fruits.get_children():
		var closest := Geometry3D.get_closest_point_to_segment(fruit.global_position, a, b)
		if fruit.global_position.distance_to(closest) <= Fruit.RADIUS + LASER_THICKNESS / 2.0:
			fruit.destroy()

# Between the index and middle fingertips, on the play plane where it appears on screen
func _laser_end(hand: Hand) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	var index_tip := hand.hand_landmarks[Hand.Landmark.INDEX_TIP].global_position
	var middle_tip := hand.hand_landmarks[Hand.Landmark.MIDDLE_TIP].global_position
	return PlayPlane.project(camera, (index_tip + middle_tip) / 2.0)

func _update_ability_bars() -> void:
	_update_ability_bar(_time_stop, _time_stop_label, _time_stop_bar,
		"Time stopped", "Time stop: recharging", "Time stop: ready (show both open hands)")
	_update_ability_bar(_laser, _laser_label, _laser_bar,
		"Laser active", "Laser: recharging", "Laser: ready (V with both hands)")

func _update_ability_bar(ability: Ability, label: Label, bar: ProgressBar, active_text: String, recharging_text: String, ready_text: String) -> void:
	if ability.is_active():
		label.text = active_text
	elif ability.is_recharging():
		label.text = recharging_text
	else:
		label.text = ready_text
	bar.value = ability.bar_value()

# World positions of the screen's top-left and bottom-right corners on the play plane
func _play_area_corners() -> Array:
	var camera := get_viewport().get_camera_3d()
	var depth := camera.global_position.z - PlayPlane.Z
	var screen_size := get_viewport().get_visible_rect().size
	return [camera.project_position(Vector2.ZERO, depth), camera.project_position(screen_size, depth)]

func _on_fruit_destroyed() -> void:
	if is_game_over:
		return
	score += 1
	_update_stats()

func _on_fruit_escaped() -> void:
	_lose_hp(1)

func _lose_hp(amount: int) -> void:
	if is_game_over:
		return
	hp = maxi(hp - amount, 0)
	_update_stats()
	if hp == 0:
		_end_game()

func _end_game() -> void:
	is_game_over = true
	_clear_objects()
	_laser_beam.hide()
	_final_score_label.text = "Score: %d" % score
	_game_over_screen.show()

func _clear_objects() -> void:
	for node in _fruits.get_children() + _bombs.get_children():
		node.queue_free()
	_held_bombs.clear()
	_hold_time.clear()

func _update_stats() -> void:
	_stats_label.text = "HP: %d    Score: %d" % [hp, score]
