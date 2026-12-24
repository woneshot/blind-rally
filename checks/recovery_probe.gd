extends SceneTree

## From the rally root (PowerShell):
## $probe = (Resolve-Path .\checks\recovery_probe.gd).Path
## godot --headless --path game --script $probe

const Race = preload("res://race/race.gd")
const Book = preload("res://ui/navigator/book.gd")
const DT := 1.0 / 60.0

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var race = Race.new()
	var initial: Dictionary = race.snapshot()
	_expect(initial.has("recovery") and is_finite(float(initial.get("recovery", -1.0))),
		"snapshot exposes a finite recovery timer")
	_expect(initial.has("checkpoint") and float(initial.get("checkpoint", -1.0)) == 0.0,
		"snapshot exposes checkpoint metres, initially zero")

	var book = Book.new()
	root.add_child(book)
	await process_frame
	_expect(book.has_method("set_progress"), "navigator exposes set_progress(distance, speed)")
	book.set_progress(123.0, 8.5)
	_expect(is_equal_approx(float(book._target_m), 123.0) and is_equal_approx(float(book._speed), 8.5),
		"set_progress updates map distance and speed")

	# Spend washer fluid once, approach the first known tree from the centreline,
	# then turn into it. Checkpoint distance is read from the selected stage.
	race.advance(0.1, 0.0, false, true)
	while float(race.snapshot().distance) < 158.0:
		race.advance(DT, 0.0, false, false)
	var expected_checkpoint := float(race.snapshot().checkpoint)
	var tree_crashed := false
	var crashed: Dictionary = {}
	for _tick in range(6000):
		race.advance(DT, 1.0, false, false)
		var state: Dictionary = race.snapshot()
		if String(state.event) == "tree_crash":
			tree_crashed = true
			crashed = state
			break
		if String(state.status) != "running":
			break

	_expect(tree_crashed, "driving input reaches a tree_crash event")
	if not tree_crashed:
		_finish()
		return
	_expect(String(crashed.status) == "running", "tree crash starts recovery without retiring the crew")
	_expect(float(crashed.recovery) >= 0.98 and float(crashed.recovery) <= 1.001,
		"tree crash exposes one second of impact hold (observed %.3f s)" % float(crashed.recovery))
	_expect(is_equal_approx(float(crashed.checkpoint), expected_checkpoint),
		"tree crash reports the active stage checkpoint (%.0f m)" % expected_checkpoint)
	var damage_after_crash := float(crashed.damage)
	var fluid_after_crash := float(crashed.fluid)
	_expect(int(crashed.get("mirror_mask", 0)) != 0, "tree impact removes at least one rear-view mirror")
	_expect(damage_after_crash > 0.0, "tree impact adds damage")
	_expect(is_equal_approx(fluid_after_crash, 84.0), "tree impact preserves washer fluid spent before the crash")

	var recovery_distance := float(crashed.distance)
	var damage_stable := true
	var fluid_stable := true
	var stayed_running := true
	for _tick in range(240):
		race.advance(DT, 0.0, false, false)
		var state: Dictionary = race.snapshot()
		stayed_running = stayed_running and String(state.status) == "running"
		damage_stable = damage_stable and is_equal_approx(float(state.damage), damage_after_crash)
		fluid_stable = fluid_stable and is_equal_approx(float(state.fluid), fluid_after_crash)
		if float(state.recovery) <= 0.0:
			break
	var recovered: Dictionary = race.snapshot()
	_expect(stayed_running, "crew remains in the stage throughout recovery")
	_expect(damage_stable, "damage is preserved through recovery")
	_expect(fluid_stable, "washer fluid is preserved through recovery")
	_expect(float(recovered.recovery) <= 0.0, "recovery timer reaches zero")
	_expect(absf(float(recovered.distance) - float(recovered.checkpoint)) < 0.01,
		"recovery returns the car to the reported checkpoint")
	_expect(String(recovered.status) == "running", "recovery never transitions to retired")
	_expect(float(recovered.distance) <= recovery_distance, "checkpoint recovery does not retain the crash position")

	for _tick in range(120):
		var before: Dictionary = race.snapshot()
		var steer := Race.road_curvature(float(before.distance)) / 0.032
		race.advance(DT, steer, false, false)
	var resumed: Dictionary = race.snapshot()
	_expect(float(resumed.distance) > float(resumed.checkpoint) and float(resumed.speed) > 0.0,
		"car movement resumes after the recovery delay")
	_expect(is_equal_approx(float(resumed.damage), damage_after_crash), "damage remains after movement resumes")
	_expect(is_equal_approx(float(resumed.fluid), fluid_after_crash), "fluid remains after movement resumes")

	_finish()


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failures.append(message)
		printerr("FAIL: ", message)


func _finish() -> void:
	if _failures.is_empty():
		print("RECOVERY_PROBE_PASS")
		quit(0)
	else:
		printerr("RECOVERY_PROBE_FAIL: ", _failures.size(), " assertion(s)")
		quit(1)
