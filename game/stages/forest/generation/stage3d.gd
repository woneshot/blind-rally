@tool
extends Node3D

const Route = preload("res://stages/forest/route3d.gd")
const Catalog = preload("res://stages/stage_catalog.gd")
const Obstacles = preload("res://stages/forest/obstacles.gd")
const WaterShader = preload("res://stages/forest/materials/stage3d_water.gdshader")
const FoamShader = preload("res://stages/forest/materials/stage3d_foam.gdshader")
const GroundShader = preload("res://stages/forest/materials/stage3d_ground.gdshader")
const NeedlesShader = preload("res://stages/forest/materials/stage3d_needles.gdshader")

const FIRST := -20.0
const CHUNK := 45.0
const TERRAIN_CELL := 30.0
const CROSS := [-18.0, -14.0, -10.0, -7.0, -5.0, -1.0, -0.58, -0.49, -0.34, -0.25,
	0.0, 0.25, 0.34, 0.49, 0.58, 1.0, 5.0, 7.0, 10.0, 14.0, 18.0]
const FORK_CROSS := [-18.0, -17.0, -16.0, -15.0, -14.0, -13.0, -12.0, -11.0, -10.0, -9.0,
	-8.0, -7.0, -6.0, -5.0, -4.0, -1.0, -0.58, -0.49, -0.34, -0.25, 0.0, 0.25, 0.34, 0.49,
	0.58, 1.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 15.0, 16.0, 17.0, 18.0]
const DIRT := Color("#a78d60")
const MUD := Color("#786451")
const SOIL := Color("#8b7951")
const MOSS := Color("#6c7050")
const DARK := Color("#292b25")
const PAPER := Color("#f4dcad")
const AMBER := Color("#edac56")

@export_range(0, 1) var stage_id := 0
var _data: Dictionary
var _end: float
var _wood: float
var _rivers: Array
var _near_forks: Array[Dictionary] = []
var generated_trunks := PackedVector3Array()
var _earth: ShaderMaterial
var _solid: StandardMaterial3D
var _leaves: StandardMaterial3D
var _needles: ShaderMaterial
var _water: ShaderMaterial
var _foam: ShaderMaterial
var _pine: ArrayMesh
var _birch: ArrayMesh
var _grass: ArrayMesh
var _terrain_lookup: Dictionary = {}
var _noise := FastNoiseLite.new()
var _built := false


func _frame(metres: float) -> Transform3D:
	return Route.frame(metres, stage_id)


func _width(metres: float) -> float:
	return Catalog.road_half_width(metres, stage_id)


func _surface(metres: float) -> String:
	return Catalog.surface_at(metres, stage_id)


func _ready() -> void:
	if _built:
		return
	_built = true
	_data = Catalog.config(stage_id)
	_end = Catalog.length_m(stage_id) + 23.0
	_wood = _data.wood
	_rivers = _data.rivers
	_noise.seed = _data.seed
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.034
	_solid = _material(0.91)
	_leaves = _material(1.0)
	_leaves.cull_mode = BaseMaterial3D.CULL_DISABLED
	var grit := _gravel_texture()
	_earth = ShaderMaterial.new()
	_earth.shader = GroundShader
	_earth.set_shader_parameter("grain_texture", grit)
	_needles = ShaderMaterial.new()
	_needles.shader = NeedlesShader
	_needles.set_shader_parameter("grain_texture", grit)
	_water = ShaderMaterial.new()
	_water.shader = WaterShader
	_foam = ShaderMaterial.new()
	_foam.shader = FoamShader

	var bounds := _index_route()
	_build_terrain(bounds)
	_build_road()
	for interval: Vector2 in _rivers:
		_build_river(interval)
		_build_banks(interval)
	_build_bridge()
	_build_barn()
	_build_gate(0.0, "СТАРТ", AMBER)
	_build_gate(Catalog.length_m(stage_id), "ФИНИШ", PAPER)
	_build_signs()
	_build_fork_details()
	_build_objects()
	_build_forest()
	_build_roadside_detail()
	_build_obstacle_trees()
	_terrain_lookup.clear()


func _material(roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = roughness
	return material


func _gravel_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 18013
	var image := Image.create_empty(128, 128, false, Image.FORMAT_RGB8)
	for y in range(128):
		for x in range(128):
			var grain := rng.randf_range(0.73, 1.0)
			image.set_pixel(x, y, Color(grain, grain, grain))
	for i in range(490):
		var x := rng.randi_range(0, 127)
		var y := rng.randi_range(0, 127)
		var stone := rng.randf_range(0.48, 0.72)
		image.set_pixel(x, y, Color(stone, stone, stone))
		image.set_pixel((x + 1) % 128, y, Color(stone + 0.19, stone + 0.21, stone + 0.22))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _batch() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	return tool


func _vertex(tool: SurfaceTool, point: Vector3, tone: Color) -> void:
	tool.set_color(tone)
	tool.set_uv(Vector2(point.x, point.z) * 0.49)
	tool.add_vertex(point)


## Points follow clockwise winding when seen from the visible side.
func _triangle(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tone: Color) -> void:
	_vertex(tool, a, tone)
	_vertex(tool, b, tone)
	_vertex(tool, c, tone)


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, near: Color, far: Color) -> void:
	_vertex(tool, a, near)
	_vertex(tool, b, far)
	_vertex(tool, c, far)
	_vertex(tool, a, near)
	_vertex(tool, c, far)
	_vertex(tool, d, near)


func _finish_mesh(tool: SurfaceTool, material: Material) -> ArrayMesh:
	tool.generate_normals()
	if material == _water:
		tool.generate_tangents()
	tool.index()
	tool.set_material(material)
	return tool.commit()


