extends RefCounted
## Road-space metres for the car, course and navigator.

const Catalog = preload("res://stages/stage_catalog.gd")
const FIRST := -32
const LAST := 3892

static var _routes: Dictionary = {}


static func _bake(id: int) -> void:
	var centres := PackedVector3Array()
	var angles := PackedFloat32Array()
	var data := Catalog.config(id)
	var bearing := 0.0
	var horizontal := Vector2(0, -FIRST)
	for metre in range(FIRST, int(Catalog.length_m(id)) + 33):
		var height := _height(metre, data)
		centres.append(Vector3(horizontal.x, height, horizontal.y))
		angles.append(bearing)
		var turn := road_curvature(metre + 0.5, id)
		horizontal += Vector2(sin(bearing + turn * 0.5), -cos(bearing + turn * 0.5))
		bearing += turn
	_routes[id] = [centres, angles]


static func _height(metre: float, data: Dictionary) -> float:
	var phase := 1.6 if data.rain else 0.0
	var height := 3.9 * (sin(metre * 0.007 + phase) - sin(phase))
	height += 1.30 * sin(metre * 0.024) + 0.38 * sin(metre * 0.058)
	for crest: float in data.crests:
		var t := (metre - crest) / 19.0
		height += 2.8 * exp(-t * t)
	for fork: Dictionary in data.forks:
		if fork.cliff:
			var t := (metre - float(fork.from) + 6.0) / 35.0
			height += 4.1 * exp(-t * t)
	return height


static func frame(metres: float, id := -1) -> Transform3D:
	var stage_id := Catalog.active_id if id < 0 else id
	if not _routes.has(stage_id):
		_bake(stage_id)
	var centres: PackedVector3Array = _routes[stage_id][0]
	var angles: PackedFloat32Array = _routes[stage_id][1]
	var position := clampf(metres - FIRST, 0, centres.size() - 1)
	var i := mini(floori(position), centres.size() - 2)
	var t := position - i
	var bearing := lerpf(angles[i], angles[i + 1], t)
	var grade := lerpf(centres[i + 1].y - centres[i].y, centres[mini(i + 2, centres.size() - 1)].y - centres[i + 1].y, t)
	var forward := Vector3(sin(bearing), grade, -cos(bearing)).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	return Transform3D(Basis(right, right.cross(forward), -forward), centres[i].lerp(centres[i + 1], t))


static func road_curvature(metres: float, id := -1) -> float:
	for turn: Vector3 in Catalog.config(id).turns:
		if metres < turn.x - turn.y:
			break
		if metres <= turn.x + turn.y:
			var ramp := absf(metres - turn.x) / turn.y
			return turn.z * (1.0 - smoothstep(0.32, 1.0, ramp))
	return 0.0


static func branch_coordinates(world: Vector3, fork: Dictionary, id := -1) -> Vector2:
	var entrance := frame(fork.from, id)
	var relative := world - entrance.origin
	return Vector2(relative.dot(-entrance.basis.z.slide(Vector3.UP).normalized()), relative.dot(entrance.basis.x))


static func branch_point(fork: Dictionary, along: float, across: float, id := -1) -> Vector3:
	var entrance := frame(fork.from, id)
	var point := entrance.origin - entrance.basis.z.slide(Vector3.UP).normalized() * along + entrance.basis.x * across
	point.y = branch_height(fork, along, id)
	return point


static func branch_height(fork: Dictionary, along: float, id := -1) -> float:
	var start := frame(fork.from, id)
	var ledge := float(fork.length)
	var height := start.origin.y + clampf(along, 0.0, ledge) * (-start.basis.z.y * 0.55)
	if fork.cliff:
		height += 1.7 * sin(clampf(along / ledge, 0.0, 1.0) * PI * 0.71)
		height -= 18.0 * smoothstep(ledge, ledge + 6.0, along)
	return height
