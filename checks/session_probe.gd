extends SceneTree

## Run from the rally root with:
## $probe = (Resolve-Path .\checks\session_probe.gd).Path
## godot --headless --path game --script $probe -- local
## godot --headless --path game --script $probe -- host
## godot --headless --path game --script $probe -- guest

const DT := 1.0 / 60.0
const FIXED_DT := 1.0 / 120.0
const Race = preload("res://race/race.gd")
const Catalog = preload("res://stages/stage_catalog.gd")
const Route = preload("res://stages/forest/route3d.gd")

var game: Node
var role := ""
var stage_id := 0
var failures: Array[String] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = String(args[0]) if not args.is_empty() else "local"
	stage_id = int(args[1]) if args.size() > 1 else 0
	Catalog.select_stage(stage_id)
	call_deferred("_run")


func _run() -> void:
	game = load("res://app/main.tscn").instantiate()
	root.add_child(game)
	match role:
		"local": game.menu.local_requested.emit()
		"host":
			game.menu.host_requested.emit()
			await _until(func(): return game.phase == game.Phase.STAGE and game.partner > 0, 20.0, "host connection")
		"guest": game.menu.join_requested.emit("127.0.0.1")
		_: _expect(false, "role must be local, host, or guest")
	if not failures.is_empty():
		_finish()
		return
	if role == "guest":
		await _run_guest()
	else:
		await _run_driver()
	_finish()


