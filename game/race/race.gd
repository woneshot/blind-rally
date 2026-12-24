extends RefCounted

const Route = preload("res://stages/forest/route3d.gd")
const Obstacles = preload("res://stages/forest/obstacles.gd")
const Catalog = preload("res://stages/stage_catalog.gd")
const LENGTH := 900.0
const STEP := 1.0 / 120.0
const GRAVITY := 9.81
const TOP_SPEED := 140.0 / 3.6
const CHECKPOINTS := [0.0, 152.0, 535.0]
const RECOVERY_TIME := 1.0
const BOOST_DURATION := 2.5
const BOOST_COOLDOWN := 12.0

const LANDMARKS := [
	{"at": 0.0, "kind": "start", "label": "Старт"},
	{"at": 100.0, "kind": "barn", "label": "Красный амбар"},
	{"at": 210.0, "kind": "ford", "label": "Первый брод"},
	{"at": 400.0, "kind": "bridge", "label": "Мост"},
	{"at": 600.0, "kind": "ford", "label": "Второй брод"},
	{"at": 760.0, "kind": "pine", "label": "Сосна"},
	{"at": LENGTH, "kind": "finish", "label": "Финиш"},
]

var _distance := 0.0
var _speed := 0.0
var _elapsed := 0.0
var _penalty := 0.0
var _damage := 0.0
var _fluid := 100.0
var _problems: Array[String] = []
var _status := "running"
var _pending := 0.0
var _offset := 0.0
var _heading := 0.0
var _steering := 0.0
var _wetness := 0.0
var _splash := 0.0
var _mud := 0.0
var _glass_crack := 0.0
var _wipe_time := 0.0
var _washer_spray := 0.0
var _wash_requested := false
var _wash_held := false
var _braking := false
var _handbrake := false
var _drift_yaw := 0.0
var _tire_scrub := 0.0
var _boost_time := 0.0
var _boost_cooldown := 0.0
var _boost_requested := false
var _checkpoint_index := 0
var _landmark_index := 0
var _tree_cursor := 0
var _recovery := 0.0
var _impact := 0.0
var _tag_angle := Vector2.ZERO
var _tag_velocity := Vector2.ZERO
var _helmet_lean := 0.0
var _mirror_mask := 0
var _splash_side := 0
var _air_height := 0.0
var _vertical_speed := 0.0
var _landing_seq := 0
var _pebble_seq := 0
var _event := ""
var _event_serial := 0
var _stage_id := Catalog.active_id
var _stage := Catalog.config(_stage_id)
var _notes := Catalog.notes(_stage_id)
var _length := Catalog.length_m(_stage_id)
var _rain := Catalog.rain(_stage_id)
var _checkpoints := Catalog.checkpoints(_stage_id)
var _branch: Dictionary = {}
var _branch_position := Vector2.ZERO
var _knocked: Dictionary = {}
var _obstacle_id := ""


static func road_curvature(meters: float) -> float:
	return Route.road_curvature(meters)

static func road_half_width(meters: float) -> float:
	return Catalog.road_half_width(meters)


static func surface_at(meters: float) -> String:
	return Catalog.surface_at(meters)


func advance(dt: float, steer: float, brake: bool, wash: bool, handbrake := false, boost := false) -> void:
	if _status != "running" or not is_finite(dt) or dt <= 0.0:
		return
	_wash_requested = _wash_requested or (wash and not _wash_held)
	_wash_held = wash
	_handbrake = handbrake
	_boost_requested = _boost_requested or boost
	_pending += dt
	var steering := clampf(steer, -1.0, 1.0) if is_finite(steer) else 0.0
	while _pending + 0.000000001 >= STEP and _status == "running":
		_pending = maxf(_pending - STEP, 0.0)
		_step(steering, brake)


