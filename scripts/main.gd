extends Node

const NOTES := {
	"start": ["A note in your own handwriting", "Mira's voicemail: \"I'm in 404. They say there is no 404. Please come.\"\n\nThe stairs gave way behind you. The only way is through.\n\nWalk softly. Running is loud. If it sees you, break its sight and hide."],
	"diary": ["Diary, 403", "\"It listens more than it looks. It cannot see into a wardrobe, unless it watched you climb in.\n\nA torch helps you find it. It helps it find you too.\""],
}
const SPAWNS := [Vector3(21.0, 0, -4.6), Vector3(20.2, 0, -3.8), Vector3(21.8, 0, -3.8), Vector3(21.0, 0, -5.6)]

var logic := Logic.new()
var building: Building
var creature: Creature
var player: Player
var hud: Hud
var net := Net.new()
var world := Node3D.new()
var peers := {}      # host: peer id -> info
var ghosts := {}     # peer id -> Node3D for teammates
var playing := false
var is_host := true
var online := false
var target := ""
var rng := RandomNumberGenerator.new()
var _send := 0.0
var _scare := 30.0
var _heart := 0.0
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0
var _ambient := AudioStreamPlayer.new()
var _local := AudioStreamPlayer.new()
var _near := 99.0

func _ready() -> void:
	Trace.boot()
	rng.randomize()
	net.name = "Net"
	net.main = self
	add_child(net)
	add_child(world)
	hud = Hud.new()
	add_child(hud)
	if Trace.previous != "":
		# whatever killed the last run, start the next one on the lightest settings
		hud.high_quality = false
		hud.show_menu()
	for i in 6:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 4.0
		v.max_distance = 30.0
		add_child(v)
		_voices.append(v)
	add_child(_ambient)
	add_child(_local)
	_environment()
	hud.solo.connect(start_solo)
	hud.hosting.connect(start_host)
	hud.joining.connect(start_join)
	hud.search_requested.connect(func():
		if not net.search():
			hud.status.text = "Cannot listen for games. Type the host's IP instead.")
	hud.action.connect(_on_action)
	hud.code_entered.connect(func(c): interact("keypad", c))
	hud.leave.connect(to_menu)
	net.found.connect(func(ip, _label): hud.add_host(ip))
	multiplayer.connected_to_server.connect(func(): net.hello.rpc_id(1))
	multiplayer.connection_failed.connect(func(): to_menu("Could not reach that host."))
	multiplayer.server_disconnected.connect(func(): to_menu("The host left the game."))
	multiplayer.peer_disconnected.connect(_on_peer_left)

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.5)
	env.ambient_light_energy = 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.03, 0.04)
	env.fog_density = 0.035
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func start_solo() -> void:
	online = false
	is_host = true
	_start_world(rng.randi())

func start_host() -> void:
	net.close()
	if net.host() != OK:
		hud.status.text = "Could not open a game. Is one already running?"
		return
	online = true
	is_host = true
	_start_world(rng.randi())
	var ips := Net.local_ips()
	hud.say("Hosting. Friends can join now.  Your IP: %s" % (", ".join(ips) if ips.size() > 0 else "not on Wi-Fi"), 10.0)

func start_join(ip: String) -> void:
	net.close()
	if net.join(ip) != OK:
		hud.status.text = "Could not start the connection."
		return
	online = true
	is_host = false
	hud.status.text = "Connecting to %s..." % ip

func _start_world(seed_value: int, state: Dictionary = {}) -> void:
	_clear_world()
	Trace.mark("world:begin", "high" if hud.high_quality else "low")
	if state.is_empty():
		logic.new_game(seed_value)
	else:
		logic.state = state
	building = Building.new()
	world.add_child(building)
	building.build()
	Trace.mark("world:building")
	creature = Creature.new()
	creature.building = building
	world.add_child(creature)
	creature.rng.seed = seed_value
	creature.caught.connect(_on_caught)
	creature.open_door.connect(func(id): _host_apply("door:" + id, "", 0))
	creature.spotted.connect(func(peer): _event_to(peer, "spotted", {}))
	player = Player.new()
	world.add_child(player)
	player.sensitivity = hud.sensitivity
	player.light.shadow_enabled = hud.high_quality
	get_viewport().scaling_3d_scale = 1.0 if hud.high_quality else 0.7
	var index := 0 if is_host else 1 + (multiplayer.get_unique_id() % 3)
	player.teleport(SPAWNS[index], PI)
	player.step.connect(func(): _play_at("step", player.global_position, -8.0))
	player.noise.connect(_on_noise)
	building.sync(logic.state)
	if logic.state.power and is_host:
		creature.wake(Vector3(1.5, 0, 0))
	playing = true
	_scare = 25.0
	hud.show_game()
	hud.say("Find Mira. Read the note on the floor.", 6.0)
	_ambient.stream = Assets.sound("drone")
	_ambient.volume_db = -10.0
	_ambient.play()
	Trace.mark("world:ready")
	_watch_start()

