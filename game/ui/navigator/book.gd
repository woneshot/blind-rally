extends Control

const Catalog = preload("res://stages/stage_catalog.gd")

const Route = preload("res://stages/forest/route3d.gd")

const SIZE := Vector2(460, 680)
const PAPER := Color("#e9ddbd")
const INK := Color("#253a32")
const GRID := Color("#cbbb97")
const ORANGE := Color("#a34627")
const WATER := Color("#297883")
const TRACK := Color("#366c55")
const MAP_SIZE := Vector2(384, 390)
const SCALE := 2.8
const AHEAD := 125.0
const BEHIND := 14.0

var _sheet: Control
var _map: Control
var _font: SystemFont
var _position_m := 0.0
var _target_m := 0.0
var _speed := 0.0
var _has_progress := false
var _map_scale := SCALE
var _map_origin := Vector2.ZERO
var _map_frame := Transform3D.IDENTITY
var _notes: Array[Dictionary]
var _checkpoints: Array
var _forks: Array


func _ready() -> void:
	_notes = Catalog.notes()
	_checkpoints = Catalog.checkpoints()
	_forks = Catalog.config().forks
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Bahnschrift", "Arial", "DejaVu Sans"])
	_font.font_weight = 700
	_sheet = Control.new()
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_sheet)
	_sheet.draw.connect(_draw_sheet)
	_map = Control.new()
	_map.position = Vector2(38, 158)
	_map.size = MAP_SIZE
	_map.clip_contents = true
	_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_map)
	_map.draw.connect(_draw_map)
	resized.connect(_fit)
	_fit()


func set_progress(meters: float, speed: float) -> void:
	if not is_finite(meters) or not is_finite(speed):
		return
	var previous_target := _target_m
	_target_m = clampf(meters, 0.0, float(Catalog.length_m()))
	_speed = maxf(speed, 0.0)
	if not _has_progress or _target_m < previous_target - 0.5 or absf(_target_m - _position_m) > 30.0:
		_position_m = _target_m
	_has_progress = true
	_redraw()


func reset_book() -> void:
	_position_m = 0.0
	_target_m = 0.0
	_speed = 0.0
	_has_progress = false
	_redraw()


func _process(delta: float) -> void:
	if absf(_position_m - _target_m) < 0.001:
		return
	_position_m = lerpf(_position_m, _target_m, 1.0 - exp(-10.0 * delta))
	_redraw()


func _redraw() -> void:
	if is_instance_valid(_sheet):
		_sheet.queue_redraw()
		_map.queue_redraw()


func _fit() -> void:
	var factor := minf(size.x / SIZE.x, size.y / SIZE.y)
	_sheet.scale = Vector2.ONE * factor
	_sheet.position = (size - SIZE * factor) * 0.5


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#13231d"))


func _draw_sheet() -> void:
	_sheet.draw_rect(Rect2(17, 16, 432, 650), Color("#0a1110"))
	_sheet.draw_rect(Rect2(12, 11, 428, 645), PAPER)
	_sheet.draw_rect(Rect2(12, 11, 428, 645), Color("#94856b"), false, 1.0)
	_sheet.draw_rect(Rect2(38, 27, 4, 23), ORANGE)
	for corner in [Vector2(23, 22), Vector2(429, 22), Vector2(23, 645), Vector2(429, 645)]:
		_sheet.draw_circle(corner, 2.3, Color("#8d785e"), true, -1.0, true)
	_text(_sheet, Vector2(50, 47), "КАРТА ШТУРМАНА", 18, INK)
	_text(_sheet, Vector2(243, 47), Catalog.title(), 15, ORANGE, 178)
	_rule(64)
	_sheet.draw_rect(Rect2(38, 122, 384, 3), Color("#c7b58f"))
	_sheet.draw_rect(Rect2(38, 122, 384 * clampf(_position_m / Catalog.length_m(), 0.0, 1.0), 3), TRACK)
	_text(_sheet, Vector2(38, 112), "%03d" % roundi(_position_m), 48, INK)
	_text(_sheet, Vector2(151, 110), "м от старта", 17, INK)
	_text(_sheet, Vector2(318, 110), "%d км/ч" % roundi(_speed * 3.6), 18, ORANGE)
	_text(_sheet, Vector2(38, 145), "ВПЕРЕДИ 125 м", 14, INK)
	_text(_sheet, Vector2(296, 145), "ПОЗАДИ 14 м", 14, INK)
	_sheet.draw_rect(Rect2(37, 157, MAP_SIZE.x + 2, MAP_SIZE.y + 2), Color("#9b8b6e"), false, 1.0)
	_text(_sheet, Vector2(39, 564), "Y  Развилка", 13, INK)
	_text(_sheet, Vector2(158, 564), "!  Опасность", 13, ORANGE)
	_text(_sheet, Vector2(290, 564), "≈  Вода / мост", 13, WATER)
	_sheet.draw_rect(Rect2(34, 574, 392, 67), Color("#ded0aa"))
	_sheet.draw_rect(Rect2(34, 574, 2, 67), ORANGE)
	var upcoming: Dictionary = {}
	for event: Dictionary in _notes:
		if _position_m <= float(event.get("until", float(event.at) + 8.0)) and float(event.at) <= _position_m + AHEAD:
			upcoming = event
			break
	if upcoming.is_empty():
		_text(_sheet, Vector2(46, 593), "ВИДИМЫЙ УЧАСТОК", 15, ORANGE)
		_text(_sheet, Vector2(46, 625), "Следуй по линии дороги", 21, INK)
	else:
		var distance := maxi(0, roundi(float(upcoming.at) - _position_m))
		_text(_sheet, Vector2(46, 592), "МАНЁВР СЕЙЧАС" if distance == 0 else "ЧЕРЕЗ %d м" % distance, 16, ORANGE)
		_text(_sheet, Vector2(46, 616), String(upcoming.label), 20, INK, 369)
		_text(_sheet, Vector2(46, 636), String(upcoming.call), 14, TRACK, 369)