func snapshot() -> Dictionary:
	var pose := Route.frame(_distance, _stage_id)
	if _branch.is_empty():
		pose.origin += pose.basis.x * _offset
	else:
		pose.basis = Route.frame(float(_branch.from), _stage_id).basis
		pose.origin = Route.branch_point(_branch, _branch_position.x, _branch_position.y, _stage_id)
	pose.origin.y += _air_height
	return {
		"car_transform": pose.rotated_local(Vector3.UP, -(_heading + _drift_yaw)),
		"distance": _distance,
		"speed": _speed,
		"status": _status,
		"elapsed": _elapsed,
		"penalty": _penalty,
		"damage": _damage,
		"fluid": _fluid,
		"problems": _problems.duplicate(),
		"steer": _steering,
		"offset": _offset,
		"heading": _heading,
		"surface": Catalog.surface_at(_distance, _stage_id),
		"rain": 1.0 if _rain else 0.0,
		"stage_id": _stage_id,
		"length": _length,
		"branch": -1.0 if _branch.is_empty() else float(_branch.at),
		"knocked_obstacles": _knocked.keys(),
		"broken_obstacles": _knocked.duplicate(),
		"obstacle_id": _obstacle_id,
		"splash": _splash,
		"splash_side": _splash_side,
		"tag_angle": _tag_angle,
		"helmet_lean": _helmet_lean,
		"mirror_mask": _mirror_mask,
		"air_height": _air_height,
		"landing_seq": _landing_seq,
		"pebble_seq": _pebble_seq,
		"mud": _mud,
		"glass_crack": _glass_crack,
		"wiper": _wipe_time / 0.78,
		"washer_spray": _washer_spray,
		"brake": _braking,
		"handbrake": _handbrake,
		"drift": _drift_yaw,
		"scrub": _tire_scrub,
		"boost": _boost_time,
		"boost_cooldown": _boost_cooldown,
		"rpm": _engine_rpm(),
		"checkpoint": _checkpoints[_checkpoint_index],
		"checkpoint_index": _checkpoint_index,
		"recovery": _recovery,
		"impact": _impact,
		"event": _event,
		"event_serial": _event_serial,
	}