func _run_driver() -> void:
	var linked := role == "host"
	_expect(game.phase == game.Phase.STAGE, "driver enters stage")
	_expect(game.book != null if not linked else game.book == null, "local driver has a navigator seat; host driver does not")
	game.countdown = 0.0
	game.race.advance(0.1, 0.0, false, true)
	var target_checkpoint := float(Catalog.checkpoints(stage_id)[1])
	var reached_checkpoint := false
	for _tick in range(60000):
		var approach: Dictionary = game.race.snapshot()
		if int(approach.checkpoint_index) >= 1:
			reached_checkpoint = true
			break
		var corrected := float(Route.road_curvature(float(approach.distance) + float(approach.speed) * 0.14, stage_id))
		corrected -= float(approach.offset) * 0.012 + float(approach.heading) * 0.031
		var steering_limit := lerpf(0.054, 0.032, smoothstep(13.0, 27.0, float(approach.speed)))
		var approach_steer := clampf(corrected / steering_limit, -1.0, 1.0)
		game.race.advance(FIXED_DT, approach_steer, float(approach.speed) > 21.0, false)
	_expect(reached_checkpoint, "autopilot reaches the first selected stage checkpoint")
	_expect(is_equal_approx(float(game.race.snapshot().checkpoint), target_checkpoint), "first checkpoint matches the selected route")
	var crashed: Dictionary
	for _tick in range(6000):
		game.race.advance(FIXED_DT, -1.0, false, false)
		crashed = game.race.snapshot()
		if crashed.event in ["tree_crash", "cliff", "dead_end", "offroad", "obstacle_crash"] and crashed.recovery > 0.0:
			break
	_expect(float(crashed.get("recovery", 0.0)) > 0.0, "deliberate post-checkpoint steering triggers an accident")
	_expect(crashed.get("status", "") == "running", "collision starts recovery and keeps the stage active")
	_expect(float(crashed.get("recovery", 0.0)) >= 0.98 and float(crashed.get("recovery", 0.0)) <= 1.001, "recovery returns control after one second")
	var expected_checkpoint := target_checkpoint
	_expect(is_equal_approx(float(crashed.get("checkpoint", -1.0)), expected_checkpoint), "crash reports the active checkpoint")
	var damage := float(crashed.get("damage", 0.0))
	var fluid := float(crashed.get("fluid", 100.0))
	_expect(damage > 0.0 and is_equal_approx(fluid, 84.0), "damage is added and spent washer fluid remains spent")
	if linked:
		game._guest_telemetry.rpc_id(game.partner, game.attempt, crashed.distance, crashed.speed, crashed.recovery, crashed.event, crashed.checkpoint_index)
		await create_timer(0.25).timeout
		_expect(game.phase == game.Phase.STAGE, "host remains in stage while guest receives tree crash telemetry")
	for _tick in range(240):
		if game.race.snapshot().recovery <= 0.0:
			break
		game.race.advance(DT, 0.0, false, false)
	var rolled_back: Dictionary = game.race.snapshot()
	_expect(rolled_back.recovery <= 0.0 and absf(rolled_back.distance - rolled_back.checkpoint) < 0.01, "recovery rolls actual race simulation back to the checkpoint")
	_expect(rolled_back.status == "running" and is_equal_approx(rolled_back.damage, damage) and is_equal_approx(rolled_back.fluid, fluid), "recovery preserves stage, damage, and fluid")
	if linked:
		game._guest_telemetry.rpc_id(game.partner, game.attempt, rolled_back.distance, rolled_back.speed, rolled_back.recovery, rolled_back.event, rolled_back.checkpoint_index)
		await create_timer(0.25).timeout
	for _tick in range(240):
		var state: Dictionary = game.race.snapshot()
		var corrected := float(Route.road_curvature(float(state.distance) + float(state.speed) * 0.14, stage_id))
		corrected -= float(state.offset) * 0.012 + float(state.heading) * 0.031
		var steering_limit := lerpf(0.054, 0.032, smoothstep(13.0, 27.0, float(state.speed)))
		game.race.advance(FIXED_DT, clampf(corrected / steering_limit, -1.0, 1.0), false, false)
	var resumed: Dictionary = game.race.snapshot()
	_expect(resumed.distance > resumed.checkpoint and resumed.speed > 0.0, "car resumes movement after recovery")
	if linked:
		game._guest_telemetry.rpc_id(game.partner, game.attempt, resumed.distance, resumed.speed, 0.0, resumed.event, resumed.checkpoint_index)
		await create_timer(0.25).timeout
	var final_state: Dictionary = _drive_clean_to_finish(game.race, stage_id)
	_expect(final_state.status == "finished", "simulation reaches the finish after recovery")
	if final_state.status != "finished":
		print("AUTOPILOT_STOP stage=%d distance=%.2f event=%s" % [stage_id, float(final_state.distance), String(final_state.event)])
		_finish()
		return
	if linked:
		game._finish_guest.rpc_id(game.partner, game.attempt, final_state)
	game._physics_process(DT)
	await create_timer(0.25).timeout
	var finish_text := _result_text(game)
	_expect(finish_text.contains("Финиш"), "result screen reports finish")
	print("FINISH ", role, " ", finish_text)
	if linked:
		await create_timer(0.5).timeout
		game._begin_stage()
		await _until(func(): return game.phase == game.Phase.STAGE, 5.0, "retry stage")
		var reset: Dictionary = game.race.snapshot()
		_expect(reset.damage == 0.0 and reset.fluid == 100.0 and reset.checkpoint == 0.0 and reset.recovery == 0.0 and int(reset.stage_id) == stage_id, "retry resets car condition and keeps the selected stage")
		await create_timer(0.75).timeout
		game._open_menu()
		await create_timer(0.25).timeout
		_expect(game.phase == game.Phase.MENU, "host disconnect returns navigator to menu")
	else:
		game._begin_stage()
		await create_timer(0.25).timeout
		var reset: Dictionary = game.race.snapshot()
		_expect(reset.damage == 0.0 and reset.fluid == 100.0 and reset.checkpoint == 0.0 and reset.recovery == 0.0 and int(reset.stage_id) == stage_id, "retry resets car condition and keeps the selected stage")
		_expect(not game.book._has_progress and game.book._target_m == 0.0, "retry resets navigator progress")


