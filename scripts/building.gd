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
var doors := {}          # id -> {"panel", "shape", "pos", "open", "swing", "closed_for"}
var interactables := {}  # id -> {"pos", "node"}
var hides := {}          # id -> {"inside", "exit", "yaw", "left", "right"}
var lamps: Array[Dictionary] = []
var zones := {}          # room -> Node3D holding its furniture and lights
var digit_labels := {}
var state := {}
var powered := false

var _buckets := {}       # merged architecture: key -> SurfaceTool
var _shell := StaticBody3D.new()
var _drawer: Node3D
var _drawer_home := Vector3.ZERO
var _safe_door: Node3D
var _cover: Node3D
var _lever: Node3D
var _fuse_in: Node3D
var _painting: Node3D
var _painting_home := Vector3.ZERO
var _fuse: Node3D
var _key: Node3D
var _reels: Array[Node3D] = []
var _tv_light: OmniLight3D
var spin_reels := false

func build() -> void:
	grid.region = Rect2i(0, 0, 48, 30)
	grid.cell_size = Vector2(CELL, CELL)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	add_child(_shell)
	for room in ROOM_X:
		zones[room] = _node(room)
	zones["corridor"] = _node("corridor")
	_architecture()
	_commit_buckets()
	for room in ROOM_X:
		if room != "stairs":
			_door(room, Vector3(ROOM_X[room] + 3.0, 0, -1.5 if NORTH.has(room) else 1.5))
	_furnish()
	_lights()
	set_power(false)

func _node(n: String) -> Node3D:
	var z := Node3D.new()
	z.name = n
	add_child(z)
	return z

# ---------- architecture ----------

func _architecture() -> void:
	for room in ROOM_X:
		var x0: float = ROOM_X[room]
		var north: bool = NORTH.has(room)
		var rect := Rect2(x0, -7.4 if north else 1.6, 6.0, 5.8)
		var floor_mat := "tiles" if room == "utility" else ("concrete" if room == "stairs" else "floor_wood")
		_flat(rect, -0.1, floor_mat, Vector3.UP, 2.0 if floor_mat == "floor_wood" else 1.6, room)
		_flat(rect, HEIGHT + 0.1, "ceiling", Vector3.DOWN, 3.0, room)
	for i in 4:
		var rect := Rect2(i * 6.0, -1.6, 6.0, 3.2)
		_flat(rect, -0.1, "floor_wood", Vector3.UP, 2.0, "c%d" % i)
		_flat(rect, HEIGHT + 0.1, "ceiling", Vector3.DOWN, 3.0, "c%d" % i)
	# outer walls
	for room in ROOM_X:
		var x: float = ROOM_X[room] + 3.0
		var z := -7.5 if NORTH.has(room) else 7.5
		var mat := _room_wall(room)
		_wall(Vector3(x, 0, z), Vector3(6.0, HEIGHT, 0.2), mat, room)
		_trim(Vector3(x, 0, z + (0.11 if z < 0 else -0.11)), Vector3(6.0, 0, 0.02), room)
	for side in [-1.0, 1.0]:
		var names: Array = NORTH if side < 0 else SOUTH
		for x in [0.0, 24.0]:
			var end_room: String = names[0] if x == 0.0 else names[3]
			_wall(Vector3(x, 0, side * 4.5), Vector3(0.2, HEIGHT, 6.0), _room_wall(end_room), end_room)
			_trim(Vector3(x + (0.11 if x == 0.0 else -0.11), 0, side * 4.5), Vector3(0.02, 0, 5.8), end_room)
		for i in 3:
			var x: float = 6.0 * (i + 1)
			# each face belongs to the room it is seen from
			_wall(Vector3(x - 0.05, 0, side * 4.5), Vector3(0.1, HEIGHT, 6.0), _room_wall(names[i]), names[i])
			_wall(Vector3(x + 0.05, 0, side * 4.5), Vector3(0.1, HEIGHT, 6.0), _room_wall(names[i + 1]), names[i + 1])
			_trim(Vector3(x - 0.11, 0, side * 4.5), Vector3(0.02, 0, 5.8), names[i])
			_trim(Vector3(x + 0.11, 0, side * 4.5), Vector3(0.02, 0, 5.8), names[i + 1])
		for room in names:
			var x0: float = ROOM_X[room]
			var key: String = "c%d" % int(x0 / 6.0)
			for span in [[x0, x0 + 2.4], [x0 + 3.6, x0 + 6.0]]:
				var mid: float = (span[0] + span[1]) / 2.0
				var w: float = span[1] - span[0]
				# corridor face: painted panelling below, paper above
				_slab(Vector3(mid, 0.5, side * 1.45), Vector3(w, 1.0, 0.1), "dado", key, 1.6)
				_slab(Vector3(mid, 2.0, side * 1.45), Vector3(w, 2.0, 0.1), "wallpaper", key, 2.0)
				_slab(Vector3(mid, 1.02, side * 1.38), Vector3(w, 0.07, 0.05), "wood_dark", key, 1.2)
				_trim(Vector3(mid, 0, side * 1.39), Vector3(w, 0, 0.02), key)
				_wall(Vector3(mid, 0, side * 1.55), Vector3(w, HEIGHT, 0.1), _room_wall(room), room)
				_trim(Vector3(mid, 0, side * 1.61), Vector3(w, 0, 0.02), room)
				_collide(Vector3(mid, HEIGHT / 2.0, side * 1.5), Vector3(w, HEIGHT, 0.2))
				_block(Vector3(mid, 0, side * 1.5), Vector3(w, HEIGHT, 0.2))
			_slab(Vector3(x0 + 3.0, 2.6, side * 1.45), Vector3(1.2, 0.8, 0.1), "wallpaper", key, 2.0)
			_slab(Vector3(x0 + 3.0, 2.6, side * 1.55), Vector3(1.2, 0.8, 0.1), _room_wall(room), room, 2.0)
	# end walls of the corridor
	for x in [0.0, 24.0]:
		var key := "c0" if x == 0.0 else "c3"
		_slab(Vector3(x, 1.5, 0), Vector3(0.2, HEIGHT, 3.0), "wallpaper", key, 2.0)
		_trim(Vector3(x + (0.11 if x == 0.0 else -0.11), 0, 0), Vector3(0.02, 0, 2.8), key)
		_collide(Vector3(x, 1.5, 0), Vector3(0.2, HEIGHT, 3.0))
		_block(Vector3(x, 0, 0), Vector3(0.2, HEIGHT, 3.0))

