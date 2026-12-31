# The fourth floor. x runs west->east (0..24), z north->south (-7.5..7.5).
class_name Building
extends Node3D

const HEIGHT := 3.0
const CELL := 0.5
const START := Vector3(21.0, 0.0, -4.6)
const ROOM_X := {"401": 0.0, "403": 6.0, "405": 12.0, "stairs": 18.0, "402": 0.0, "404": 6.0, "406": 12.0, "utility": 18.0}
const NORTH := ["401", "403", "405", "stairs"]
const SOUTH := ["402", "404", "406", "utility"]

var grid := AStarGrid2D.new()
var doors := {}          # id -> {"pivot", "shape", "pos", "open"}
var interactables := {}  # id -> {"pos", "prompt", "node"}
var hides := {}          # id -> {"inside", "exit", "yaw"}
var lamps: Array[OmniLight3D] = []
var digit_labels := {}
var safe_door: Node3D

func build() -> void:
	grid.region = Rect2i(0, 0, 48, 30)
	grid.cell_size = Vector2(CELL, CELL)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	_box(Vector3(12, -0.1, 0), Vector3(24, 0.2, 15), "wood", true, false)
	_box(Vector3(12, HEIGHT + 0.1, 0), Vector3(24, 0.2, 15), "plaster", true, false)
	_wall(Vector3(12, 0, -7.5), Vector3(24.2, HEIGHT, 0.2), "wallpaper")
	_wall(Vector3(12, 0, 7.5), Vector3(24.2, HEIGHT, 0.2), "wallpaper")
	_wall(Vector3(0, 0, 0), Vector3(0.2, HEIGHT, 15), "wallpaper")
	_wall(Vector3(24, 0, 0), Vector3(0.2, HEIGHT, 15), "wallpaper")
	for x in [6.0, 12.0, 18.0]:
		_wall(Vector3(x, 0, -4.5), Vector3(0.2, HEIGHT, 6), "wallpaper")
		_wall(Vector3(x, 0, 4.5), Vector3(0.2, HEIGHT, 6), "wallpaper")
	for side in [-1.0, 1.0]:
		var names: Array = NORTH if side < 0 else SOUTH
		for room in names:
			var x0: float = ROOM_X[room]
			var z: float = side * 1.5
			_wall(Vector3(x0 + 1.2, 0, z), Vector3(2.4, HEIGHT, 0.2), "corridor")
			_wall(Vector3(x0 + 4.8, 0, z), Vector3(2.4, HEIGHT, 0.2), "corridor")
			_box(Vector3(x0 + 3.0, 2.6, z), Vector3(1.2, 0.8, 0.2), "corridor", true, false)
			if room != "stairs":
				_door(room, Vector3(x0 + 3.0, 0, z))
	_furnish()
	_lights()
	set_power(false)

func _box(center: Vector3, size: Vector3, kind: String, solid: bool = true, blocks: bool = true, parent: Node3D = self, mat: Material = null) -> Node3D:
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat if mat else Assets.material(kind)
	mesh.position = center
	parent.add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		mesh.add_child(body)
	if blocks:
		_block(center, size)
	return mesh

# base is the floor position
func _wall(base: Vector3, size: Vector3, kind: String) -> void:
	_box(base + Vector3(0, size.y / 2.0, 0), size, kind)
	if kind != "furniture":
		_box(base + Vector3(0, 0.08, 0), Vector3(size.x + 0.04, 0.16, size.z + 0.04), "furniture", false, false)

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int(p.x / CELL), 0, 47), clampi(int((p.z + 7.5) / CELL), 0, 29))

func point_of(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, 0.0, (c.y + 0.5) * CELL - 7.5)

func _block(center: Vector3, size: Vector3) -> void:
	var half := Vector2(size.x, size.z) / 2.0 + Vector2(0.25, 0.25)
	for cx in 48:
		for cy in 30:
			var p := point_of(Vector2i(cx, cy))
			if absf(p.x - center.x) < half.x and absf(p.z - center.z) < half.y:
				grid.set_point_solid(Vector2i(cx, cy), true)

