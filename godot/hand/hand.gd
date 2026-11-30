extends Node3D

class_name Hand

const NUM_LANDMARKS: int = 21
const CAMERA_IMAGE_SIZE := Vector2(640, 480)

# MediaPipe's hand landmarks
# Per finger from the palm outwards: MCP (knuckle), PIP (middle joint), DIP, TIP; the thumb has CMC, MCP, IP, TIP
enum Landmark {
	WRIST = 0,
	THUMB_CMC = 1, THUMB_MCP = 2, THUMB_IP = 3, THUMB_TIP = 4,
	INDEX_MCP = 5, INDEX_PIP = 6, INDEX_DIP = 7, INDEX_TIP = 8,
	MIDDLE_MCP = 9, MIDDLE_PIP = 10, MIDDLE_DIP = 11, MIDDLE_TIP = 12,
	RING_MCP = 13, RING_PIP = 14, RING_DIP = 15, RING_TIP = 16,
	PINKY_MCP = 17, PINKY_PIP = 18, PINKY_DIP = 19, PINKY_TIP = 20,
}

const HAND_LINES_MAPPING = [
	# Thumb
	[Landmark.WRIST, Landmark.THUMB_CMC], [Landmark.THUMB_CMC, Landmark.THUMB_MCP],
	[Landmark.THUMB_MCP, Landmark.THUMB_IP], [Landmark.THUMB_IP, Landmark.THUMB_TIP],
	# Index Finger
	[Landmark.WRIST, Landmark.INDEX_MCP], [Landmark.INDEX_MCP, Landmark.INDEX_PIP],
	[Landmark.INDEX_PIP, Landmark.INDEX_DIP], [Landmark.INDEX_DIP, Landmark.INDEX_TIP],
	# Middle Finger
	[Landmark.INDEX_MCP, Landmark.MIDDLE_MCP], [Landmark.MIDDLE_MCP, Landmark.MIDDLE_PIP],
	[Landmark.MIDDLE_PIP, Landmark.MIDDLE_DIP], [Landmark.MIDDLE_DIP, Landmark.MIDDLE_TIP],
	# Ring Finger
	[Landmark.MIDDLE_MCP, Landmark.RING_MCP], [Landmark.RING_MCP, Landmark.RING_PIP],
	[Landmark.RING_PIP, Landmark.RING_DIP], [Landmark.RING_DIP, Landmark.RING_TIP],
	# Pinky
	[Landmark.WRIST, Landmark.PINKY_MCP], [Landmark.RING_MCP, Landmark.PINKY_MCP],
	[Landmark.PINKY_MCP, Landmark.PINKY_PIP], [Landmark.PINKY_PIP, Landmark.PINKY_DIP],
	[Landmark.PINKY_DIP, Landmark.PINKY_TIP],
]

# Hand counts as lost if no data arrived for this long
const TRACKING_TIMEOUT_MS: int = 200

@export var fire_interval: float = 0.4
# Each hand has its own ammo: a shot costs one, and it slowly refills
@export var max_ammo: int = 10
@export var ammo_per_second: float = 1.0
# Show the recognized gesture's name under the hand
@export var show_gesture_label: bool = true

const AMMO_COLOR: Color = Color.WHITE
const NO_AMMO_COLOR: Color = Color(1.0, 0.3, 0.25)

var landmark_sphere: PackedScene = preload("res://hand/hand_landmark.tscn")
var bullet: PackedScene = preload("res://bullet/bullet.tscn")

var hand_landmarks: Array[HandLandmark] = []
var hand_lines: Array[MeshInstance3D] = []

var gesture: GestureRecognizer.Gesture:
	get:
		return _gestures.current

# Fractional while refilling; a shot needs at least one whole bullet
var ammo: float

var _gestures := GestureRecognizer.new()
var _gesture_label: Label3D
var _ammo_label: Label3D

var _last_data_ms: int = -TRACKING_TIMEOUT_MS
var _fire_cooldown: float = 0.0

func _ready() -> void:
	ammo = max_ammo
	_create_hand_landmark_spheres()
	_create_hand_lines()
	_gesture_label = _create_label()
	_ammo_label = _create_label()

func _create_hand_landmark_spheres() -> void:
	for i in range(NUM_LANDMARKS):
		var landmark_instance = landmark_sphere.instantiate() as HandLandmark
		landmark_instance.from_landmark_id(i)
		add_child(landmark_instance)
		hand_landmarks.append(landmark_instance)

func _create_hand_lines() -> void:
	for i in HAND_LINES_MAPPING.size():
		var line_instance := MeshInstance3D.new()
		add_child(line_instance)
		hand_lines.append(line_instance)

func _create_label() -> Label3D:
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.02
	label.font_size = 48
	label.outline_size = 16
	add_child(label)
	return label

