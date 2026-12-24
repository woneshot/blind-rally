extends Control

const Glass = preload("res://vehicles/driver/windscreen.gdshader")
const StageParticles = preload("res://effects/stage_particles.gd")
const TireMarks = preload("res://effects/tire_marks.gd")
const CabinGrade = preload("res://effects/cabin_grade.gdshader")
const NAVIGATOR_EYES := Vector3(0.37, 1.25, 0.25)
const DRIVER_HEAD_LAYER := 6
const NAVIGATOR_HEAD_LAYER := 7

var car: Node3D
var cockpit: Node3D
var camera: Camera3D
var navigator_camera: Camera3D
var crew: Node3D
var clipboard_rest := Transform3D.IDENTITY
var cabin_landing_seq := -1
var cabin_landing_pulse := 0.0
var cabin_pose_time := -1.0
var paper_material := ShaderMaterial.new()
var clipboard: Node3D
var navigator_only := false
var glass: MeshInstance3D
var particles: Node3D
var tire_marks: MultiMeshInstance3D
var glass_material := ShaderMaterial.new()
var grade_materials: Array[ShaderMaterial] = []
var instruments: Label
var boost_indicator: Label
var handbrake: Node3D
var ground_ray := PhysicsRayQueryParameters3D.new()
var ride_height := 0.0
var ride_pitch := 0.0
var ride_roll := 0.0
var camera_dive := 0.0
var driver_look := Vector2.ZERO
var navigator_look := Vector2(0, -0.66)
var previous_speed := 0.0
var previous_distance := 0.0
var previous_effect_time := -1.0
var water_phase := 0.0
var camera_mount := Vector3.ZERO
var camera_mount_rotation := Vector3.ZERO
var camera_mount_fov := 72.0

func _ready() -> void:
	var stage := $TrackViewport/World/SpecialStage
	car = stage.get_node("Car")
	cockpit = car.get_node("Cockpit")
	handbrake = cockpit.get_node("Footwell/Handbrake")
	camera = car.get_node("DriverEyes")
	camera.set_cull_mask_value(1, true) # The shared live roadbook is on the default layer.
	camera.set_cull_mask_value(DRIVER_HEAD_LAYER, false)
	camera.set_cull_mask_value(8, false)
	camera_mount = camera.position
	camera_mount_rotation = camera.rotation
	camera_mount_fov = camera.fov
	particles = StageParticles.new()
	stage.add_child(particles)
	tire_marks = TireMarks.new()
	stage.add_child(tire_marks)
	glass = MeshInstance3D.new()
	var pane := QuadMesh.new()
	pane.size = Vector2(1.60, 0.95)
	glass.mesh = pane
	glass_material.shader = Glass
	glass.material_override = glass_material
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glass.position = Vector3(0, 1.38, -0.845)
	glass.rotation.x = deg_to_rad(19)
	car.add_child(glass)
	crew = car.get_node("Crew")
	clipboard = car.get_node("Roadbook")
	clipboard_rest = clipboard.transform
	crew.hold_book(clipboard.transform)
	_add_picture_grade(self, navigator_only)
	instruments = _readout(18, Color("#f9edcf"))
	instruments.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	instruments.offset_left = 16
	instruments.offset_top = -39
	instruments.visible = not navigator_only
	boost_indicator = _readout(17, Color("#ffbf81"))
	boost_indicator.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	boost_indicator.offset_left = 16
	boost_indicator.offset_top = 12
	boost_indicator.visible = false
	if navigator_only:
		_create_navigator_camera(camera.get_viewport())
	set_looks(driver_look, navigator_look)

func create_passenger_view() -> SubViewportContainer:
	var panel := SubViewportContainer.new()
	panel.stretch = true
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var view := SubViewport.new()
	view.world_3d = camera.get_world_3d()
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = Viewport.MSAA_2X
	panel.add_child(view)
	_create_navigator_camera(view)
	_add_picture_grade(panel, true)
	return panel

func _add_picture_grade(seat: Control, navigator_view: bool) -> void:
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	seat.add_child(copy)
	var grade := ColorRect.new()
	grade.name = "CabinGrade"
	grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := ShaderMaterial.new()
	shader.shader = CabinGrade
	shader.set_shader_parameter("grade_strength", 0.66 if navigator_view else 0.94)
	shader.set_shader_parameter("protect_book", 1.0 if navigator_view else 0.0)
	grade.material = shader
	grade_materials.append(shader)
	seat.add_child(grade)
	grade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _create_navigator_camera(view: Viewport) -> void:
	navigator_camera = Camera3D.new()
	navigator_camera.name = "NavigatorEyes"
	navigator_camera.fov = 60.0
	navigator_camera.near = 0.035
	navigator_camera.far = camera.far
	navigator_camera.cull_mask = (1 << 20) - 1
	navigator_camera.set_cull_mask_value(1, true)
	navigator_camera.set_cull_mask_value(4, false)
	navigator_camera.set_cull_mask_value(8, false)
	navigator_camera.set_cull_mask_value(NAVIGATOR_HEAD_LAYER, false)
	view.add_child(navigator_camera)
	navigator_camera.make_current()
	_update_eyes()