func _step(steer: float, brake: bool) -> void:
	_boost_time = maxf(0.0, _boost_time - STEP)
	_boost_cooldown = maxf(0.0, _boost_cooldown - STEP)
	if _recovery > 0.0:
		if _event == "cliff":
			_air_height = -0.5 * GRAVITY * pow(RECOVERY_TIME - _recovery, 2.0)
		_swing_tag(Vector2.ZERO)
		_helmet_lean = move_toward(_helmet_lean, 0, STEP * 3.0)
		_recovery = maxf(0.0, _recovery - STEP)
		_impact = move_toward(_impact, 0.0, STEP * 2.8)
		_splash = move_toward(_splash, 0.0, STEP * 1.25)
		_washer_spray = move_toward(_washer_spray, 0.0, STEP * 2.2)
		if _recovery < 0.00001:
			_recovery = 0.0
			_return_to_checkpoint()
		_wash_requested = false
		_boost_requested = false
		return

	if _boost_requested and _boost_cooldown == 0.0 and not brake and not _handbrake:
		_boost_time = BOOST_DURATION
		_boost_cooldown = BOOST_DURATION + BOOST_COOLDOWN
	_boost_requested = false
	_braking = brake
	var surface := Catalog.surface_at(_distance, _stage_id)
	var grip := 0.92
	var drag := 0.0
	match surface:
		"water":
			grip = 0.47
			drag = 0.035 * _speed
		"wood":
			grip = 0.76
		"mud":
			grip = 0.73
			drag = 0.017 * _speed
	_update_glass(surface)
	grip *= 1.0 - 0.18 * _wetness
	if _rain:
		grip *= 0.89

	var road := Route.frame(_distance, _stage_id)
	var uphill := -road.basis.z.y
	var old_speed := _speed
	var boost_power := smoothstep(0.0, 0.42, _boost_time)
	var max_speed := lerpf(TOP_SPEED, 29.0, _damage / 100.0) + boost_power * 2.65
	var engine := lerpf(9.6, 4.7, smoothstep(4.0, TOP_SPEED, _speed))
	var throttle := 0.18 if _handbrake else 1.0 - 0.56 * _tire_scrub
	if brake:
		var deceleration := 5.0 + 7.7 * grip + GRAVITY * uphill
		_speed = move_toward(_speed, minf(_speed, 4.0), deceleration * STEP)
	else:
		var handbrake_drag := lerpf(4.0, 2.75, smoothstep(9.0, 25.0, _speed)) if _handbrake else 0.0
		var acceleration_drive := (engine + boost_power * 2.5) * throttle - drag - GRAVITY * uphill - handbrake_drag
		var next_speed := maxf(0.0, _speed + acceleration_drive * STEP)
		var ceiling := maxf(max_speed, _speed - 3.4 * STEP)
		_speed = minf(next_speed, ceiling)
	var old_offset := _offset
	_update_steering(steer, grip)
	var lateral := clampf((_steering * 0.63 + _drift_yaw) * _speed / 23.0, -1.0, 1.0)
	var acceleration := clampf((_speed - old_speed) / STEP, -14.0, 8.0)
	_swing_tag(Vector2(-acceleration * 0.038, -lateral * 0.64))
	_helmet_lean = lerpf(_helmet_lean, lateral, 1.0 - exp(-3.6 * STEP))
	if not _branch.is_empty():
		_step_branch(old_speed)
		return

	# The route is indexed in horizontal metres. An outside line covers more ground.
	var arc_length_ratio := sqrt(1.0 - uphill * uphill) / maxf(0.4, 1.0 - _offset * Route.road_curvature(_distance, _stage_id))
	var travel_heading := _heading - _drift_yaw * 0.20
	var progress := (old_speed + _speed) * 0.5 * cos(travel_heading) * STEP * arc_length_ratio
	var next_distance := _distance + progress
	if _enter_branch(next_distance):
		_elapsed += STEP
		return
	var from := Vector2(_distance, old_offset)
	var to := Vector2(next_distance, _offset)
	if _resolve_obstacles(from, to):
		_elapsed += STEP
		return
	if _hit_tree(from, to):
		_distance = next_distance
		_crash("tree_crash")
		_elapsed += STEP
		return
	var limit := Obstacles.track_limit(next_distance, _offset, _stage_id)
	if absf(_offset) > limit:
		_distance = next_distance
		_crash("offroad")
		_elapsed += STEP
		return

	_update_road_events(next_distance)
	if next_distance >= _length:
		_elapsed += STEP * (_length - _distance) / progress
		_distance = _length
		_status = "finished"
	else:
		_elapsed += STEP
		_distance += progress

	var checkpoint := _checkpoint_index + 1
	while checkpoint < _checkpoints.size() and _distance >= float(_checkpoints[checkpoint]):
		if _distance - progress <= float(_checkpoints[checkpoint]) and absf(_offset) <= Catalog.road_half_width(_distance, _stage_id):
			_checkpoint_index = checkpoint
		checkpoint += 1
	while _landmark_index + 1 < _notes.size():
		var next_mark: Dictionary = _notes[_landmark_index + 1]
		if _distance < float(next_mark["at"]):
			break
		_landmark_index += 1
		_set_event(String(next_mark["kind"]))


func _update_steering(steer: float, grip: float) -> void:
	_steering = move_toward(_steering, steer, (4.2 + grip * 2.6) * STEP)
	var steering_curvature := lerpf(0.054, 0.032, smoothstep(13.0, 27.0, _speed))
	var desired_acceleration := _steering * _speed * _speed * steering_curvature
	var traction := GRAVITY * grip * (1.1 if _braking else 1.22)
	var speed_factor := smoothstep(7.0, 20.0, _speed)
	var opposing := clampf(-steer * _drift_yaw * 5.0, 0.0, 1.0)
	var target := _steering * 0.48 * speed_factor if _handbrake and opposing < 0.12 else 0.0
	var response := (3.2 if _handbrake else lerpf(2.4, 1.17, speed_factor)) + opposing * 6.2
	_drift_yaw = lerpf(_drift_yaw, target, 1.0 - exp(-response * STEP))
	var scrub := absf(_drift_yaw) * 2.5 + (speed_factor * 0.18 if _handbrake else 0.0)
	_tire_scrub = move_toward(_tire_scrub, clampf(scrub, 0.0, 1.0), 3.2 * STEP)
	var yaw_rate := clampf(desired_acceleration, -traction, traction) / maxf(_speed, 4.0)
	yaw_rate += _drift_yaw * grip * 0.57
	var road_yaw := Route.road_curvature(_distance, _stage_id) * _speed if _branch.is_empty() else 0.0
	var heading_target := clampf((yaw_rate - road_yaw) * 0.52, -0.78, 0.78)
	_heading = lerpf(_heading, heading_target, 1.0 - exp(-5.5 * grip * STEP))
	_offset += (_speed * sin(_heading - _drift_yaw * 0.20)) * STEP
	if _branch.is_empty() and absf(_offset) > Catalog.road_half_width(_distance, _stage_id):
		_speed = move_toward(_speed, 6.0, 4.5 * STEP)
	_speed = maxf(0.0, _speed - absf(_drift_yaw) * 2.7 * STEP)


