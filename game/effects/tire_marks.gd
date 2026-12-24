extends MultiMeshInstance3D

const MaterialShader = preload("res://effects/tire_marks.gdshader")
const CAPACITY := 720
const CONTACTS := [Vector3(-0.72, 0.0, 1.08), Vector3(0.72, 0.0, 1.08)]

var _ray := PhysicsRayQueryParameters3D.new()
var _last := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _has_contact := [false, false]
var _cursor := 0
var _written := 0


func _ready() -> void:
	var ink := ShaderMaterial.new()
	ink.shader = MaterialShader
	var segment := PlaneMesh.new()
	segment.size = Vector2.ONE
	segment.material = ink
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = segment
	multimesh.instance_count = CAPACITY
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func stamp(state: Dictionary, ground: PhysicsDirectSpaceState3D) -> void:
	var intensity := smoothstep(0.32, 0.93, float(state.scrub))
	if intensity <= 0.0 or float(state.speed) < 5.0 or state.surface in ["water", "wood"] or state.recovery > 0.0:
		_has_contact[0] = false
		_has_contact[1] = false
		return

	var pose: Transform3D = state.car_transform
	for wheel in range(CONTACTS.size()):
		var tire: Vector3 = pose * CONTACTS[wheel]
		_ray.from = tire + Vector3.UP * 0.22
		_ray.to = tire - Vector3.UP * 0.55
		var hit := ground.intersect_ray(_ray)
		if hit.is_empty():
			_has_contact[wheel] = false
			continue
		var up: Vector3 = hit.normal
		var point: Vector3 = hit.position + up * 0.014
		if _has_contact[wheel]:
			var advance := point - _last[wheel]
			var length := advance.length()
			if length < 0.22:
				continue
			if length < 1.25:
				var forward := advance / length
				var side := up.cross(forward).normalized()
				var basis := Basis(side * 0.25, forward.cross(side), forward * (length + 0.038))
				multimesh.set_instance_transform(_cursor, Transform3D(basis, point - advance * 0.5))
				multimesh.set_instance_custom_data(_cursor, Color(intensity, float(state.surface == "mud"), 0.0))
				_cursor = (_cursor + 1) % CAPACITY
				_written = mini(_written + 1, CAPACITY)
				multimesh.visible_instance_count = _written
		_last[wheel] = point
		_has_contact[wheel] = true