func _draw_map() -> void:
	_map.draw_rect(Rect2(Vector2.ZERO, MAP_SIZE), Color("#f1e7c8"))
	for x: int in range(0, 385, 24):
		_map.draw_line(Vector2(x, 0), Vector2(x, MAP_SIZE.y), GRID, 1.0)
	for y: int in range(0, 391, 24):
		_map.draw_line(Vector2(0, y), Vector2(MAP_SIZE.x, y), GRID, 1.0)
	_layout_map()
	var road := PackedVector2Array()
	var start := maxf(0.0, _position_m - BEHIND)
	var finish := minf(float(Catalog.length_m()), _position_m + AHEAD)
	var meter := start
	while meter < finish:
		road.append(_project(meter))
		meter += 2.0
	road.append(_project(finish))
	if road.size() >= 2:
		_map.draw_polyline(road, Color("#366c551a"), 26.0, true)
		_map.draw_polyline(road, Color("#7b8e72"), 15.0, true)
		_map.draw_polyline(road, Color("#b5c4a4"), 11.0, true)
		_map.draw_polyline(road, TRACK, 2.5, true)
	_draw_forks(start, finish)
	for offset in [25.0, 50.0, 75.0, 100.0]:
		var at := _position_m + float(offset)
		if at > finish:
			break
		var point := _project(at)
		var tangent := (_project(at + 0.5) - _project(at - 0.5)).normalized()
		_map.draw_line(point, point + tangent.orthogonal() * 11.0, Color("#57715daa"), 1.0, true)
	for event: Dictionary in _notes:
		var at := float(event.at)
		if at >= start and at <= finish:
			_landmark(at, String(event.kind))
	for index in range(1, _checkpoints.size()):
		var checkpoint: float = _checkpoints[index]
		if checkpoint >= start and checkpoint <= finish:
			_draw_checkpoint(checkpoint, index)
	var car := _project(_position_m)
	_map.draw_arc(car, 22.0 + sin(_position_m * 0.13) * 2.0, 0, TAU, 30, Color("#a3462772"), 1.5, true)
	_map.draw_circle(car, 14, PAPER)
	_map.draw_colored_polygon(PackedVector2Array([
		car + Vector2(0, -12), car + Vector2(9, 10), car + Vector2(0, 6), car + Vector2(-9, 10),
	]), ORANGE)
	_map.draw_arc(car, 14, 0, TAU, 30, INK, 1.5, true)


func _draw_forks(start: float, finish: float) -> void:
	for fork: Dictionary in _forks:
		var entrance := float(fork.from)
		var length := float(fork.length)
		var visible_from := maxf(0.0, start - entrance)
		var visible_to := minf(length, finish - entrance)
		if visible_to <= visible_from:
			continue
		var branch_start := _project_world(Route.branch_point(fork, visible_from, 0.0))
		var branch_end := _project_world(Route.branch_point(fork, visible_to, 0.0))
		var color := ORANGE if fork.cliff else Color("#817861")
		_map.draw_dashed_line(branch_start, branch_end, color, 3.0, 6.0, true, true)
		if visible_to == length:
			var crossbar := (branch_end - branch_start).normalized().orthogonal() * 6.0
			_map.draw_line(branch_end - crossbar, branch_end + crossbar, color, 3.0, true)


func _project_world(world: Vector3) -> Vector2:
	var relative := world - _map_frame.origin
	return _map_origin + Vector2(relative.dot(_map_frame.basis.x), relative.dot(_map_frame.basis.z)) * _map_scale

