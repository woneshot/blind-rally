@tool
extends Node3D

const DIAL_START := 130.0
const DIAL_SWEEP := 260.0

var _wheel: Node3D
var _wiper: Node3D
var _bonnet: Node3D
var _speed: Node3D
var _revs: Node3D
var _level: Node3D
var _low: Node3D
var _fault: Node3D
var _mirror_view: SubViewport
var _mirror_camera: Camera3D
var _mirror_left: Node3D
var _mirror_right: Node3D
var _mirror_timer := 0.0
var _wheel_rest: Basis
var _wiper_rest: Basis
var _state: Dictionary = {}


func _ready() -> void:
	var cabin := $Model
	_wheel = cabin.find_child("Wheel", true, false)
	_wiper = cabin.find_child("Wiper", true, false)
	_speed = cabin.find_child("Speed", true, false)
	_revs = cabin.find_child("Revs", true, false)
	_level = cabin.find_child("Level", true, false)
	_low = cabin.find_child("Low", true, false)
	_fault = cabin.find_child("Fault", true, false)
	_bonnet = cabin.find_child("Bonnet", true, false)
	_mirror_left = cabin.find_child("MirrorLeft", true, false)
	_mirror_right = cabin.find_child("MirrorRight", true, false)
	_wheel_rest = _wheel.basis
	_wiper_rest = _wiper.basis
	if not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
		_setup_mirror(cabin)
	_apply_state()


func set_state(s: Dictionary) -> void:
	_state = s
	if is_node_ready():
		_apply_state()


func _apply_state() -> void:
	var steer := clampf(_state.get("steer", 0.0), -1.0, 1.0)
	var wipe := clampf(_state.get("wiper", 0.0), 0.0, 1.0)
	var kmh := maxf(float(_state.get("speed", 0.0)) * 3.6, 0.0)
	var fluid := clampf(_state.get("fluid", 100.0), 0.0, 100.0)
	_wheel.basis = _wheel_rest * Basis(Vector3.BACK, -steer * 1.52)
	_wiper.basis = _wiper_rest * Basis(Vector3.BACK, deg_to_rad(115.0) * sin(wipe * PI))
	var crack := clampf(_state.get("glass_crack", 0.0), 0.0, 1.0)
	var impact := clampf(_state.get("impact", 0.0), 0.0, 1.0)
	_bonnet.rotation = Vector3(deg_to_rad(2.3 + impact * 0.9), 0.0, deg_to_rad(-0.85)) * crack
	var broken := int(_state.get("mirror_mask", 0))
	_mirror_left.visible = (broken & 1) == 0
	_mirror_right.visible = (broken & 2) == 0
	_point(_speed, kmh / 160.0)
	_point(_revs, float(_state.get("rpm", 900.0)) / 8000.0)
	_point(_level, fluid / 100.0)
	_low.visible = fluid < 16.0
	_fault.visible = float(_state.get("damage", 0.0)) >= 35.0


func _point(needle: Node3D, fraction: float) -> void:
	needle.rotation.z = deg_to_rad(DIAL_START - DIAL_SWEEP * clampf(fraction, 0.0, 1.0))



func _setup_mirror(cabin: Node3D) -> void:
	var mirror := cabin.find_child("MirrorLeft_Mirror_glass", true, false) as MeshInstance3D
	if mirror == null:
		return
	_mirror_view = SubViewport.new()
	_mirror_view.size = Vector2i(160, 90)
	_mirror_view.world_3d = get_world_3d()
	_mirror_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_mirror_view)
	_mirror_camera = Camera3D.new()
	_mirror_view.add_child(_mirror_camera)
	_mirror_camera.near = 0.12
	_mirror_camera.far = 140.0
	_mirror_camera.fov = 40.0
	mirror.layers = 4
	_mirror_camera.set_cull_mask_value(3, false)
	var silver := StandardMaterial3D.new()
	silver.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	silver.albedo_color = Color("#c6d0cd")
	silver.albedo_texture = _mirror_view.get_texture()
	mirror.material_override = silver


func _process(delta: float) -> void:
	if _mirror_camera == null or not _mirror_left.visible:
		return
	_mirror_timer -= delta
	if _mirror_timer > 0.0:
		return
	_mirror_timer = 0.14
	var eye := Vector3(-0.98, 1.08, -0.57)
	var orientation := Basis.looking_at(Vector3(-0.10, -0.045, 1.0), Vector3.UP)
	_mirror_camera.global_transform = global_transform * Transform3D(orientation, eye)
	_mirror_view.render_target_update_mode = SubViewport.UPDATE_ONCE