# proves frames are really being drawn after the world opens
func _watch_start() -> void:
	for i in 30:
		await get_tree().process_frame
		if not playing:
			return
	Trace.mark("world:running", "%d fps" % Engine.get_frames_per_second())

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			Trace.mark("background")
		NOTIFICATION_APPLICATION_RESUMED:
			Trace.mark("resumed")
		NOTIFICATION_WM_CLOSE_REQUEST:
			Trace.mark("quit")
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# the phone's Back button used to close the app mid-game
			if playing:
				_on_action("menu")
			else:
				Trace.mark("quit")
				get_tree().quit()

func _clear_world() -> void:
	playing = false
	peers.clear()
	ghosts.clear()
	for c in world.get_children():
		world.remove_child(c)
		c.queue_free()
	_ambient.stop()

func to_menu(note: String = "") -> void:
	net.close()
	online = false
	is_host = true
	_clear_world()
	Trace.mark("menu")
	hud.show_menu(note)

# ---------- input and interaction ----------

func _unhandled_key_input(event: InputEvent) -> void:
	if not playing or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_E: _on_action("use")
		KEY_F: _on_action("light")
		KEY_C: _on_action("crouch")
		KEY_ESCAPE: _on_action("menu")

func _on_action(name: String) -> void:
	if not playing:
		return
	match name:
		"light":
			if player.hidden_in == "":
				player.light.visible = not player.light.visible
				_play_local("beep", -18.0)
		"crouch":
			player.crouching = not player.crouching
		"menu":
			var info := "The game keeps running while this is open."
			if online and is_host:
				info += "\nHost IP: " + ", ".join(Net.local_ips())
			hud.show_pause(info)
		"use":
			_use()

func _use() -> void:
	if player.hidden_in != "":
		player.leave_hide(building.hides[player.hidden_in])
		_play_local("creak", -10.0)
		return
	if target == "":
		return
	if target.begins_with("hide:"):
		var id := target.substr(5)
		player.enter_hide(id, building.hides[id])
		_play_local("creak", -10.0)
		_on_noise(2.0)
	elif target.begins_with("note:"):
		var id := target.substr(5)
		if id == "order":
			var names := []
			for room in logic.state.order:
				names.append(Logic.SYMBOLS[room])
			hud.show_note("Torn page, 402", "\"The safe in 401 wants three numbers. I painted them where we lived, so I would not forget.\n\nFirst %s, then %s, then %s.\"" % names)
		else:
			hud.show_note(NOTES[id][0], NOTES[id][1])
		_play_local("pickup", -10.0)
	elif target == "keypad":
		if logic.state.power:
			hud.show_keypad()
		else:
			hud.say("The keypad is dead.")
	else:
		interact(target)

func interact(action: String, arg: String = "") -> void:
	if is_host:
		on_request(_my_id(), action, arg)
	else:
		net.request.rpc_id(1, action, arg)

func _find_target() -> String:
	if not playing or player.hidden_in != "":
		return ""
	var from := player.camera.global_position
	var fwd := -player.camera.global_transform.basis.z
	var best := ""
	var best_score := 0.8
	for id in building.interactables:
		var item: Dictionary = building.interactables[id]
		if item.node != null and not item.node.visible and id != "keypad":
			continue
		var to: Vector3 = item.pos - from
		var dist := to.length()
		if dist > 2.3:
			continue
		var score := fwd.dot(to / maxf(dist, 0.01))
		if score > best_score and _reachable(from, item.pos):
			best = id
			best_score = score
	return best

func _reachable(from: Vector3, to: Vector3) -> bool:
	# stop a little short so the object's own collision does not count
	var q := PhysicsRayQueryParameters3D.create(from, from.lerp(to, 1.0 - minf(0.5, 0.45 / maxf(from.distance_to(to), 0.01))), 1)
	return building.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# ---------- host ----------

