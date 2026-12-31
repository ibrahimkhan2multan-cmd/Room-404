# "The Tenant". Simulated on the host; clients only display it.
class_name Creature
extends Node3D

signal caught(peer: int)
signal open_door(id: String)
signal spotted(peer: int)

enum Mode { DORMANT, PATROL, INVESTIGATE, CHASE, SEARCH }
const SPEED := {Mode.PATROL: 1.15, Mode.INVESTIGATE: 1.8, Mode.CHASE: 3.0, Mode.SEARCH: 1.5}

var building: Building
var mode: int = Mode.DORMANT
var route: Array[Vector3] = []
var goal := Vector3.ZERO
var target_peer := 0
var seen_hiding := {}
var timer := 0.0
var grace := 0.0
var rng := RandomNumberGenerator.new()
var _arms: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _walk := 0.0
var _last := Vector3.ZERO

func _ready() -> void:
	var skin := Assets.flat(Color(0.34, 0.32, 0.29))
	skin.roughness = 0.6
	var black := Assets.flat(Color(0.015, 0.012, 0.012))
	_part(self, Vector3(0, 1.45, 0), 0.17, 0.85, skin)
	var head := _part(self, Vector3(0.07, 2.12, 0), 0.15, 0.4, skin)
	head.rotation.z = -0.5
	for x in [-0.055, 0.055]:
		_part(head, Vector3(x, 0.03, -0.13), 0.028, 0.07, black)
		_part(head, Vector3(x, 0.03, -0.152), 0.008, 0.016, Assets.flat(Color(0.9, 0.9, 0.8), 3.0))
	_part(head, Vector3(0, -0.1, -0.12), 0.035, 0.14, black)
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.22 * side, 1.82, 0)
		add_child(arm)
		_part(arm, Vector3(0.05 * side, -0.62, 0), 0.045, 1.3, skin)
		for f in 3:
			_part(arm, Vector3(0.05 * side + (f - 1) * 0.035, -1.38, -0.03), 0.012, 0.28, black)
		_arms.append(arm)
		var leg := Node3D.new()
		leg.position = Vector3(0.11 * side, 1.08, 0)
		add_child(leg)
		_part(leg, Vector3(0, -0.54, 0), 0.065, 1.1, skin)
		_legs.append(leg)
	visible = false

func _part(parent: Node3D, pos: Vector3, radius: float, height: float, mat: Material) -> Node3D:
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 10
	c.rings = 4
	m.mesh = c
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m

func _process(delta: float) -> void:
	var speed := Vector2(position.x - _last.x, position.z - _last.z).length() / maxf(delta, 0.001)
	_last = position
	_walk += delta * clampf(speed, 0.0, 4.0) * 3.0
	var swing := sin(_walk) * clampf(speed / 2.0, 0.0, 0.8)
	for i in 2:
		_legs[i].rotation.x = swing * (1 if i == 0 else -1)
		_arms[i].rotation.x = -swing * 0.5 * (1 if i == 0 else -1) + (0.9 if mode == Mode.CHASE else 0.05)

func wake(at: Vector3, delay: float = 8.0) -> void:
	position = at
	_last = at
	mode = Mode.PATROL
	grace = delay
	route.clear()
	visible = false

func banish() -> void:
	mode = Mode.DORMANT
	visible = false

func forward() -> Vector3:
	return -global_transform.basis.z

# p: {"pos": Vector3, "light": bool, "crouch": bool, "hidden": String}
func can_see(p: Dictionary) -> bool:
	if p.hidden != "":
		return false
	var eye := global_position + Vector3(0, 1.9, 0)
	var head: Vector3 = p.pos + Vector3(0, 0.9 if p.crouch else 1.5, 0)
	var to := head - eye
	var reach := 12.0 if p.light else 8.0
	if p.crouch:
		reach *= 0.65
	var dist := to.length()
	if dist > reach:
		return false
	var flat_to := Vector3(to.x, 0, to.z).normalized()
	if dist > 1.6 and forward().dot(flat_to) < 0.35:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, head, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func hear(pos: Vector3, radius: float) -> void:
	if mode == Mode.DORMANT or mode == Mode.CHASE or grace > 0.0:
		return
	if global_position.distance_to(pos) <= radius:
		mode = Mode.INVESTIGATE
		goal = pos
		route = building.path(position, goal)