func path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var a := _free_near(cell_of(from))
	var b := _free_near(cell_of(to))
	var out: Array[Vector3] = []
	for c in grid.get_id_path(a, b, true):
		out.append(point_of(c))
	# skip the centre of the cell we are already in, or every re-plan steps backwards
	if out.size() > 1 and not grid.is_point_solid(cell_of(from)):
		out.remove_at(0)
	return out

func _free_near(c: Vector2i) -> Vector2i:
	for r in 5:
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if grid.is_in_boundsv(n) and not grid.is_point_solid(n):
					return n
	return c

func _door(id: String, base: Vector3) -> void:
	var pivot := Node3D.new()
	pivot.position = base + Vector3(-0.6, 0, 0)
	add_child(pivot)
	var panel := _box(Vector3(0.6, 1.1, 0), Vector3(1.18, 2.2, 0.08), "door", true, false, pivot)
	_box(Vector3(0.45, -0.05, 0.07), Vector3(0.08, 0.08, 0.06), "metal", false, false, panel)
	_box(Vector3(0.45, -0.05, -0.07), Vector3(0.08, 0.08, 0.06), "metal", false, false, panel)
	for face in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = id.to_upper()
		label.font_size = 48
		label.pixel_size = 0.0035
		label.modulate = Color(0.75, 0.66, 0.42)
		label.shaded = true
		label.position = Vector3(0, 0.62, 0.05 * face)
		label.rotation.y = 0.0 if face > 0 else PI
		panel.add_child(label)
	doors[id] = {"pivot": pivot, "body": panel.get_child(0), "pos": base, "open": false, "swing": signf(base.z)}
	interactables["door:" + id] = {"pos": base + Vector3(0, 1.1, 0), "prompt": "Door " + id.to_upper(), "node": panel}
	if id == "404":
		set_locked_404(true)

func set_locked_404(locked: bool) -> void:
	var c := cell_of(Vector3(9.0, 0, 1.5))
	for dx in range(-2, 2):
		grid.set_point_solid(Vector2i(c.x + dx, c.y), locked)

func set_door(id: String, open: bool) -> void:
	var d: Dictionary = doors[id]
	if d.open == open:
		return
	d.open = open
	# swing into the room
	var target: float = (-PI * 0.55 * d.swing) if open else 0.0
	if is_inside_tree():
		create_tween().tween_property(d.pivot, "rotation:y", target, 0.6).set_trans(Tween.TRANS_SINE)
	d.body.get_child(0).set_deferred("disabled", open)

func _item(id: String, pos: Vector3, prompt: String, node: Node3D) -> void:
	interactables[id] = {"pos": pos, "prompt": prompt, "node": node}

func _bed(at: Vector3) -> void:
	_box(at + Vector3(0, 0.22, 0), Vector3(1.1, 0.25, 2.1), "furniture")
	_box(at + Vector3(0, 0.45, 0.05), Vector3(1.0, 0.22, 1.95), "fabric", false, false)
	_box(at + Vector3(0, 0.62, -0.75), Vector3(0.7, 0.14, 0.4), "fabric", false, false)
	_box(at + Vector3(0, 0.6, -1.05), Vector3(1.15, 0.9, 0.08), "furniture", false, false)

func _table(at: Vector3) -> void:
	_box(at + Vector3(0, 0.78, 0), Vector3(1.2, 0.06, 0.7), "furniture", false, false)
	for x in [-0.52, 0.52]:
		for z in [-0.28, 0.28]:
			_box(at + Vector3(x, 0.375, z), Vector3(0.07, 0.75, 0.07), "furniture", false, false)
	# one invisible blocker instead of colliding with each leg
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.2, 0.8, 0.7)
	cs.shape = shape
	body.add_child(cs)
	body.position = at + Vector3(0, 0.4, 0)
	add_child(body)
	_block(body.position, shape.size)

