extends Node3D
## The same stage host persists across sessions and keeps the crew, cameras and effects mounted.

const Catalog = preload("res://stages/stage_catalog.gd")
const COURSE_PATHS := [
	"res://stages/forest/course/course.tscn",
	"res://stages/rain/course/course.tscn",
]

var _stage_id := 0
var _weather: Environment
var _breakables: Dictionary = {}


func _ready() -> void:
	_weather = $Air.environment.duplicate() as Environment
	var sky := _weather.sky.duplicate() as Sky
	sky.sky_material = sky.sky_material.duplicate() as ShaderMaterial
	_weather.sky = sky
	$Air.environment = _weather
	_index_breakables()
	select_stage(Catalog.active_id)


func select_stage(id: int) -> void:
	if id == _stage_id or id < 0 or id >= COURSE_PATHS.size():
		return
	var scene := load(COURSE_PATHS[id]) as PackedScene
	if scene == null:
		push_error("Missing course scene for stage %d." % id)
		return
	var old := get_node("Course")
	remove_child(old)
	old.queue_free()
	var course := scene.instantiate()
	course.name = "Course"
	add_child(course)
	_stage_id = id
	_index_breakables()
	var wet := Catalog.rain(id)
	_weather.fog_density = 0.009 if wet else 0.0042
	_weather.fog_light_color = Color("#778988") if wet else Color(0.70, 0.76, 0.76)
	_weather.fog_sky_affect = 0.50 if wet else 0.16
	_weather.ambient_light_color = Color("#a0afbe") if wet else Color(0.76, 0.85, 0.97)
	_weather.ambient_light_energy = 0.70 if wet else 0.57
	(_weather.sky.sky_material as ShaderMaterial).set_shader_parameter("overcast", 1.0 if wet else 0.0)
	$Sun.light_color = Color("#99aeb9") if wet else Color(1.0, 0.90, 0.76)
	$Sun.light_energy = 0.36 if wet else 0.94


func set_stage_state(state: Dictionary) -> void:
	select_stage(int(state.get("stage_id", Catalog.active_id)))
	var broken: Variant = state.get("broken_obstacles", {})
	for id: String in _breakables:
		var item: Dictionary = _breakables[id]
		var node: Node3D = item.node
		var down: bool = broken.has(id)
		if down == bool(item.down):
			continue
		var rest: Transform3D = item.rest
		if down:
			var is_gate := id.begins_with("gate_")
			var shift := Vector3(0.22, -0.01, -1.65) if is_gate else Vector3(0.68, -0.12, -0.8)
			var tip := Quaternion(Vector3.RIGHT, PI * 0.46) if is_gate else Quaternion(Vector3.FORWARD, PI * 0.42)
			rest = rest.translated_local(shift * (1.0 if id.hash() % 2 == 0 else -1.0))
			rest.basis *= Basis(tip)
		node.transform = rest
		item.down = down


func _index_breakables() -> void:
	_breakables.clear()
	var group := get_node_or_null("Course/RoadsideProps/Breakables")
	if group == null:
		return
	for child: Node3D in group.get_children():
		_breakables[String(child.name)] = {"node": child, "rest": child.transform, "down": false}
