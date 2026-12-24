extends SceneTree

## Run from the rally root after the 3D driver scene is integrated:
## $probe = (Resolve-Path .\checks\three_d_probe.gd).Path
## godot --headless --path game --script $probe

const Race = preload("res://race/race.gd")

const ROAD_TOKENS: Array[String] = ["road", "track", "дорог", "трасс"]
const CABIN_TOKENS: Array[String] = ["cabin", "cockpit", "interior", "salon", "кабин", "салон", "интерьер"]
const TURN_START := 217.0
const TURN_END := 305.0

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load("res://app/main.tscn") as PackedScene
	if packed == null:
		_fail("main.tscn could not be loaded")
		_finish()
		return

	var game := packed.instantiate()
	root.add_child(game)
	await process_frame
	if not game.has_method("_local") or not game.has_method("_physics_process"):
		_fail("main scene does not expose the local stage entry points")
		_finish()
		return

	game._local()
	game.set_physics_process(false)
	game.countdown = 0.0
	if is_instance_valid(game.count_label):
		game.count_label.hide()
	await process_frame
	await process_frame

	var driver: Node = game.driver
	var navigator: Node = game.book
	if not is_instance_valid(driver):
		_fail("local stage has no driver view")
		_finish()
		return
	if not is_instance_valid(navigator):
		_fail("local stage has no navigator view")
		_finish()
		return

	var driver_nodes: Array[Node] = []
	_collect_nodes(driver, driver_nodes)
	var viewports: Array[SubViewport] = []
	var cameras: Array[Camera3D] = []
	var meshes: Array[MeshInstance3D] = []
	for node in driver_nodes:
		if node is SubViewport:
			viewports.append(node as SubViewport)
		elif node is Camera3D:
			cameras.append(node as Camera3D)
		elif node is MeshInstance3D:
			meshes.append(node as MeshInstance3D)

	var active_viewport: SubViewport
	var active_camera: Camera3D
	for viewport in viewports:
		var viewport_camera := viewport.get_camera_3d()
		if viewport_camera != null and viewport_camera.current:
			active_viewport = viewport
			active_camera = viewport_camera
			break
	if active_camera == null:
		for camera in cameras:
			if camera.current:
				active_camera = camera
				active_viewport = camera.get_viewport() as SubViewport
				break
	_expect(active_viewport != null and active_camera != null and active_camera.current,
		"an active Camera3D is rendering in a driver SubViewport")

	var road_mesh := _find_semantic_mesh(meshes, ROAD_TOKENS)
	var cabin_mesh := _find_semantic_mesh(meshes, CABIN_TOKENS)
	_expect(road_mesh != null, "a road/track MeshInstance3D exists in the driver 3D view")
	_expect(cabin_mesh != null, "a cabin/cockpit MeshInstance3D exists in the driver 3D view")
	if road_mesh == null or cabin_mesh == null:
		print(_mesh_inventory(meshes))

	var navigator_nodes: Array[Node] = []
	_collect_nodes(navigator, navigator_nodes)
	var navigator_3d_nodes: PackedStringArray = []
	for node in navigator_nodes:
		if node is Camera3D or node is MeshInstance3D:
			navigator_3d_nodes.append(str(node.get_path()))
		elif node is SubViewport and (node as SubViewport).world_3d != null:
			navigator_3d_nodes.append(str(node.get_path()) + " (3D world)")
	_expect(navigator_3d_nodes.is_empty(),
		"the navigator view contains no 3D world" + ("; found " + ", ".join(navigator_3d_nodes) if not navigator_3d_nodes.is_empty() else ""))

	if active_camera != null and game.race != null:
		await _probe_camera_turn(game, driver, active_camera)

	game._open_menu()
	await create_timer(0.25).timeout
	_finish()


