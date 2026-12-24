extends Node3D

const WHEEL_CENTER := Vector3(-0.002, 0.846, -0.378)


func set_looks(driver: Vector2, navigator: Vector2) -> void:
	$Driver/Head.rotation.y = driver.x
	$Driver/Head.rotation.x = driver.y
	$Navigator/Head.rotation.y = navigator.x
	$Navigator/Head.rotation.x = navigator.y


func set_inertia(lean: float, air: float, impact: float, bump: float = 0.0) -> void:
	var load := clampf(impact, 0.0, 1.0)
	for seat: Node3D in [$Driver, $Navigator]:
		var head := seat.get_node("Head") as Node3D
		head.position = Vector3(-lean * 0.065, 1.25 + air * 0.035 + bump * 1.2 - load * 0.028, 0.25 - load * 0.045)
		head.rotation.z = lean * 0.13
		seat.get_node("Torso").rotation.z = lean * 0.055
		for side: String in ["L", "R"]:
			var belt := seat.get_node("Harness" + side) as MeshInstance3D
			belt.position.x = (-0.105 if side == "L" else 0.105) - lean * 0.012
			belt.position.y = 0.93 + bump * 0.35 - load * 0.008
			belt.rotation.z = deg_to_rad(10.0 if side == "L" else -10.0) + lean * 0.055


func set_steering(steer: float) -> void:
	var rotation := Basis(Vector3.BACK, -steer * 1.52)
	_pose_arm($Driver/ForearmL, $Driver/GloveL, Vector3(-0.22, 0.79, 0.08), WHEEL_CENTER + rotation * Vector3(-0.132, 0.065, 0))
	_pose_arm($Driver/ForearmR, $Driver/GloveR, Vector3(0.22, 0.79, 0.08), WHEEL_CENTER + rotation * Vector3(0.132, 0.065, 0))

func hold_book(clipboard: Transform3D, washer_reach := 0.0) -> void:
	var seat: Vector3 = $Navigator.position
	var left_grip := clipboard * Vector3(-0.18, -0.13, 0.025) - seat
	var right_grip := clipboard * Vector3(0.18, -0.13, 0.025) - seat
	left_grip = left_grip.lerp(Vector3(0.20, 0.884, -0.437) - seat, washer_reach)
	_pose_arm($Navigator/ForearmL, $Navigator/GloveL, Vector3(-0.22, 0.76, 0.13), left_grip)
	_pose_arm($Navigator/ForearmR, $Navigator/GloveR, Vector3(0.22, 0.76, 0.13), right_grip)


func _pose_arm(arm: MeshInstance3D, glove: MeshInstance3D, elbow: Vector3, grip: Vector3) -> void:
	glove.position = grip
	arm.position = elbow.lerp(grip, 0.5)
	var forearm := grip - elbow
	arm.basis = Basis.looking_at(forearm).scaled_local(Vector3(0.12, 0.12, forearm.length() + 0.06))
