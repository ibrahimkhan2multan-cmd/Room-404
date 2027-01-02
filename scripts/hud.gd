# Menus, touch controls and overlays.
class_name Hud
extends CanvasLayer

signal solo
signal hosting
signal joining(ip: String)
signal search_requested
signal action(name: String)
signal code_entered(code: String)
signal leave
signal again
signal overlay_changed
signal settings_changed

const STICK_RADIUS := 110.0
const INK := Color(0.86, 0.83, 0.76)
const RED := Color(0.72, 0.09, 0.07)
const GRAIN := """
shader_type canvas_item;
uniform float fear = 0.0;
void fragment() {
	vec2 p = UV - 0.5;
	float v = smoothstep(0.34, 0.76, length(p));
	vec2 cell = floor(UV * vec2(400.0, 190.0)) + floor(mod(TIME * 14.0, 60.0)) * 7.3;
	float n = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 4375.85);
	float pulse = fear * (0.75 + 0.25 * sin(TIME * 7.0));
	COLOR = vec4(mix(vec3(n * 0.05), vec3(0.2, 0.0, 0.0), pulse), clamp(v * (0.6 + pulse * 0.4) + n * 0.035, 0.0, 1.0));
}
"""

var root := Control.new()
var overlay: Control
var kind := ""          # which overlay is open, "" for none
var game_ui: Control
var prompt := Label.new()
var objective := Label.new()
var message := Label.new()
var fps := Label.new()
var status: Label
var hosts_box: VBoxContainer
var ip_edit: LineEdit
var fade := ColorRect.new()
var vignette := ColorRect.new()
var look_delta := Vector2.ZERO
var move := Vector2.ZERO
var run_on := false
var crouch_on := false
var verb := ""          # what the big button does right now
var awareness := 0.0
var stamina := 1.0
var _stick_finger := -1
var _stick_origin := Vector2.ZERO
var _look_finger := -1
var _buttons := {}
var _art := Control.new()
var _code := ""
var _code_label: Label
var _msg_time := 0.0
var _back := Callable()

func _ready() -> void:
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var shader := Shader.new()
	shader.code = GRAIN
	var mat := ShaderMaterial.new()
	mat.shader = shader
	vignette.material = mat
	vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.visible = false
	root.add_child(vignette)
	_build_game_ui()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade)