func _my_id() -> int:
	return multiplayer.get_unique_id() if online else 1

func _my_info() -> Dictionary:
	return {"pos": player.global_position, "yaw": player.yaw, "light": player.light.visible, "crouch": player.crouching, "hidden": player.hidden_in}

func on_hello(peer: int) -> void:
	if playing:
		net.world.rpc_id(peer, logic.state)
		hud.say("A friend joined.")

func on_player_info(peer: int, info: Dictionary) -> void:
	if not (info.get("pos") is Vector3 and info.get("hidden") is String):
		return
	if info.hidden != "" and not building.hides.has(info.hidden):
		return
	peers[peer] = info

func on_request(peer: int, action: String, arg: String) -> void:
	if not playing:
		return
	# a client may only use things it is standing next to
	if peer != _my_id():
		var id := "keypad" if action == "keypad" else action
		if not building.interactables.has(id) or not peers.has(peer):
			return
		if peers[peer].pos.distance_to(building.interactables[id].pos) > 3.5:
			return
	_host_apply(action, arg, peer)

# peer 0 means the creature did it
func _host_apply(action: String, arg: String, peer: int) -> void:
	var had_power: bool = logic.state.power
	var result := logic.apply(action, arg)
	if result.sound != "":
		var at: Vector3 = building.interactables.get(action, {}).get("pos", player.global_position)
		_broadcast("sound", {"kind": result.sound, "pos": at})
		if peer != 0:
			creature.hear(at, 7.0)
	if result.msg != "" and peer != 0:
		_event_to(peer, "say", {"text": result.msg})
	if result.ok:
		_publish()
		if not had_power and logic.state.power:
			creature.wake(Vector3(1.5, 0, 0))

func _publish() -> void:
	if online:
		net.world.rpc(logic.state)
	apply_world(logic.state)

func _on_caught(peer: int) -> void:
	logic.caught()
	_event_to(peer, "caught", {"left": Logic.MAX_CATCHES - logic.state.catches})
	_publish()

func _on_noise(radius: float) -> void:
	if is_host:
		creature.hear(player.global_position, radius)
	elif radius > 1.0:
		net.request_noise.rpc_id(1, player.global_position, radius)

func _scare_now() -> void:
	var kinds := ["knock", "whisper", "flicker", "door", "glimpse", "static"]
	var kind: String = kinds[rng.randi() % kinds.size()]
	var near := player.global_position + Vector3(rng.randf_range(-3, 3), 1.5, rng.randf_range(-3, 3))
	match kind:
		"door":
			var ids := ["401", "402", "403", "405", "406", "utility"]
			var id: String = ids[rng.randi() % ids.size()]
			_host_apply("door:" + id, "", 0)
		"flicker":
			_broadcast("flicker", {})
		"glimpse":
			_broadcast("glimpse", {})
		_:
			_broadcast("sound", {"kind": kind, "pos": near})

func _broadcast(kind: String, data: Dictionary) -> void:
	if online:
		net.event.rpc(kind, data)
	on_event(kind, data)

func _event_to(peer: int, kind: String, data: Dictionary) -> void:
	if peer == _my_id():
		on_event(kind, data)
	elif online:
		net.event.rpc_id(peer, kind, data)

func _on_peer_left(peer: int) -> void:
	peers.erase(peer)
	if ghosts.has(peer):
		ghosts[peer].queue_free()
		ghosts.erase(peer)

# ---------- everyone ----------

func apply_world(state: Dictionary) -> void:
	if not playing:
		_start_world(0, state)
		return
	logic.state = state
	building.sync(state)
	if state.finished:
		creature.banish()
		hud.show_end("CHAPTER 1 COMPLETE", "The recorder plays your own voice:\n\n\"Don't open 405.\"\n\nYou never recorded that. Behind you, Room 404 is no longer the only door with that number.\n\nTo be continued in Chapter 2.")
	elif state.over:
		creature.banish()
		hud.show_end("IT KEPT YOU", "Three times was enough.")

func apply_snapshot(c: Array, others: Dictionary) -> void:
	if not playing:
		return
	creature.position = c[0]
	creature.rotation.y = c[1]
	creature.visible = c[2]
	creature.mode = c[3]
	var me := _my_id()
	for peer in others:
		if peer != me:
			_show_ghost(peer, others[peer])
	for peer in ghosts.keys():
		if not others.has(peer):
			_on_peer_left(peer)

