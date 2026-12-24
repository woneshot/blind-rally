extends Control

const Catalog = preload("res://stages/stage_catalog.gd")

const Menu = preload("res://ui/menu/menu.gd")
const Book = preload("res://ui/navigator/book.gd")
const Driver = preload("res://vehicles/driver/driver_view.tscn")
const Race = preload("res://race/race.gd")
const Motor = preload("res://vehicles/driver/motor_audio.gd")
const PORT := 27460
# Test mode: the guest navigator owns SPACE; the host ignores its local handbrake.
const NAVIGATOR_HANDBRAKE_ARG := "--test-navigator-handbrake"
const TELEMETRY_INTERVAL := 1.0 / 20.0
const NAVIGATOR_REST := Vector2(0, -0.66)
const LOOK_LIMIT := deg_to_rad(108)
const MOUSE_LOOK := 0.0045
const WASHER_VIEW_MIN := -0.23
const INK := Color("#0f2420")
const PAPER := Color("#f3e9ce")
const ORANGE := Color("#f58e4a")

enum Mode { LOCAL, HOST, GUEST }
enum Phase { MENU, WAITING, STAGE, RESULTS }

var mode := Mode.LOCAL
var phase := Phase.MENU
var attempt := 0
var navigator_handbrake := false
var navigator_handbrake_held := false
var guest_handbrake_sent := false
var race
var menu
var book
var roadbook
var driver
var cabin_view
var navigator_panel: Control
var washer_hint: Label
var washer_hint_time := 0.0
var driver_look := Vector2.ZERO
var navigator_look := NAVIGATOR_REST
var displayed_remote_look := Vector2.ZERO
var mouse_seat := -1
var replica_state: Dictionary = {}
var replica_pose := Transform3D.IDENTITY
var count_label: Label
var recovery_panel: PanelContainer
var recovery_label: Label
var net_update_in := 0.0
var motor
var countdown := 0.0
var link_timeout := 0.0
var washer_pressed := false
var boost_pressed := false
var partner := 0

func _ready() -> void:
	navigator_handbrake = NAVIGATOR_HANDBRAKE_ARG in OS.get_cmdline_user_args()
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_lost.bind("Не удалось подключиться. Проверьте IP водителя."))
	multiplayer.server_disconnected.connect(_lost.bind("Связь с водителем потеряна."))
	multiplayer.peer_disconnected.connect(_peer_left)
	get_window().focus_exited.connect(_release_mouse)
	_open_menu()

func _clear_screen() -> void:
	_release_mouse()
	for child in get_children():
		remove_child(child)
		child.queue_free()
	menu = null
	driver = null
	cabin_view = null
	navigator_panel = null
	washer_hint = null
	book = null
	roadbook = null
	count_label = null
	recovery_panel = null
	recovery_label = null
	motor = null

func _reset_link() -> void:
	phase = Phase.MENU
	mode = Mode.LOCAL
	partner = 0
	link_timeout = 0
	var peer := multiplayer.multiplayer_peer
	if peer != null and not peer is OfflineMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func _open_menu(message := "") -> void:
	_reset_link()
	race = null
	_clear_screen()
	menu = Menu.new()
	add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	menu.local_requested.connect(_local)
	menu.host_requested.connect(_host)
	menu.join_requested.connect(_join)
	menu.cancel_requested.connect(_open_menu)
	if not message.is_empty():
		menu.set_message(message)

func _local() -> void:
	_reset_link()
	_begin_stage()

func _host() -> void:
	_reset_link()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT, 1) != OK:
		menu.set_message("Не удалось открыть порт %d." % PORT)
		return
	mode = Mode.HOST
	phase = Phase.WAITING
	multiplayer.multiplayer_peer = peer
	var addresses := PackedStringArray()
	for address in IP.get_local_addresses():
		if address.contains(".") and not address.contains(":") and not address.begins_with("127.") and not address.begins_with("169.254."):
			addresses.append(address)
	menu.set_message("Ждём штурмана. IP водителя: %s   ·   UDP %d" % [", ".join(addresses), PORT], true)

func _join(address: String) -> void:
	_reset_link()
	address = address.strip_edges()
	if address.is_empty():
		menu.set_message("Введите IP компьютера водителя.")
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, PORT) != OK:
		menu.set_message("Не удалось подключиться к этому адресу.")
		return
	mode = Mode.GUEST
	attempt = 0
	phase = Phase.WAITING
	link_timeout = 10.0
	multiplayer.multiplayer_peer = peer
	menu.set_message("Подключение к %s…" % address, true)

func _connected() -> void:
	if mode == Mode.GUEST and phase == Phase.WAITING:
		_guest_ready.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _guest_ready() -> void:
	if mode != Mode.HOST or phase != Phase.WAITING:
		return
	partner = multiplayer.get_remote_sender_id()
	_begin_stage()