func _run_guest() -> void:
	await _until(func(): return game.phase == game.Phase.STAGE and game.book != null, 20.0, "guest stage")
	var expected_checkpoint := float(Catalog.checkpoints()[1])
	_expect(game.driver == null and game.book != null, "guest receives navigator seat only")
	await _until(func(): return game.book._target_m > expected_checkpoint + 1.0 and game.recovery_panel.visible, 60.0, "crash telemetry after checkpoint")
	_expect(game.book._target_m < expected_checkpoint + 70.0, "guest navigator receives live crash position")
	var checkpoint_caption := "КП %d" % Catalog.checkpoints().find(expected_checkpoint)
	_expect(game.recovery_label.text.contains(checkpoint_caption), "guest recovery overlay names the active checkpoint")
	print("GUEST_TREE ", game.book._target_m, " ", game.recovery_label.text)
	await _until(func(): return absf(game.book._target_m - expected_checkpoint) < 0.01 and not game.recovery_panel.visible, 10.0, "checkpoint rollback telemetry")
	_expect(absf(game.book._target_m - expected_checkpoint) < 0.01, "guest navigator follows rollback to the active checkpoint")
	await _until(func(): return game.book._target_m > expected_checkpoint + 1.0, 10.0, "resumed live telemetry")
	print("GUEST_RESUMED ", game.book._target_m)
	await _until(func(): return game.phase == game.Phase.RESULTS, 60.0, "finish result")
	var guest_result := _result_text(game)
	_expect(guest_result.contains("Финиш"), "guest receives finish result")
	_expect(guest_result.contains("Время со штрафами") and guest_result.contains("Ходовое") and guest_result.contains("Штраф"), "guest receives a complete finish result with time and penalties")
	print("FINISH guest ", guest_result)
	await _until(func(): return game.phase == game.Phase.STAGE, 10.0, "retry synchronization")
	await process_frame
	_expect(game.book._target_m < 2.0 and not game.recovery_panel.visible, "guest retry resets navigator and recovery overlay")
	await _until(func(): return game.phase == game.Phase.MENU, 10.0, "host disconnect")
	_expect(true, "host disconnect returns guest to menu")


func _drive_clean_to_finish(race, selected_stage: int) -> Dictionary:
	var last_crash_distance := -1000.0
	var repeated_crashes := 0
	var last_event_serial := int(race.snapshot().event_serial)
	for _tick in range(60000):
		var state: Dictionary = race.snapshot()
		if state.status != "running":
			return state
		var event_serial := int(state.event_serial)
		if float(state.recovery) > 0.98 and event_serial != last_event_serial:
			if absf(float(state.distance) - last_crash_distance) < 5.0:
				repeated_crashes += 1
			else:
				repeated_crashes = 1
			last_crash_distance = float(state.distance)
			last_event_serial = event_serial
			if repeated_crashes >= 3:
				printerr("AUTOPILOT_REPEAT stage=%d distance=%.2f event=%s" % [selected_stage, last_crash_distance, String(state.event)])
				return state
		var distance: float = state.distance
		var speed: float = state.speed
		var cap := 39.0
		var lateral_limit := 6.3 if selected_stage == 0 else 4.6
		for ahead in range(3, 121, 4):
			var curvature := absf(Route.road_curvature(distance + ahead, selected_stage))
			if curvature > 0.0001:
				var corner_speed_sq := lateral_limit / curvature
				cap = minf(cap, sqrt(corner_speed_sq + 2.0 * 7.9 * ahead))
		var curvature := Route.road_curvature(distance + speed * 0.14, selected_stage)
		var steering_limit := lerpf(0.054, 0.032, smoothstep(13.0, 27.0, speed))
		var corrected := curvature - float(state.offset) * 0.012 - float(state.heading) * 0.031
		var steer := clampf(corrected / steering_limit, -1.0, 1.0)
		race.advance(FIXED_DT, steer, speed > cap, false)
	return race.snapshot()


func _until(predicate: Callable, seconds: float, label: String) -> void:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < deadline and not predicate.call():
		await process_frame
	_expect(predicate.call(), label)


func _result_text(node: Node) -> String:
	var words := PackedStringArray()
	for label in node.find_children("*", "Label", true, false):
		words.append(label.text)
	return " | ".join(words)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures.append(message)
		printerr("FAIL: ", message)


func _finish() -> void:
	if failures.is_empty():
		print("SESSION_PROBE_PASS ", role)
		quit(0)
	else:
		printerr("SESSION_PROBE_FAIL ", failures.size(), " assertion(s): ", failures)
		quit(1)