func mount_roadbook(roadbook: Control) -> void:
	if roadbook == null:
		return
	var book_view := SubViewport.new()
	book_view.disable_3d = true
	book_view.size = Vector2i(460, 680)
	book_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(book_view)
	book_view.add_child(roadbook)
	roadbook.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var page := MeshInstance3D.new()
	page.name = "LiveMap"
	page.layers = 1
	var paper := QuadMesh.new()
	paper.size = Vector2(0.303, 0.454)
	paper.subdivide_width = 12
	paper.subdivide_depth = 14
	page.mesh = paper
	page.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	paper_material.shader = preload("res://vehicles/vela/paper.gdshader")
	paper_material.set_shader_parameter("print_texture", book_view.get_texture())
	page.material_override = paper_material
	clipboard.get_node("MapSurface").add_child(page)

func set_looks(driver_angles: Vector2, navigator_angles: Vector2) -> void:
	driver_look = driver_angles
	navigator_look = navigator_angles
	_update_eyes()
	if crew != null:
		crew.set_looks(driver_angles, navigator_angles)

func _update_eyes() -> void:
	camera.rotation = camera_mount_rotation + Vector3(driver_look.y + camera_dive, driver_look.x, 0.0)
	if navigator_camera != null and navigator_camera.is_inside_tree():
		var aim := Basis.from_euler(Vector3(navigator_look.y, navigator_look.x, 0.0), EULER_ORDER_YXZ)
		navigator_camera.global_transform = car.global_transform * Transform3D(aim, NAVIGATOR_EYES)

