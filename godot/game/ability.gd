extends RefCounted

class_name Ability

# A gesture-triggered ability: ready -> active -> cooldown -> ready.
# It starts once its pose has been held for hold_time, stays active for duration
# (or until the pose is released, if ends_on_release), then recharges for cooldown.

signal started
signal ended

var duration: float
var cooldown: float
var hold_time: float
var ends_on_release: bool

# Seconds left of the active phase, of the cooldown, and how long the pose has been held while ready
var active_left: float = 0.0
var cooldown_left: float = 0.0
var _pose_held: float = 0.0

func _init(p_duration: float, p_cooldown: float, p_hold_time: float = 0.0, p_ends_on_release: bool = false) -> void:
	duration = p_duration
	cooldown = p_cooldown
	hold_time = p_hold_time
	ends_on_release = p_ends_on_release

func is_active() -> bool:
	return active_left > 0.0

func is_recharging() -> bool:
	return cooldown_left > 0.0

# pose: whether the triggering pose is shown this frame
func update(delta: float, pose: bool) -> void:
	if active_left > 0.0:
		active_left -= delta
		if active_left <= 0.0 or (ends_on_release and not pose):
			active_left = 0.0
			cooldown_left = cooldown
			ended.emit()
	elif cooldown_left > 0.0:
		cooldown_left = maxf(cooldown_left - delta, 0.0)
	else:
		_pose_held = _pose_held + delta if pose else 0.0
		if pose and _pose_held >= hold_time:
			_pose_held = 0.0
			active_left = duration
			started.emit()

func reset() -> void:
	active_left = 0.0
	cooldown_left = 0.0
	_pose_held = 0.0

# For a progress bar, 0..1: time left while active, recharge progress during cooldown, full when ready
func bar_value() -> float:
	if is_active():
		return active_left / duration
	if is_recharging():
		return 1.0 - cooldown_left / cooldown
	return 1.0
