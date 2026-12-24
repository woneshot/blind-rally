extends SceneTree
## godot --headless --path game --script <absolute path to this file>
## Use a graphical renderer with -- --pictures <directory> to capture the cabin.

const Catalog = preload("res://stages/stage_catalog.gd")
const Route = preload("res://stages/forest/route3d.gd")
const Race = preload("res://race/race.gd")
const Obstacles = preload("res://stages/forest/obstacles.gd")
const Driver = preload("res://vehicles/driver/driver_view.tscn")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var pictures := ""
	if args.size() >= 2 and args[0] == "--pictures":
		pictures = args[1]
	for id in range(2):
		Catalog.select_stage(id)
		_check_geometry(id)
		_check_drivability(id)
		_check_wrong_turns(id)
	await _check_baked_courses()
	if not pictures.is_empty():
		await _cabin_frames(pictures)
	quit(0 if failures == 0 else 1)


func _check_geometry(id: int) -> void:
	var length := Catalog.length_m(id)
	var last := Route.frame(0.0, id).origin
	var measured := 0.0
	var cells := {}
	var tightest := INF
	for metre in range(1, int(length) + 1):
		var point := Route.frame(metre, id).origin
		measured += last.distance_to(point)
		last = point
		var xy := Vector2(point.x, point.z)
		var cell := Vector2i((xy / 42.0).floor())
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				for prior: Vector3 in cells.get(cell + Vector2i(dx, dy), []):
					if metre - prior.z > 45.0:
						tightest = minf(tightest, xy.distance_to(Vector2(prior.x, prior.y)))
		if not cells.has(cell):
			cells[cell] = PackedVector3Array()
		var samples: PackedVector3Array = cells[cell]
		samples.append(Vector3(xy.x, xy.y, metre))
		cells[cell] = samples
	print("stage %d horizontal %.0f m, 3D %.1f m, nonlocal clearance %.1f m" % [id, length, measured, tightest])
	_expect(tightest > 36.0, "verges do not cross nonlocal road")
	for fork: Dictionary in Catalog.config(id).forks:
		var end := Route.branch_point(fork, fork.length, 0.0, id)
		var main_clearance := INF
		for metre in range(int(fork.from), int(fork.from) + 65):
			var center := Route.frame(metre, id).origin
			main_clearance = minf(main_clearance, Vector2(center.x, center.z).distance_to(Vector2(end.x, end.z)))
		print("fork %.0f endpoint clearance from main road %.2f m" % [fork.from, main_clearance])
		_expect(main_clearance >= 7.0, "fork endpoint clears main tire tracks")


func _check_drivability(id: int) -> void:
	var race := Race.new()
	var furthest := 0.0
	var recoveries := 0
	var recovery_last := false
	for tick in range(36000):
		var s := race.snapshot()
		var at := float(s.distance)
		var speed := float(s.speed)
		var curvature := Route.road_curvature(at + speed * 0.17, id)
		var grip := 0.92
		match s.surface:
			"water": grip = 0.47
			"wood": grip = 0.76
			"mud": grip = 0.73
		grip *= 0.89 if Catalog.rain(id) else 1.0
		var speed_goal := 29.0
		for ahead in range(0, 86, 3):
			var future := at + ahead
			var bend := absf(Route.road_curvature(future, id))
			var limit := 28.5 if bend < 0.005 else sqrt(6.6 * grip / bend)
			match Catalog.surface_at(future, id):
				"water": limit = minf(limit, 17.5)
				"wood": limit = minf(limit, 22.5)
			speed_goal = minf(speed_goal, sqrt(limit * limit + 2.0 * 6.5 * ahead))
		var steer_limit := lerpf(0.054, 0.032, smoothstep(13.0, 27.0, speed))
		var steer := clampf(curvature / steer_limit - 0.13 * float(s.offset) - 0.72 * float(s.heading), -1.0, 1.0)
		var was_recovering := float(s.recovery) > 0.0
		if was_recovering and not recovery_last:
			recoveries += 1
			print("recovery at %.1f, speed %.1f, offset %.2f, event %s" % [at, speed, s.offset, s.event])
			if recoveries >= 8:
				break
		recovery_last = was_recovering
		furthest = maxf(furthest, at)
		if s.status == "finished":
			print("stage %d finish in %.2f s, penalty %.2f, recoveries %d, breakables %s"
				% [id, s.elapsed, s.penalty, recoveries, s.broken_obstacles])
			_expect(s.broken_obstacles.has("gate_0"), "correct turn knocks down the gate")
			_expect(recoveries == 0, "clean reference run")
			return
		race.advance(1.0 / 60.0, steer, speed > speed_goal, float(s.mud) > 0.54 and float(s.fluid) > 15.0)
	_expect(false, "stage %d playable to finish (reached %.1f m)" % [id, furthest])