func _readout(points: int, tint: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_outline_color", Color("#122021"))
	label.add_theme_constant_override("outline_size", 5)
	add_child(label)
	return label

func set_state(s: Dictionary) -> void:
	$TrackViewport/World/SpecialStage.set_stage_state(s)
	var pose: Transform3D = s.car_transform
	var speed := float(s.speed)
	var distance := float(s.distance)
	if Engine.is_in_physics_frame():
		_sample_wheels(pose)
		tire_marks.stamp(s, car.get_world_3d().direct_space_state)
	if distance < previous_distance - 0.4:
		camera_dive = 0.0
	pose.origin.y += ride_height * 0.64
	pose = pose.rotated_local(Vector3.RIGHT, ride_pitch * 0.65)
	pose = pose.rotated_local(Vector3.BACK, ride_roll * 0.65)
	var speed_ratio := clampf(speed / 30, 0, 1)
	var drift := float(s.drift)
	var brake_dive := clampf((speed - previous_speed) * 0.14, -0.024, 0.016)
	camera_dive = lerpf(camera_dive, brake_dive, 0.10)
	pose = pose.rotated_local(Vector3.BACK, 0.018 * float(s.steer) * speed_ratio + drift * 0.06)
	var impact := float(s.impact)
	pose = pose.rotated_local(Vector3.RIGHT, 0.075 * impact)
	car.transform = pose
	camera.position = camera_mount + Vector3(-drift * 0.042, camera_dive * 0.25, camera_dive)
	var boosted := float(s.boost)
	var cooldown := float(s.boost_cooldown)
	camera.fov = lerpf(camera.fov, camera_mount_fov + 1.65 * smoothstep(0.0, 0.55, boosted), 0.08)
	boost_indicator.visible = not navigator_only and cooldown > 0.0
	if boost_indicator.visible:
		boost_indicator.text = "ПОДХВАТ  %.1f с" % boosted if boosted > 0.0 else "Подхват  ·  %d с" % ceili(cooldown)
	_update_eyes()
	previous_speed = speed
	previous_distance = distance
	cockpit.set_state(s)
	handbrake.rotation.x = lerpf(handbrake.rotation.x, -0.38 if s.handbrake else 0.0, 0.22)
	var swing: Vector2 = s.get("tag_angle", Vector2.ZERO)
	car.get_node("RallyTag").rotation = Vector3(clampf(swing.x, -0.8, 0.8), 0, clampf(swing.y, -0.8, 0.8))
	var lean := float(s.get("helmet_lean", 0.0))
	var air := clampf(float(s.get("air_height", 0.0)), 0.0, 1.0)
	var pose_time := float(s.get("elapsed", 0.0))
	var landing_seq := int(s.get("landing_seq", 0))
	if cabin_pose_time < 0.0 or pose_time < cabin_pose_time:
		cabin_landing_seq = landing_seq
		cabin_landing_pulse = 0.0
	else:
		cabin_landing_pulse = move_toward(cabin_landing_pulse, 0.0, minf(pose_time - cabin_pose_time, 0.2) * 3.5)
		if landing_seq != cabin_landing_seq:
			cabin_landing_pulse = 1.0
			cabin_landing_seq = landing_seq
	cabin_pose_time = pose_time
	var bump := sin(distance * 1.8) * 0.009 * speed_ratio
	var load := maxf(impact, cabin_landing_pulse)
	clipboard.transform = clipboard_rest.rotated_local(Vector3.BACK, lean * 0.065)
	clipboard.transform = clipboard.transform.rotated_local(Vector3.RIGHT, cabin_landing_pulse * 0.08)
	clipboard.position += Vector3(-lean * 0.018, bump + air * 0.025 - cabin_landing_pulse * 0.025, 0)
	paper_material.set_shader_parameter("lift", clampf(absf(bump) * 1.6 + air * 0.018 + load * 0.035, 0.0, 0.045))
	crew.set_inertia(lean, air, load, bump)
	crew.set_steering(s.steer)
	var washer_reach := sin(clampf(float(s.washer_spray), 0.0, 1.0) * PI)
	crew.hold_book(clipboard.transform, washer_reach)
	particles.set_state(s)
	for grade_material in grade_materials:
		grade_material.set_shader_parameter("motion", smoothstep(12.0, 35.0, speed))
		grade_material.set_shader_parameter("motion_direction", Vector2(float(s.steer) * 0.28 + drift, 0.15))
	glass_material.set_shader_parameter("dirt", s.mud)
	glass_material.set_shader_parameter("spray", s.splash)
	glass_material.set_shader_parameter("splash_side", float(s.get("splash_side", 0)))
	glass_material.set_shader_parameter("rain", float(s.get("rain", 0.0)))
	var effect_time := float(s.elapsed)
	if previous_effect_time >= 0.0 and effect_time >= previous_effect_time:
		var effect_delta := minf(effect_time - previous_effect_time, 0.2)
		# Gravity pulls water down at rest; air pushes it up as speed rises.
		var water_velocity := 0.45 - speed * 0.065 - (0.32 if boosted > 0.0 else 0.0)
		water_phase += water_velocity * effect_delta
	elif effect_time < previous_effect_time:
		water_phase = 0.0
	previous_effect_time = effect_time
	glass_material.set_shader_parameter("water_phase", water_phase)
	glass_material.set_shader_parameter("pebble_seq", float(s.get("pebble_seq", 0)))
	glass_material.set_shader_parameter("seconds", s.elapsed)
	glass_material.set_shader_parameter("crack", s.glass_crack)
	glass_material.set_shader_parameter("washer", s.washer_spray)
	glass_material.set_shader_parameter("wiper", s.wiper)
	instruments.text = "%d км/ч     %d / %d м     Омыватель %d%%     Урон %d%%" % [roundi(s.speed * 3.6), int(s.distance), roundi(float(s.get("length", preload("res://stages/stage_catalog.gd").length_m()))), roundi(s.fluid), roundi(s.damage)]

func _contact_delta(space: PhysicsDirectSpaceState3D, axle: Vector3) -> float:
	ground_ray.from = axle + Vector3.UP * 0.42
	ground_ray.to = axle - Vector3.UP * 0.62
	var hit := space.intersect_ray(ground_ray)
	return float(hit.position.y) - axle.y if not hit.is_empty() else 0.0

func _sample_wheels(pose: Transform3D) -> void:
	var space := car.get_world_3d().direct_space_state
	var fl := _contact_delta(space, pose * Vector3(-0.72, 0, -1.25))
	var fr := _contact_delta(space, pose * Vector3(0.72, 0, -1.25))
	var rl := _contact_delta(space, pose * Vector3(-0.72, 0, 1.20))
	var rr := _contact_delta(space, pose * Vector3(0.72, 0, 1.20))
	ride_height = lerpf(ride_height, (fl + fr + rl + rr) * 0.25, 0.22)
	ride_pitch = lerpf(ride_pitch, atan2(fl + fr - rl - rr, 4.9), 0.16)
	ride_roll = lerpf(ride_roll, atan2(fr + rr - fl - rl, 2.88), 0.16)
