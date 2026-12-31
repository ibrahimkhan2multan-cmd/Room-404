# Menu, touch controls and overlays.
class_name Hud
extends CanvasLayer

signal solo
signal hosting
signal joining(ip: String)
signal search_requested
signal action(name: String)
signal code_entered(code: String)
signal leave

const STICK_RADIUS := 110.0

var root := Control.new()
var menu: Control
var game_ui: Control
var keypad: Control
var reader: Control
var end_screen: Control
var prompt := Label.new()
var objective := Label.new()
var message := Label.new()
var status: Label
var hosts_box: VBoxContainer
var ip_edit: LineEdit
var fade := ColorRect.new()
var look_delta := Vector2.ZERO
var move := Vector2.ZERO
var run_on := false
var sensitivity := 1.0
var high_quality := true
var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _look_finger := -1
var _buttons := {}
var _stick_art := Control.new()
var _code := ""
var _code_label: Label
var _msg_time := 0.0

func _ready() -> void:
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build_game_ui()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)
	show_menu()

func _label(text: String, size: int, color: Color = Color(0.86, 0.83, 0.76)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(text: String, call: Callable, size: int = 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(120, 68)
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(call)
	return b

func _panel(width: float, shade: float = 0.92) -> Array:
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.012, 0.016, shade)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	return [bg, box]

func _close_overlays() -> void:
	for c in [menu, keypad, reader, end_screen]:
		if c:
			c.queue_free()
	menu = null
	keypad = null
	reader = null
	end_screen = null

func overlay_open() -> bool:
	return menu != null or keypad != null or reader != null or end_screen != null

func show_menu(note: String = "") -> void:
	_close_overlays()
	game_ui.visible = false
	_release()
	var p := _panel(520)
	menu = p[0]
	var box: VBoxContainer = p[1]
	box.add_child(_label("ROOM 404", 84, Color(0.72, 0.09, 0.07)))
	box.add_child(_label("Chapter 1: The Fourth Floor", 24))
	var play := _button("Play solo", func(): solo.emit())
	box.add_child(play)
	# the automated Android test reads this to know where to tap (after layout has settled)
	get_tree().create_timer(1.5).timeout.connect(_announce.bind(play, "solo"))
	box.add_child(_button("Host Wi-Fi game", func(): hosting.emit()))
	box.add_child(_button("Join Wi-Fi game", func(): show_join()))
	var quality := _button("Graphics: " + ("High" if high_quality else "Low"), func(): pass, 24)
	quality.pressed.connect(func():
		high_quality = not high_quality
		quality.text = "Graphics: " + ("High" if high_quality else "Low"))
	box.add_child(quality)
	var row := HBoxContainer.new()
	var slider := HSlider.new()
	slider.min_value = 0.4
	slider.max_value = 2.5
	slider.step = 0.1
	slider.value = sensitivity
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v): sensitivity = v)
	row.add_child(_label("Look speed", 22))
	row.get_child(0).custom_minimum_size.x = 170
	row.add_child(slider)
	box.add_child(row)
	status = _label(note, 22, Color(0.9, 0.55, 0.4))
	box.add_child(status)
	if Trace.previous != "":
		status.text = "The last run stopped unexpectedly. Graphics set to Low."
		var copy := _button("Copy crash report", func(): pass, 22)
		copy.pressed.connect(func():
			DisplayServer.clipboard_set(Trace.previous)
			copy.text = "Copied. Paste it in the chat.")
		box.add_child(copy)

func _announce(c: Variant, key: String) -> void:
	if is_instance_valid(c):
		var at: Vector2 = get_viewport().get_screen_transform() * c.get_global_rect().get_center()
		print("UI %s %d %d" % [key, int(at.x), int(at.y)])

func show_join() -> void:
	_close_overlays()
	var p := _panel(560)
	menu = p[0]
	var box: VBoxContainer = p[1]
	box.add_child(_label("Join a game", 44))
	box.add_child(_label("Both phones must be on the same Wi-Fi or hotspot.", 22))
	hosts_box = VBoxContainer.new()
	box.add_child(hosts_box)
	status = _label("Searching...", 22)
	box.add_child(status)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Or type the host's IP, e.g. 192.168.1.5"
	ip_edit.add_theme_font_size_override("font_size", 26)
	ip_edit.custom_minimum_size.y = 64
	box.add_child(ip_edit)
	box.add_child(_button("Connect to IP", func():
		if ip_edit.text.strip_edges().is_valid_ip_address():
			joining.emit(ip_edit.text.strip_edges())
		else:
			status.text = "That is not a valid IP address."))
	box.add_child(_button("Back", func(): leave.emit()))
	search_requested.emit()

func add_host(ip: String) -> void:
	if not menu or not is_instance_valid(hosts_box) or hosts_box.has_node(ip.replace(".", "_")):
		return
	var b := _button("Join host at " + ip, func(): joining.emit(ip))
	b.name = ip.replace(".", "_")
	hosts_box.add_child(b)
	status.text = "Found a game."

func show_game() -> void:
	_close_overlays()
	game_ui.visible = true
	fade.color.a = 1.0
	create_tween().tween_property(fade, "color:a", 0.0, 2.0)