func _room_wall(room: String) -> String:
	return "plaster_wall" if room in ["utility", "stairs", "406", "403"] else "wallpaper"

static func _soft(a: float, width: float, low: float) -> float:
	return lerpf(low, 1.0, smoothstep(0.0, width, a))

# floor or ceiling of one room, darkened along its edges
func _flat(rect: Rect2, y: float, mat: String, normal: Vector3, tile: float, key: String) -> void:
	var size := Vector3(rect.size.x, 0.2, rect.size.y)
	var center := Vector3(rect.get_center().x, y, rect.get_center().y)
	var mesh := RoomMesh.box(size, center, tile, func(p: Vector3, _n):
		var d := minf(minf(p.x - rect.position.x, rect.end.x - p.x), minf(p.z - rect.position.y, rect.end.y - p.z))
		return _soft(d, 0.7, 0.42))
	_add(mat, key, mesh, center)
	_collide(center, size)

func _slab(center: Vector3, size: Vector3, mat: String, key: String, tile: float) -> void:
	var along_x := size.x > size.z
	var half := (size.x if along_x else size.z) / 2.0
	var mid := center.x if along_x else center.z
	var mesh := RoomMesh.box(size, center, tile, func(p: Vector3, _n):
		var end := half - absf((p.x if along_x else p.z) - mid)
		return _soft(p.y, 0.5, 0.45) * _soft(HEIGHT - p.y, 0.45, 0.6) * (_soft(end, 0.35, 0.75) if half > 1.4 else 1.0))
	_add(mat, key, mesh, center)

# a solid full-height wall; base is the floor position
func _wall(base: Vector3, size: Vector3, mat: String, key: String) -> void:
	var center := base + Vector3(0, size.y / 2.0, 0)
	_slab(center, size, mat, key, 2.0)
	_collide(center, size)
	_block(base, size)

# skirting board and cornice along one wall face
func _trim(base: Vector3, size: Vector3, key: String) -> void:
	_slab(base + Vector3(0, 0.08, 0), Vector3(size.x + 0.005, 0.16, size.z + 0.005), "wood_dark", key, 1.2)
	_slab(base + Vector3(0, HEIGHT - 0.05, 0), Vector3(size.x + 0.03, 0.1, size.z + 0.03), "wood_dark", key, 1.2)

func _add(mat: String, key: String, mesh: ArrayMesh, at: Vector3) -> void:
	var id := mat + "|" + key
	if not _buckets.has(id):
		_buckets[id] = SurfaceTool.new()
	_buckets[id].append_from(mesh, 0, Transform3D(Basis(), at))