func _enter_branch(next_distance: float) -> bool:
	var width := Catalog.road_half_width(next_distance, _stage_id)
	if absf(_offset) <= width + 0.35:
		return false
	var next_frame := Route.frame(next_distance, _stage_id)
	var world := next_frame.origin + next_frame.basis.x * _offset
	for fork: Dictionary in _stage.forks:
		if next_distance < float(fork.from) or next_distance > float(fork.from) + float(fork.length) + 15.0:
			continue
		if _offset * float(fork.side) <= 0.0:
			continue
		var lane := Route.branch_coordinates(world, fork, _stage_id)
		var width_branch := 3.15 if fork.cliff else 2.8
		if lane.x < 4.0 or lane.x >= float(fork.length) or absf(lane.y) > width_branch:
			continue
		var entrance := Route.frame(float(fork.from), _stage_id)
		var motion := -next_frame.basis.z.rotated(Vector3.UP, -_heading)
		_heading = atan2(motion.dot(entrance.basis.x), -motion.dot(entrance.basis.z))
		_branch = fork
		_branch_position = lane
		_distance = next_distance
		_set_event("wrong_branch")
		return true
	return false


func _step_branch(old_speed: float) -> void:
	var travel := _heading - _drift_yaw * 0.20
	var motion := (old_speed + _speed) * 0.5 * STEP
	_branch_position += Vector2(cos(travel), sin(travel)) * motion
	_offset = _branch_position.y
	_elapsed += STEP
	if _branch_position.x >= float(_branch.length):
		var name := "cliff" if _branch.cliff else "barrier"
		_crash("cliff" if _branch.cliff else "dead_end", "%s_%d" % [name, int(_branch.from)])
	elif absf(_branch_position.y) > (3.15 if _branch.cliff else 2.8) + 2.2:
		_crash("offroad")


func _resolve_obstacles(from: Vector2, to: Vector2) -> bool:
	var hit := Obstacles.contacts(from, to, _knocked, _stage_id)
	for item: Dictionary in hit:
		if not item.breakable:
			_distance = to.x
			var kind := String(item.kind)
			var event := "cliff" if kind == "cliff" else "obstacle_crash"
			if kind == "barrier" and String(item.id).begins_with("barrier_"):
				event = "dead_end"
			_crash(event, String(item.id))
			return true
	for item: Dictionary in hit:
		var key := String(item.id)
		_knocked[key] = true
		var gate := String(item.kind) == "gate"
		_speed *= 0.87 if gate else 0.97
		_impact = maxf(_impact, 0.36 if gate else 0.11)
		_set_event("gate_break" if gate else "prop_hit", key)
	return false


func _swing_tag(target: Vector2) -> void:
	_tag_velocity += ((target - _tag_angle) * 39.0 - _tag_velocity * 3.6) * STEP
	_tag_angle += _tag_velocity * STEP


func _update_road_events(next_distance: float) -> void:
	for crest: float in _stage.crests:
		if _distance < crest and next_distance >= crest and _speed > 17.0:
			_vertical_speed = clampf((_speed - 12.0) * 0.16, 1.05, 3.2)
	if _vertical_speed != 0.0 or _air_height > 0.0:
		_air_height += _vertical_speed * STEP
		_vertical_speed -= GRAVITY * STEP
		if _air_height <= 0.0:
			_air_height = 0.0
			_vertical_speed = 0.0
			_landing_seq += 1
	for patch: float in _stage.gravel:
		if _distance < patch and next_distance >= patch and _speed > 19.0:
			_pebble_seq += 1


