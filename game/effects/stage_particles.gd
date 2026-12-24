extends Node3D

const BarrierBreak = preload("res://effects/barrier_break_fx.gd")
const ParticleMaterial = preload("res://effects/stage_particles.gdshader")
const CAPACITY := 210

var _random := RandomNumberGenerator.new()
var _buffer := MultiMesh.new()
var _positions := PackedVector3Array()
var _velocities := PackedVector3Array()
var _ages := PackedFloat32Array()
var _lifetimes := PackedFloat32Array()
var _sizes := PackedFloat32Array()
var _types := PackedInt32Array()
var _car_pose := Transform3D.IDENTITY
var _last_distance := 0.0
var _speed := 0.0
var _scrub := 0.0
var _drift := 0.0
var _emission := 0.0
var _surface := ""
var _splash_side := 0
var _air_height := 0.0
var _damage := 0.0
var _damage_emission := 0.0
var _leaf_emission := 0.0
var _last_event := 0
var _cliff_impact_pending := false
var _cursor := 0


func _ready() -> void:
	_random.seed = 5264
	var art := ShaderMaterial.new()
	art.shader = ParticleMaterial
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.material = art
	_buffer.transform_format = MultiMesh.TRANSFORM_3D
	_buffer.use_custom_data = true
	_buffer.mesh = card
	_buffer.instance_count = CAPACITY
	_positions.resize(CAPACITY)
	_velocities.resize(CAPACITY)
	_ages.resize(CAPACITY)
	_lifetimes.resize(CAPACITY)
	_sizes.resize(CAPACITY)
	_types.resize(CAPACITY)
	var particles := MultiMeshInstance3D.new()
	particles.multimesh = _buffer
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.custom_aabb = AABB(Vector3(-1800, -50, -1800), Vector3(3600, 200, 3600))
	add_child(particles)


func set_state(state: Dictionary) -> void:
	_car_pose = state.car_transform
	var distance := float(state.distance)
	if distance + 0.5 < _last_distance:
		_lifetimes.fill(0.0)
	_last_distance = distance
	_speed = state.speed
	_scrub = state.scrub
	_drift = state.drift
	_surface = state.surface
	_splash_side = int(state.get("splash_side", 0))
	_air_height = float(state.get("air_height", 0.0))
	_damage = float(state.get("damage", 0.0))
	var serial := int(state.event_serial)
	if serial != _last_event and state.event == "gate_break":
		_spawn_barrier_effect(false)
	elif serial != _last_event and state.event == "cliff":
		_cliff_impact_pending = true
	if _cliff_impact_pending and float(state.get("recovery", 0.0)) <= 0.32:
		_cliff_impact_pending = false
		_spawn_barrier_effect(true)
	if serial != _last_event and state.event in ["tree_crash", "offroad"]:
		var type := 2 if state.event == "tree_crash" else 1
		for i in range(26):
			_spawn(type, -1.7, _random.randf_range(-0.9, 0.9), 14.0)
	_last_event = serial


func _spawn_barrier_effect(cliff_crash: bool) -> void:
	var effect := BarrierBreak.new()
	add_child(effect)
	effect.start(_car_pose, _speed, cliff_crash)