func _commit_buckets() -> void:
	for id in _buckets:
		var m := MeshInstance3D.new()
		m.mesh = _buckets[id].commit()
		m.material_override = Assets.material(id.get_slice("|", 0))
		add_child(m)
	_buckets.clear()

func _collide(center: Vector3, size: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = center
	_shell.add_child(cs)

# ---------- navigation ----------

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(int(p.x / CELL), 0, 47), clampi(int((p.z + 7.5) / CELL), 0, 29))

func point_of(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, 0.0, (c.y + 0.5) * CELL - 7.5)

func _block(center: Vector3, size: Vector3) -> void:
	var half := Vector2(size.x, size.z) / 2.0 + Vector2(0.22, 0.22)
	for cx in 48:
		for cy in 30:
			var p := point_of(Vector2i(cx, cy))
			if absf(p.x - center.x) < half.x and absf(p.z - center.z) < half.y:
				grid.set_point_solid(Vector2i(cx, cy), true)

func _open_line(a: Vector3, b: Vector3) -> bool:
	var steps := maxi(1, int(a.distance_to(b) / 0.2))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		for off in [Vector3(0.14, 0, 0), Vector3(-0.14, 0, 0), Vector3(0, 0, 0.14), Vector3(0, 0, -0.14)]:
			if grid.is_point_solid(cell_of(p + off)):
				return false
	return true

func path(from: Vector3, to: Vector3) -> Array[Vector3]:
	var raw: Array[Vector3] = []
	for c in grid.get_id_path(_free_near(cell_of(from)), _free_near(cell_of(to)), true):
		raw.append(point_of(c))
	# cut the staircase corners out of the grid path so it moves like a living thing
	var out: Array[Vector3] = []
	var at := Vector3(from.x, 0, from.z)
	var i := 0
	while i < raw.size():
		var far := i
		for j in range(raw.size() - 1, i, -1):
			if _open_line(at, raw[j]):
				far = j
				break
		out.append(raw[far])
		at = raw[far]
		i = far + 1
	return out

func _free_near(c: Vector2i) -> Vector2i:
	for r in 6:
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				var n := c + Vector2i(dx, dy)
				if grid.is_in_boundsv(n) and not grid.is_point_solid(n):
					return n
	return c

# ---------- doors ----------

func _door(id: String, base: Vector3) -> void:
	var model := Assets.model("door")
	model.position = base
	add_child(model)
	var panel: Node3D = model.find_child("Panel", true, false)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.17, 2.18, 0.08)
	cs.shape = shape
	cs.position = Vector3(0.59, 1.09, 0)
	body.add_child(cs)
	panel.add_child(body)
	for face in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = id.to_upper()
		label.font_size = 40 if id == "utility" else 52
		label.pixel_size = 0.0016
		label.modulate = Color(0.12, 0.07, 0.02)
		label.outline_size = 0
		label.shaded = true
		label.position = Vector3(0.59, 1.55, 0.048 * face)
		label.rotation.y = 0.0 if face > 0 else PI
		panel.add_child(label)
	doors[id] = {"panel": panel, "shape": cs, "pos": base, "open": false, "swing": signf(base.z), "closed_for": 9.0}
	interactables["door:" + id] = {"pos": base + Vector3(0, 1.1, 0), "node": null}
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
	d.closed_for = 0.0
	# swing into the room
	var target: float = (-PI * 0.55 * d.swing) if open else 0.0
	_swing(d.panel, "rotation:y", target, 0.8)
	d.shape.set_deferred("disabled", open)

func _swing(node: Node3D, property: String, value: Variant, seconds: float) -> void:
	if is_inside_tree():
		node.create_tween().tween_property(node, property, value, seconds).set_trans(Tween.TRANS_SINE)
	else:
		node.set_indexed(property, value)

# ---------- furniture ----------

# solid is the footprint (width, height, depth) before turning
func _prop(room: String, kind: String, pos: Vector3, yaw: float = 0.0, solid: Vector3 = Vector3.ZERO, remap: Dictionary = {}) -> Node3D:
	var n := Assets.model(kind, remap)
	n.position = pos
	n.rotation.y = yaw
	zones[room].add_child(n)
	if solid != Vector3.ZERO:
		var size := solid
		if absf(sin(yaw)) > 0.7:
			size = Vector3(solid.z, solid.y, solid.x)
		var center := Vector3(pos.x, pos.y + size.y / 2.0, pos.z)
		_collide(center, size)
		_block(center, size)
	return n