func _place_mesh(label: String, tool: SurfaceTool, material: Material, parent: Node3D, collision: bool = false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = _finish_mesh(tool, material)
	parent.add_child(node)
	if collision:
		node.create_trimesh_collision()
	return node


func _index_route() -> Rect2:
	var bounds := Rect2(Vector2.ZERO, Vector2.ZERO)
	for meter in range(int(FIRST), int(_end) + 1, 3):
		var frame := _frame(float(meter))
		var xz := Vector2(frame.origin.x, frame.origin.z)
		bounds = bounds.expand(xz)
		var cell := Vector2i((xz / TERRAIN_CELL).floor())
		if not _terrain_lookup.has(cell):
			_terrain_lookup[cell] = PackedVector3Array()
		var points: PackedVector3Array = _terrain_lookup[cell]
		points.append(frame.origin)
		_terrain_lookup[cell] = points
	return bounds.grow(100.0)


func _distant_ground(x: float, z: float) -> float:
	var low := _noise.get_noise_2d(x * 0.27, z * 0.27)
	return -0.7 + low * 14.0 + _noise.get_noise_2d(x * 0.8 + 80.0, z * 0.8) * 2.6


func _terrain_y(x: float, z: float) -> float:
	var cell := Vector2i((Vector2(x, z) / TERRAIN_CELL).floor())
	var closest := 3600.0
	var height := 0.0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := cell + Vector2i(dx, dz)
			if not _terrain_lookup.has(key):
				continue
			for center: Vector3 in _terrain_lookup[key]:
				var distance := (Vector2(x, z) - Vector2(center.x, center.z)).length_squared()
				if distance < closest:
					closest = distance
					height = center.y
	var distance := sqrt(closest)
	var land := lerpf(height - 1.87, _distant_ground(x, z), smoothstep(18.0, 42.0, distance))
	for fork: Dictionary in _data.forks:
		if not fork.cliff:
			continue
		var local := Route.branch_coordinates(Vector3(x, 0, z), fork, stage_id)
		var along := smoothstep(10.0, float(fork.length) + 5.0, local.x)
		along *= 1.0 - smoothstep(float(fork.length) + 32.0, float(fork.length) + 77.0, local.x)
		land -= 20.0 * along * (1.0 - smoothstep(9.0, 26.0, absf(local.y)))
	return land


func _terrain_tone(x: float, z: float) -> Color:
	var patch := _noise.get_noise_2d(x + 223.0, z - 64.0)
	return MOSS.lerp(SOIL, smoothstep(-0.50, 0.48, patch)).darkened(0.10)


func _build_terrain(bounds: Rect2) -> void:
	const STEP := 6.0
	const TILES := 14
	var regions := Vector2i((bounds.size / (STEP * TILES)).ceil())
	var x_count := regions.x * TILES + 1
	var z_count := regions.y * TILES + 1
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for z in range(z_count):
		for x in range(x_count):
			var p := bounds.position + Vector2(x, z) * STEP
			points.append(Vector3(p.x, _terrain_y(p.x, p.y), p.y))
			colors.append(Color(_terrain_tone(p.x, p.y), 0.0))
	for region_z in range(regions.y):
		for region_x in range(regions.x):
			var tool := _batch()
			for z in range(region_z * TILES, (region_z + 1) * TILES):
				for x in range(region_x * TILES, (region_x + 1) * TILES):
					var i := z * x_count + x
					_vertex(tool, points[i], colors[i])
					_vertex(tool, points[i + 1], colors[i + 1])
					_vertex(tool, points[i + x_count + 1], colors[i + x_count + 1])
					_vertex(tool, points[i], colors[i])
					_vertex(tool, points[i + x_count + 1], colors[i + x_count + 1])
					_vertex(tool, points[i + x_count], colors[i + x_count])
			_place_mesh("Terrain_%d_%d" % [region_x, region_z], tool, _earth, self)


func _river_cut(meter: float, side: float) -> float:
	var lower := 0.0
	for interval: Vector2 in _rivers:
		if meter < interval.x - 4.0 or meter > interval.y + 5.0:
			continue
		var mask := smoothstep(interval.x - 4.0, interval.x + 2.0, meter) * (1.0 - smoothstep(interval.y - 3.0, interval.y + 5.0, meter))
		var offroad := smoothstep(3.15, 5.85, absf(side))
		if interval.x == _wood:
			lower += mask * 2.2 * smoothstep(2.73, 5.40, absf(side))
		else:
			lower += mask * lerpf(0.052, 0.99, offroad)
	return lower


func _ground_y(frame: Transform3D, meter: float, side: float) -> float:
	var width := _width(meter)
	var across := absf(side)
	var coefficient := across / width
	var rut := (1.0 - smoothstep(0.045, 0.168, absf(coefficient - 0.415))) * 0.075
	var grade := -0.055 * coefficient - rut
	var p := frame.origin + frame.basis.x * side
	if across > width:
		var bank := 0.90 + 0.60 * sin(meter * 0.019 + signf(side) * 1.9)
		bank += _noise.get_noise_2d(p.x * 1.8, p.z * 1.8) * 0.87
		if stage_id == 1:
			bank += 0.82 + 0.44 * sin(meter * 0.053 - signf(side) * 1.3)
		grade = lerpf(-0.055, bank, smoothstep(width, 8.7, across))
		if across > 11.0:
			grade = lerpf(grade, _terrain_y(p.x, p.z) - frame.origin.y, smoothstep(11.0, 18.0, across))
		var fork := _fork_grade(meter, p, width, side)
		if fork.y > 0.0:
			grade = lerpf(grade, fork.x - frame.origin.y, fork.y)
	return p.y + grade - _river_cut(meter, side)


func _fork_grade(metres: float, point: Vector3, width: float, side: float) -> Vector2:
	for fork: Dictionary in _data.forks:
		if metres < float(fork.from) - 2.0 or metres > float(fork.from) + 65.0 or side * float(fork.side) < 0.0:
			continue
		var local := Route.branch_coordinates(point, fork, stage_id)
		var ledge := float(fork.length)
		var influence := smoothstep(4.0, 13.0, local.x)
		var wall := 1.0 - smoothstep(ledge + 7.0, ledge + 16.0, local.x)
		var width_mask := 1.0 - smoothstep(2.5, 5.4, absf(local.y))
		var road_mask := smoothstep(width - 0.05, width + 0.65, absf(side))
		var height := Route.branch_height(fork, local.x, stage_id)
		if fork.cliff:
			width_mask = maxf(width_mask, smoothstep(ledge - 5.0, ledge + 1.0, local.x)
				* (1.0 - smoothstep(4.5, 8.0, absf(local.y))))
		return Vector2(height, influence * wall * width_mask * road_mask)
	return Vector2.ZERO


func _ground_point(frame: Transform3D, meter: float, side: float) -> Vector3:
	var p := frame.origin + frame.basis.x * side
	p.y = _ground_y(frame, meter, side)
	return p


func _section(meter: float, slots: Array) -> PackedVector3Array:
	var frame := _frame(meter)
	var width := _width(meter)
	var points := PackedVector3Array()
	for slot: float in slots:
		var side := slot * width if absf(slot) <= 1.0 else slot
		points.append(_ground_point(frame, meter, side))
	return points


func _road_tone(meters: float, across: float) -> Color:
	var base := DIRT if stage_id == 0 else Color("#797052")
	match _surface(meters):
		"mud": base = MUD if stage_id == 0 else Color("#665646")
		"water": base = MUD.darkened(0.17)
		"wood": base = Color("#695846")
	if across > 1.0:
		var speckle := _noise.get_noise_2d(meters * 2.9, across * 6.1)
		return SOIL.lerp(MOSS, smoothstep(1.8, 8.0, across)).lightened(speckle * 0.19)
	var tone := _noise.get_noise_2d(meters * 2.1, across * 99.0) * 0.12
	var track := smoothstep(0.046, 0.194, absf(across - 0.42))
	return base.lightened(tone + 0.12 * track).darkened(0.13 * smoothstep(0.72, 1.0, across))


func _wet_bank(meter: float) -> float:
	var wet := 0.0
	if stage_id == 1:
		wet = 0.37 + 0.22 * smoothstep(0.0, 0.75, sin(meter * 0.038 + 0.6))
	for river: Vector2 in _rivers:
		if river.x == _wood:
			continue
		var approach := smoothstep(river.x - 9.0, river.x + 1.0, meter)
		var exit := 1.0 - smoothstep(river.y - 3.0, river.y + 21.0, meter)
		wet = maxf(wet, approach * exit)
	return wet


func _build_road() -> void:
	var start := FIRST
	while start < _end:
		var end := minf(_end, start + CHUNK)
		var road := _batch()
		var apron := _batch()
		var meter := start
		_near_forks.clear()
		for fork: Dictionary in _data.forks:
			if start <= float(fork.from) + 70.0 and end >= float(fork.from) - 4.0:
				_near_forks.append(fork)
		var slots := CROSS if _near_forks.is_empty() else FORK_CROSS
		var near := _section(meter, slots)
		while meter < end:
			var next := minf(end, meter + (1.66 if _near_forks.is_empty() else 0.85))
			for interval: Vector2 in _rivers:
				if interval.x > meter and interval.x < next:
					next = interval.x
				if interval.y > meter and interval.y < next:
					next = interval.y
			var far := _section(next, slots)
			var near_wet := _wet_bank(meter)
			var far_wet := _wet_bank(next)
			for lane in range(slots.size() - 1):
				var a := float(slots[lane])
				var b := float(slots[lane + 1])
				var across := absf((a + b) * 0.5)
				var tone := _road_tone((meter + next) * 0.5, across)
				var batch := road if absf(a) <= 1.0 and absf(b) <= 1.0 else apron
				if batch == apron and not _near_forks.is_empty():
					var p := (near[lane] + near[lane + 1] + far[lane] + far[lane + 1]) * 0.25
					tone = _fork_tone(p, tone)
				_quad(batch, near[lane], far[lane], far[lane + 1], near[lane + 1], Color(tone, near_wet), Color(tone, far_wet))
			near = far
			meter = next
		_place_mesh("Road_%d" % int(start), road, _earth, self, true)
		_place_mesh("Verges_%d" % int(start), apron, _earth, self, true)
		start = end


func _fork_tone(world: Vector3, soil: Color) -> Color:
	for fork in _near_forks:
		var local := Route.branch_coordinates(world, fork, stage_id)
		var width := 3.15 if fork.cliff else 2.8
		var ledge := float(fork.length)
		var cover := (1.0 - smoothstep(width - 0.5, width + 0.45, absf(local.y))) * smoothstep(-1, 9, local.x)
		cover *= 1.0 - smoothstep(ledge - 1.0, ledge + (1.8 if fork.cliff else 6.0), local.x)
		var tyre := 1.0 - smoothstep(0.22, 0.65, absf(absf(local.y) - 1.08))
		var earth := Color("#9c825b") if stage_id == 0 else Color("#77705e")
		var cliff := smoothstep(ledge - 0.2, ledge + 2.0, local.x) * (1.0 - smoothstep(ledge + 5.0, ledge + 10.0, local.x))
		cliff *= (1.0 - smoothstep(3.0, 7.0, absf(local.y))) if fork.cliff else 0.0
		soil = soil.lerp(earth.darkened(tyre * 0.22), cover).lerp(Color("#4a453b"), cliff)
	return soil


func _water_point(meter: float, side: float, interval: Vector2) -> Vector3:
	var bend := sin(side * 0.12 + interval.x) * smoothstep(4.5, 17.0, absf(side)) * 1.7
	var frame := _frame(meter + bend)
	var p := frame.origin + frame.basis.x * side
	if interval.x == _wood:
		p.y = _frame(_wood + 10.0).origin.y - 0.96
	else:
		p.y = _frame(meter).origin.y + 0.065
	return p


func _build_river(interval: Vector2) -> void:
	var bed := _batch()
	var length := interval.y - interval.x
	for row in range(12):
		var a := interval.x + row * length / 12.0
		var b := interval.x + (row + 1) * length / 12.0
		for i in range(24):
			var left := -36.0 + i * 3.0
			var right := left + 3.0
			_river_vertex(bed, a, left, interval)
			_river_vertex(bed, b, left, interval)
			_river_vertex(bed, b, right, interval)
			_river_vertex(bed, a, left, interval)
			_river_vertex(bed, b, right, interval)
			_river_vertex(bed, a, right, interval)
	var mesh := _place_mesh("Water_%d" % int(interval.x), bed, _water, self)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _river_vertex(tool: SurfaceTool, meter: float, side: float, interval: Vector2) -> void:
	var point := _water_point(meter, side, interval)
	var bed_y := _ground_y(_frame(meter), meter, side)
	var shore := minf(meter - interval.x, interval.y - meter)
	var depth := clampf((point.y - bed_y) / 1.28, 0.0, 1.0)
	depth *= lerpf(0.24, 1.0, smoothstep(0, 3.0, shore))
	tool.set_uv(Vector2(side, meter - interval.x))
	tool.set_color(Color(depth, clampf(1.0 - shore / 2.4, 0.0, 1.0), 0.0))
	tool.add_vertex(point)


func _build_banks(interval: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(interval.x) + 90863
	var bank := _batch()
	var wake := _batch()
	for edge in [interval.x - 1.0, interval.y + 1.2]:
		for side in [-1.0, 1.0]:
			for i in range(22):
				var at := float(edge) + rng.randf_range(-1.3, 1.3)
				var x := float(side) * rng.randf_range(5.1, 13.8)
				var p := _ground_point(_frame(at), at, x)
				var size := rng.randf_range(0.12, 0.59)
				var color := Color("#625d4f").lerp(Color("#98917d"), rng.randf())
				_round(bank, p - Vector3.UP * 0.085, p + Vector3.UP * size * 0.59,
					size, size * 0.44, 6, rng.randf() * TAU, color, 0.32)
				if i % 3 == 0:
					for blade in range(7):
						var a := blade * 2.39996
						var out := Vector3(cos(a), 0, sin(a))
						var perpendicular := out.cross(Vector3.UP) * 0.025
						var leaf := p + out * 0.21
						_triangle(bank, leaf - perpendicular, leaf + perpendicular,
							leaf + out * 0.22 + Vector3.UP * rng.randf_range(0.35, 0.71), Color("#737342"))
	var center := (interval.x + interval.y) * 0.5
	for side in [-1.0, 1.0]:
		for i in range(5):
			var at := center + rng.randf_range(-4.2, 4.2)
			var lateral := float(side) * (5.9 + i * 1.85 + rng.randf())
			var p := _water_point(at, lateral, interval)
			var radius := rng.randf_range(0.24, 0.49)
			var bed_y := _ground_y(_frame(at), at, lateral)
			var offset := Vector3(rng.randf_range(-0.10, 0.12), 0.07, rng.randf_range(-0.11, 0.09))
			var phase := rng.randf() * TAU
			var stone := Color("#484d45").lightened(rng.randf_range(0.06, 0.19))
			_round(bank, Vector3(p.x, minf(bed_y, p.y - 0.18), p.z), p + offset,
				radius * 0.77, radius, 7, phase, stone.darkened(0.16), 0.24)
			_round(bank, p + offset, p + offset * 1.6 + Vector3.UP * (0.08 + radius * 0.38),
				radius, radius * 0.39, 7, phase, stone, 0.24)
			_wake_quad(wake, at, lateral, radius, interval)
	var mesh := _place_mesh("RiverBanks_%d" % int(interval.x), bank, _leaves, self)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var streaks := _place_mesh("RiverWakes_%d" % int(interval.x), wake, _foam, self)
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _wake_quad(tool: SurfaceTool, meter: float, side: float, radius: float, interval: Vector2) -> void:
	for uv: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(3, 1), Vector2(-1, -1), Vector2(3, 1), Vector2(3, -1)]:
		var p := _water_point(meter + uv.y * radius * 1.64, side + uv.x * radius * 1.49, interval)
		tool.set_uv(uv)
		tool.add_vertex(p + Vector3.UP * 0.017)


func _box(tool: SurfaceTool, center: Vector3, size: Vector3, tone: Color, axes: Basis = Basis.IDENTITY) -> void:
	var h := size * 0.5
	var a := center + axes * Vector3(-h.x, -h.y, h.z)
	var b := center + axes * Vector3(-h.x, -h.y, -h.z)
	var c := center + axes * Vector3(h.x, -h.y, -h.z)
	var d := center + axes * Vector3(h.x, -h.y, h.z)
	var up := axes.y * size.y
	var top := tone.lightened(0.06)
	var side := tone.darkened(0.13)
	_quad(tool, a + up, b + up, c + up, d + up, top, top)
	_quad(tool, d, c, b, a, side, side)
	_quad(tool, a, a + up, d + up, d, tone, tone)
	_quad(tool, c, c + up, b + up, b, tone, tone)
	_quad(tool, b, b + up, a + up, a, side, side)
	_quad(tool, d, d + up, c + up, c, side, side)


func _beam(tool: SurfaceTool, from: Vector3, to: Vector3, width: float, depth: float, tone: Color) -> void:
	var direction := (to - from).normalized()
	var x := direction.cross(Vector3.FORWARD).normalized()
	if x.is_zero_approx():
		x = Vector3.RIGHT
	var axes := Basis(x, direction, x.cross(direction))
	_box(tool, (from + to) * 0.5, Vector3(width, from.distance_to(to), depth), tone, axes)


func _upright(meter: float, side: float) -> Transform3D:
	var frame := _frame(meter)
	var right := frame.basis.x
	var around := Basis(right, Vector3.UP, right.cross(Vector3.UP))
	return Transform3D(around, _ground_point(frame, meter, side))


func _landmark(label: String, meter: float, side: float) -> Node3D:
	var group := Node3D.new()
	group.name = label
	group.transform = _upright(meter, side)
	add_child(group)
	return group


func _build_bridge() -> void:
	var timber := _batch()
	var boards := _batch()
	var plank := Color("#977b5d")
	var oak := Color("#645142")
	var ends := [_wood, _wood + 21.9]
	for i in range(61):
		var at := _wood + 0.12 + i * 0.36
		var frame := _frame(at)
		var tint := plank.lightened(0.14 * sin(i * 2.193)).darkened(0.10 * cos(i * 0.624))
		_box(boards, frame.origin + Vector3.UP * 0.035, Vector3(5.86, 0.12, 0.343), tint, frame.basis)
		if i % 3 == 0:
			for side in [-1.0, 1.0]:
				_box(boards, frame.origin + frame.basis * Vector3(float(side) * 2.68, 0.10, 0.06),
					Vector3(0.10, 0.011, 0.10), DARK, frame.basis)
	for side in [-1.0, 1.0]:
		var x := float(side) * 2.93
		for i in range(9):
			var at := lerpf(ends[0], ends[1], i / 8.0)
			var frame := _frame(at)
			_box(timber, frame * Vector3(x, 0.42, 0.0), Vector3(0.23, 1.21, 0.27), oak)
			if i in [0, 8]:
				_box(timber, frame * Vector3(x, 0.94, 0.15), Vector3(0.28, 0.14, 0.065), PAPER)
			if i == 8:
				continue
			var next_frame := _frame(lerpf(ends[0], ends[1], (i + 1) / 8.0))
			for height in [-0.23, 0.45, 0.85]:
				_beam(timber, frame * Vector3(x, height, 0), next_frame * Vector3(x, height, 0), 0.16, 0.16, oak.lightened(0.11))
		for at in [_wood + 3.0, _wood + 12.0, _wood + 19.0]:
			var frame := _frame(at)
			_box(timber, frame * Vector3(x * 0.78, -0.67, 0.0), Vector3(0.30, 1.69, 0.30), oak.darkened(0.18))
	_place_mesh("BridgeTimber", timber, _solid, self)
	_place_mesh("BridgeDeck", boards, _solid, self)


func _build_barn() -> void:
	var group := _landmark("RedBarn", _data.barn, 11.8 if stage_id == 0 else -11.6)
	var wood := _batch()
	var red := Color("#ad4e35") if stage_id == 0 else Color("#626e5f")
	var shadow := Color("#72352e") if stage_id == 0 else Color("#3e4b42")
	var eave := Color("#d6b58a")
	var roof := Color("#393b3b")
	_box(wood, Vector3(0.0, 1.69, 0.0), Vector3(8.1, 4.25, 8.4), shadow)
	var peak_front := Vector3(0, 6.05, 4.204)
	var peak_back := Vector3(0, 6.05, -4.204)
	_triangle(wood, Vector3(-4.05, 3.79, 4.204), peak_front, Vector3(4.05, 3.79, 4.204), red)
	_triangle(wood, Vector3(4.05, 3.79, -4.204), peak_back, Vector3(-4.05, 3.79, -4.204), red)
	for i in range(32):
		var x := -3.92 + i * 0.253
		var tint := red.lerp(shadow, 0.12 + 0.09 * sin(i * 6.42) + 0.12 * cos(i * 2.95))
		var board_height := 3.95 + (1.0 - absf(x) / 4.08) * 2.21
		_box(wood, Vector3(x, board_height * 0.5 - 0.15, 4.204), Vector3(0.238, board_height, 0.094), tint)
		_box(wood, Vector3(x, 1.7, -4.22), Vector3(0.238, 4.08, 0.075), tint)
		_box(wood, Vector3(-4.072, 1.7, x * 1.037), Vector3(0.083, 4.08, 0.248), tint.darkened(0.08))
		_box(wood, Vector3(4.072, 1.7, x * 1.037), Vector3(0.083, 4.08, 0.248), tint.darkened(0.08))
	for side in [-1, 1]:
		var s := float(side)
		var tilt := Basis(Vector3.BACK, -s * 0.48)
		for band in range(19):
			var z := -4.4 + 0.49 * band
			_box(wood, Vector3(s * 2.17, 5.01, z), Vector3(4.97, 0.16, 0.488), roof.lightened(0.057 * sin(band * 1.728)), tilt)
		_beam(wood, Vector3(s * 4.36, 3.88, 4.57), Vector3(0, 6.14, 4.57), 0.18, 0.18, eave)
		_beam(wood, Vector3(s * 4.36, 3.88, -4.58), Vector3(0, 6.14, -4.58), 0.18, 0.18, shadow)
		for z in [-4.25, 4.26]:
			_box(wood, Vector3(s * 3.97, 1.82, z), Vector3(0.17, 4.04, 0.15), eave.darkened(0.14))
		var door_x := s * 1.0
		_box(wood, Vector3(door_x, 1.45, 4.30), Vector3(1.93, 2.99, 0.10), shadow.darkened(0.48))
		_beam(wood, Vector3(door_x - 0.84, 0.18, 4.41), Vector3(door_x + 0.84, 2.68, 4.41), 0.15, 0.08, eave)
		_beam(wood, Vector3(door_x + 0.84, 0.18, 4.41), Vector3(door_x - 0.84, 2.68, 4.41), 0.15, 0.08, eave)
		_window(wood, Vector3(s * 2.90, 1.88, 4.29), eave)
	for z in [-2.65, 0.0, 2.65]:
		_window(wood, Vector3(-4.124, 2.01, z), eave, Basis(Vector3.UP, -PI * 0.5))
	_box(wood, Vector3(0.0, 3.02, 4.33), Vector3(4.21, 0.17, 0.15), eave)
	_box(wood, Vector3(0.0, 4.67, 4.30), Vector3(0.91, 0.57, 0.10), DARK)
	for i in range(5):
		_box(wood, Vector3(0.0, 4.44 + i * 0.118, 4.37), Vector3(0.96, 0.053, 0.06), shadow)
	_box(wood, Vector3(0.0, 6.14, 0.0), Vector3(0.31, 0.18, 9.29), roof.lightened(0.15))
	_place_mesh("SidingAndRoof", wood, _solid, group)


func _window(tool: SurfaceTool, center: Vector3, trim: Color, axes: Basis = Basis.IDENTITY) -> void:
	_box(tool, center, Vector3(1.02, 0.91, 0.10), trim, axes)
	_box(tool, center + axes.z * 0.056, Vector3(0.80, 0.69, 0.04), Color("#564732"), axes)
	_box(tool, center + axes.z * 0.085, Vector3(0.07, 0.75, 0.03), trim, axes)
	_box(tool, center + axes.z * 0.085, Vector3(0.84, 0.07, 0.03), trim, axes)


func _build_gate(meter: float, label: String, color: Color) -> void:
	var group := _landmark("Start" if meter <= 0.0 else "Finish", meter, 0.0)
	var gate := _batch()
	for x in [-4.65, 4.65]:
		_box(gate, Vector3(x, 1.93, 0), Vector3(0.29, 4.2, 0.33), DARK)
		for i in range(5):
			_box(gate, Vector3(x, 0.38 + i * 0.72, 0), Vector3(0.305, 0.33, 0.35), color)
		_beam(gate, Vector3(x, 1.78, -0.03), Vector3(x * 1.16, -0.11, -1.62), 0.12, 0.17, DARK)
	_box(gate, Vector3(0, 3.77, 0), Vector3(9.72, 0.90, 0.31), DARK)
	_box(gate, Vector3(0, 4.24, 0), Vector3(9.73, 0.094, 0.36), color)
	for side in [-1.0, 1.0]:
		for i in range(7):
			var z := float(side)
			var x := z * (3.30 + i * 0.29)
			_box(gate, Vector3(x, 3.89 - float(i % 2) * 0.26, 0.169), Vector3(0.25, 0.24, 0.045), color)
	_place_mesh("GateStructure", gate, _solid, group)
	var marks := _batch()
	for row in range(2):
		for column in range(15):
			var a := meter - 0.64 + row * 0.42
			var b := a + 0.38
			var x := -3.23 + column * 0.43
			var front := _frame(a)
			var back := _frame(b)
			var raised := Vector3.UP * 0.021
			var tone := color.darkened(0.18) if (row + column) % 2 == 0 else DARK
			_quad(marks, _ground_point(front, a, x) + raised, _ground_point(back, b, x) + raised,
				_ground_point(back, b, x + 0.415) + raised, _ground_point(front, a, x + 0.415) + raised, tone, tone)
	var stripes := _place_mesh("TimingStripe_%d" % int(meter), marks, _solid, self)
	stripes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var lettering := Label3D.new()
	lettering.text = label
	lettering.font_size = 89
	lettering.pixel_size = 0.0082
	lettering.modulate = color
	lettering.outline_size = 0
	lettering.position = Vector3(0, 3.78, 0.194)
	lettering.shaded = true
	group.add_child(lettering)


func _build_signs() -> void:
	var signs: Array[Vector2] = []
	for interval: Vector2 in _rivers:
		if interval.x != _wood:
			signs.append(Vector2(interval.x - 9.0, 0.0))
	for turn: Vector3 in _data.turns:
		if absf(turn.z) > 0.024 and absf(turn.z) < 0.037:
			signs.append(Vector2(turn.x - turn.y + 2.0, signf(turn.z)))
	for info: Vector2 in signs:
		var turn := info.y
		var side := -turn if turn != 0.0 else 1.0
		var group := _landmark("Marker_%d" % int(info.x), info.x, side * (_width(info.x) + 1.0))
		var sign := _batch()
		_box(sign, Vector3(0, 0.68, 0), Vector3(0.13, 1.48, 0.14), DARK)
		_box(sign, Vector3(0, 1.37, 0.035), Vector3(1.26, 0.69, 0.12), DARK)
		_box(sign, Vector3(0, 1.37, 0.10), Vector3(1.14, 0.57, 0.045), AMBER if turn != 0 else Color("#789e99"))
		if turn != 0.0:
			var tip := Vector3(turn * 0.27, 1.37, 0.132)
			_beam(sign, Vector3(-turn * 0.14, 1.57, 0.132), tip, 0.107, 0.038, DARK)
			_beam(sign, Vector3(-turn * 0.14, 1.17, 0.132), tip, 0.107, 0.038, DARK)
		else:
			for y in [1.26, 1.46]:
				for i in range(4):
					var x := -0.40 + i * 0.20
					_beam(sign, Vector3(x, y + i % 2 * 0.07, 0.135), Vector3(x + 0.2, y + (i + 1) % 2 * 0.07, 0.135), 0.050, 0.029, PAPER)
		_place_mesh("Marker", sign, _solid, group)
		if turn == 0.0:
			for entry in [info.x + 9.0, info.x + 24.0]:
				var bank := _landmark("FordStakes_%d" % int(entry), entry, 0.0)
				var stakes := _batch()
				var width := _width(entry) + 0.72
				for x in [-width, width]:
					_box(stakes, Vector3(x, 0.29, 0), Vector3(0.15, 1.7, 0.16), DARK)
					for i in range(3):
						_box(stakes, Vector3(x, 0.42 + i * 0.27, 0), Vector3(0.157, 0.119, 0.168), PAPER)
				_place_mesh("BorderStakes", stakes, _solid, bank)


func _build_fork_details() -> void:
	for i in range(_data.forks.size()):
		var fork: Dictionary = _data.forks[i]
		var end := float(fork.length)
		var origin := Route.branch_point(fork, end, 0.0, stage_id)
		var start := _frame(fork.from)
		var group := Node3D.new()
		group.name = "Fork_%d" % i
		group.transform = Transform3D(Basis(start.basis.x, Vector3.UP, start.basis.x.cross(Vector3.UP)), origin)
		add_child(group)
		var props := _batch()
		if fork.cliff:
			# A broken verge and sparse survey stakes disclose the missing road at the lip.
			for x in [-3.50, 3.5]:
				var tilt := Basis(Vector3.BACK, -0.21 * signf(x))
				_box(props, Vector3(x, 0.16, 1.3), Vector3(0.13, 0.99, 0.15), DARK, tilt)
				_box(props, Vector3(x - signf(x) * 0.10, 0.53, 1.39), Vector3(0.18, 0.17, 0.06), PAPER, tilt)
			for j in range(8):
				var x := -4.9 + j * 1.39
				var radius := 0.27 + 0.14 * sin(j * 2.18)
				_round(props, Vector3(x, -0.43, 0.37), Vector3(x + 0.04, 0.04, 0.25),
					radius, radius * 0.7, 5, j * 2.4, Color("#6e6253"), 0.27)
		else:
			# A forestry landing ends at a low stacked timber barricade.
			for row in range(3):
				for col in range(3 - row):
					var y := 0.19 + row * 0.29
					var z := -0.61 + col * 0.48 + row * 0.18
					var axis := Basis(Vector3.FORWARD, -PI * 0.5)
					var log_center := Vector3(0.0, y, z)
					_box(props, log_center, Vector3(0.32, 7.05, 0.34), Color("#6a5140").lightened(row * 0.06), axis)
			for x in [-3.0, 3.0]:
				_box(props, Vector3(x, 0.46, 0.33), Vector3(0.18, 1.17, 0.18), DARK)
				_box(props, Vector3(x, 0.84, 0.42), Vector3(0.21, 0.19, 0.035), AMBER)
		_place_mesh("ForestryProps", props, _solid, group)


func _build_objects() -> void:
	var breakable_root := Node3D.new()
	breakable_root.name = "Breakables"
	add_child(breakable_root)
	var fixed := Node3D.new()
	fixed.name = "FixedObstacles"
	add_child(fixed)
	for item: Dictionary in Obstacles.objects(stage_id):
		var kind := String(item.kind)
		if kind == "barrier":
			continue # Bridge rails already use the same centre and width.
		var mesh := _batch()
		var group := Node3D.new()
		group.name = item.id
		group.transform = _upright(item.at, item.offset)
		var parent := breakable_root if item.breakable else fixed
		parent.add_child(group)
		match kind:
			"gate":
				var reach := float(item.half_x)
				_box(mesh, Vector3(0, 0.90, 0), Vector3(reach * 2.0, 0.16, 0.12), Color("#c88e44"))
				for i in range(9):
					var x := lerpf(-reach + 0.20, reach - 0.20, i / 8.0)
					var slant := Basis(Vector3.BACK, -0.27)
					_box(mesh, Vector3(x, 0.90, 0.068), Vector3(0.34, 0.148, 0.015), PAPER, slant)
			"post":
				_box(mesh, Vector3(0, 0.53, 0), Vector3(0.27, 1.28, 0.27), Color("#654d38"))
				_box(mesh, Vector3(0, 1.01, 0.14), Vector3(0.18, 0.18, 0.025), AMBER)
			"cone":
				_box(mesh, Vector3(0, 0.025, 0), Vector3(0.32, 0.09, 0.34), DARK)
				_round(mesh, Vector3(0, 0.06, 0), Vector3(0, 0.24, 0), 0.127, 0.079, 12, 0.0, Color("#db732d"), 0.0)
				_round(mesh, Vector3(0, 0.24, 0), Vector3(0, 0.34, 0), 0.079, 0.051, 12, 0.0, PAPER, 0.0)
				_round(mesh, Vector3(0, 0.34, 0), Vector3(0, 0.48, 0), 0.051, 0.022, 12, 0.0, Color("#db732d"), 0.0)
			"stake":
				_box(mesh, Vector3(0, 0.31, 0), Vector3(0.11, 0.71, 0.13), Color("#766d56"))
				_box(mesh, Vector3(0, 0.62, 0), Vector3(0.115, 0.15, 0.14), PAPER)
			"stone":
				_round(mesh, Vector3(0, -0.27, 0), Vector3(-0.1, 0.29, 0.02), 0.61, 0.70, 8,
					float(item.at), Color("#6c6a60"), 0.20)
				_round(mesh, Vector3(-0.1, 0.29, 0.02), Vector3(0.12, 0.76, -0.02), 0.70, 0.39, 8,
					float(item.at), Color("#817b6b"), 0.20)
		_place_mesh("Visible", mesh, _solid, group)


func _round(tool: SurfaceTool, lower: Vector3, upper: Vector3, r0: float, r1: float,
		count: int, phase: float, tone: Color, variation: float) -> void:
	for i in range(count):
		var a := phase + float(i) / count * TAU
		var b := phase + float(i + 1) / count * TAU
		var off_a := Vector3(cos(a), 0.0, sin(a))
		var off_b := Vector3(cos(b), 0.0, sin(b))
		var wa := 1.0 + variation * sin(i * 2.086 + phase)
		var wb := 1.0 + variation * sin(((i + 1) % count) * 2.086 + phase)
		var base_a := lower + off_a * r0 * wa + Vector3.DOWN * r0 * (wa - 1.0) * 0.7
		var base_b := lower + off_b * r0 * wb + Vector3.DOWN * r0 * (wb - 1.0) * 0.7
		var high_a := upper + off_a * r1 * wa
		var high_b := upper + off_b * r1 * wb
		var shade := tone.darkened(0.07 + 0.14 * (1.0 + sin(a + b)) * 0.5)
		var crown := tone.lightened(0.08)
		_quad(tool, base_a, base_b, high_b, high_a, shade, crown)
		_triangle(tool, lower, base_b, base_a, shade.darkened(0.17))
		_triangle(tool, upper, high_a, high_b, crown)


func _tree_mesh(conifer: bool) -> ArrayMesh:
	var tool := _batch()
	if conifer:
		_round(tool, Vector3(0, -0.17, 0), Vector3(0.04, 4.7, 0.02), 0.22, 0.09, 7, 0.0, Color("#664b39"), 0.15)
		_pine_crown(tool, 0.0)
	else:
		var bark := Color("#bcaa8b")
		_round(tool, Vector3(0, -0.16, 0), Vector3(-0.20, 3.4, 0.07), 0.15, 0.09, 6, 0.0, bark, 0.11)
		_round(tool, Vector3(-0.20, 3.4, 0.07), Vector3(-0.37, 5.95, 0.26), 0.09, 0.027, 6, 0.0, bark, 0.11)
		for i in range(6):
			var a := i * 2.39996
			var h := 2.45 + i * 0.43
			var root := Vector3(-h * 0.055, h, 0.10)
			var tip := root + Vector3(cos(a) * 1.04, 0.94, sin(a) * 1.04)
			var foliage := Color("#b9914f").lerp(Color("#c9a865"), 0.31 + sin(i * 3.13) * 0.29)
			_round(tool, root, tip, 0.073, 0.026, 5, a, bark.darkened(0.09), 0.12)
			_round(tool, tip + Vector3.DOWN * 0.40, tip + Vector3.UP * 0.17, 0.46, 1.02, 7, a, foliage, 0.26)
			_round(tool, tip + Vector3.UP * 0.17, tip + Vector3.UP * 1.23, 1.02, 0.24, 7, a, foliage.lightened(0.06), 0.26)
		for i in range(6):
			var h := 0.37 + i * 0.42
			var root := Vector3(-h * 0.058, h, h * 0.02)
			var dark_bark := Color("#6a5c4a")
			_round(tool, root, root + Vector3.UP * 0.079, 0.163 - h * 0.014, 0.155 - h * 0.014, 6, 0.0, dark_bark, 0.12)
	return _finish_mesh(tool, _needles if conifer else _leaves)


func _grass_mesh() -> ArrayMesh:
	var tool := _batch()
	for i in range(8):
		var a := i * 2.39996
		var growth := 0.37 + sin(i * 3.81) * 0.14
		var base := Vector3(cos(a) * 0.12, 0.0, sin(a) * 0.12)
		var fan := Vector3(-sin(a), 0.0, cos(a)) * 0.043
		var tip := Vector3(cos(a) * 0.33, growth, sin(a) * 0.33)
		_triangle(tool, base - fan, tip, base + fan, Color("#957f4e").lightened(i * 0.024))
	return _finish_mesh(tool, _leaves)


func _vegetation_transform(rng: RandomNumberGenerator, meter: float, x: float, height: float) -> Transform3D:
	var frame := _frame(meter)
	var ground := frame.origin + frame.basis.x * x
	ground.y = _ground_y(frame, meter, x) if absf(x) <= 18.0 else _terrain_y(ground.x, ground.z)
	var width := rng.randf_range(0.73, 1.01) * height
	var axes := Basis.from_euler(Vector3(rng.randf_range(-0.09, 0.09), rng.randf_range(0.0, TAU), rng.randf_range(-0.08, 0.08)))
	return Transform3D(axes.scaled(Vector3(width, height, width)), ground)


func _plant_blocks_route(origin: Vector3, at: float, lateral: float) -> bool:
	if not Obstacles.fork_at(at, lateral, stage_id, 2.6).is_empty():
		return true
	var horizontal := Vector2(origin.x, origin.z)
	var cell := Vector2i((horizontal / TERRAIN_CELL).floor())
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := cell + Vector2i(dx, dz)
			if not _terrain_lookup.has(key):
				continue
			for point: Vector3 in _terrain_lookup[key]:
				if horizontal.distance_squared_to(Vector2(point.x, point.z)) < 26.0:
					return true
	return false


func _plant_batch(label: String, shape: ArrayMesh, plants: Array[Transform3D], rng: RandomNumberGenerator) -> void:
	if plants.is_empty():
		return
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = shape
	multi.instance_count = plants.size()
	for i in range(plants.size()):
		var tint := rng.randf_range(0.70, 1.0)
		multi.set_instance_transform(i, plants[i])
		multi.set_instance_color(i, Color(tint * rng.randf_range(0.95, 1.0), tint, tint * rng.randf_range(0.93, 1.0)))
	var group := MultiMeshInstance3D.new()
	group.name = label
	group.multimesh = multi
	if shape == _grass:
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(group)


func _build_forest() -> void:
	_pine = _tree_mesh(true)
	_birch = _tree_mesh(false)
	_grass = _grass_mesh()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_data.seed) + 758923
	for start in range(int(FIRST), int(_end), int(CHUNK)):
		var pines: Array[Transform3D] = []
		var birches: Array[Transform3D] = []
		var grass: Array[Transform3D] = []
		var end := mini(start + int(CHUNK), int(_end))
		for meter in range(start, end, 3):
			for side in [-1.0, 1.0]:
				var dir := float(side)
				var at := minf(_end, meter + rng.randf_range(0.1, 2.95))
				var in_channel := _surface(at) in ["water", "wood"]
				var clearing := (dir == (1.0 if stage_id == 0 else -1.0) and absf(at - float(_data.barn)) < 19.0) or \
					(dir < 0.0 and absf(at - float(_data.pine)) < 13.5) or absf(at - Catalog.length_m(stage_id)) < 8.0 or absf(at) < 8.0
				if not in_channel:
					for tuft in range(2):
						var x := _width(at) + rng.randf_range(0.25, 4.0)
						if Obstacles.fork_at(at, dir * x, stage_id, 1.3).is_empty():
							grass.append(_vegetation_transform(rng, at + tuft * 0.47, dir * x, rng.randf_range(0.73, 1.32)))
				for row in range(3):
					if row < 3 and (in_channel or (row < 2 and clearing)):
						continue
					if row == 0 and rng.randf() < 0.24:
						continue
					var x := rng.randf_range(6.3 if row == 0 else 6.9, 10.2) + row * 8.5
					var height := rng.randf_range(0.72, 1.80)
					var plant := _vegetation_transform(rng, at, x * dir, height)
					if _plant_blocks_route(plant.origin, at, x * dir):
						continue
					var is_birch := rng.randf() < (0.25 if stage_id == 0 else 0.12)
					var cohort := birches if is_birch else pines
					cohort.append(plant)
					if row <= 1:
						var radius := (0.15 if is_birch else 0.22) * plant.basis.x.length()
						generated_trunks.append(Vector3(at, x * dir, radius))
		_plant_batch("Pines_%d" % start, _pine, pines, rng)
		_plant_batch("Birches_%d" % start, _birch, birches, rng)
		_plant_batch("RoadGrass_%d" % start, _grass, grass, rng)


