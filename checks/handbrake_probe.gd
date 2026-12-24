extends SceneTree

## Handbrake seat isolation probe.
##
## From the rally root (PowerShell):
## $probe = (Resolve-Path .\checks\handbrake_probe.gd).Path
## godot --headless --path game --script $probe -- local
## godot --headless --path game --script $probe -- local --test-navigator-handbrake
## godot --headless --path game --script $probe -- host
## godot --headless --path game --script $probe -- guest
##
## For the test mode, pass --test-navigator-handbrake to BOTH host and guest.
## The host checks that only the navigator can move the handbrake; the guest
## just holds SPACE during its window. The guest quits after the host so the
## host can observe the press before the connection closes.

const DT := 1.0 / 60.0
const FLAG := "--test-navigator-handbrake"
const Catalog = preload("res://stages/stage_catalog.gd")

var game
var role := "local"
var navigator_mode := false
var stage_id := 0
var started := 0
var stage_started := 0
var stage_ready := false
var host_space_down := false
var guest_space_down := false
var saw_host := false
var saw_guest := false
var failures: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = String(args[0]) if not args.is_empty() else "local"
	navigator_mode = FLAG in args
	for arg: String in args:
		if arg.is_valid_int():
			stage_id = int(arg)
	Catalog.select_stage(stage_id)
	call_deferred("_start")


func _start() -> void:
	game = load("res://app/main.tscn").instantiate()
	root.add_child(game)
	started = Time.get_ticks_msec()
	match role:
		"local":
			game.menu.local_requested.emit()
			game.set_physics_process(false)
			await process_frame
			_run_local()
		"host":
			game.menu.host_requested.emit()
		"guest":
			game.menu.join_requested.emit("127.0.0.1")
		_:
			_finish(false, "role must be local, host, or guest")


func _run_local() -> void:
	game.countdown = 0.0
	if not _expect(_toggle_matches(), "main exposes and parses the handbrake toggle"):
		_finish(false, "local toggle")
		return
	_space(true)
	await process_frame
	game._physics_process(DT)
	var held := bool(game.race.snapshot().handbrake)
	_space(false)
	await process_frame
	game._physics_process(DT)
	var released := bool(game.race.snapshot().handbrake)
	_expect(held, "SPACE applies the handbrake in %s mode" % _mode_name())
	_expect(not released, "the handbrake releases with SPACE in %s mode" % _mode_name())
	_finish(failures.is_empty(), "local smoke test")


func _process(_delta: float) -> bool:
	if game == null or role == "local":
		return false
	var now := Time.get_ticks_msec()
	if now - started > 20000:
		return _finish(false, "%s timeout" % role)
	if role == "guest":
		return _guest_tick(now)
	return _host_tick(now)


func _host_tick(now: int) -> bool:
	if not stage_ready:
		if game.phase != game.Phase.STAGE or game.partner <= 0:
			return false
		stage_ready = true
		stage_started = now
		game.countdown = 0.0
		if not _expect(_toggle_matches(), "host parses the handbrake toggle"):
			return _finish(false, "host toggle")
	var t := float(now - stage_started) / 1000.0
	if t >= 0.20 and t < 0.80 and not host_space_down:
		_space(true)
		host_space_down = true
	if t >= 0.80 and host_space_down:
		_space(false)
		host_space_down = false
	if game.race != null and t >= 0.20 and t <= 1.10 and bool(game.race.snapshot().handbrake):
		saw_host = true
	if game.race != null and t >= 1.50 and t <= 2.70 and bool(game.race.snapshot().handbrake):
		saw_guest = true
	if t >= 2.80:
		if navigator_mode:
			_expect(not saw_host, "driver SPACE is ignored when the navigator owns the handbrake")
			_expect(saw_guest, "navigator SPACE reaches the host when the navigator owns the handbrake")
		else:
			_expect(saw_host, "driver SPACE applies the handbrake in the default mode")
			_expect(not saw_guest, "navigator SPACE is ignored in the default mode")
		return _finish(failures.is_empty(), "host observation")
	return false


func _guest_tick(now: int) -> bool:
	if not stage_ready:
		if game.phase != game.Phase.STAGE:
			return false
		stage_ready = true
		stage_started = now
		if not _expect(_toggle_matches(), "guest parses the handbrake toggle"):
			return _finish(false, "guest toggle")
	var t := float(now - stage_started) / 1000.0
	if t >= 1.70 and t < 2.40 and not guest_space_down:
		_space(true)
		guest_space_down = true
	if t >= 2.40 and guest_space_down:
		_space(false)
		guest_space_down = false
	if t >= 3.00:
		return _finish(failures.is_empty(), "guest press window")
	return false


func _toggle_matches() -> bool:
	return _has_toggle() and bool(game.navigator_handbrake) == navigator_mode


func _has_toggle() -> bool:
	for property: Dictionary in game.get_property_list():
		if String(property.name) == "navigator_handbrake":
			return true
	return false


func _space(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_SPACE
	event.keycode = KEY_SPACE
	event.pressed = pressed
	Input.parse_input_event(event)


func _expect(ok: bool, description: String) -> bool:
	if not ok:
		failures.append(description)
		print("HANDBRAKE FAIL ", role, " ", _mode_name(), " ", description)
	return ok


func _mode_name() -> String:
	return "navigator" if navigator_mode else "driver"


func _finish(ok: bool, details: String) -> bool:
	print("HANDBRAKE ", "PASS" if ok else "FAIL", " ", role, " ", _mode_name(), " ", details)
	if game != null:
		game._open_menu()
	quit(0 if ok else 1)
	return true