func _item(id: String, pos: Vector3, node: Node3D = null) -> void:
	interactables[id] = {"pos": pos, "node": node}

func _bed(room: String, at: Vector3, yaw: float = 0.0) -> void:
	_prop(room, "bed", at, yaw, Vector3(1.2, 0.6, 2.15))

func _wardrobe(room: String, id: String, at: Vector3, facing: float) -> void:
	var n := _prop(room, "wardrobe", at, 0.0 if facing > 0 else PI, Vector3(1.25, 2.2, 0.72))
	hides[id] = {"inside": at + Vector3(0, 0, -0.17 * facing), "exit": at + Vector3(0, 0, 0.85 * facing),
		"yaw": PI if facing > 0 else 0.0, "left": n.find_child("DoorL", true, false), "right": n.find_child("DoorR", true, false)}
	_item("hide:" + id, at + Vector3(0, 1.15, 0.4 * facing))

func animate_hide(id: String) -> void:
	var h: Dictionary = hides[id]
	for pair in [[h.left, -1.7], [h.right, 1.7]]:
		var door: Node3D = pair[0]
		var tw := door.create_tween()
		tw.tween_property(door, "rotation:y", pair[1], 0.25).set_trans(Tween.TRANS_SINE)
		tw.tween_interval(0.25)
		tw.tween_property(door, "rotation:y", 0.0, 0.35).set_trans(Tween.TRANS_SINE)

# lies flat unless given a wall yaw
func _note(room: String, id: String, at: Vector3, yaw: float = 0.0, upright: bool = false) -> void:
	var n := _prop(room, "note", at, yaw)
	if upright:
		n.rotation.x = PI / 2.0
	_item("note:" + id, at, n)

func _text(room: String, text: String, at: Vector3, yaw: float, color: Color, size: int = 96) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.004
	label.modulate = color
	label.outline_size = 0
	label.shaded = true
	label.position = at
	label.rotation.y = yaw
	zones[room].add_child(label)
	return label

# stains and handprints: 0 prints, 1 drips, 2 tally marks, 3 mould
func _grime(room: String, kind: int, at: Vector3, yaw: float, size: float) -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var m := MeshInstance3D.new()
	m.mesh = quad
	m.material_override = Assets.material("grime%d" % kind)
	m.position = at
	m.rotation.y = yaw
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zones[room].add_child(m)

func _picture(room: String, which: int, at: Vector3, yaw: float) -> Node3D:
	return _prop(room, "picture", at, yaw, Vector3.ZERO, {"portrait": "portrait%d" % which})

