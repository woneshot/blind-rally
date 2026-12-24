extends SceneTree

const LOG_TIMEOUT := 12000
const FACE_DRIVER := Vector2(PI * 0.5, 0.0)
const FACE_NAVIGATOR := Vector2(-PI * 0.5, 0.0)
const Catalog = preload("res://stages/stage_catalog.gd")

var game
var role := "local"
var signal_path := ""
var stage_id := 0
var wait_from := 0
var saw_look := false
var saw_roadbook := false
var look_started := 0


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "local"
	if role == "host" and args.size() > 1:
		if args.size() > 2:
			signal_path = String(args[1])
			stage_id = int(args[2])
		elif String(args[1]).is_valid_int():
			stage_id = int(args[1])
		else:
			signal_path = String(args[1])
	elif args.size() > 1:
		stage_id = int(args[1])
	Catalog.select_stage(stage_id)
	game = load("res://app/main.tscn").instantiate()
	root.add_child(game)
	match role:
		"host":
			game.menu.host_requested.emit()
			if not signal_path.is_empty():
				var ready := FileAccess.open(signal_path, FileAccess.WRITE)
				ready.store_line("ready")
				ready.close()
		"guest": game.menu.join_requested.emit("127.0.0.1")
		"local":
			game.menu.local_requested.emit()
			await process_frame
			await _probe_local()
	wait_from = Time.get_ticks_msec()


func _process(_delta: float) -> bool:
	if game == null or role == "local":
		return false
	if wait_from > 0 and Time.get_ticks_msec() - wait_from > LOG_TIMEOUT:
		return _finish(false, "peer timed out")
	if role == "host" and saw_roadbook and game.phase == game.Phase.MENU:
		return _finish(true, "host saw navigator make eye contact and return to paper")
	if game.phase != game.Phase.STAGE:
		return false
	if role == "host":
		game.driver_look = FACE_NAVIGATOR
		if _look_is(game.cabin_view.crew.get_node("Navigator/Head"), FACE_DRIVER):
			saw_look = true
		if saw_look and _look_is(game.cabin_view.crew.get_node("Navigator/Head"), game.NAVIGATOR_REST):
			saw_roadbook = true
	else:
		var hold_done := saw_look and Time.get_ticks_msec() - look_started >= 400
		game.navigator_look = game.NAVIGATOR_REST if hold_done else FACE_DRIVER
		if _look_is(game.cabin_view.crew.get_node("Driver/Head"), FACE_NAVIGATOR):
			if not saw_look and _look_is(game.cabin_view.crew.get_node("Navigator/Head"), FACE_DRIVER):
				saw_look = true
				look_started = Time.get_ticks_msec()
		if saw_look and _look_is(game.cabin_view.crew.get_node("Navigator/Head"), game.NAVIGATOR_REST) and game.replica_pose.origin.length() > 0.20:
			# Give the last navigator angle several packets before disconnecting.
			if not saw_roadbook:
				saw_roadbook = true
				create_timer(0.4).timeout.connect(_finish.bind(true, "guest saw driver and moving cabin, then returned to paper"))
	return false


func _probe_local() -> void:
	var view = game.cabin_view
	var driver: Camera3D = view.camera
	var navigator: Camera3D = view.navigator_camera
	if driver.get_world_3d() != navigator.get_world_3d():
		_finish(false, "split views use different worlds")
		return
	var book: Node3D = view.car.get_node("Roadbook")
	if not book.has_node("Sheets") or book.get_node("MapSurface").get_child_count() != 1:
		_finish(false, "cabin is missing the physical page or navigator printout")
		return
	var map_mesh: MeshInstance3D = book.get_node("MapSurface/LiveMap")
	if (driver.cull_mask & map_mesh.layers) == 0 or (navigator.cull_mask & map_mesh.layers) == 0:
		_finish(false, "dynamic printout is not visible to both seats")
		return
	if navigator.global_basis.z.y < 0.25 or driver.global_basis.z.y > 0.17:
		_finish(false, "wrong rest angle")
		return
	game.driver_look = FACE_NAVIGATOR
	game.navigator_look = FACE_DRIVER
	await physics_frame
	await physics_frame
	var to_passenger := (navigator.global_position - driver.global_position).normalized()
	_finish(
		(-driver.global_basis.z).dot(to_passenger) > 0.94
		and navigator.global_basis.z.dot(to_passenger) > 0.94
		and _look_is(view.crew.get_node("Driver/Head"), FACE_NAVIGATOR)
		and _look_is(view.crew.get_node("Navigator/Head"), FACE_DRIVER),
		"both heads and cameras look at each other in the same world"
	)


func _look_is(head: Node3D, expected: Vector2) -> bool:
	return absf(head.rotation.y - expected.x) < 0.06 and absf(head.rotation.x - expected.y) < 0.06


func _finish(passed: bool, details: String) -> bool:
	print("CREW ", "PASS" if passed else "FAIL", " ", role, " ", details)
	if game != null:
		game._open_menu()
	quit(0 if passed else 1)
	return true
