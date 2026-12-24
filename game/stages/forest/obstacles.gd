extends RefCounted
## Solid and breakable contacts live in the same road-space as the course meshes.

const Catalog = preload("res://stages/stage_catalog.gd")
const Route = preload("res://stages/forest/route3d.gd")
static var _trees: Dictionary = {}
static var _objects: Dictionary = {}


static func featured_trees(id := -1) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var data := Catalog.config(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = data.seed + 23112
	for m in range(47, int(data.length) - 30, 32):
		var at := m + rng.randf_range(-7.0, 7.0)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		if Catalog.surface_at(at, id) in ["water", "wood"] or absf(at - float(data.barn)) < 18.0:
			continue
		var x := side * (Catalog.road_half_width(at, id) + rng.randf_range(1.60, 2.60))
		if fork_at(at, x, id, 4.0).is_empty():
			result.append(Vector3(at, x, rng.randf_range(0.28, 0.43)))
	result.append(Vector3(data.pine, -5.6, 0.51))
	return result


static func trees(id := -1) -> Array[Vector3]:
	var stage_id := Catalog.active_id if id < 0 else id
	if not _trees.has(stage_id):
		var result := featured_trees(stage_id)
		var resource := "res://stages/%s/course/trunks.tres" % ("forest" if stage_id == 0 else "rain")
		if ResourceLoader.exists(resource):
			var data = load(resource)
			for trunk: Vector3 in data.trunks:
				result.append(trunk)
		result.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x)
		_trees[stage_id] = result
	return _trees[stage_id]


static func fork_at(metres: float, lateral: float, id := -1, margin := 0.0) -> Dictionary:
	var frame := Route.frame(metres, id)
	var point := frame.origin + frame.basis.x * lateral
	for fork: Dictionary in Catalog.config(id).forks:
		if metres < float(fork.from) - 2.0 - margin or metres > float(fork.from) + 65.0 + margin:
			continue
		var local := Route.branch_coordinates(point, fork, id)
		var half_width := 3.15 if fork.cliff else 2.8
		var runout := 12.0 if fork.cliff else 5.0
		if local.x >= -margin and local.x <= float(fork.length) + runout + margin and absf(local.y) <= half_width + margin:
			return fork
	return {}


static func objects(id := -1) -> Array[Dictionary]:
	var stage_id := Catalog.active_id if id < 0 else id
	if _objects.has(stage_id):
		return _objects[stage_id]
	var data := Catalog.config(stage_id)
	var result: Array[Dictionary] = []
	for i in range(data.forks.size()):
		var fork: Dictionary = data.forks[i]
		if fork.has("gate"):
			var gate := float(fork.gate)
			var half := Catalog.road_half_width(gate, stage_id)
			result.append(_object("gate_%d" % i, "gate", gate, 0.0, 0.22, half + 0.25, true))
			for side in [-1.0, 1.0]:
				var suffix := "left" if side < 0.0 else "right"
				result.append(_object("gate_post_%d_%s" % [i, suffix], "post", gate,
					float(side) * (half + 0.45), 0.20, 0.20, false))
	var bridge := float(data.wood)
	for side in [-1.0, 1.0]:
		var key := "bridge_left" if side < 0.0 else "bridge_right"
		result.append(_object(key, "barrier", bridge + 11.0, float(side) * 2.93, 11.0, 0.12, false))
	for at in [145.0, 469.0, 1061.0, 1694.0, 2240.0, 2850.0, 3340.0]:
		var side := 1.0 if int(at) % 2 == 0 else -1.0
		var width := Catalog.road_half_width(at, stage_id)
		result.append(_object("cone_%d" % int(at), "cone", at, side * (width - 0.17), 0.19, 0.17, true))
		result.append(_object("stake_%d" % int(at), "stake", at + 3.6, side * (width + 0.30), 0.12, 0.12, true))
	for at in [680.0, 1288.0, 2094.0, 2720.0, 3450.0]:
		var width := Catalog.road_half_width(at, stage_id)
		result.append(_object("stone_%d" % int(at), "stone", at, -(width + 1.5), 0.62, 0.78, false))
	_objects[stage_id] = result
	return result


static func _object(key: String, kind: String, at: float, x: float, half_m: float, half_x: float, broken: bool) -> Dictionary:
	return {"id": key, "kind": kind, "at": at, "offset": x, "half_m": half_m, "half_x": half_x, "breakable": broken}


static func track_limit(metres: float, lateral: float, id := -1) -> float:
	var frame := Route.frame(metres, id)
	var point := frame.origin + frame.basis.x * lateral
	# Give both visible branches their full width without widening the whole road.
	for fork: Dictionary in Catalog.config(id).forks:
		if metres < float(fork.from) - 3.0 or metres > float(fork.from) + 65.0:
			continue
		var p := Route.branch_coordinates(point, fork, id)
		if p.x > 0.0 and p.x < float(fork.length) + 3.0 and absf(p.y) <= 3.8:
			return 17.8
	return 11.0


static func contacts(from: Vector2, to: Vector2, broken: Dictionary = {}, id := -1) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	# Use an expanded footprint and a swept segment so speed cannot tunnel through bars.
	for item: Dictionary in objects(id):
		if broken.has(item.id):
			continue
		var min_end := float(item.at) - float(item.half_m) - 1.18
		var max_end := float(item.at) + float(item.half_m) + 1.18
		if maxf(from.x, to.x) < min_end or minf(from.x, to.x) > max_end:
			continue
		var radius := float(item.half_x) + 0.87
		if minf(from.y, to.y) <= float(item.offset) + radius and maxf(from.y, to.y) >= float(item.offset) - radius:
			result.append(item)
	for fork: Dictionary in Catalog.config(id).forks:
		if to.x < float(fork.from) or to.x > float(fork.from) + 65.0:
			continue
		var p := Route.frame(to.x, id) * Vector3(to.y, 0, 0)
		var local := Route.branch_coordinates(p, fork, id)
		if absf(local.y) <= 4.15 and local.x >= float(fork.length) and local.x < float(fork.length) + 7.0:
			var kind := "cliff" if fork.cliff else "barrier"
			result.append({"id": "%s_%d" % [kind, int(fork.from)], "kind": kind, "breakable": false})
	return result