func _probe_camera_turn(game: Node, driver: Node, camera: Camera3D) -> void:
	var transform_at_turn_start: Transform3D
	var car_transform_at_turn_start: Transform3D
	var saw_turn := false
	var max_position_delta := 0.0
	var max_rotation_delta := 0.0
	var max_car_position_delta := 0.0
	var max_car_rotation_delta := 0.0
	var race = game.race

	# Advance the real race model through the first left bend. Feed each snapshot
	# through the driver's normal state-update method and allow one render frame.
	for _tick in range(500):
		var before: Dictionary = race.snapshot()
		var distance := float(before.get("distance", 0.0))
		if distance >= TURN_END:
			break
		var steer := clampf(Race.road_curvature(distance) / 0.032, -1.0, 1.0)
		race.advance(0.1, steer, false, false)
		var state: Dictionary = race.snapshot()
		driver.set_state(state)
		await process_frame
		distance = float(state.get("distance", 0.0))
		if distance >= TURN_START and distance <= TURN_END:
			var car_transform_value: Variant = state.get("car_transform")
			if not car_transform_value is Transform3D:
				_fail("race.snapshot() does not contain car_transform: Transform3D")
				break
			var car_transform: Transform3D = car_transform_value
			if not saw_turn:
				transform_at_turn_start = camera.global_transform
				car_transform_at_turn_start = car_transform
				saw_turn = true
			else:
				var current := camera.global_transform
				max_position_delta = maxf(max_position_delta, transform_at_turn_start.origin.distance_to(current.origin))
				var initial_rotation := transform_at_turn_start.basis.get_rotation_quaternion()
				var current_rotation := current.basis.get_rotation_quaternion()
				max_rotation_delta = maxf(max_rotation_delta, initial_rotation.angle_to(current_rotation))
				max_car_position_delta = maxf(max_car_position_delta,
					car_transform_at_turn_start.origin.distance_to(car_transform.origin))
				var initial_car_rotation := car_transform_at_turn_start.basis.get_rotation_quaternion()
				var current_car_rotation := car_transform.basis.get_rotation_quaternion()
				max_car_rotation_delta = maxf(max_car_rotation_delta,
					initial_car_rotation.angle_to(current_car_rotation))

	_expect(saw_turn, "the race simulation reached the first bend")
	_expect(max_position_delta > 0.1,
		"the Camera3D global position changes through the bend (observed %.3f m)" % max_position_delta)
	_expect(max_rotation_delta > deg_to_rad(0.5),
		"the Camera3D global orientation changes through the bend (observed %.2f°)" % rad_to_deg(max_rotation_delta))
	_expect(max_car_position_delta > 0.1,
		"the simulated car_transform position changes through the bend (observed %.3f m)" % max_car_position_delta)
	_expect(max_car_rotation_delta > deg_to_rad(0.5),
		"the simulated car_transform orientation changes through the bend (observed %.2f°)" % rad_to_deg(max_car_rotation_delta))


func _find_semantic_mesh(meshes: Array[MeshInstance3D], tokens: Array[String]) -> MeshInstance3D:
	for mesh in meshes:
		var description := _node_description(mesh).to_lower()
		for token in tokens:
			if description.contains(token):
				return mesh
	return null


func _node_description(node: Node) -> String:
	var parts := PackedStringArray([str(node.name), str(node.get_path())])
	for group in node.get_groups():
		parts.append(str(group))
	if node.has_meta("qa_role"):
		parts.append(str(node.get_meta("qa_role")))
	return " ".join(parts)


func _mesh_inventory(meshes: Array[MeshInstance3D]) -> String:
	var names := PackedStringArray()
	for mesh in meshes:
		names.append(str(mesh.get_path()))
	return "; meshes found: " + (", ".join(names) if not names.is_empty() else "none")


func _collect_nodes(node: Node, result: Array[Node]) -> void:
	result.append(node)
	for child in node.get_children():
		_collect_nodes(child, result)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_fail(message)


func _fail(message: String) -> void:
	_failures.append(message)
	printerr("FAIL: ", message)


func _finish() -> void:
	if _failures.is_empty():
		print("THREE_D_PROBE_PASS")
		quit(0)
	else:
		printerr("THREE_D_PROBE_FAIL: ", _failures.size(), " assertion(s)")
		quit(1)