func _build_game_ui() -> void:
	game_ui = Control.new()
	game_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(game_ui)
	objective = _label("", 22, Color(0.8, 0.76, 0.62))
	objective.set_anchors_preset(Control.PRESET_TOP_WIDE)
	objective.offset_top = 14
	game_ui.add_child(objective)
	message = _label("", 28)
	message.set_anchors_preset(Control.PRESET_TOP_WIDE)
	message.offset_top = 90
	message.offset_left = 180
	message.offset_right = -180
	game_ui.add_child(message)
	prompt = _label("", 24, Color.WHITE)
	prompt.set_anchors_preset(Control.PRESET_FULL_RECT)
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.offset_top = 90
	game_ui.add_child(prompt)
	var dot := _label("•", 22, Color(1, 1, 1, 0.55))
	dot.set_anchors_preset(Control.PRESET_FULL_RECT)
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	game_ui.add_child(dot)
	_stick_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_stick_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick_art.draw.connect(_draw_controls)
	game_ui.add_child(_stick_art)

# offsets are measured from the bottom-right corner; "pause" from the top-right
func _layout() -> void:
	var s := root.size
	_buttons = {
		"use": [s + Vector2(-150, -230), 68.0, "USE"],
		"light": [s + Vector2(-310, -130), 52.0, "LIGHT"],
		"run": [s + Vector2(-140, -80), 52.0, "RUN"],
		"crouch": [s + Vector2(-300, -270), 48.0, "CROUCH"],
		"menu": [Vector2(s.x - 60, 55), 34.0, "II"],
	}

func _draw_controls() -> void:
	var font := ThemeDB.fallback_font
	for key in _buttons:
		var b: Array = _buttons[key]
		var lit: bool = key == "run" and run_on
		_stick_art.draw_circle(b[0], b[1], Color(1, 1, 1, 0.28 if lit else 0.09))
		_stick_art.draw_arc(b[0], b[1], 0, TAU, 40, Color(1, 1, 1, 0.3), 2.0, true)
		var size := font.get_string_size(b[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		_stick_art.draw_string(font, b[0] + Vector2(-size.x / 2, 6), b[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.75))
	var at := _stick_origin if _stick_finger >= 0 else Vector2(170, root.size.y - 170)
	_stick_art.draw_arc(at, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.2), 3.0, true)
	_stick_art.draw_circle(at + move * STICK_RADIUS, 40, Color(1, 1, 1, 0.18))

func _release() -> void:
	_stick_finger = -1
	_look_finger = -1
	move = Vector2.ZERO
	look_delta = Vector2.ZERO
	run_on = false

func _input(event: InputEvent) -> void:
	if not game_ui.visible or overlay_open():
		return
	var to_local := root.get_global_transform().affine_inverse()
	if event is InputEventScreenTouch:
		var at: Vector2 = to_local * event.position
		if event.pressed:
			for key in _buttons:
				if at.distance_to(_buttons[key][0]) <= _buttons[key][1] * 1.15:
					if key == "run":
						run_on = not run_on
					else:
						action.emit(key)
					return
			if at.x < root.size.x * 0.42 and _stick_finger < 0:
				_stick_finger = event.index
				_stick_origin = at
			elif _look_finger < 0:
				_look_finger = event.index
		elif event.index == _stick_finger:
			_stick_finger = -1
			move = Vector2.ZERO
		elif event.index == _look_finger:
			_look_finger = -1
	elif event is InputEventScreenDrag:
		if event.index == _stick_finger:
			move = ((to_local * event.position - _stick_origin) / STICK_RADIUS).limit_length(1.0)
		elif event.index == _look_finger:
			look_delta += event.relative
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			look_delta += event.relative

func say(text: String, seconds: float = 4.0) -> void:
	if text == "":
		return
	message.text = text
	_msg_time = seconds

func _process(delta: float) -> void:
	_msg_time -= delta
	if _msg_time <= 0.0:
		message.text = ""
	if game_ui.visible:
		_layout()
		_stick_art.queue_redraw()

func flash(color: Color) -> void:
	fade.color = color
	create_tween().tween_property(fade, "color:a", 0.0, 2.5)

func show_note(title: String, body: String) -> void:
	_close_overlays()
	_release()
	var p := _panel(760, 0.85)
	reader = p[0]
	p[1].add_child(_label(title, 34, Color(0.75, 0.66, 0.42)))
	p[1].add_child(_label(body, 28))
	p[1].add_child(_button("Close", func(): _close_overlays()))

func show_keypad() -> void:
	_close_overlays()
	_release()
	_code = ""
	var p := _panel(420, 0.7)
	keypad = p[0]
	var box: VBoxContainer = p[1]
	_code_label = _label("_ _ _", 52, Color(0.5, 0.95, 0.6))
	box.add_child(_code_label)
	var grid := GridContainer.new()
	grid.columns = 3
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "X"]:
		var b := _button(key, _press.bind(key))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	box.add_child(grid)

func _press(key: String) -> void:
	if key == "X":
		_close_overlays()
		return
	_code = "" if key == "C" else _code + key
	var shown := []
	for i in 3:
		shown.append(_code[i] if i < _code.length() else "_")
	_code_label.text = " ".join(shown)
	if _code.length() == 3:
		var entered := _code
		_close_overlays()
		code_entered.emit(entered)

func show_end(title: String, body: String) -> void:
	_close_overlays()
	_release()
	var p := _panel(760, 0.93)
	end_screen = p[0]
	p[1].add_child(_label(title, 56, Color(0.72, 0.09, 0.07)))
	p[1].add_child(_label(body, 28))
	p[1].add_child(_button("Main menu", func(): leave.emit()))

func show_pause(info: String) -> void:
	_close_overlays()
	_release()
	var p := _panel(520, 0.82)
	reader = p[0]
	p[1].add_child(_label(info, 26))
	p[1].add_child(_button("Resume", func(): _close_overlays()))
	p[1].add_child(_button("Leave game", func(): leave.emit()))