func _spawn(type: int, longitudinal: float, side: float, energy: float) -> void:
	var index := _cursor
	_cursor = (_cursor + 1) % CAPACITY
	_types[index] = type
	_ages[index] = 0.0
	_positions[index] = _car_pose * Vector3(side, 0.10 if type != 2 else 0.45, longitudinal)
	if type == 4 or type == 5:
		_positions[index] = _car_pose * Vector3(side * 0.25, 0.92, -1.25)
	elif type == 6:
		_positions[index] = _car_pose * Vector3(side * 2.5, _random.randf_range(0.2, 1.5), -7.0)
	var lateral := signf(side) * _random.randf_range(1.5, 6.4)
	var lift := _random.randf_range(2.2, 8.1)
	var forward := -_random.randf_range(0.27, 0.71) * energy
	if type == 1:
		lift *= 0.25
		lateral *= 0.54
		# Drift dust keeps much of the car velocity in world space.
		# A braking car can therefore be enveloped by its own trail.
		if _scrub > 0.2:
			forward = -energy * _random.randf_range(0.95, 1.02)
	elif type == 2:
		forward *= 0.75
	elif type == 3:
		lift *= 0.47
		forward *= -0.39
	if type == 4:
		lateral *= 0.15
		lift = _random.randf_range(0.5, 1.5)
		forward = _random.randf_range(0.0, 1.0)
	elif type == 5:
		lateral *= 0.08
		lift = _random.randf_range(1.2, 2.8)
		forward = 0.3
	elif type == 6:
		lateral = -side * _random.randf_range(0.5, 2.0)
		lift = _random.randf_range(0.3, 2.0)
		forward = _random.randf_range(2.0, 5.0)
	_velocities[index] = _car_pose.basis * Vector3(lateral, lift, forward)
	_lifetimes[index] = _random.randf_range(0.48, 0.89) if type != 1 else _random.randf_range(0.62, 1.02)
	_sizes[index] = _random.randf_range(0.075, 0.20) if type != 1 else _random.randf_range(0.30, 0.88)
	if type == 1 and _scrub > 0.2:
		_lifetimes[index] = _random.randf_range(1.4, 2.0)
	if type == 3:
		_sizes[index] *= 0.37
	elif type == 4:
		_lifetimes[index] = _random.randf_range(1.2, 2.0)
		_sizes[index] = _random.randf_range(0.25, 0.5)
	elif type == 5:
		_lifetimes[index] = _random.randf_range(0.3, 0.6)
		_sizes[index] = _random.randf_range(0.12, 0.26)
	elif type == 6:
		_lifetimes[index] = _random.randf_range(1.2, 2.0)
		_sizes[index] = _random.randf_range(0.08, 0.15)


func _process(delta: float) -> void:
	var in_water := _surface == "water"
	var rate := 112.0 if in_water else (13.0 if _surface == "gravel" else 0.0) + 91.0 * _scrub
	_emission += clampf((_speed - 7.0) / 19.0, 0.0, 1.0) * rate * minf(delta, 0.07) * (1.0 if _air_height < 0.2 else 0.0)
	_damage_emission += smoothstep(35.0, 90.0, _damage) * 18.0 * minf(delta, 0.07)
	while _damage_emission >= 1.0:
		_spawn(5 if _damage > 80.0 and _random.randf() < 0.35 else 4, -1.2, _random.randf_range(-0.8, 0.8), _speed)
		_damage_emission -= 1.0
	_leaf_emission += smoothstep(8.0, 30.0, _speed) * 3.0 * minf(delta, 0.07)
	while _leaf_emission >= 1.0:
		_spawn(6, -7.0, -1.0 if _random.randf() < 0.5 else 1.0, _speed)
		_leaf_emission -= 1.0
	while _emission >= 1.0:
		var side := 0.88 if _random.randf() > 0.5 else -0.88
		if in_water and _splash_side != 0:
			side = float(_splash_side) * 0.88
		_spawn(0 if in_water else 1, (0.65 if not in_water and _scrub > 0.2 else lerpf(-1.53, -0.46, _scrub)), side, _speed)
		if not in_water and (_surface == "gravel" or _scrub > 0.25) and _random.randf() < 0.3 + _scrub * 0.5:
			var outside := -signf(_drift) * 0.72 if absf(_drift) > 0.03 else side
			_spawn(3, -1.25, outside, _speed)
		_emission -= 1.0
	for i in range(CAPACITY):
		var life := _lifetimes[i]
		if life <= 0.0:
			_buffer.set_instance_custom_data(i, Color(0, 0, 0, 0))
			continue
		var age := _ages[i] + delta
		_ages[i] = age
		if age >= life or _positions[i].y < _car_pose.origin.y - 1.4:
			_lifetimes[i] = 0.0
			_buffer.set_instance_custom_data(i, Color(0, 0, 0, 0))
			continue
		var type := _types[i]
		var fraction := age / life
		var gravity := 1.15 if type == 1 else (0.1 if type == 4 or type == 5 else (1.0 if type == 6 else 10.6))
		_velocities[i] += Vector3.DOWN * gravity * delta
		_positions[i] += _velocities[i] * delta
		var particle_size := _sizes[i] * (0.6 + fraction * 1.8 if type == 1 or type == 4 else (1.0 - fraction * 0.65 if type == 5 else 1.0))
		var stretch := 1.0 if type == 1 or type == 4 else (1.5 if type == 5 else (0.55 if type == 6 else 2.4))
		var basis := Basis.from_scale(Vector3(particle_size, particle_size * stretch, particle_size))
		_buffer.set_instance_transform(i, Transform3D(basis, _positions[i]))
		_buffer.set_instance_custom_data(i, Color(1.0 - fraction, float(type) / 6.0, 0, 1.0))