func _pine_crown(tool: SurfaceTool, phase: float) -> void:
	for layer in range(7):
		var height := 1.75 + layer * 0.58
		var reach := 1.76 * (1.0 - layer * 0.113)
		for i in range(8):
			var index := float(i + layer * 8)
			var angle := phase + i * TAU / 8.0 + layer * 2.39
			var radial := Vector3(cos(angle), 0, sin(angle))
			var across := Vector3(-radial.z, 0, radial.x)
			var drift := Vector3(sin(layer * 0.37) * 0.22, 0, cos(layer * 0.44) * 0.13)
			var root := drift + Vector3.UP * (height + 0.69)
			var tip := drift + radial * reach * (1.0 + sin(index * 2.99) * 0.24) + Vector3.UP * (height - 0.33 + 0.16 * cos(index * 2.8))
			var elbow := root.lerp(tip, 0.47) + Vector3.UP * 0.10
			var width := reach * 0.42
			var shade := Color("#2d4933").lerp(Color("#71905e"), 0.41 + 0.22 * sin(index * 2.359) + layer * 0.032)
			_triangle(tool, root, elbow + across * width, tip, shade)
			_triangle(tool, root, tip, elbow - across * width, shade.darkened(0.25))
			_triangle(tool, elbow + across * width, tip, elbow + across * width * 0.86 + radial * reach * 0.35, shade.lightened(0.12))
	_round(tool, Vector3(0.12, 4.61, 0), Vector3(0.22, 6.43, 0.03), 0.53, 0.014, 7, phase, Color("#4d704a"), 0.24)