func _peer_left(id: int) -> void:
	if mode == Mode.HOST and id == partner:
		_lost("Штурман отключился. Заезд завершён.")

func _lost(message: String) -> void:
	if mode != Mode.LOCAL:
		_open_menu(message)

func _begin_stage() -> void:
	attempt += 1
	if mode == Mode.HOST:
		_start_guest.rpc_id(partner, attempt, Catalog.active_id)
	_build_stage()

@rpc("authority", "call_remote", "reliable")
func _start_guest(number: int, stage_id: int) -> void:
	if mode == Mode.GUEST and stage_id >= 0 and stage_id < Catalog.STAGES.size() and number > attempt:
		Catalog.select_stage(stage_id)
		attempt = number
		_build_stage()

func _build_stage() -> void:
	_clear_screen()
	phase = Phase.STAGE
	link_timeout = 0
	countdown = 3.0
	net_update_in = 0.0
	driver_look = Vector2.ZERO
	navigator_look = NAVIGATOR_REST
	displayed_remote_look = NAVIGATOR_REST if mode == Mode.HOST else Vector2.ZERO
	replica_state = {}
	washer_pressed = false
	boost_pressed = false
	navigator_handbrake_held = false
	guest_handbrake_sent = false
	washer_hint_time = 0.0
	var row := HBoxContainer.new()
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 2)
	cabin_view = Driver.instantiate()
	cabin_view.navigator_only = mode == Mode.GUEST
	_add_seat(row, cabin_view, 0.56)
	if mode == Mode.LOCAL:
		navigator_panel = cabin_view.create_passenger_view()
		_add_seat(row, navigator_panel, 0.44)
	elif mode == Mode.GUEST:
		navigator_panel = cabin_view
	if mode != Mode.GUEST:
		race = Race.new()
		driver = cabin_view
		driver.set_state(race.snapshot())
	motor = Motor.new()
	add_child(motor)
	if mode != Mode.HOST:
		roadbook = Book.new()
		book = roadbook
		washer_hint = _label("", 18, PAPER)
		washer_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		washer_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		washer_hint.add_theme_color_override("font_outline_color", INK)
		washer_hint.add_theme_constant_override("outline_size", 5)
		navigator_panel.add_child(washer_hint)
		washer_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		washer_hint.offset_top = -40
		cabin_view.mount_roadbook(roadbook)
	_present_looks()
	count_label = _label("", 58, ORANGE)
	add_child(count_label)
	count_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_recovery_overlay()

func _build_recovery_overlay() -> void:
	var overlay := CenterContainer.new()
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	recovery_panel = PanelContainer.new()
	recovery_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color("#14201ced")
	skin.border_color = ORANGE
	skin.border_width_top = 3
	skin.content_margin_top = 12
	skin.content_margin_bottom = 16
	skin.content_margin_left = 28
	skin.content_margin_right = 28
	recovery_panel.add_theme_stylebox_override("panel", skin)
	overlay.add_child(recovery_panel)
	recovery_label = _label("", 23, PAPER)
	recovery_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	recovery_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	recovery_panel.add_child(recovery_label)
	recovery_panel.hide()

func _add_seat(row: HBoxContainer, seat: Control, ratio: float) -> void:
	seat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seat.size_flags_stretch_ratio = ratio
	seat.clip_contents = true
	row.add_child(seat)

func _physics_process(dt: float) -> void:
	if phase == Phase.WAITING and link_timeout > 0:
		link_timeout -= dt
		if link_timeout <= 0:
			_lost("Водитель не ответил. Проверьте адрес и доступ к сети.")
	if phase != Phase.STAGE:
		return
	_update_crew(dt)
	if countdown > 0:
		count_label.text = str(ceili(countdown))
		countdown -= dt
		if countdown <= 0:
			count_label.hide()
		if mode == Mode.HOST:
			_send_crew_state(dt, race.snapshot())
		elif mode == Mode.GUEST:
			_update_replica(dt)
		return
	if mode == Mode.GUEST:
		_update_replica(dt)
		return
	var steer := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var brake := Input.is_physical_key_pressed(KEY_S)
	var handbrake := _handbrake_held()
	race.advance(dt, steer, brake, washer_pressed, handbrake, boost_pressed)
	washer_pressed = false
	boost_pressed = false
	var state: Dictionary = race.snapshot()
	driver.set_state(state)
	motor.set_state(state)
	_present_progress(state.distance, state.speed, state.recovery, state.event, state.checkpoint_index)
	if mode == Mode.HOST:
		_send_crew_state(dt, state)
	if state.status != "running":
		if mode == Mode.HOST:
			_finish_guest.rpc_id(partner, attempt, state)
		_show_result(state)

