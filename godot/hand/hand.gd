extends Node3D

class_name Hand

const NUM_LANDMARKS: int = 21
const HAND_SCALE: float = 30.0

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

# [tip, pip] landmark ids per finger, thumb excluded
const INDEX_FINGER := [Landmark.INDEX_TIP, Landmark.INDEX_PIP]
const OTHER_FINGERS := [
	[Landmark.MIDDLE_TIP, Landmark.MIDDLE_PIP],
	[Landmark.RING_TIP, Landmark.RING_PIP],
	[Landmark.PINKY_TIP, Landmark.PINKY_PIP],
]
const ALL_FINGERS := [
	[Landmark.INDEX_TIP, Landmark.INDEX_PIP],
	[Landmark.MIDDLE_TIP, Landmark.MIDDLE_PIP],
	[Landmark.RING_TIP, Landmark.RING_PIP],
	[Landmark.PINKY_TIP, Landmark.PINKY_PIP],
]

# Hand counts as lost if no data arrived for this long
const TRACKING_TIMEOUT_MS: int = 200

@export var fire_interval: float = 0.3

var landmark_sphere: PackedScene = preload("res://hand/hand_landmark.tscn")
var bullet: PackedScene = preload("res://bullet/bullet.tscn")

var hand_landmarks: Array[HandLandmark] = []
var hand_lines: Array[MeshInstance3D] = []

var _last_data_ms: int = -TRACKING_TIMEOUT_MS
var _fire_cooldown: float = 0.0

func _ready() -> void:
	_create_hand_landmark_spheres()
	_create_hand_lines()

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

func _process(delta: float) -> void:
	_update_hand_lines()

	# Shoot while pointing, at most once per fire_interval
	_fire_cooldown = max(0.0, _fire_cooldown - delta)
	if _fire_cooldown == 0.0 and is_tracked() and is_pointing():
		_shoot()
		_fire_cooldown = fire_interval

func is_tracked() -> bool:
	return Time.get_ticks_msec() - _last_data_ms < TRACKING_TIMEOUT_MS

# Only the index finger straight, middle, ring and pinky curled (thumb is ignored)
func is_pointing(straight_ratio: float = 1.2, curled_ratio: float = 1.0) -> bool:
	if _finger_ratio(INDEX_FINGER) < straight_ratio:
		return false
	for finger in OTHER_FINGERS:
		if _finger_ratio(finger) > curled_ratio:
			return false
	return true

# Index, middle, ring and pinky all straight (thumb is ignored)
func is_open(straight_ratio: float = 1.2) -> bool:
	for finger in ALL_FINGERS:
		if _finger_ratio(finger) < straight_ratio:
			return false
	return true

# Distance wrist->tip relative to wrist->pip
func _finger_ratio(finger: Array) -> float:
	var wrist = hand_landmarks[Landmark.WRIST].target
	var tip_dist = wrist.distance_to(hand_landmarks[finger[0]].target)
	var pip_dist = wrist.distance_to(hand_landmarks[finger[1]].target)
	return tip_dist / max(pip_dist, 0.001)

func _shoot() -> void:
	var tip = hand_landmarks[Landmark.INDEX_TIP].global_position
	var dir = tip - hand_landmarks[Landmark.INDEX_MCP].global_position
	dir.z = 0
	if dir.is_zero_approx():
		return
	dir = dir.normalized()
	var bullet_inst: Bullet = bullet.instantiate()
	add_child(bullet_inst)
	bullet_inst.direction = dir
	bullet_inst.global_position = tip
	# dir lies in the XY plane, so BACK is never parallel to it (UP would be when pointing up)
	bullet_inst.look_at(bullet_inst.global_position + dir, Vector3.BACK)

func _update_hand_lines() -> void:
	for i in HAND_LINES_MAPPING.size():
		var mapping = HAND_LINES_MAPPING[i]
		var p0 = hand_landmarks[mapping[0]].global_position
		var p1 = hand_landmarks[mapping[1]].global_position
		LineRenderer.edit_line(hand_lines[i], p0, p1)

func _update_hand_landmark(landmark_id: int, landmark_pos: Vector3) -> void:
	var lm = hand_landmarks[landmark_id]
	lm.target = landmark_pos

func parse_hand_landmarks_from_data(hand_data: Array) -> void:
	_last_data_ms = Time.get_ticks_msec()
	for lm_id in range(NUM_LANDMARKS):
		var lm_data = hand_data[lm_id]
		var pos_cam = Vector3(lm_data[0], lm_data[1], lm_data[2]) - Vector3.ONE * 0.5
		var pos_xyz = Vector3(-pos_cam[0], -pos_cam[1], pos_cam[2]) * HAND_SCALE
		pos_xyz.z += 16
		_update_hand_landmark(lm_id, pos_xyz)