func _layout_map() -> void:
	_map_frame = Route.frame(_position_m)
	var first := maxf(0.0, _position_m - BEHIND)
	var last := minf(float(Catalog.length_m()), _position_m + AHEAD)
	var minimum := Vector2.ZERO
	var maximum := Vector2.ZERO
	var meter := first
	while meter < last:
		var point := _relative(meter)
		minimum = minimum.min(point)
		maximum = maximum.max(point)
		meter += 2.0
	var end_point := _relative(last)
	minimum = minimum.min(end_point)
	maximum = maximum.max(end_point)
	var extent := maximum - minimum
	_map_scale = minf(SCALE, minf((MAP_SIZE.x - 48.0) / maxf(extent.x, 1.0), (MAP_SIZE.y - 36.0) / maxf(extent.y, 1.0)))
	_map_origin = MAP_SIZE * 0.5 - (minimum + maximum) * 0.5 * _map_scale


func _relative(meter: float) -> Vector2:
	var target := Route.frame(meter).origin - _map_frame.origin
	return Vector2(target.dot(_map_frame.basis.x), -target.dot(-_map_frame.basis.z))


func _project(meter: float) -> Vector2:
	return _map_origin + _relative(meter) * _map_scale

func _draw_checkpoint(meter: float, index: int) -> void:
	var pos := _project(meter)
	var marker := pos + Vector2(-29, 0)
	_map.draw_line(pos, marker, ORANGE, 1.5, true)
	_map.draw_circle(marker, 9, INK)
	_map.draw_circle(marker, 7, PAPER)
	_map.draw_circle(marker, 4, ORANGE)
	var label_pos := Vector2(clampf(marker.x - 14.0, 3.0, MAP_SIZE.x - 42.0), clampf(marker.y - 13.0, 14.0, MAP_SIZE.y - 3.0))
	_text(_map, label_pos, "КП %d" % index, 12, INK)

func _landmark(at: float, kind: String) -> void:
	var pos := _project(at)
	var side := -1.0 if pos.x > MAP_SIZE.x - 75.0 else 1.0
	var center := pos + Vector2(33.0 * side, 0)
	if kind == "ford" or kind == "bridge":
		_map.draw_line(pos + Vector2(-22, -4), pos + Vector2(22, -4), WATER, 4.0, true)
		_map.draw_line(pos + Vector2(-22, 4), pos + Vector2(22, 4), WATER, 4.0, true)
		if kind == "bridge":
			_map.draw_line(pos + Vector2(-9, -7), pos + Vector2(-9, 7), INK, 3.0)
			_map.draw_line(pos + Vector2(9, -7), pos + Vector2(9, 7), INK, 3.0)
	elif kind == "barn":
		_map.draw_rect(Rect2(center + Vector2(-9, -6), Vector2(18, 13)), ORANGE)
		_map.draw_colored_polygon(PackedVector2Array([center + Vector2(-12, -6), center + Vector2(0, -15), center + Vector2(12, -6)]), INK)
	elif kind == "pine":
		_map.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -16), center + Vector2(-10, 8), center + Vector2(10, 8)]), INK)
		_map.draw_line(center + Vector2(0, 6), center + Vector2(0, 12), ORANGE, 3.0)
	elif kind == "start" or kind == "finish":
		_map.draw_line(pos + Vector2(-20, 0), pos + Vector2(20, 0), ORANGE, 5.0)
	elif kind in ["left", "right"]:
		_text(_map, center + Vector2(-8, 6), "←" if kind == "left" else "→", 19, TRACK)
	elif kind == "fork":
		_map.draw_line(center + Vector2(0, 8), center + Vector2(0, -1), INK, 2.0, true)
		_map.draw_line(center + Vector2(0, -1), center + Vector2(-8, -9), INK, 2.0, true)
		_map.draw_line(center + Vector2(0, -1), center + Vector2(8, -9), INK, 2.0, true)
	else:
		_map.draw_colored_polygon(PackedVector2Array([
			center + Vector2(0, -12), center + Vector2(11, 8), center + Vector2(-11, 8),
		]), ORANGE)
		_text(_map, center + Vector2(-2, 5), "!", 13, PAPER)
	var tag := "%d" % int(at)
	_text(_map, center + Vector2(13.0 if side > 0.0 else -39.0, 5), tag, 14, INK)


func _text(canvas: Control, at: Vector2, content: String, points: int, color: Color, width: float = -1.0) -> void:
	canvas.draw_string(_font, at, content, HORIZONTAL_ALIGNMENT_LEFT, width, points, color)


func _rule(y: float) -> void:
	_sheet.draw_line(Vector2(38, y), Vector2(422, y), Color("#a99676"), 1.0, true)