func _wardrobe(id: String, at: Vector3, facing: float) -> void:
	# facing: +1 opens toward +z, -1 toward -z
	_box(at + Vector3(0, 1.05, 0), Vector3(1.2, 2.1, 0.7), "furniture")
	_box(at + Vector3(0, 1.05, 0.36 * facing), Vector3(0.02, 1.9, 0.01), "", false, false, self, Assets.flat(Color(0.01, 0.01, 0.01)))
	for x in [-0.12, 0.12]:
		_box(at + Vector3(x, 1.05, 0.38 * facing), Vector3(0.04, 0.2, 0.04), "metal", false, false)
	var front := at + Vector3(0, 0, 0.75 * facing)
	hides[id] = {"inside": at + Vector3(0, 0, 0.42 * facing), "exit": front, "yaw": PI if facing > 0 else 0.0}
	_item("hide:" + id, front + Vector3(0, 1.0, -0.3 * facing), "Hide in wardrobe", null)

func _note(id: String, at: Vector3, prompt: String) -> void:
	var n := _box(at, Vector3(0.22, 0.012, 0.3), "", false, false, self, Assets.flat(Color(0.8, 0.77, 0.66), 0.12))
	_item("note:" + id, at, prompt, n)

func _digit(room: String, at: Vector3, yaw: float) -> void:
	var label := Label3D.new()
	label.font_size = 160
	label.pixel_size = 0.004
	label.modulate = Color(0.55, 0.04, 0.03)
	label.outline_size = 0
	label.shaded = true
	label.position = at
	label.rotation.y = yaw
	add_child(label)
	digit_labels[room] = label

func _furnish() -> void:
	# 401: safe
	_bed(Vector3(1.0, 0, -5.9))
	_wardrobe("a", Vector3(5.2, 0, -7.0), 1.0)
	_box(Vector3(2.9, 0.4, -7.05), Vector3(0.8, 0.8, 0.6), "metal")
	safe_door = _box(Vector3(2.9, 0.42, -6.73), Vector3(0.66, 0.66, 0.04), "metal", false, false)
	_box(Vector3(0.18, 0.1, 0), Vector3(0.14, 0.2, 0.03), "", false, false, safe_door, Assets.flat(Color(0.1, 0.5, 0.2), 0.6))
	_item("keypad", Vector3(2.9, 0.5, -6.7), "Safe keypad", safe_door)
	var key := _box(Vector3(2.9, 0.84, -6.75), Vector3(0.18, 0.02, 0.06), "", false, false, self, Assets.flat(Color(0.85, 0.65, 0.2), 0.5))
	key.visible = false
	_item("key", Vector3(2.9, 0.85, -6.75), "Take brass key", key)
	# 402: fuse
	_table(Vector3(1.2, 0, 6.4))
	var fuse := _box(Vector3(1.2, 0.87, 6.3), Vector3(0.07, 0.11, 0.2), "", false, false, self, Assets.flat(Color(0.9, 0.85, 0.7), 0.35))
	_item("fuse", Vector3(1.2, 0.87, 6.3), "Take fuse", fuse)
	_note("order", Vector3(1.55, 0.82, 6.45), "Read torn page")
	_bed(Vector3(5.0, 0, 6.0))
	# 403
	_bed(Vector3(11.0, 0, -5.9))
	_table(Vector3(7.2, 0, -6.6))
	_note("diary", Vector3(7.2, 0.82, -6.6), "Read diary")
	_digit("403", Vector3(9.2, 1.7, -7.38), 0.0)
	# 405
	_wardrobe("b", Vector3(13.0, 0, -7.0), 1.0)
	_table(Vector3(16.6, 0, -4.0))
	_box(Vector3(16.6, 1.0, -4.0), Vector3(0.5, 0.38, 0.4), "metal", false, false)
	_digit("405", Vector3(17.88, 1.7, -5.6), -PI / 2.0)
	# 406
	_bed(Vector3(13.0, 0, 6.0))
	_wardrobe("c", Vector3(16.6, 0, 7.0), -1.0)
	_digit("406", Vector3(12.12, 1.7, 4.0), PI / 2.0)
	# utility
	var fb := _box(Vector3(23.82, 1.4, 4.5), Vector3(0.14, 0.8, 0.6), "metal", false, false)
	_item("fusebox", Vector3(23.7, 1.4, 4.5), "Fuse box", fb)
	_box(Vector3(19.0, 0.9, 6.8), Vector3(1.4, 1.8, 0.6), "metal")
	_wardrobe("d", Vector3(22.8, 0, 7.0), -1.0)
	# 404
	_table(Vector3(9.0, 0, 6.4))
	var rec := _box(Vector3(9.0, 0.86, 6.4), Vector3(0.24, 0.09, 0.16), "metal", false, false)
	_box(Vector3(0.08, 0.05, 0), Vector3(0.03, 0.02, 0.03), "", false, false, rec, Assets.flat(Color(1, 0.05, 0.02), 4.0))
	_item("recorder", Vector3(9.0, 0.9, 6.4), "Play Mira's recorder", rec)
	_digit_404()
	# stairwell: the way you came up has collapsed
	for i in 6:
		_box(Vector3(23.2, 0.12 + i * 0.22, -6.8 + i * 0.38), Vector3(1.3, 0.22 + i * 0.02, 0.4), "plaster")
	_note("start", Vector3(20.7, 0.02, -2.7), "Read note on the floor")
	# corridor clutter
	_box(Vector3(0.45, 0.45, -1.0), Vector3(0.6, 0.9, 0.7), "furniture")

