extends SceneTree

const STEP := 1.0 / 60.0
const Catalog = preload("res://stages/stage_catalog.gd")
var game
var role := "local"
var signal_path := ""
var stage_id := 0
var started := 0
var stage_started := 0
var tried_closed := false
var tried_open := false
var received_wash := false


func _initialize() -> void:
	call_deferred("_start")


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if not args.is_empty() else "local"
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
	started = Time.get_ticks_msec()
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
			game.set_physics_process(false)
			await process_frame
			_run_local()


func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	game._input(event)


func _run_local() -> void:
	game.countdown = 0.0
	_press(KEY_ENTER)
	game._physics_process(STEP)
	if not _check(game.race.snapshot().fluid == 100.0, "looking down must not fire washer"):
		return
	game.navigator_look = Vector2(1.5, 0.05)
	_press(KEY_ENTER)
	game._physics_process(STEP)
	if not _check(game.race.snapshot().fluid == 100.0, "looking sideways must not fire washer"):
		return
	game.navigator_look = Vector2.ZERO
	_press(KEY_ENTER)
	game._physics_process(STEP)
	if not _check(game.race.snapshot().fluid == 84.0, "navigator forward should use one wash"):
		return
	_press(KEY_W)
	game._physics_process(STEP)
	var start: Dictionary = game.race.snapshot()
	if not _check(start.fluid == 84.0 and start.boost > 2.45, "driver W must only boost"):
		return
	for frame in range(157):
		game._physics_process(STEP)
	_press(KEY_W)
	game._physics_process(STEP)
	var end: Dictionary = game.race.snapshot()
	_finish(end.boost == 0.0 and end.boost_cooldown > 0.0, "2.5-second boost and cooldown")


func _process(_delta: float) -> bool:
	if game == null or role == "local":
		return false
	var now := Time.get_ticks_msec()
	if now - started > 14000:
		return _finish(false, "network action timeout")
	if role == "host" and received_wash and game.phase == game.Phase.MENU:
		return _finish(true, "guest authorized wash without remote boost")
	if game.phase != game.Phase.STAGE or game.countdown > 0.0:
		return false
	if stage_started == 0:
		stage_started = now
	if role == "host":
		var state: Dictionary = game.race.snapshot()
		if now - stage_started < 600 and state.fluid < 100.0:
			return _finish(false, "host allowed wash while guest read paper")
		# The host has no navigator book node; accepted fluid consumption is the
		# authoritative signal that the guest looked up and sent a valid wash.
		if state.fluid == 84.0:
			received_wash = true
	else:
		if not tried_closed:
			_press(KEY_ENTER)
			_press(KEY_W)
			tried_closed = true
		if now - stage_started > 780 and not tried_open:
			game.navigator_look = Vector2.ZERO
			_press(KEY_ENTER)
			tried_open = true
		if tried_open and float(game.replica_state.get("fluid", 100.0)) == 84.0 and game.roadbook._target_m > 12.0:
			return _finish(float(game.replica_state.boost) == 0.0, "raised glance sent one wash; guest W ignored")
	return false


func _check(ok: bool, description: String) -> bool:
	if not ok:
		_finish(false, description)
	return ok


func _finish(ok: bool, description: String) -> bool:
	print("SEATS ", "PASS" if ok else "FAIL", " ", role, " ", description)
	if game != null:
		game._open_menu()
	quit(0 if ok else 1)
	return true