# Returns after moving. players: peer -> info
func think(delta: float, players: Dictionary) -> void:
	if mode == Mode.DORMANT:
		return
	if grace > 0.0:
		grace -= delta
		if grace <= 0.0:
			visible = true
		return
	var seen := 0
	var best := 1e9
	for peer in players:
		var p: Dictionary = players[peer]
		if can_see(p):
			var d := global_position.distance_to(p.pos)
			if d < best:
				best = d
				seen = peer
	if seen != 0:
		if mode != Mode.CHASE:
			spotted.emit(seen)
		mode = Mode.CHASE
		target_peer = seen
		goal = players[seen].pos
		seen_hiding.erase(seen)
		timer -= delta
		if timer <= 0.0 or route.is_empty():
			route = building.path(position, goal)
			timer = 0.35
	elif mode == Mode.CHASE:
		# lost sight: did it watch them climb into a hiding place just now?
		var p: Dictionary = players.get(target_peer, {})
		if not p.is_empty() and p.hidden != "" and global_position.distance_to(p.pos) < 3.5:
			seen_hiding[target_peer] = true
			goal = building.hides[p.hidden].exit
		mode = Mode.SEARCH
		route = building.path(position, goal)
		timer = 6.0
	for peer in players:
		var p: Dictionary = players[peer]
		var reachable: bool = p.hidden == "" or seen_hiding.has(peer)
		var at: Vector3 = p.pos if p.hidden == "" else building.hides[p.hidden].exit
		if reachable and Vector2(at.x - position.x, at.z - position.z).length() < 0.9 and (p.hidden != "" or can_see(p)):
			_after_catch(peer)
			return
	_move(delta)
	if route.is_empty() and mode != Mode.CHASE:
		if mode == Mode.INVESTIGATE:
			mode = Mode.SEARCH
			timer = 5.0
		elif mode == Mode.SEARCH:
			timer -= delta
			rotation.y += delta * 1.3
			if timer <= 0.0:
				mode = Mode.PATROL
				seen_hiding.clear()
		else:
			_new_patrol()
	elif mode == Mode.CHASE and route.is_empty():
		var to := goal - position
		if to.length() > 0.2:
			position += Vector3(to.x, 0, to.z).normalized() * SPEED[mode] * delta

func _new_patrol() -> void:
	var rooms := ["401", "402", "403", "405", "406", "utility", "stairs"]
	var room: String = rooms[rng.randi() % rooms.size()]
	var z := -4.0 if Building.NORTH.has(room) else 4.0
	goal = Vector3(Building.ROOM_X[room] + 3.0, 0, z)
	if rng.randf() < 0.3:
		goal = Vector3(rng.randf_range(1.0, 23.0), 0, 0)
	route = building.path(position, goal)

func _move(delta: float) -> void:
	for id in building.doors:
		var d: Dictionary = building.doors[id]
		if not d.open and id != "404" and position.distance_to(d.pos) < 0.95 and not route.is_empty():
			if signf(route[route.size() - 1].z - d.pos.z) != signf(position.z - d.pos.z):
				open_door.emit(id)
	var step: float = SPEED[mode] * delta
	while step > 0.0 and not route.is_empty():
		var to := route[0] - position
		to.y = 0
		var len := to.length()
		if len > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 10.0))
		if len <= step:
			position = Vector3(route[0].x, 0, route[0].z)
			route.remove_at(0)
			step -= len
		else:
			position += to / len * step
			step = 0.0

func _after_catch(peer: int) -> void:
	seen_hiding.erase(peer)
	caught.emit(peer)
	# withdraw to the far end so the victim gets a chance to move
	wake(Vector3(1.5, 0, 0), 10.0)