func _show_ghost(peer: int, info: Dictionary) -> void:
	if not ghosts.has(peer):
		var g := Node3D.new()
		var body := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.24
		cap.height = 1.65
		body.mesh = cap
		body.material_override = Assets.material("fabric")
		body.position.y = 0.83
		g.add_child(body)
		var torch := SpotLight3D.new()
		torch.name = "Torch"
		torch.position = Vector3(0, 1.45, -0.3)
		torch.spot_range = 10.0
		torch.spot_angle = 28.0
		torch.light_energy = 2.0
		g.add_child(torch)
		world.add_child(g)
		g.position = info.pos
		ghosts[peer] = g
	var n: Node3D = ghosts[peer]
	n.position = n.position.lerp(info.pos, 0.5)
	n.rotation.y = info.yaw
	n.visible = info.hidden == ""
	n.get_node("Torch").visible = info.light

func on_event(kind: String, data: Dictionary) -> void:
	if not playing:
		return
	match kind:
		"say":
			hud.say(data.text)
		"sound":
			_play_at(data.kind, data.pos, 0.0)
		"flicker":
			building.flicker(1.8)
		"glimpse":
			_glimpse()
		"spotted":
			_play_local("screech", -8.0)
			Input.vibrate_handheld(200)
		"caught":
			if player.hidden_in != "":
				player.leave_hide(building.hides[player.hidden_in])
			player.teleport(SPAWNS[0], PI)
			hud.flash(Color(0.35, 0.0, 0.0, 1.0))
			_play_local("screech", 0.0)
			Input.vibrate_handheld(700)
			if data.left > 0:
				hud.say("It caught you. %d more and it keeps you." % data.left, 5.0)

# a figure at the end of the corridor that is gone when you look twice
func _glimpse() -> void:
	var fake := Creature.new()
	world.add_child(fake)
	fake.position = Vector3(1.0 if player.global_position.x > 12.0 else 23.0, 0, 0)
	fake.rotation.y = -PI / 2.0 if player.global_position.x > 12.0 else PI / 2.0
	fake.visible = true
	_play_local("whisper", -12.0)
	get_tree().create_timer(1.1).timeout.connect(func():
		if is_instance_valid(fake):
			fake.queue_free())

func _play_at(kind: String, pos: Vector3, db: float) -> void:
	var v := _voices[_voice]
	_voice = (_voice + 1) % _voices.size()
	v.stream = Assets.sound(kind)
	v.volume_db = db
	v.position = pos
	v.play()

func _play_local(kind: String, db: float) -> void:
	_local.stream = Assets.sound(kind)
	_local.volume_db = db
	_local.play()

func _physics_process(delta: float) -> void:
	if not playing or not is_host or logic.state.finished or logic.state.over:
		return
	var everyone := peers.duplicate()
	everyone[_my_id()] = _my_info()
	creature.think(delta, everyone)
	_scare -= delta
	if _scare <= 0.0:
		_scare = rng.randf_range(18.0, 40.0)
		_scare_now()
	if online:
		_send -= delta
		if _send <= 0.0 and multiplayer.get_peers().size() > 0:
			_send = 0.05
			net.snapshot.rpc([creature.position, creature.rotation.y, creature.visible, creature.mode], everyone)

func _process(delta: float) -> void:
	if not playing:
		return
	if online and not is_host:
		_send -= delta
		if _send <= 0.0:
			_send = 0.05
			net.player_info.rpc_id(1, _my_info())
	var key := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var busy := hud.overlay_open()
	player.move = Vector2.ZERO if busy else (hud.move + key)
	player.running = hud.run_on or Input.is_physical_key_pressed(KEY_SHIFT)
	player.look(hud.look_delta)
	hud.look_delta = Vector2.ZERO
	target = _find_target()
	if player.hidden_in != "":
		hud.prompt.text = "Press USE to climb out"
	else:
		hud.prompt.text = "" if target == "" else building.interactables[target].prompt
	hud.objective.text = logic.objective()
	_near = creature.position.distance_to(player.global_position) if creature.visible else 99.0
	_heart -= delta
	if _near < 9.0 and _heart <= 0.0:
		_heart = clampf(_near / 7.0, 0.4, 1.3)
		_play_local("heart", clampf(-_near * 1.5, -20.0, 0.0))
