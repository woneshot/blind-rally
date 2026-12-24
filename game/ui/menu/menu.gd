extends Control

const Catalog = preload("res://stages/stage_catalog.gd")

signal local_requested()
signal host_requested()
signal join_requested(address: String)
signal cancel_requested()

const DESIGN_SIZE := Vector2(1280, 720)
const COURSE_IMAGE = preload("res://ui/menu/forest_menu.jpg")
const INK := Color("#14231d")
const PAPER := Color("#f6ecd7")
const MUTED := Color("#c2cbb5")
const ORANGE := Color("#ff7746")

var _canvas: Control
var _display: SystemFont
var _body: Font
var _address: LineEdit
var _status: Label
var _cancel: Button
var _stage_choice: OptionButton
var _message: String = ""
var _waiting: bool = false


func _ready() -> void:
	_display = SystemFont.new()
	_display.font_names = PackedStringArray(["Bahnschrift", "Arial", "DejaVu Sans"])
	_display.font_weight = 800
	_body = ThemeDB.fallback_font
	_canvas = Control.new()
	_canvas.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.draw.connect(_draw_menu)

	_stage_choice = OptionButton.new()
	_stage_choice.position = Vector2(88, 267)
	_stage_choice.size = Vector2(620, 41)
	_stage_choice.add_theme_font_size_override("font_size", 19)
	var selected_id: int = Catalog.active_id
	for stage_id: int in range(Catalog.STAGES.size()):
		_stage_choice.add_item("%s   ·   %d м" % [Catalog.title(stage_id), roundi(Catalog.length_m(stage_id))], stage_id)
	_stage_choice.select(_stage_choice.get_item_index(selected_id))
	_stage_choice.item_selected.connect(_select_stage)
	_canvas.add_child(_stage_choice)

	var local_button := _button("Заезд на одном ПК   ›", Vector2(855, 228), Vector2(338, 56), true)
	local_button.pressed.connect(local_requested.emit)
	var host_button := _button("Создать сервер", Vector2(855, 342), Vector2(338, 48))
	host_button.pressed.connect(_on_host)

	_address = LineEdit.new()
	_address.position = Vector2(855, 427)
	_address.size = Vector2(205, 48)
	_address.placeholder_text = "192.168.1.10"
	_address.tooltip_text = "IP-адрес компьютера хоста"
	_address.add_theme_font_size_override("font_size", 17)
	_address.add_theme_color_override("font_placeholder_color", MUTED)
	_address.add_theme_color_override("font_color", PAPER)
	_address.add_theme_stylebox_override("normal", _box(Color("#0d1b16"), Color("#607366")))
	_address.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, ORANGE, 0))
	_address.text_submitted.connect(_on_address_submitted)
	_canvas.add_child(_address)
	var join_button := _button("Войти", Vector2(1070, 427), Vector2(123, 48))
	join_button.pressed.connect(_request_join)

	_status = Label.new()
	_status.position = Vector2(855, 488)
	_status.size = Vector2(338, 67)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.clip_text = true
	_status.add_theme_font_size_override("font_size", 16)
	_status.add_theme_color_override("font_color", PAPER)
	_status.text = _message
	_canvas.add_child(_status)

	_cancel = _button("‹   Отменить подключение", Vector2(855, 569), Vector2(338, 43))
	_cancel.visible = _waiting
	_cancel.pressed.connect(_on_cancel)
	resized.connect(_fit_canvas)
	_fit_canvas()


func set_message(message: String, waiting: bool = false) -> void:
	_message = message
	_waiting = waiting
	if is_instance_valid(_status):
		_status.text = message
		_cancel.visible = waiting
		_stage_choice.disabled = waiting


func _select_stage(index: int) -> void:
	Catalog.select_stage(_stage_choice.get_item_id(index))
	_canvas.queue_redraw()


func _on_host() -> void:
	host_requested.emit()


func _on_address_submitted(_submitted: String) -> void:
	_request_join()


func _request_join() -> void:
	var address := _address.text.strip_edges()
	if address.is_empty():
		set_message("Введите IP-адрес хоста.")
		_address.grab_focus()
		return
	join_requested.emit(address)


func _on_cancel() -> void:
	set_message("")
	cancel_requested.emit()


func _fit_canvas() -> void:
	var factor := minf(size.x / DESIGN_SIZE.x, size.y / DESIGN_SIZE.y)
	_canvas.scale = Vector2.ONE * factor
	_canvas.position = (size - DESIGN_SIZE * factor) * 0.5


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK)