func _label(text: String, size: int, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("outline_size", 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _style(color: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(10)
	return s

func _button(text: String, call: Callable, size: int = 28) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(110, 64)
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_color_override("font_color", INK)
	b.add_theme_stylebox_override("normal", _style(Color(0.09, 0.07, 0.07, 0.95), Color(0.32, 0.22, 0.18)))
	b.add_theme_stylebox_override("hover", _style(Color(0.13, 0.08, 0.08, 0.95), Color(0.45, 0.25, 0.2)))
	b.add_theme_stylebox_override("pressed", _style(Color(0.3, 0.06, 0.05), RED))
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(call)
	return b

# a full-screen sheet with a centred column
func _open(what: String, width: float, shade: float = 0.92) -> VBoxContainer:
	_close_overlays(false)
	_release()
	kind = what
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.012, 0.016, shade)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	overlay = bg
	root.move_child(fade, -1)
	overlay_changed.emit()
	return box

func _close_overlays(notify: bool = true) -> void:
	if overlay:
		root.remove_child(overlay)
		overlay.queue_free()
	overlay = null
	kind = ""
	if notify:
		overlay_changed.emit()

func overlay_open() -> bool:
	return overlay != null

# the phone's Back button inside a sub-screen
func back() -> void:
	if _back.is_valid():
		_back.call()
	else:
		_close_overlays()

# ---------- screens ----------

func show_menu(note: String = "") -> void:
	var box := _open("menu", 520, 1.0)
	_back = Callable()
	game_ui.visible = false
	vignette.visible = false
	box.add_child(_label("ROOM 404", 84, RED))
	box.add_child(_label("Chapter 1: The Fourth Floor", 24))
	var play := _button("Play solo", func(): solo.emit())
	box.add_child(play)
	# the automated Android test reads this to know where to tap (after layout has settled)
	get_tree().create_timer(1.5).timeout.connect(_announce.bind(play, "solo"))
	box.add_child(_button("Host Wi-Fi game", func(): hosting.emit()))
	box.add_child(_button("Join Wi-Fi game", func(): show_join()))
	box.add_child(_button("Settings", func(): show_settings(show_menu)))
	status = _label(note, 22, Color(0.9, 0.55, 0.4))
	box.add_child(status)
	if Trace.previous != "":
		if note == "":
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

func show_loading() -> void:
	var box := _open("loading", 520, 1.0)
	game_ui.visible = false
	box.add_child(_label("Climbing to the fourth floor...", 30))

func show_join() -> void:
	var box := _open("join", 560, 1.0)
	_back = func(): leave.emit()
	box.add_child(_label("Join a game", 44))
	box.add_child(_label("Both phones must be on the same Wi-Fi, or one joins the other's hotspot.", 22))
	hosts_box = VBoxContainer.new()
	box.add_child(hosts_box)
	status = _label("Searching...", 22)
	box.add_child(status)
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "Or type the host's IP, e.g. 192.168.1.5"
	ip_edit.add_theme_font_size_override("font_size", 26)
	ip_edit.custom_minimum_size.y = 60
	box.add_child(ip_edit)
	box.add_child(_button("Connect to IP", func():
		if ip_edit.text.strip_edges().is_valid_ip_address():
			joining.emit(ip_edit.text.strip_edges())
		else:
			status.text = "That is not a valid IP address."))
	box.add_child(_button("Back", func(): leave.emit()))
	search_requested.emit()

func add_host(ip: String) -> void:
	if kind != "join" or hosts_box.has_node(ip.replace(".", "_")):
		return
	var b := _button("Join host at " + ip, func(): joining.emit(ip))
	b.name = ip.replace(".", "_")
	hosts_box.add_child(b)
	status.text = "Found a game."

func show_settings(return_to: Callable) -> void:
	var box := _open("settings", 640, 0.96)
	_back = return_to
	box.add_child(_label("Settings", 40))
	_slider(box, "Look speed", 0.3, 2.5, Settings.sensitivity, func(v): Settings.sensitivity = v)
	_slider(box, "Volume", 0.0, 1.0, Settings.volume, func(v): Settings.volume = v)
	_cycle(box, func(): return "Graphics: " + Settings.QUALITY[Settings.quality],
		func(): Settings.quality = (Settings.quality + 1) % 3)
	_cycle(box, func(): return "Frame rate limit: %d" % Settings.fps_cap,
		func(): Settings.fps_cap = 30 if Settings.fps_cap == 60 else 60)
	_cycle(box, func(): return "Show frame rate: " + ("On" if Settings.show_fps else "Off"),
		func(): Settings.show_fps = not Settings.show_fps)
	_cycle(box, func(): return "Vibration: " + ("On" if Settings.vibrate else "Off"),
		func(): Settings.vibrate = not Settings.vibrate)
	box.add_child(_button("Done", func():
		Settings.save_file()
		settings_changed.emit()
		return_to.call()))

func _slider(box: VBoxContainer, title: String, low: float, high: float, value: float, set_value: Callable) -> void:
	var row := HBoxContainer.new()
	var name_label := _label(title, 24)
	name_label.custom_minimum_size.x = 200
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = 0.05
	slider.value = value
	slider.custom_minimum_size.y = 48
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(func(v):
		set_value.call(v)
		settings_changed.emit())
	row.add_child(slider)
	box.add_child(row)

func _cycle(box: VBoxContainer, text: Callable, next: Callable) -> void:
	var b := _button(text.call(), func(): pass, 24)
	b.pressed.connect(func():
		next.call()
		b.text = text.call()
		settings_changed.emit())
	box.add_child(b)

func show_pause(info: String) -> void:
	var box := _open("pause", 520, 0.84)
	_back = Callable()
	box.add_child(_label(info, 24))
	box.add_child(_button("Resume", func(): _close_overlays()))
	box.add_child(_button("Journal", func(): action.emit("notes")))
	box.add_child(_button("Settings", func(): show_settings(show_pause.bind(info))))
	box.add_child(_button("Leave game", func(): leave.emit()))

# notes: [[title, body]], numbers: String, hint: String
func show_journal(notes: Array, numbers: String, hint: String) -> void:
	var box := _open("journal", 720, 0.94)
	_back = Callable()
	box.add_child(_label("Journal", 40))
	box.add_child(_label(numbers, 24, Color(0.75, 0.66, 0.42)))
	if notes.is_empty():
		box.add_child(_label("Nothing read yet.", 22))
	var grid := GridContainer.new()
	grid.columns = 2
	for n in notes:
		var b := _button(n[0], func(): show_note(n[0], n[1], show_journal.bind(notes, numbers, hint)), 22)
		b.custom_minimum_size.x = 356
		b.clip_text = true
		grid.add_child(b)
	box.add_child(grid)
	var hint_button := _button("Show a hint", func(): pass, 22)
	hint_button.pressed.connect(func():
		hint_button.text = hint
		hint_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART)
	box.add_child(hint_button)
	box.add_child(_button("Close", func(): _close_overlays()))

func show_note(title: String, body: String, return_to: Callable = Callable()) -> void:
	var box := _open("note", 760, 0.88)
	_back = return_to
	box.add_child(_label(title, 34, Color(0.75, 0.66, 0.42)))
	box.add_child(_label(body, 27))
	box.add_child(_button("Close", back))

func show_keypad() -> void:
	_code = ""
	var box := _open("keypad", 400, 0.72)
	_back = Callable()
	_code_label = _label("_ _ _", 50, Color(0.5, 0.95, 0.6))
	box.add_child(_code_label)
	var grid := GridContainer.new()
	grid.columns = 3
	for key in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "X"]:
		var b := _button(key, _press.bind(key))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	box.add_child(grid)

func _press(key: String) -> void:
	action.emit("key")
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

func show_end(title: String, body: String, can_replay: bool) -> void:
	var box := _open("end", 760, 0.93)
	_back = func(): leave.emit()
	box.add_child(_label(title, 54, RED))
	box.add_child(_label(body, 27))
	if can_replay:
		box.add_child(_button("Play again", func(): again.emit()))
	else:
		box.add_child(_label("The host can start again.", 22))
	box.add_child(_button("Main menu", func(): leave.emit()))

# ---------- in game ----------

func show_game() -> void:
	_close_overlays(false)
	_release()
	game_ui.visible = true
	vignette.visible = Settings.quality > 0
	awareness = 0.0
	message.text = ""
	fade.color = Color(0, 0, 0, 1)
	create_tween().tween_property(fade, "color:a", 0.0, 2.0)
	overlay_changed.emit()

func set_fear(amount: float) -> void:
	vignette.material.set_shader_parameter("fear", amount)

func _build_game_ui() -> void:
	game_ui = Control.new()
	game_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	game_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	game_ui.visible = false
	root.add_child(game_ui)
	objective = _label("", 21, Color(0.8, 0.76, 0.62))
	objective.set_anchors_preset(Control.PRESET_TOP_WIDE)
	objective.offset_top = 12
	objective.offset_left = 240
	objective.offset_right = -240
	game_ui.add_child(objective)
	message = _label("", 27)
	message.set_anchors_preset(Control.PRESET_TOP_WIDE)
	message.offset_top = 110
	message.offset_left = 220
	message.offset_right = -220
	game_ui.add_child(message)
	prompt = _label("", 22, Color.WHITE)
	prompt.set_anchors_preset(Control.PRESET_FULL_RECT)
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.offset_top = 80
	game_ui.add_child(prompt)
	fps = _label("", 18, Color(0.6, 0.9, 0.6))
	fps.position = Vector2(20, 12)
	fps.autowrap_mode = TextServer.AUTOWRAP_OFF
	game_ui.add_child(fps)
	_art.set_anchors_preset(Control.PRESET_FULL_RECT)
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.draw.connect(_draw_controls)
	game_ui.add_child(_art)

# notches and rounded corners, in canvas units: left, top, right, bottom
func _margins() -> Vector4:
	var win := Vector2(DisplayServer.window_get_size())
	var safe := DisplayServer.get_display_safe_area()
	if not OS.has_feature("mobile") or win.x <= 0 or safe.size.x <= 0:
		return Vector4.ZERO
	var k := root.size / win
	return Vector4(
		clampf(safe.position.x * k.x, 0, 110), clampf(safe.position.y * k.y, 0, 60),
		clampf((win.x - safe.end.x) * k.x, 0, 110), clampf((win.y - safe.end.y) * k.y, 0, 60))

func _layout() -> void:
	var m := _margins()
	var br := root.size - Vector2(m.z, m.w)
	_buttons = {
		"use": [br + Vector2(-150, -225), 70.0],
		"light": [br + Vector2(-318, -118), 52.0],
		"run": [br + Vector2(-135, -75), 54.0],
		"crouch": [br + Vector2(-305, -265), 48.0],
		"menu": [Vector2(br.x - 58, m.y + 52), 34.0],
		"notes": [Vector2(br.x - 142, m.y + 52), 34.0],
	}

func _circle(at: Vector2, radius: float, lit: bool, dim: float = 1.0) -> void:
	_art.draw_circle(at, radius, Color(0.6, 0.15, 0.1, 0.5) if lit else Color(0, 0, 0, 0.28 * dim))
	_art.draw_arc(at, radius, 0, TAU, 40, Color(1, 1, 1, 0.32 * dim), 2.0, true)

func _lines(at: Vector2, points: Array, color: Color) -> void:
	var out := PackedVector2Array()
	for p in points:
		out.append(at + p)
	_art.draw_polyline(out, color, 3.0, true)

func _draw_controls() -> void:
	if _buttons.is_empty():
		return
	var white := Color(1, 1, 1, 0.8)
	var font := ThemeDB.fallback_font
	var use: Array = _buttons.use
	_circle(use[0], use[1], false, 1.0 if verb != "" else 0.45)
	var text := verb if verb != "" else "USE"
	var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24)
	_art.draw_string(font, use[0] + Vector2(-size.x / 2, 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 24,
		white if verb != "" else Color(1, 1, 1, 0.35))
	var c: Vector2 = _buttons.light[0]
	_circle(c, _buttons.light[1], false)
	_lines(c, [Vector2(-20, -6), Vector2(-2, -6), Vector2(8, -13), Vector2(8, 13), Vector2(-2, 6), Vector2(-20, 6), Vector2(-20, -6)], white)
	for y in [-11.0, 0.0, 11.0]:
		_lines(c, [Vector2(13, y * 0.6), Vector2(23, y)], white)
	c = _buttons.run[0]
	_circle(c, _buttons.run[1], run_on)
	for x in [-12.0, 6.0]:
		_lines(c, [Vector2(x - 6, -15), Vector2(x + 9, 0), Vector2(x - 6, 15)], white)
	c = _buttons.crouch[0]
	_circle(c, _buttons.crouch[1], crouch_on)
	for y in [-10.0, 5.0]:
		_lines(c, [Vector2(-15, y - 5), Vector2(0, y + 8), Vector2(15, y - 5)], white)
	c = _buttons.menu[0]
	_circle(c, _buttons.menu[1], false)
	for x in [-8.0, 8.0]:
		_art.draw_rect(Rect2(c + Vector2(x - 3, -12), Vector2(6, 24)), white)
	c = _buttons.notes[0]
	_circle(c, _buttons.notes[1], false)
	_art.draw_rect(Rect2(c + Vector2(-11, -15), Vector2(22, 30)), white, false, 2.5)
	for y in [-7.0, 0.0, 7.0]:
		_lines(c, [Vector2(-6, y), Vector2(6, y)], white)
	var at := _stick_origin if _stick_finger >= 0 else Vector2(180, root.size.y - 180)
	_art.draw_arc(at, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.28 if _stick_finger >= 0 else 0.14), 3.0, true)
	_art.draw_circle(at + move * STICK_RADIUS, 40, Color(1, 1, 1, 0.2 if _stick_finger >= 0 else 0.1))
	var mid := root.size / 2.0
	_art.draw_circle(mid, 3.0 if verb == "" else 5.0, Color(1, 1, 1, 0.55 if verb == "" else 0.9))
	if stamina < 0.99:
		var w := 220.0 * stamina
		_art.draw_rect(Rect2(mid.x - w / 2, root.size.y - 30, w, 6), Color(1, 1, 1, 0.45) if stamina > 0.3 else Color(0.9, 0.3, 0.2, 0.7))
	if awareness > 0.04:
		# an eye that opens as it becomes sure of you
		var e := Vector2(mid.x, 72)
		var tint := Color(1, 1, 1, 0.5).lerp(Color(1.0, 0.1, 0.05, 1.0), awareness)
		var open := 5.0 + 13.0 * awareness
		for s in [-1.0, 1.0]:
			_lines(e, [Vector2(-30, 0), Vector2(-14, s * open), Vector2(0, s * (open + 2)), Vector2(14, s * open), Vector2(30, 0)], tint)
		_art.draw_circle(e, 3.0 + 6.0 * awareness, tint)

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
			var hit := ""
			var best := 1.2
			for key in _buttons:
				var d: float = at.distance_to(_buttons[key][0]) / _buttons[key][1]
				if d < best:
					best = d
					hit = key
			if hit == "run":
				run_on = not run_on
			elif hit != "":
				action.emit(hit)
			elif at.x < root.size.x * 0.42 and _stick_finger < 0:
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
		_art.queue_redraw()
		fps.text = "%d fps" % Engine.get_frames_per_second() if Settings.show_fps else ""

func flash(color: Color) -> void:
	fade.color = color
	create_tween().tween_property(fade, "color:a", 0.0, 2.5)