func _send_crew_state(dt: float, state: Dictionary) -> void:
	net_update_in -= dt
	if net_update_in > 0.0:
		return
	net_update_in += TELEMETRY_INTERVAL
	_guest_telemetry.rpc_id(partner, attempt, state.distance, state.speed, state.recovery, state.event, state.checkpoint_index)
	_guest_cabin.rpc_id(partner, attempt, state, driver_look)

func _handbrake_held() -> bool:
	if navigator_handbrake and mode == Mode.HOST:
		return navigator_handbrake_held
	return Input.is_physical_key_pressed(KEY_SPACE)

func _update_crew(dt: float) -> void:
	if mode != Mode.HOST:
		var direction := Vector2(
			float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT)),
			float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN))
		)
		navigator_look = _bounded_look(navigator_look + direction * 1.75 * dt)
		washer_hint_time = maxf(0.0, washer_hint_time - dt)
		washer_hint.text = "Подними взгляд к лобовому стеклу" if washer_hint_time > 0.0 else ""
		if washer_hint_time <= 0.0 and countdown <= 0.0 and _sees_windscreen(navigator_look):
			washer_hint.text = "Enter  ·  омыватель"
	var remote_look := navigator_look if mode == Mode.HOST else driver_look
	displayed_remote_look = displayed_remote_look.lerp(remote_look, 1.0 - exp(-26.0 * dt))
	_present_looks()
	if mode == Mode.GUEST:
		net_update_in -= dt
		if net_update_in <= 0.0 and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			net_update_in = TELEMETRY_INTERVAL
			_host_navigator_look.rpc_id(1, attempt, navigator_look)
		_send_guest_handbrake()

func _send_guest_handbrake() -> void:
	if not navigator_handbrake or mode != Mode.GUEST:
		return
	if multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	var held := Input.is_physical_key_pressed(KEY_SPACE)
	if held == guest_handbrake_sent:
		return
	guest_handbrake_sent = held
	_host_handbrake.rpc_id(1, attempt, held)

func _present_looks() -> void:
	cabin_view.set_looks(
		displayed_remote_look if mode == Mode.GUEST else driver_look,
		displayed_remote_look if mode == Mode.HOST else navigator_look
	)

func _bounded_look(angles: Vector2) -> Vector2:
	return angles.clamp(Vector2(-LOOK_LIMIT, -1.13), Vector2(LOOK_LIMIT, 0.47))

func _sees_windscreen(angles: Vector2) -> bool:
	if not angles.is_finite() or angles.y < WASHER_VIEW_MIN or absf(angles.x) > 0.90:
		return false
	var at_glass := 0.37 - tan(angles.x) * 1.095
	return at_glass >= -0.76 and at_glass <= 0.76

func _request_wash() -> void:
	if not _sees_windscreen(navigator_look):
		washer_hint_time = 1.3
		return
	washer_hint_time = 0.0
	if mode == Mode.GUEST:
		_host_wash.rpc_id(1, attempt, navigator_look)
	elif mode == Mode.LOCAL:
		washer_pressed = true

@rpc("any_peer", "call_remote", "reliable")
func _host_wash(number: int, angles: Vector2) -> void:
	var sender_is_navigator := multiplayer.get_remote_sender_id() == partner and partner > 0
	if mode == Mode.HOST and phase == Phase.STAGE and countdown <= 0.0 and number == attempt and sender_is_navigator and _sees_windscreen(angles):
		washer_pressed = true

@rpc("any_peer", "call_remote", "reliable")
func _host_handbrake(number: int, pressed: bool) -> void:
	if not navigator_handbrake:
		return
	var sender_is_navigator := multiplayer.get_remote_sender_id() == partner and partner > 0
	if mode == Mode.HOST and phase == Phase.STAGE and number == attempt and sender_is_navigator:
		navigator_handbrake_held = pressed

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _host_navigator_look(number: int, angles: Vector2) -> void:
	if mode == Mode.HOST and phase == Phase.STAGE and number == attempt and multiplayer.get_remote_sender_id() == partner and angles.is_finite():
		navigator_look = _bounded_look(angles)

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _guest_cabin(number: int, state: Dictionary, angles: Vector2) -> void:
	if mode != Mode.GUEST or phase != Phase.STAGE or number != attempt:
		return
	var new_pose: Transform3D = state.car_transform
	if replica_state.is_empty() or replica_pose.origin.distance_to(new_pose.origin) > 12.0:
		replica_pose = new_pose
	replica_state = state
	driver_look = _bounded_look(angles)