func _furnish() -> void:
	var e := PI / 2.0    # faces east (+x)
	var w := -PI / 2.0   # faces west (-x)
	var n := PI          # faces north (-z)
	# 401: the safe
	_bed("401", Vector3(1.0, 0, -6.25))
	_wardrobe("401", "a", Vector3(5.2, 0, -7.0), 1.0)
	var safe := _prop("401", "safe", Vector3(2.9, 0, -7.05), 0.0, Vector3(0.8, 0.82, 0.6))
	_safe_door = safe.find_child("SafeDoor", true, false)
	_item("keypad", Vector3(2.8, 0.47, -6.72))
	_key = _prop("401", "key", Vector3(2.92, 0.44, -6.95), 0.3)
	_item("key", Vector3(2.92, 0.45, -6.95), _key)
	_prop("401", "nightstand", Vector3(1.98, 0, -7.12), 0.0, Vector3(0.56, 0.66, 0.46))
	_prop("401", "bottles", Vector3(1.9, 0.68, -7.15))
	_prop("401", "chair", Vector3(2.2, 0, -3.2), 2.4, Vector3(0.45, 0.5, 0.45))
	_prop("401", "rug", Vector3(3.0, 0.0, -4.4), 0.15)
	_prop("401", "window", Vector3(4.0, 1.0, -7.39))
	_prop("401", "curtain", Vector3(3.4, 0.55, -7.3))
	_prop("401", "cardboard_box", Vector3(5.5, 0, -2.1), 0.2, Vector3(0.5, 0.36, 0.42))
	_prop("401", "cardboard_box", Vector3(5.48, 0.36, -2.14), -0.3)
	_picture("401", 0, Vector3(0.11, 1.65, -3.6), e)
	_grime("401", 3, Vector3(0.105, 2.4, -2.4), e, 1.3)
	# 402: the spare fuse
	_prop("402", "table", Vector3(1.4, 0, 6.5), 0.0, Vector3(1.22, 0.8, 0.72))
	_note("402", "order", Vector3(1.6, 0.8, 6.35), 0.3)
	_prop("402", "phone", Vector3(1.05, 0.8, 6.55), n)
	var stand := _prop("402", "nightstand", Vector3(3.85, 0, 7.08), n, Vector3(0.56, 0.45, 0.46))
	_drawer = stand.find_child("Drawer", true, false)
	_drawer_home = _drawer.position
	_fuse = Assets.model("fuse")
	_fuse.position = Vector3(0, -0.055, -0.17)
	_fuse.rotation.y = 0.5
	_drawer.add_child(_fuse)
	_item("drawer", Vector3(3.85, 0.55, 6.82))
	_item("fuse", Vector3(3.85, 0.5, 6.73), _fuse)
	_bed("402", Vector3(5.1, 0, 6.25), n)
	_prop("402", "sofa", Vector3(0.62, 0, 3.9), e, Vector3(1.95, 0.8, 0.86))
	_prop("402", "nightstand", Vector3(5.55, 0, 3.6), w, Vector3(0.56, 0.66, 0.46))
	_prop("402", "tv", Vector3(5.55, 0.68, 3.6), w)
	_tv_light = OmniLight3D.new()
	_tv_light.position = Vector3(5.0, 1.0, 3.6)
	_tv_light.light_color = Color(0.55, 0.68, 1.0)
	_tv_light.omni_range = 4.0
	_tv_light.visible = false
	zones["402"].add_child(_tv_light)
	_prop("402", "rug", Vector3(2.6, 0, 4.2), e)
	_prop("402", "window", Vector3(2.5, 1.0, 7.39), n)
	_picture("402", 1, Vector3(0.11, 1.75, 3.9), e)
	_grime("402", 2, Vector3(5.89, 1.5, 4.8), w, 0.9)
	# 403
	_bed("403", Vector3(11.0, 0, -6.25))
	_prop("403", "teddy", Vector3(10.9, 0.62, -5.7), 0.4)
	_prop("403", "table", Vector3(7.3, 0, -6.6), 0.0, Vector3(1.22, 0.8, 0.72))
	_note("403", "diary", Vector3(7.3, 0.8, -6.5), -0.2)
	_prop("403", "chair", Vector3(7.5, 0, -5.8), n + 0.3, Vector3(0.45, 0.5, 0.45))
	_prop("403", "bookshelf", Vector3(6.3, 0, -3.6), e, Vector3(1.05, 1.95, 0.34))
	_prop("403", "radiator", Vector3(9.4, 0, -7.3), 0.0, Vector3(0.95, 0.72, 0.16))
	_prop("403", "window", Vector3(7.3, 1.05, -7.39))
	digit_labels["403"] = _text("403", "", Vector3(9.25, 1.75, -7.39), 0.0, Color(0.5, 0.03, 0.02), 120)
	_grime("403", 1, Vector3(9.25, 2.35, -7.395), 0.0, 1.1)
	_grime("403", 0, Vector3(11.895, 1.4, -3.4), w, 0.8)
	# 405: the painting hides a number
	_wardrobe("405", "b", Vector3(13.0, 0, -7.0), 1.0)
	_prop("405", "sofa", Vector3(12.62, 0, -4.0), e, Vector3(1.95, 0.8, 0.86))
	_prop("405", "bookshelf", Vector3(15.3, 0, -7.22), 0.0, Vector3(1.05, 1.95, 0.34))
	_prop("405", "table", Vector3(17.2, 0, -2.5), w, Vector3(1.22, 0.8, 0.72))
	_prop("405", "tv", Vector3(17.25, 0.8, -2.5), w)
	_prop("405", "cardboard_box", Vector3(14.2, 0, -7.1), 0.5, Vector3(0.5, 0.36, 0.42))
	_prop("405", "rug", Vector3(14.8, 0, -4.3), 1.4)
	digit_labels["405"] = _text("405", "", Vector3(17.893, 1.7, -5.4), w, Color(0.5, 0.03, 0.02), 100)
	_painting = _picture("405", 2, Vector3(17.887, 1.7, -5.4), w)
	_painting.scale = Vector3(2.3, 2.3, 1.0)
	_painting_home = _painting.position
	_item("painting", Vector3(17.8, 1.6, -5.4))
	# 406: dark, and painted with something that shines
	_bed("406", Vector3(13.1, 0, 6.25), n)
	_wardrobe("406", "c", Vector3(16.6, 0, 7.0), -1.0)
	_prop("406", "bathtub", Vector3(17.45, 0, 3.3), w, Vector3(1.66, 0.64, 0.76))
	_prop("406", "curtain", Vector3(16.9, 0.5, 4.3), w)
	_prop("406", "sink", Vector3(13.1, 0, 1.92), 0.0, Vector3(0.52, 0.9, 0.5))
	_prop("406", "toilet", Vector3(16.9, 0, 1.94), 0.0, Vector3(0.5, 0.8, 0.6))
	_prop("406", "window", Vector3(14.8, 1.0, 7.39), n)
	_note("406", "torn", Vector3(14.4, 0.015, 4.4), 1.1)
	digit_labels["406"] = _text("406", "", Vector3(12.11, 1.7, 4.2), e, Color(0.55, 1.0, 0.65), 120)
	digit_labels["406"].shaded = false
	_grime("406", 3, Vector3(17.89, 2.3, 5.5), w, 1.6)
	_grime("406", 1, Vector3(15.0, 2.3, 7.395), n, 1.4)
	# utility room
	var fb := _prop("utility", "fusebox", Vector3(23.78, 0, 4.5), w)
	_cover = fb.find_child("Cover", true, false)
	_lever = fb.find_child("Lever", true, false)
	_fuse_in = fb.find_child("FuseIn", true, false)
	_item("fusebox", Vector3(23.7, 1.4, 4.5))
	_prop("utility", "bookshelf", Vector3(19.2, 0, 7.22), n, Vector3(1.05, 1.95, 0.34), {"wood_dark": "metal_rust"})
	_wardrobe("utility", "d", Vector3(22.8, 0, 7.0), -1.0)
	for at in [Vector3(23.75, 0, 2.0), Vector3(18.25, 0, 5.6), Vector3(23.75, 0, 6.2)]:
		_prop("utility", "pipes", at, w, Vector3(0.14, 2.6, 0.14))
	_prop("utility", "radiator", Vector3(21.0, 0, 7.3), n, Vector3(0.95, 0.72, 0.16))
	_prop("utility", "cardboard_box", Vector3(18.5, 0, 2.2), 0.3, Vector3(0.5, 0.36, 0.42))
	_prop("utility", "debris", Vector3(20.2, 0, 6.6), 1.0)
	_grime("utility", 2, Vector3(18.11, 1.5, 3.4), e, 1.0)
	# 404
	_prop("404", "table", Vector3(9.0, 0, 6.5), 0.0, Vector3(1.22, 0.8, 0.72))
	var rec := _prop("404", "recorder", Vector3(9.0, 0.8, 6.4), n)
	_reels = [rec.find_child("ReelL", true, false), rec.find_child("ReelR", true, false)]
	_item("recorder", Vector3(9.0, 0.87, 6.4))
	_prop("404", "chair", Vector3(9.0, 0, 5.55), 0.0, Vector3(0.45, 0.5, 0.45))
	_bed("404", Vector3(11.1, 0, 6.25), n)
	_prop("404", "teddy", Vector3(6.5, 0, 6.8), 2.4)
	_prop("404", "clock", Vector3(9.0, 2.35, 7.37), n)
	_prop("404", "window", Vector3(7.4, 1.0, 7.39), n)
	for i in 4:
		_picture("404", i, Vector3(11.89, 1.5 + 0.12 * (i % 2), 2.4 + i * 0.75), w)
	_text("404", "YOU ARE STILL\n   IN HERE", Vector3(10.4, 1.95, 7.392), n, Color(0.04, 0.0, 0.0), 70)
	_text("404", "404 404 404\n404 404\n404", Vector3(6.11, 1.6, 4.4), e, Color(0.04, 0.0, 0.0), 70)
	_grime("404", 0, Vector3(6.105, 1.2, 2.6), e, 1.0)
	_grime("404", 2, Vector3(6.105, 0.9, 5.9), e, 1.0)
	_grime("404", 3, Vector3(8.5, 2.5, 7.394), n, 1.6)
	# stairwell: the way you came up has collapsed
	_prop("stairs", "stairs", Vector3(23.1, 0, -5.1))
	_collide(Vector3(23.1, 0.8, -6.1), Vector3(1.45, 1.6, 2.2))
	_block(Vector3(23.1, 0.8, -6.1), Vector3(1.45, 1.6, 2.2))
	_prop("stairs", "debris", Vector3(22.0, 0, -6.9), 0.7)
	_prop("stairs", "debris", Vector3(19.0, 0, -6.8), 2.5)
	_prop("stairs", "window", Vector3(20.4, 1.1, -7.39))
	_note("stairs", "start", Vector3(20.7, 0.015, -2.7), -0.4)
	_grime("stairs", 0, Vector3(18.11, 1.35, -3.0), e, 0.8)
	# corridor
	_prop("corridor", "nightstand", Vector3(0.4, 0, -1.05), e, Vector3(0.56, 0.66, 0.46))
	_prop("corridor", "phone", Vector3(0.4, 0.68, -1.05), e)
	_prop("corridor", "clock", Vector3(0.13, 2.15, 0), e)
	_prop("corridor", "radiator", Vector3(6.0, 0, -1.3), 0.0, Vector3(0.95, 0.72, 0.14))
	_prop("corridor", "radiator", Vector3(18.0, 0, 1.3), n, Vector3(0.95, 0.72, 0.14))
	_prop("corridor", "window", Vector3(23.89, 1.0, 0), w)
	_prop("corridor", "curtain", Vector3(23.8, 0.55, -0.75), w)
	_prop("corridor", "curtain", Vector3(23.8, 0.55, 0.75), w)
	_prop("corridor", "pipes", Vector3(12.05, 0, -1.34))
	_prop("corridor", "debris", Vector3(11.4, 0, 1.15), 0.3).scale = Vector3(0.6, 0.6, 0.6)
	_prop("corridor", "bottles", Vector3(16.6, 0, 1.2), 1.0)
	_prop("corridor", "cardboard_box", Vector3(0.4, 0, 1.08), 0.2, Vector3(0.5, 0.36, 0.42))
	for x in [4.6, 13.0]:
		_prop("corridor", "switch_plate", Vector3(x, 1.25, -1.39))
	_picture("corridor", 3, Vector3(1.2, 1.75, -1.39), 0.0)
	_picture("corridor", 0, Vector3(10.9, 1.7, -1.39), 0.0)
	_picture("corridor", 2, Vector3(5.0, 1.75, 1.39), n)
	_picture("corridor", 1, Vector3(13.1, 1.7, 1.39), n)
	_note("corridor", "landlord", Vector3(17.1, 1.45, -1.385), 0.0, true)
	_grime("corridor", 0, Vector3(8.0, 1.35, 1.385), n, 0.8)
	_grime("corridor", 0, Vector3(10.2, 1.1, 1.385), n, 0.6)
	_grime("corridor", 1, Vector3(9.0, 2.75, 1.385), n, 0.9)
	_grime("corridor", 2, Vector3(16.9, 1.6, 1.385), n, 0.8)
	_grime("corridor", 3, Vector3(2.0, 2.55, 1.385), n, 1.1)