func _build_obstacle_trees() -> void:
	var bark_material := ShaderMaterial.new()
	bark_material.shader = preload("res://stages/forest/materials/stage_bark.gdshader")
	var crowns := _batch()
	_pine_crown(crowns, 0.63)
	var crown_mesh := _finish_mesh(crowns, _needles)
	for entry in Obstacles.featured_trees(stage_id):
		var group := _landmark("ObstaclePine_%d" % int(entry.x), entry.x, entry.y)
		var trunk := _batch()
		var height := 1.53 if entry.x == float(_data.pine) else 1.0 + entry.z * 1.21
		var bark := Color("#654b36")
		_round(trunk, Vector3(0, -0.20, 0), Vector3(0, 2.72, 0), entry.z, entry.z * 0.79, 12, 0, bark, 0.0)
		_round(trunk, Vector3(0, 2.72, 0), Vector3(0.14, 5.1 * height, 0.08), entry.z * 0.79, entry.z * 0.16, 12, 0, bark, 0.0)
		for rib in range(12):
			var dir := Vector3(cos(rib * TAU / 12), 0, sin(rib * TAU / 12))
			var base := dir * entry.z * 0.981
			_beam(trunk, base + Vector3.DOWN * 0.13, base * 0.81 + Vector3.UP * (1.38 + sin(rib * 6.313) * 0.88),
				0.032, 0.030, bark.darkened(0.2 + 0.13 * sin(rib * 3.439)))
		_place_mesh("Trunk", trunk, bark_material, group)
		var crown := MeshInstance3D.new()
		crown.mesh = crown_mesh
		crown.scale = Vector3(1.45, height * 1.18, 1.45)
		crown.rotation.y = entry.x * 2.39996
		crown.position.y = 0.65
		group.add_child(crown)


