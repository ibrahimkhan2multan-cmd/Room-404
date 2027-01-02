# "The Tenant". Simulated on the host; clients only move and animate it.
class_name Creature
extends Node3D

signal grabbing(peer: int)
signal caught(peer: int)
signal open_door(id: String)
signal spotted(peer: int)

enum Mode { DORMANT, PATROL, INVESTIGATE, CHASE, SEARCH, ATTACK }
const SPEED := {Mode.PATROL: 1.05, Mode.INVESTIGATE: 1.7, Mode.CHASE: 3.05, Mode.SEARCH: 1.35}
const GRAB_TIME := 1.1
const RETREAT := Vector3(1.5, 0, 0)

var building: Building
var mode: int = Mode.DORMANT
var route: Array[Vector3] = []
var goal := Vector3.ZERO
var target_peer := 0
var seen_hiding := {}
var awareness := {}   # peer -> 0..1
var search_points: Array[Vector3] = []
var timer := 0.0
var grace := 0.0
var calm := 10.0      # seconds since it last saw anyone
var rng := RandomNumberGenerator.new()
var remote := false
var silent := false   # the apparition down the hall makes no sound
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var _anim: AnimationPlayer
var _breath: AudioStreamPlayer3D
var _feet: AudioStreamPlayer3D
var _speed := 0.0
var _stride := 0.0
var _last := Vector3.ZERO
var _door_wait := 0.0
var _door_id := ""

func _ready() -> void:
	var model := Assets.model("tenant")
	model.rotation.y = PI
	add_child(model)
	_anim = model.find_child("AnimationPlayer", true, false)
	if _anim:
		for n in ["idle", "walk", "run", "search"]:
			if _anim.has_animation(n):
				_anim.get_animation(n).loop_mode = Animation.LOOP_LINEAR
		_anim.play("idle")
	if not silent:
		_breath = AudioStreamPlayer3D.new()
		_breath.stream = Assets.sound("breathing")
		_breath.unit_size = 2.5
		_breath.max_distance = 14.0
		_breath.position.y = 1.8
		add_child(_breath)
		_feet = AudioStreamPlayer3D.new()
		_feet.unit_size = 4.0
		_feet.max_distance = 22.0
		add_child(_feet)
	visible = false

func _process(delta: float) -> void:
	if remote and mode != Mode.DORMANT:
		if position.distance_to(net_pos) > 3.0:
			position = net_pos
		else:
			position = position.lerp(net_pos, 1.0 - exp(-delta * 14.0))
		rotation.y = lerp_angle(rotation.y, net_yaw, 1.0 - exp(-delta * 14.0))
	var moved := Vector2(position.x - _last.x, position.z - _last.z).length()
	_last = position
	if moved > 1.5:
		moved = 0.0
	_speed = lerpf(_speed, moved / maxf(delta, 0.001), minf(1.0, delta * 8.0))
	_animate()
	if silent:
		return
	if visible != _breath.playing:
		if visible:
			_breath.play()
		else:
			_breath.stop()
	_stride += moved
	var running := _speed > 2.2
	if visible and _stride > (0.95 if running else 0.62):
		_stride = 0.0
		_feet.stream = Assets.sound("stalk%d" % (randi() % 3 + 1))
		_feet.volume_db = 2.0 if running else -5.0
		_feet.play()

func _animate() -> void:
	if _anim == null:
		return
	var want := "idle"
	var rate := 1.0
	if mode == Mode.ATTACK:
		want = "attack"
	elif _speed > 2.2:
		want = "run"
		rate = clampf(_speed / 3.0, 0.8, 1.3)
	elif _speed > 0.12:
		want = "walk"
		rate = clampf(_speed / 1.1, 0.6, 1.6)
	elif mode == Mode.SEARCH:
		want = "search"
	if _anim.assigned_animation != want and _anim.has_animation(want):
		_anim.play(want, 0.25)
	_anim.speed_scale = rate

