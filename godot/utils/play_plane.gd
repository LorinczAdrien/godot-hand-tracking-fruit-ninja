class_name PlayPlane

# The game is played on one plane at this depth: fruits, bullets and everything else that
# can collide are placed on it, so hits only depend on x and y.
# The hands are drawn in 3D around it (at about z = 1, see Hand.parse_hand_landmarks_from_data)
const Z: float = 1.0

# The point on the play plane that appears at the same place on screen as world_pos,
# e.g. to start a bullet "at the fingertip" when the fingertip is in front of or behind the plane
static func project(camera: Camera3D, world_pos: Vector3) -> Vector3:
	var from := camera.global_position
	var to_pos := world_pos - from
	if is_zero_approx(to_pos.z):
		return Vector3(world_pos.x, world_pos.y, Z)
	return from + to_pos * ((Z - from.z) / to_pos.z)