func _build_roadside_detail() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 429671
	for start in range(int(FIRST), int(_end), int(CHUNK)):
		var shapes := _batch()
		for i in range(60):
			var meter := rng.randf_range(start, minf(start + CHUNK, _end))
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var frame := _frame(meter)
			var x := _width(meter) + rng.randf_range(0.14, 4.1)
			var in_water := _surface(meter) == "water"
			var scale := rng.randf_range(0.05, 0.24) * (2.15 if in_water else 1.0)
			if not in_water and i % 4 == 0:
				x *= 0.66
				scale *= 0.41
			if not Obstacles.fork_at(meter, x * side, stage_id, 0.8).is_empty():
				continue
			var p := _ground_point(frame, meter, x * side)
			var tint := Color("#4e534a").lerp(Color("#b4a181"), rng.randf())
			_round(shapes, p - Vector3.UP * scale * 0.16, p + Vector3.UP * scale * rng.randf_range(0.34, 0.79),
				scale, scale * rng.randf_range(0.21, 0.60), 5, rng.randf() * TAU, tint, 0.34)
		for at in range(start + 8, mini(start + int(CHUNK), int(_end)), 23):
			if _surface(at) != "gravel":
				continue
			for side in [-1.0, 1.0]:
				if not Obstacles.fork_at(at, 5.17 * side, stage_id, 1.2).is_empty():
					continue
				var p := _ground_point(_frame(at), at, 5.17 * side)
				_box(shapes, p + Vector3.UP * 0.37, Vector3(0.11, 0.82, 0.12), Color("#766d56"))
				_box(shapes, p + Vector3.UP * 0.69, Vector3(0.115, 0.13, 0.13), PAPER)
		var detail := _place_mesh("RoadsideDetail_%d" % start, shapes, _solid, self)
		detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for index in range(1, _data.checkpoints.size()):
		var group := _landmark("Checkpoint_%d" % index, _data.checkpoints[index], 5.31)
		var sign := _batch()
		_box(sign, Vector3(0, 0.72, 0), Vector3(0.14, 1.49, 0.15), DARK)
		_box(sign, Vector3(0, 1.44, 0.03), Vector3(1.48, 0.68, 0.15), PAPER)
		_box(sign, Vector3(0, 1.44, 0.102), Vector3(1.38, 0.57, 0.024), Color("#30564c"))
		_place_mesh("CheckpointSign", sign, _solid, group)
		var number := Label3D.new()
		number.text = "КП %d" % index
		number.font_size = 52
		number.pixel_size = 0.009
		number.modulate = PAPER
		number.outline_size = 0
		number.position = Vector3(0, 1.45, 0.12)
		group.add_child(number)
