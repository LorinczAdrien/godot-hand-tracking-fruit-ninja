extends RefCounted

class_name GestureRecognizer

# Turns a hand's landmark positions into one named gesture

enum Gesture { NONE, POINT, OPEN, V, PINCH }

enum FingerState { STRAIGHT, CURLED, BETWEEN }

# [tip, pip] landmark ids per finger, thumb excluded (it is the least reliable to track)
const FINGERS := [
	[Hand.Landmark.INDEX_TIP, Hand.Landmark.INDEX_PIP],
	[Hand.Landmark.MIDDLE_TIP, Hand.Landmark.MIDDLE_PIP],
	[Hand.Landmark.RING_TIP, Hand.Landmark.RING_PIP],
	[Hand.Landmark.PINKY_TIP, Hand.Landmark.PINKY_PIP],
]

# Finger states of each gesture, in FINGERS order: index, middle, ring, pinky
const GESTURE_PATTERNS := {
	Gesture.POINT: [FingerState.STRAIGHT, FingerState.CURLED, FingerState.CURLED, FingerState.CURLED],
	Gesture.OPEN: [FingerState.STRAIGHT, FingerState.STRAIGHT, FingerState.STRAIGHT, FingerState.STRAIGHT],
	Gesture.V: [FingerState.STRAIGHT, FingerState.STRAIGHT, FingerState.CURLED, FingerState.CURLED],
}

# A finger is straight when its tip is this much farther from the wrist than its pip joint
const STRAIGHT_RATIO: float = 1.2
# ... and curled when its tip is closer to the wrist than its pip joint
const CURLED_RATIO: float = 1.0

# Pinch: thumb and index fingertips closer than this, relative to the palm's size
const PINCH_RATIO: float = 0.3

# A different gesture must be seen for this long before it replaces the current one,
# so passing through a pose while changing gestures doesn't count
const HOLD_TIME: float = 0.1

var current: Gesture = Gesture.NONE

var _candidate: Gesture = Gesture.NONE
var _candidate_time: float = 0.0

# positions: landmark positions indexed by Hand.Landmark
func update(positions: Array[Vector3], delta: float) -> void:
	var detected := classify(positions)
	if detected == current:
		_candidate = current
		_candidate_time = 0.0
		return
	if detected != _candidate:
		_candidate = detected
		_candidate_time = 0.0
	_candidate_time += delta
	if _candidate_time >= HOLD_TIME:
		current = _candidate

# Forget the current gesture immediately, e.g. when the hand is lost
func reset() -> void:
	current = Gesture.NONE
	_candidate = Gesture.NONE
	_candidate_time = 0.0

static func classify(positions: Array[Vector3]) -> Gesture:
	if is_pinching(positions):
		return Gesture.PINCH
	var states := []
	for finger in FINGERS:
		states.append(finger_state(positions, finger))
	for gesture in GESTURE_PATTERNS:
		if GESTURE_PATTERNS[gesture] == states:
			return gesture
	return Gesture.NONE

# Thumb tip touching the index tip
static func is_pinching(positions: Array[Vector3]) -> bool:
	if finger_state(positions, FINGERS[0]) == FingerState.CURLED:
		return false
	var palm_size := positions[Hand.Landmark.WRIST].distance_to(positions[Hand.Landmark.MIDDLE_MCP])
	var gap := positions[Hand.Landmark.THUMB_TIP].distance_to(positions[Hand.Landmark.INDEX_TIP])
	return gap < palm_size * PINCH_RATIO

# Compares wrist->tip with wrist->pip: works whatever the hand's size or rotation
static func finger_state(positions: Array[Vector3], finger: Array) -> FingerState:
	var wrist := positions[Hand.Landmark.WRIST]
	var tip_dist := wrist.distance_to(positions[finger[0]])
	var pip_dist := wrist.distance_to(positions[finger[1]])
	var ratio := tip_dist / maxf(pip_dist, 0.001)
	if ratio >= STRAIGHT_RATIO:
		return FingerState.STRAIGHT
	if ratio <= CURLED_RATIO:
		return FingerState.CURLED
	return FingerState.BETWEEN