# ---------- light ----------

func _lamp(room: String, kind: String, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var fixture := _prop(room, kind, at)
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, -0.4 if kind == "pendant" else -0.2, 0)
	light.light_color = color
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.2
	zones[room].add_child(light)
	lamps.append({"light": light, "energy": energy, "bulb": fixture.find_child("Bulb", true, false)})

func _glow(room: String, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.position = at
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	zones[room].add_child(l)

func _lights() -> void:
	for x in [3.0, 12.0, 21.0]:
		_lamp("corridor", "corridor_light", Vector3(x, HEIGHT, 0), Color(1.0, 0.76, 0.48), 1.15, 6.5)
	for room in ROOM_X:
		# 406 has a dead bulb and 404 has only its red glow
		if room in ["404", "406"]:
			continue
		var z := -4.5 if NORTH.has(room) else 4.5
		_lamp(room, "pendant", Vector3(ROOM_X[room] + 3.0, HEIGHT, z), Color(1.0, 0.82, 0.58), 0.95, 5.5)
	_glow("404", Vector3(9.0, 2.3, 5.2), Color(1.0, 0.1, 0.06), 1.0, 5.5)
	_glow("stairs", Vector3(19.4, 2.5, -2.3), Color(0.3, 0.9, 0.45), 0.5, 4.5)
	# moonlight through the boards
	_glow("stairs", Vector3(20.4, 1.8, -6.6), Color(0.35, 0.5, 0.95), 0.55, 4.0)
	_glow("corridor", Vector3(22.9, 1.8, 0), Color(0.35, 0.5, 0.95), 0.5, 4.5)
	_glow("401", Vector3(4.0, 1.7, -6.7), Color(0.35, 0.5, 0.95), 0.4, 3.5)

func set_power(on: bool) -> void:
	powered = on
	for l in lamps:
		l.light.visible = on
		if l.bulb:
			l.bulb.set_surface_override_material(0, Assets.material("bulb" if on else "porcelain"))

func flicker(seconds: float) -> void:
	for l in lamps:
		var tw: Tween = l.light.create_tween()
		for i in int(seconds / 0.14):
			tw.tween_property(l.light, "light_energy", l.energy * randf_range(0.0, 0.5), 0.07)
			tw.tween_property(l.light, "light_energy", l.energy * randf_range(0.5, 1.1), 0.07)
		tw.tween_property(l.light, "light_energy", l.energy, 0.1)

func tv_flash() -> void:
	_tv_light.visible = true
	var tw := _tv_light.create_tween()
	for i in 24:
		tw.tween_property(_tv_light, "light_energy", randf_range(0.2, 1.4), 0.08)
	tw.tween_callback(_tv_light.hide)

# ---------- state ----------

func sync(s: Dictionary) -> void:
	var first := state.is_empty()
	state = s.duplicate(true)
	set_power(s.power)
	set_locked_404(not s.unlocked)
	for id in doors:
		set_door(id, s.doors.get(id, false))
	for room in digit_labels:
		digit_labels[room].text = "%s\n%d" % [Logic.SYMBOLS[room].substr(4), s.digits[room]]
	var quick := 0.0 if first else 1.0
	_swing(_drawer, "position", _drawer_home + (Vector3(0, 0, 0.28) if s.drawer else Vector3.ZERO), 0.5 * quick + 0.01)
	_fuse.visible = not s.fuse_taken
	_swing(_cover, "rotation:y", -2.2 if s.cover else 0.0, 0.5 * quick + 0.01)
	_swing(_lever, "rotation:x", 1.4 if s.power else 0.0, 0.25 * quick + 0.01)
	_fuse_in.visible = s.fuse_in
	_swing(_painting, "position", _painting_home + (Vector3(0, -0.28, 1.2) if s.painting else Vector3.ZERO), 0.7 * quick + 0.01)
	_swing(_painting, "rotation:z", 0.42 if s.painting else 0.0, 0.7 * quick + 0.01)
	_swing(_safe_door, "rotation:y", -1.9 if s.safe_open else 0.0, 1.1 * quick + 0.01)
	_key.visible = s.safe_open and not s.has_key and not s.unlocked

func available(id: String) -> bool:
	if state.is_empty():
		return false
	match id:
		"drawer": return not state.drawer
		"fuse": return state.drawer and not state.fuse_taken
		"painting": return not state.painting
		"keypad": return not state.safe_open
		"key": return state.safe_open and not state.has_key and not state.unlocked
	return true

# [button verb, prompt line]
func prompt(id: String) -> Array:
	if id.begins_with("door:"):
		var door_name := id.substr(5)
		if door_name == "404" and not state.unlocked:
			return ["UNLOCK" if state.has_key else "TRY", "Room 404"]
		return ["CLOSE" if doors[door_name].open else "OPEN", "Door " + door_name.to_upper()]
	if id.begins_with("note:"):
		return ["READ", "Read"]
	if id.begins_with("hide:"):
		return ["HIDE", "Wardrobe"]
	match id:
		"drawer": return ["OPEN", "Drawer"]
		"fuse": return ["TAKE", "Fuse"]
		"fusebox":
			if state.power: return ["LOOK", "Fuse box"]
			if not state.cover: return ["OPEN", "Fuse box"]
			if not state.fuse_in: return ["FIT", "Empty fuse slot"]
			return ["PULL", "Lever"]
		"painting": return ["MOVE", "Painting"]
		"keypad": return ["USE", "Safe keypad"]
		"key": return ["TAKE", "Brass key"]
		"recorder": return ["PLAY", "Mira's recorder"]
	return ["USE", id]

func room_of(p: Vector3) -> String:
	if absf(p.z) < 1.5:
		return "corridor"
	var i := clampi(int(p.x / 6.0), 0, 3)
	return (NORTH if p.z < 0 else SOUTH)[i]

# Rooms behind shut doors are not drawn at all: it is the biggest saving on a phone.
func update_zones(viewer: Vector3, delta: float) -> void:
	var here := room_of(viewer)
	for id in doors:
		var d: Dictionary = doors[id]
		if not d.open:
			d.closed_for += delta
		zones[id].visible = d.open or d.closed_for < 1.0 or here == id or viewer.distance_to(d.pos) < 0.5

func _process(delta: float) -> void:
	if spin_reels:
		for r in _reels:
			r.rotate_y(delta * 4.0)