func _engine_rpm() -> float:
	var kmh := _speed * 3.6
	var ratio := 195.0
	if kmh >= 27.0:
		ratio = 124.0
	if kmh >= 47.0:
		ratio = 87.0
	if kmh >= 68.0:
		ratio = 66.0
	if kmh >= 94.0:
		ratio = 51.0
	var wheelspin := absf(_drift_yaw) * 850.0 if not _braking and not _handbrake else 0.0
	return clampf(900.0 + kmh * ratio + wheelspin, 900.0, 7800.0)


func _update_glass(surface: String) -> void:
	_wetness = move_toward(_wetness, 0.0, STEP * 0.29)
	_splash = move_toward(_splash, 0.0, STEP * 1.25)
	_washer_spray = move_toward(_washer_spray, 0.0, STEP * 2.72)
	_impact = move_toward(_impact, 0.0, STEP * 1.8)
	if surface == "water":
		_splash_side = int(signf(_offset)) if absf(_offset) > 1.45 else 0
		var spray := clampf((_speed - 5.0) / 27.0, 0.0, 1.0)
		_wetness = 1.0
		_splash = move_toward(_splash, spray, STEP * 4.5)
		_mud = minf(1.0, _mud + (0.16 + spray * 1.2) * STEP)
	_wipe_time = maxf(0.0, _wipe_time - STEP)
	if _wipe_time > 0.0:
		_mud = move_toward(_mud, 0.0, STEP * 1.9)
	elif _wash_requested and _fluid >= 16.0:
		_wipe_time = 0.78
		_washer_spray = 1.0
		_fluid -= 16.0
	_wash_requested = false


func _hit_tree(from: Vector2, to: Vector2) -> bool:
	var trees := Obstacles.trees(_stage_id)
	# Test the nose and the body along the full physics step.
	var start := from + Vector2(1.02 * cos(_heading), 1.02 * sin(_heading))
	var end := to + Vector2(1.02 * cos(_heading), 1.02 * sin(_heading))
	while _tree_cursor < trees.size() and trees[_tree_cursor].x < from.x - 1.4:
		_tree_cursor += 1
	for index in range(_tree_cursor, trees.size()):
		var tree := trees[index]
		if tree.x > end.x + 1.4:
			break
		var trunk := Vector2(tree.x, tree.y)
		var nose_distance := Geometry2D.get_closest_point_to_segment(trunk, start, end).distance_to(trunk)
		var body_distance := Geometry2D.get_closest_point_to_segment(trunk, from, to).distance_to(trunk)
		if body_distance <= tree.z + 1.14 and _speed > 4.0:
			_mirror_mask |= 1 if tree.y < to.y else 2
		if minf(nose_distance, body_distance) <= tree.z + 0.88:
			return true
	return false


func _crash(kind: String, obstacle_id := "") -> void:
	var sector := "Стартовый участок" if _landmark_index == 0 else String(_notes[_landmark_index].label)
	if not _problems.has(sector):
		_problems.append(sector)

	_impact = 1.0
	_tag_velocity.x += 2.6
	var severity := clampf(_speed / 34.0, 0.0, 1.0)
	var major := kind in ["tree_crash", "obstacle_crash", "cliff", "dead_end"]
	_damage = minf(100.0, _damage + lerpf(8.0, 42.0 if major else 30.0, severity * severity))
	if major and kind != "cliff" and severity > 0.45:
		_glass_crack = maxf(_glass_crack, severity)
	_penalty += 4.0
	_speed = 0.0
	_boost_time = 0.0
	_drift_yaw = 0.0
	_tire_scrub = 0.0
	_recovery = RECOVERY_TIME
	_air_height = 0.0
	_vertical_speed = 0.0
	_set_event(kind, obstacle_id)


func _return_to_checkpoint() -> void:
	_distance = float(_checkpoints[_checkpoint_index])
	_branch = {}
	_branch_position = Vector2.ZERO
	_air_height = 0.0
	_offset = 0.0
	_heading = 0.0
	_steering = 0.0
	_tree_cursor = 0
	_landmark_index = 0
	while _landmark_index + 1 < _notes.size() and float(_notes[_landmark_index + 1]["at"]) <= _distance:
		_landmark_index += 1


func _set_event(kind: String, obstacle_id := "") -> void:
	_event = kind
	_obstacle_id = obstacle_id
	_event_serial += 1