func _draw_menu() -> void:
	_canvas.draw_rect(Rect2(Vector2.ZERO, DESIGN_SIZE), INK)
	_canvas.draw_texture_rect_region(COURSE_IMAGE, Rect2(0, 0, 825, 720), Rect2(64, 0, 742, 648))
	_canvas.draw_rect(Rect2(0, 0, 825, 720), Color("#10211b45"))
	_canvas.draw_rect(Rect2(52, 54, 718, 264), Color("#12221be9"))
	_canvas.draw_rect(Rect2(52, 54, 8, 264), ORANGE)
	_write(Vector2(88, 105), "ВЫБОР СПЕЦУЧАСТКА", 24, ORANGE, _display)
	_write(Vector2(83, 220), "ЛЕСНОЕ РАЛЛИ", 83, PAPER, _display)
	_write(Vector2(89, 251), "Дождь" if Catalog.rain() else "Сухая погода", 17, PAPER, _body)
	_draw_crew_controls()
	_canvas.draw_rect(Rect2(823, 54, 402, 596), Color("#101d17"))
	_canvas.draw_rect(Rect2(823, 54, 402, 596), Color("#5a6a57"), false, 1)
	_canvas.draw_rect(Rect2(823, 54, 402, 5), ORANGE)
	_write(Vector2(855, 139), "ВЫБОР ЗАЕЗДА", 38, PAPER, _display)
	_divider(166)
	_write(Vector2(855, 208), "ЛОКАЛЬНО", 17, MUTED, _display)
	_divider(303)
	_write(Vector2(855, 328), "ПО СЕТИ", 17, MUTED, _display)
	_write(Vector2(855, 414), "IP-адрес хоста", 16, MUTED, _body)
	_divider(554)



func _draw_crew_controls() -> void:
	_canvas.draw_rect(Rect2(52, 486, 718, 164), Color("#12221bf5"))
	_canvas.draw_rect(Rect2(52, 486, 718, 164), Color("#596d58"), false, 1.0)
	_canvas.draw_line(Vector2(413, 506), Vector2(413, 630), Color("#596d58"), 1.0)
	_write(Vector2(88, 522), "ВОДИТЕЛЬ", 18, ORANGE, _display)
	_write(Vector2(88, 555), "A / D — руль   ·   ПКМ — оглядеться", 16, PAPER, _body)
	_write(Vector2(88, 585), "S — тормоз   ·   Пробел — ручник", 17, PAPER, _body)
	_write(Vector2(88, 615), "W — подхват   ·   C — взгляд вперёд", 16, PAPER, _body)
	_write(Vector2(439, 522), "ШТУРМАН", 18, ORANGE, _display)
	_write(Vector2(439, 555), "ПКМ или стрелки — оглядеться", 18, PAPER, _body)
	_write(Vector2(439, 585), "Home — взгляд на карту", 18, PAPER, _body)
	_write(Vector2(439, 615), "Enter — омыватель при взгляде на дорогу", 16, PAPER, _body)

func _divider(y: float) -> void:
	_canvas.draw_line(Vector2(855, y), Vector2(1193, y), Color("#4e6252"), 1.0)


func _write(origin: Vector2, caption: String, font_size: int, color: Color, font: Font) -> void:
	_canvas.draw_string(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _button(caption: String, origin: Vector2, extent: Vector2, primary: bool = false) -> Button:
	var button := Button.new()
	button.text = caption
	button.position = origin
	button.size = extent
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", _display)
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", INK if primary else PAPER)
	button.add_theme_color_override("font_hover_color", INK if primary else PAPER)
	button.add_theme_color_override("font_pressed_color", INK if primary else PAPER)
	button.add_theme_color_override("font_focus_color", INK if primary else PAPER)
	button.add_theme_stylebox_override("normal", _box(ORANGE if primary else Color("#233a2e"), ORANGE if primary else Color("#607366")))
	button.add_theme_stylebox_override("hover", _box(Color("#ff986c") if primary else Color("#304c3c"), ORANGE))
	button.add_theme_stylebox_override("pressed", _box(Color("#e85f2d") if primary else Color("#192b21"), ORANGE))
	button.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, PAPER, 0))
	_canvas.add_child(button)
	return button


func _box(background: Color, border: Color, padding: int = 12) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = background
	box.border_color = border
	box.set_border_width_all(1)
	box.content_margin_left = padding
	box.content_margin_right = padding
	box.content_margin_top = 2
	box.content_margin_bottom = 2
	return box