func _check_wrong_turns(id: int) -> void:
	for fork: Dictionary in Catalog.config(id).forks:
		var race := Race.new()
		race.set("_distance", float(fork.from) - 3.0)
		race.set("_speed", 18.0)
		var entered := false
		var event := ""
		for tick in range(600):
			race.advance(1.0 / 60.0, 0.0, false, false)
			var state := race.snapshot()
			entered = entered or state.event == "wrong_branch"
			if float(state.recovery) > 0.0:
				event = String(state.event)
				break
		var expected := "cliff" if fork.cliff else "dead_end"
		print("stage %d fork %.0f straight-line outcome %s" % [id, fork.from, event])
		_expect(entered and event == expected, "straight at the fork triggers %s" % expected)


func _check_baked_courses() -> void:
	var driver := Driver.instantiate()
	root.add_child(driver)
	var stage := driver.get_node("TrackViewport/World/SpecialStage") as Node3D
	for id in range(2):
		Catalog.select_stage(id)
		var race := Race.new()
		var state := race.snapshot()
		driver.set_state(state)
		await physics_frame
		await physics_frame
		var gate := stage.get_node("Course/RoadsideProps/Breakables/gate_0") as Node3D
		var standing := gate.transform
		state.broken_obstacles = {"gate_0": true, "cone_145": true}
		driver.set_state(state)
		_expect(gate.transform != standing, "driver snapshot knocks down the visible gate")
		state.broken_obstacles = {}
		driver.set_state(state)
		_expect(gate.transform == standing, "fresh snapshot restores the gate")
		var state_space := stage.get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.new()
		var count := 0
		var missing := 0
		var max_delta := 0.0
		for m in range(0, int(Catalog.length_m(id)) + 1, 7):
			var point := Route.frame(m, id).origin
			query.from = point + Vector3.UP * 0.65
			query.to = point + Vector3.DOWN * 0.65
			var hit := state_space.intersect_ray(query)
			count += 1
			if hit.is_empty():
				missing += 1
			else:
				max_delta = maxf(max_delta, absf(float(hit.position.y) - point.y))
		print("stage %d baked road: %d/%d samples with floor, max centerline error %.3f m" % [id, count - missing, count, max_delta])
		_expect(missing == 0 and max_delta < 0.12, "baked road follows the shared route frame")
	driver.free()


func _cabin_frames(output: String) -> void:
	var driver := Driver.instantiate()
	root.add_child(driver)
	for id in range(2):
		Catalog.select_stage(id)
		var race := Race.new()
		var fork: Dictionary = Catalog.config(id).forks[0]
		var viewpoints := [0.0, float(fork.from) - 12.0, float(fork.at) + 5.0, float(fork.gate) + 2.0,
			float(Catalog.config(id).wood) - 8.0, Catalog.length_m(id) - 12.0]
		for i in range(viewpoints.size()):
			var at := float(viewpoints[i])
			race.set("_distance", at)
			var state := race.snapshot()
			if at > float(fork.gate):
				state.broken_obstacles = {"gate_0": true}
			driver.set_state(state)
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(output.path_join("stage_%d_%d.png" % [id, i]))
		var branch_view := race.snapshot()
		branch_view.car_transform = Transform3D(Route.frame(fork.from, id).basis,
			Route.branch_point(fork, float(fork.length) - 9.0, 0.0, id))
		driver.set_state(branch_view)
		await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(output.path_join("stage_%d_cliff.png" % id))
	driver.free()


func _expect(pass_condition: bool, label: String) -> void:
	if not pass_condition:
		failures += 1
		printerr("FAIL: ", label)
