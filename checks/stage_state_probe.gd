extends SceneTree

const Catalog = preload("res://stages/stage_catalog.gd")
const Race = preload("res://race/race.gd")
const Obstacles = preload("res://stages/forest/obstacles.gd")
const Route = preload("res://stages/forest/route3d.gd")
const STEP := 1.0 / 120.0

var failures: Array[String] = []


func _initialize() -> void:
	for stage_id in range(Catalog.STAGES.size()):
		Catalog.select_stage(stage_id)
		_check_stage(stage_id)
	if failures.is_empty():
		print("STAGE_STATE_PROBE_PASS")
		quit(0)
	else:
		printerr("STAGE_STATE_PROBE_FAIL ", failures)
		quit(1)


func _check_stage(stage_id: int) -> void:
	var data: Dictionary = Catalog.config(stage_id)
	var race = Race.new()
	var initial: Dictionary = race.snapshot()
	_expect(int(initial.stage_id) == stage_id, "stage %d snapshot selects its route" % stage_id)
	_expect(is_equal_approx(float(initial.length), float(data.length)), "stage %d snapshot reports route length" % stage_id)
	_expect(bool(initial.rain) == bool(data.rain), "stage %d snapshot reports weather" % stage_id)

	# State injection isolates the road response under test from unrelated hazards.
	var shoulder = Race.new()
	var centre = Race.new()
	shoulder._distance = 20.0
	shoulder._speed = 20.0
	centre._distance = 20.0
	centre._speed = 20.0
	shoulder._offset = Catalog.road_half_width(20.0, stage_id) + 0.8
	for _tick in range(36):
		var state: Dictionary = shoulder.snapshot()
		shoulder.advance(STEP, Route.road_curvature(state.distance, stage_id) / 0.032, false, false)
		state = centre.snapshot()
		centre.advance(STEP, Route.road_curvature(state.distance, stage_id) / 0.032, false, false)
	var shoulder_state: Dictionary = shoulder.snapshot()
	var centre_state: Dictionary = centre.snapshot()
	_expect(shoulder_state.status == "running" and shoulder_state.speed < centre_state.speed,
		"stage %d open shoulder slows the car versus the centerline" % stage_id)

	var river: Vector2 = data.rivers[0]
	var splash = Race.new()
	splash._distance = river.x + 0.1
	splash._speed = 22.0
	splash._offset = -1.8 if stage_id == 0 else 1.8
	splash.advance(STEP, 0.0, false, false)
	var splash_state: Dictionary = splash.snapshot()
	var side := -1 if stage_id == 0 else 1
	_expect(splash_state.surface == "water" and int(splash_state.splash_side) == side,
		"stage %d ford reports splash on the contacted side" % stage_id)

	var crest := float(data.crests[0])
	var jump = Race.new()
	jump._distance = crest - 0.12
	jump._speed = 27.0
	for _tick in range(30):
		var state: Dictionary = jump.snapshot()
		jump.advance(STEP, Route.road_curvature(state.distance, stage_id) / 0.032, false, false)
	var jump_state: Dictionary = jump.snapshot()
	_expect(float(jump_state.air_height) > 0.0 or int(jump_state.landing_seq) > 0,
		"stage %d crest produces an airborne or landed state" % stage_id)

	var trees: Array[Vector3] = Obstacles.featured_trees(stage_id)
	var tree: Vector3 = trees[0]
	var impact = Race.new()
	impact._distance = tree.x - 0.12
	impact._speed = 24.0
	impact._offset = tree.y
	impact.advance(STEP, 0.0, false, false)
	var impact_state: Dictionary = impact.snapshot()
	_expect(impact_state.event == "tree_crash" and int(impact_state.mirror_mask) != 0,
		"stage %d tree impact records a lost mirror" % stage_id)

	var steady = Race.new()
	var boosted = Race.new()
	steady._distance = 20.0
	boosted._distance = 20.0
	for _tick in range(48):
		steady.advance(STEP, 0.0, false, false)
		boosted.advance(STEP, 0.0, false, false, false, true)
	_expect(float(boosted.snapshot().speed) > float(steady.snapshot().speed),
		"stage %d engine boost adds forward speed" % stage_id)
	print("STAGE_STATE stage=%d len=%.0f rain=%s crest=%.2f mirror=%d speed=%.1f/%.1f"
		% [stage_id, data.length, str(data.rain), float(jump_state.air_height), int(impact_state.mirror_mask), float(steady.snapshot().speed), float(boosted.snapshot().speed)])


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures.append(message)
		printerr("FAIL: ", message)