func _update_replica(dt: float) -> void:
	if replica_state.is_empty():
		return
	var target_pose: Transform3D = replica_state.car_transform
	replica_pose = replica_pose.interpolate_with(target_pose, 1.0 - exp(-21.0 * dt))
	var visual := replica_state.duplicate()
	visual.car_transform = replica_pose
	cabin_view.set_state(visual)
	motor.set_state(visual)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _guest_telemetry(number: int, metres: float, speed: float, recovery: float, event: String, checkpoint_index: int) -> void:
	if mode == Mode.GUEST and phase == Phase.STAGE and number == attempt:
		_present_progress(metres, speed, recovery, event, checkpoint_index)

func _present_progress(metres: float, speed: float, recovery: float, event: String, checkpoint_index: int) -> void:
	if roadbook != null:
		roadbook.set_progress(metres, speed)
	recovery_panel.visible = recovery > 0.0
	if recovery_panel.visible:
		var reason := "Удар о дерево" if event == "tree_crash" else "Вылет с трассы"
		var checkpoint_name := "Старт" if checkpoint_index == 0 else "КП %d" % checkpoint_index
		recovery_label.text = "%s  ·  +4 с\nВозврат на %s" % [reason, checkpoint_name]
@rpc("authority", "call_remote", "reliable")
func _finish_guest(number: int, state: Dictionary) -> void:
	if mode == Mode.GUEST and phase == Phase.STAGE and number == attempt:
		_show_result(state)

func _input(event: InputEvent) -> void:
	if phase == Phase.STAGE and _look_input(event):
		get_viewport().set_input_as_handled()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var key: Key = event.physical_keycode
	if key == KEY_ESCAPE and phase != Phase.MENU:
		_open_menu()
	elif phase == Phase.STAGE and driver != null and key == KEY_W and countdown <= 0:
		boost_pressed = true
	elif phase == Phase.STAGE and mode != Mode.HOST and key in [KEY_ENTER, KEY_KP_ENTER] and countdown <= 0:
		_request_wash()
	elif phase == Phase.STAGE and mode != Mode.GUEST and key == KEY_C:
		driver_look = Vector2.ZERO
	elif phase == Phase.STAGE and mode != Mode.HOST and key == KEY_HOME:
		navigator_look = NAVIGATOR_REST
	elif phase == Phase.RESULTS and key == KEY_R and mode != Mode.GUEST:
		_begin_stage()
	else:
		return
	get_viewport().set_input_as_handled()

func _look_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if not event.pressed:
			_release_mouse()
			return true
		mouse_seat = 1 if navigator_panel != null and navigator_panel.get_global_rect().has_point(event.position) else 0
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return true
	if event is InputEventMouseMotion and mouse_seat >= 0:
		var movement: Vector2 = -event.relative * MOUSE_LOOK
		if mouse_seat == 1:
			navigator_look = _bounded_look(navigator_look + movement)
		else:
			driver_look = _bounded_look(driver_look + movement)
		_present_looks()
		return true
	return false

func _release_mouse() -> void:
	if mouse_seat >= 0:
		mouse_seat = -1
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _label(value: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	return label

func _time(seconds: float) -> String:
	var total := roundi(seconds * 100)
	return "%02d:%02d.%02d" % [total / 6000, (total / 100) % 60, total % 100]

func _show_result(state: Dictionary) -> void:
	_clear_screen()
	phase = Phase.RESULTS
	var background := ColorRect.new()
	background.color = INK
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := VBoxContainer.new()
	center.add_child(panel)
	panel.custom_minimum_size.x = 570
	panel.add_theme_constant_override("separation", 12)
	panel.add_child(_label(Catalog.title().to_upper() + "     /     КАРТОЧКА ЭКИПАЖА", 18, ORANGE))
	panel.add_child(_label("Финиш" if state.status == "finished" else "Сход экипажа", 54, PAPER))
	panel.add_child(_label("Время со штрафами    " + _time(state.elapsed + state.penalty), 32, PAPER))
	panel.add_child(_label("Ходовое  %s     ·     Штраф  +%s с" % [_time(state.elapsed), str(state.penalty)], 21, PAPER))
	var notes := PackedStringArray(state.problems)
	var incidents := _label("Проблемные секторы    " + (", ".join(notes) if not notes.is_empty() else "чистый заезд"), 19, PAPER)
	incidents.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(incidents)
	if mode == Mode.GUEST:
		panel.add_child(_label("Повтор запускает водитель", 18, ORANGE))
	else:
		var retry := Button.new()
		retry.text = "Повторить заезд   [R]"
		retry.custom_minimum_size.y = 48
		retry.pressed.connect(_begin_stage)
		panel.add_child(retry)
	var back := Button.new()
	back.text = "В меню   [Esc]"
	back.custom_minimum_size.y = 42
	back.pressed.connect(_open_menu)
	panel.add_child(back)