func _digit_404() -> void:
	for d in [[Vector3(9.0, 1.9, 7.38), PI, "YOU ARE STILL\n   IN HERE"], [Vector3(6.12, 1.5, 4.5), PI / 2.0, "404 404 404\n404 404\n404"]]:
		var l := Label3D.new()
		l.text = d[2]
		l.font_size = 64
		l.pixel_size = 0.004
		l.modulate = Color(0.5, 0.03, 0.02)
		l.shaded = true
		l.position = d[0]
		l.rotation.y = d[1]
		add_child(l)

func _lamp(pos: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.set_meta("energy", energy)
	add_child(l)
	lamps.append(l)
	_box(pos + Vector3(0, 0.22, 0), Vector3(0.3, 0.06, 0.3), "", false, false, self, Assets.flat(color, 0.0))

func _lights() -> void:
	for x in [3.0, 12.0, 21.0]:
		_lamp(Vector3(x, 2.7, 0), Color(1.0, 0.72, 0.42), 1.1, 6.5)
	for room in ROOM_X:
		if room == "404":
			continue
		var z := -4.5 if NORTH.has(room) else 4.5
		_lamp(Vector3(ROOM_X[room] + 3.0, 2.7, z), Color(0.8, 0.82, 0.7), 0.7, 5.0)
	var red := OmniLight3D.new()
	red.position = Vector3(9.0, 2.4, 5.0)
	red.light_color = Color(1.0, 0.08, 0.05)
	red.light_energy = 0.9
	red.omni_range = 5.0
	add_child(red)
	var exit := OmniLight3D.new()
	exit.position = Vector3(19.0, 2.5, -2.4)
	exit.light_color = Color(0.3, 0.9, 0.45)
	exit.light_energy = 0.45
	exit.omni_range = 4.0
	add_child(exit)

func set_power(on: bool) -> void:
	for l in lamps:
		l.visible = on

func flicker(seconds: float) -> void:
	for l in lamps:
		var tw := create_tween()
		var full: float = l.get_meta("energy")
		for i in int(seconds / 0.14):
			tw.tween_property(l, "light_energy", full * randf_range(0.0, 0.6), 0.07)
			tw.tween_property(l, "light_energy", full * randf_range(0.5, 1.1), 0.07)
		tw.tween_property(l, "light_energy", full, 0.1)

func sync(state: Dictionary) -> void:
	set_power(state.power)
	set_locked_404(not state.unlocked)
	for id in doors:
		set_door(id, state.doors.get(id, false))
	for room in digit_labels:
		digit_labels[room].text = "%s\n%d" % [Logic.SYMBOLS[room].substr(4), state.digits[room]]
	interactables.fuse.node.visible = not state.has_fuse and not state.power
	interactables.key.node.visible = state.safe_open and not state.has_key and not state.unlocked
	safe_door.visible = not state.safe_open
