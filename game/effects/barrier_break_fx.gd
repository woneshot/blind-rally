extends Node3D
## A short, world-space burst at the car nose when it breaks a timber barrier.
const DURATION := 1.15
var _age := 0.0
var _pieces: Array[Dictionary] = []
var _puffs: Array[Dictionary] = []
var _flash: MeshInstance3D
var _flash_material: StandardMaterial3D
var _random := RandomNumberGenerator.new()

func start(pose: Transform3D, energy: float, cliff_crash := false) -> void:
	transform = pose
	_random.seed = 81479
	var wood := _material(Color(0.38, 0.36, 0.31) if cliff_crash else Color(0.54, 0.34, 0.16))
	var wire := _material(Color(0.24, 0.26, 0.25))
	for i in range(20 if cliff_crash else 15):
		var fragment := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(_random.randf_range(0.025, 0.055), _random.randf_range(0.035, 0.07), _random.randf_range(0.10, 0.30))
		if cliff_crash:
			mesh.size = Vector3.ONE * _random.randf_range(0.04, 0.12)
		fragment.mesh = mesh
		fragment.material_override = wood
		fragment.position = Vector3(_random.randf_range(-0.65, 0.65), _random.randf_range(0.70, 1.2), -1.65)
		fragment.rotation = Vector3(_random.randf_range(-1.0, 1.0), _random.randf_range(-1.0, 1.0), _random.randf_range(-1.0, 1.0))
		add_child(fragment)
		_pieces.append({"node": fragment, "velocity": Vector3(_random.randf_range(-3.2, 3.2), _random.randf_range(1.1, 3.2), -_random.randf_range(1.0, 4.0) - energy * 0.08), "spin": Vector3(_random.randf_range(-7.0, 7.0), _random.randf_range(-7.0, 7.0), _random.randf_range(-7.0, 7.0))})
	for i in range(0 if cliff_crash else 3):
		var fragment := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.012
		mesh.bottom_radius = 0.012
		mesh.height = _random.randf_range(0.32, 0.70)
		fragment.mesh = mesh
		fragment.material_override = wire
		fragment.position = Vector3(_random.randf_range(-0.5, 0.5), 0.9, -1.65)
		add_child(fragment)
		_pieces.append({"node": fragment, "velocity": Vector3(_random.randf_range(-2.2, 2.2), _random.randf_range(1.0, 2.5), -_random.randf_range(1.0, 3.0)), "spin": Vector3(_random.randf_range(-8.0, 8.0), _random.randf_range(-8.0, 8.0), _random.randf_range(-8.0, 8.0))})
	for i in range(8):
		var puff := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.09
		sphere.height = 0.18
		puff.mesh = sphere
		var material := _material(Color(0.51, 0.48, 0.43, 0.38) if cliff_crash else Color(0.70, 0.61, 0.48, 0.32), true)
		puff.material_override = material
		puff.position = Vector3(_random.randf_range(-0.55, 0.55), _random.randf_range(0.65, 1.15), -1.65)
		add_child(puff)
		_puffs.append({"node": puff, "material": material, "velocity": Vector3(_random.randf_range(-0.7, 0.7), _random.randf_range(0.4, 1.1), -_random.randf_range(0.2, 1.2))})
	_flash = MeshInstance3D.new()
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.16
	flash_mesh.height = 0.32
	_flash.mesh = flash_mesh
	_flash_material = _material(Color(0.82, 0.79, 0.68, 0.36) if cliff_crash else Color(1.0, 0.82, 0.51, 0.52), true)
	_flash.material_override = _flash_material
	_flash.position = Vector3(0, 0.95, -1.65)
	add_child(_flash)

func _material(color: Color, transparent := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	if transparent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.no_depth_test = false
	return mat

func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		queue_free()
		return
	for piece: Dictionary in _pieces:
		var node: MeshInstance3D = piece.node
		var velocity: Vector3 = piece.velocity
		velocity.y -= 9.81 * delta
		piece.velocity = velocity
		node.position += velocity * delta
		node.rotation += Vector3(piece.spin) * delta
	for puff: Dictionary in _puffs:
		var node: MeshInstance3D = puff.node
		node.position += Vector3(puff.velocity) * delta
		node.scale = Vector3.ONE * (1.0 + _age * 3.0)
		var mat: StandardMaterial3D = puff.material
		mat.albedo_color.a = 0.32 * (1.0 - _age / DURATION)
	_flash_material.albedo_color.a = 0.24 * (1.0 - clampf(_age / 0.13, 0.0, 1.0))