func wake(at: Vector3, delay: float = 8.0) -> void:
	position = at
	_last = at
	net_pos = at
	mode = Mode.PATROL
	grace = delay
	calm = 10.0
	timer = 1.0
	_door_wait = 0.0
	route.clear()
	search_points.clear()
	awareness.clear()
	seen_hiding.clear()
	visible = false

func banish() -> void:
	mode = Mode.DORMANT
	visible = false

func forward() -> Vector3:
	return -global_transform.basis.z

func _clear_line(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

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
	if dist > 1.6 and forward().dot(flat_to) < 0.3:
		return false
	return _clear_line(eye, head)

func hear(pos: Vector3, radius: float) -> void:
	if mode in [Mode.DORMANT, Mode.CHASE, Mode.ATTACK] or grace > 0.0:
		return
	# walls and doors muffle
	if not _clear_line(global_position + Vector3(0, 1.9, 0), pos + Vector3(0, 1.0, 0)):
		radius *= 0.65
	if global_position.distance_to(pos) <= radius:
		mode = Mode.INVESTIGATE
		goal = pos
		route = building.path(position, goal)

# players: peer -> info
func think(delta: float, players: Dictionary) -> void:
	if mode == Mode.DORMANT:
		return
	if grace > 0.0:
		grace -= delta
		if grace <= 0.0:
			visible = true
		return
	if mode == Mode.ATTACK:
		timer -= delta
		if timer <= 0.0:
			var victim := target_peer
			# withdraw to the far end so the victim gets a chance to move
			wake(RETREAT, 10.0)
			# a friend who dropped out mid-attack is not a catch
			if players.has(victim):
				caught.emit(victim)
		return
	calm += delta
	var seen := _notice(delta, players)
	if seen != 0:
		if mode != Mode.CHASE and calm > 4.0:
			spotted.emit(seen)
		calm = 0.0
		mode = Mode.CHASE
		target_peer = seen
		goal = players[seen].pos
		seen_hiding.erase(seen)
		search_points.clear()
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
		_plan_search(goal)
	for peer in players:
		var p: Dictionary = players[peer]
		var hiding: bool = p.hidden != ""
		if hiding and not seen_hiding.has(peer):
			continue
		var at: Vector3 = building.hides[p.hidden].exit if hiding else p.pos
		if Vector2(at.x - position.x, at.z - position.z).length() < 0.95 and (hiding or can_see(p)):
			_grab(peer, at)
			return
	if _door_wait > 0.0:
		_door_wait -= delta
		if _door_wait <= 0.0 and not building.doors[_door_id].open:
			open_door.emit(_door_id)
		return
	_move(delta)
	if not route.is_empty() or _door_wait > 0.0:
		return
	match mode:
		Mode.INVESTIGATE:
			_plan_search(position)
		Mode.SEARCH:
			timer -= delta
			rotation.y += delta * 0.9
			if timer <= 0.0:
				if search_points.is_empty():
					mode = Mode.PATROL
					seen_hiding.clear()
					timer = 0.5
				else:
					goal = search_points.pop_back()
					route = building.path(position, goal)
					timer = 1.8
		Mode.PATROL:
			timer -= delta
			if timer <= 0.0:
				_new_patrol(players)
				timer = rng.randf_range(0.6, 2.2)
		Mode.CHASE:
			var to := goal - position
			if to.length() > 0.2:
				position += Vector3(to.x, 0, to.z).normalized() * SPEED[mode] * delta

# Suspicion builds while a player is in view; returns the closest one it is sure about.
func _notice(delta: float, players: Dictionary) -> int:
	for peer in awareness.keys():
		if not players.has(peer):
			awareness.erase(peer)
	var seen := 0
	var best := 1e9
	for peer in players:
		var p: Dictionary = players[peer]
		var a: float = awareness.get(peer, 0.0)
		if can_see(p):
			var d := global_position.distance_to(p.pos)
			var rate := 3.5 if d < 3.0 else (1.5 if d < 7.0 else 0.75)
			if p.light:
				rate *= 1.3
			if p.crouch:
				rate *= 0.6
			if mode == Mode.CHASE or calm < 4.0:
				rate *= 3.0
			a = minf(1.0, a + rate * delta)
			if a >= 1.0:
				if d < best:
					best = d
					seen = peer
			elif a > 0.35 and mode in [Mode.PATROL, Mode.SEARCH]:
				mode = Mode.INVESTIGATE
				goal = p.pos
				route = building.path(position, goal)
		else:
			a = maxf(0.0, a - delta * 0.4)
		awareness[peer] = a
	return seen

# Go where they were last, then poke around: wardrobes in that room and a couple of corners.
func _plan_search(at: Vector3) -> void:
	mode = Mode.SEARCH
	goal = at
	search_points.clear()
	var room := building.room_of(at)
	for id in building.hides:
		var front: Vector3 = building.hides[id].exit
		if building.room_of(front) == room and front.distance_to(at) < 6.0:
			search_points.append(front)
	for i in 8:
		var p := at + Vector3(rng.randf_range(-2.5, 2.5), 0, rng.randf_range(-2.5, 2.5))
		if search_points.size() < 3 and absf(p.z) < 7.2 and p.x > 0.3 and p.x < 23.7 \
				and building.room_of(p) == room and not building.grid.is_point_solid(building.cell_of(p)):
			search_points.append(p)
	route = building.path(position, goal)
	timer = 1.8

func _new_patrol(players: Dictionary) -> void:
	var rooms := ["401", "402", "403", "405", "406", "utility", "stairs"]
	var room: String = rooms[rng.randi() % rooms.size()]
	goal = Vector3(Building.ROOM_X[room] + 3.0, 0, -4.0 if Building.NORTH.has(room) else 4.0)
	if rng.randf() < 0.3:
		goal = Vector3(rng.randf_range(1.0, 23.0), 0, 0)
	# left alone for too long, it drifts towards somebody
	if calm > 40.0 and rng.randf() < 0.65 and not players.is_empty():
		var near: Vector3 = players.values()[rng.randi() % players.size()].pos
		goal = Vector3(clampf(near.x + rng.randf_range(-3.0, 3.0), 1.0, 23.0), 0, clampf(near.z, -4.0, 4.0))
	route = building.path(position, goal)

func _move(delta: float) -> void:
	if route.is_empty():
		return
	# a shut door in the way has to be opened first
	for id in building.doors:
		var d: Dictionary = building.doors[id]
		if d.open or (id == "404" and not building.state.get("unlocked", false)):
			continue
		var a: float = position.z - d.pos.z
		var b: float = route[0].z - d.pos.z
		if absf(a) < 0.75 and signf(a) != signf(b):
			var cross := lerpf(position.x, route[0].x, a / (a - b))
			if absf(cross - d.pos.x) < 0.8:
				_door_id = id
				_door_wait = 0.45 if mode == Mode.CHASE else 0.8
				return
	var step: float = SPEED[mode] * delta
	while step > 0.0 and not route.is_empty():
		var to := route[0] - position
		to.y = 0
		var length := to.length()
		if length > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 10.0))
		if length <= step:
			position = Vector3(route[0].x, 0, route[0].z)
			route.remove_at(0)
			step -= length
		else:
			position += to / length * step
			step = 0.0

func _grab(peer: int, at: Vector3) -> void:
	var to := at - position
	if Vector2(to.x, to.z).length() > 0.05:
		rotation.y = atan2(-to.x, -to.z)
	seen_hiding.erase(peer)
	target_peer = peer
	mode = Mode.ATTACK
	timer = GRAB_TIME
	route.clear()
	_door_wait = 0.0
	grabbing.emit(peer)