func _process(delta: float) -> void:
	_update_hand_lines()

	# Gestures use the latest tracked (unsmoothed) positions
	if is_tracked():
		_gestures.update(_landmark_targets(), delta)
	else:
		_gestures.reset()
	_update_gesture_label()

	ammo = minf(ammo + ammo_per_second * delta, max_ammo)
	# Shoot while pointing, at most once per fire_interval, while there is ammo
	_fire_cooldown = max(0.0, _fire_cooldown - delta)
	if _fire_cooldown == 0.0 and gesture == GestureRecognizer.Gesture.POINT and ammo >= 1.0 and _shoot():
		ammo -= 1.0
		_fire_cooldown = fire_interval
	_update_ammo_label()

func is_tracked() -> bool:
	return Time.get_ticks_msec() - _last_data_ms < TRACKING_TIMEOUT_MS

func _landmark_targets() -> Array[Vector3]:
	var targets: Array[Vector3] = []
	for landmark in hand_landmarks:
		targets.append(landmark.target)
	return targets

func _update_gesture_label() -> void:
	var visible_gesture := show_gesture_label and gesture != GestureRecognizer.Gesture.NONE
	_gesture_label.visible = visible_gesture
	if visible_gesture:
		_gesture_label.text = GestureRecognizer.Gesture.keys()[gesture]
		_gesture_label.global_position = hand_landmarks[Landmark.WRIST].global_position + Vector3.DOWN * 2.7

# Just under the wrist, while the hand is tracked; red when empty
func _update_ammo_label() -> void:
	_ammo_label.visible = is_tracked()
	if _ammo_label.visible:
		_ammo_label.text = "Ammo %d/%d" % [floori(ammo), max_ammo]
		_ammo_label.modulate = AMMO_COLOR if ammo >= 1.0 else NO_AMMO_COLOR
		_ammo_label.global_position = hand_landmarks[Landmark.WRIST].global_position + Vector3.DOWN * 1.5

# Returns whether a bullet was fired
func _shoot() -> bool:
	# Start and aim on the play plane, where the finger appears to be on screen
	var camera := get_viewport().get_camera_3d()
	var tip := PlayPlane.project(camera, hand_landmarks[Landmark.INDEX_TIP].global_position)
	var knuckle := PlayPlane.project(camera, hand_landmarks[Landmark.INDEX_MCP].global_position)
	var dir := tip - knuckle
	if dir.is_zero_approx():
		return false
	dir = dir.normalized()
	var bullet_inst: Bullet = bullet.instantiate()
	add_child(bullet_inst)
	bullet_inst.direction = dir
	bullet_inst.global_position = tip
	# dir lies in the XY plane, so BACK is never parallel to it (UP would be when pointing up)
	bullet_inst.look_at(bullet_inst.global_position + dir, Vector3.BACK)
	return true

func _update_hand_lines() -> void:
	for i in HAND_LINES_MAPPING.size():
		var mapping = HAND_LINES_MAPPING[i]
		var p0 = hand_landmarks[mapping[0]].global_position
		var p1 = hand_landmarks[mapping[1]].global_position
		LineRenderer.edit_line(hand_lines[i], p0, p1)

func _update_hand_landmark(landmark_id: int, landmark_pos: Vector3) -> void:
	var lm = hand_landmarks[landmark_id]
	lm.target = landmark_pos

# hand_data: MediaPipe landmarks, x and y normalized to 0..1 over the camera image
func parse_hand_landmarks_from_data(hand_data: Array) -> void:
	_last_data_ms = Time.get_ticks_msec()
	var camera := get_viewport().get_camera_3d()
	var screen_size := get_viewport().get_visible_rect().size
	# Fit the camera image to the screen
	var image_on_screen := CAMERA_IMAGE_SIZE * maxf(screen_size.x / CAMERA_IMAGE_SIZE.x, screen_size.y / CAMERA_IMAGE_SIZE.y)
	var play_depth := camera.global_position.z - PlayPlane.Z
	var world_per_pixel := camera.project_position(Vector2.RIGHT, play_depth).x - camera.project_position(Vector2.ZERO, play_depth).x
	var depth_scale := image_on_screen.x * world_per_pixel
	
	for lm_id in range(NUM_LANDMARKS):
		var lm_data = hand_data[lm_id]
		# x is mirrored, so the virtual hand moves like a mirror image
		var screen_pos: Vector2 = screen_size / 2.0 + Vector2(0.5 - lm_data[0], lm_data[1] - 0.5) * image_on_screen
		var z: float = PlayPlane.Z + lm_data[2] * depth_scale
		# The point at that depth which appears at screen_pos
		_update_hand_landmark(lm_id, camera.project_position(screen_pos, camera.global_position.z - z))
