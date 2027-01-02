extends Node

const NOTES := {
	"start": ["A note in your own handwriting", "Mira's voicemail: \"I'm in 404. They say there is no 404. Please come.\"\n\nThe stairs gave way behind you. The only way is through.\n\nWalk softly. Running is loud. If it sees you, break its sight and hide."],
	"diary": ["Diary, 403", "\"It listens more than it looks. It cannot see into a wardrobe, unless it watched you climb in.\n\nA torch helps you find it. It helps it find you too.\""],
	"torn": ["Torn letter, 406", "\"...the bulb in here died the week she moved in. I stopped replacing it.\n\nSome paint only shows itself in the dark. Put your torch out and look at the wall I shared with 404.\""],
	"landlord": ["Notice in the corridor", "TENANTS OF THE FOURTH FLOOR\n\nThe safe in 401 is for valuables only. Spare fuses are kept in 402.\n\nThere is no flat 404. Please stop asking other residents about it.\n\n- The Management"],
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
var slots := {}      # host: peer id -> spawn number
var ghosts := {}     # peer id -> Node3D for teammates
var playing := false
var loading := false
var is_host := true
var online := false
var target := ""
var rng := RandomNumberGenerator.new()
var _generation := 0
var _pending := {}
var _send := 0.0
var _scare := 30.0
var _heart := 0.0
var _look_time := {}
var _look_timer := 0.0
var _fps_timer := 20.0
var _voices: Array[AudioStreamPlayer3D] = []
var _voice := 0
var _ambient := AudioStreamPlayer.new()
var _chase := AudioStreamPlayer.new()
var _local := AudioStreamPlayer.new()
var _pulse := AudioStreamPlayer.new()
var _buzz := AudioStreamPlayer3D.new()

func _ready() -> void:
	Trace.boot()
	rng.randomize()
	Settings.load_file()
	if Trace.previous != "":
		# whatever killed the last run, start the next one on the lightest settings
		Settings.quality = 0
	net.name = "Net"
	net.main = self
	add_child(net)
	add_child(world)
	hud = Hud.new()
	add_child(hud)
	for i in 8:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 4.0
		v.max_distance = 30.0
		add_child(v)
		_voices.append(v)
	for p in [_ambient, _chase, _local, _pulse]:
		add_child(p)
	_buzz.position = Vector3(12, 2.8, 0)
	_buzz.unit_size = 1.5
	_buzz.max_distance = 12.0
	_buzz.volume_db = -14.0
	add_child(_buzz)
	_environment()
	Settings.apply(get_viewport())
	hud.solo.connect(start_solo)
	hud.hosting.connect(start_host)
	hud.joining.connect(start_join)
	hud.search_requested.connect(func():
		if not net.search():
			hud.status.text = "Cannot search here. Type the host's IP instead.")
	hud.action.connect(_on_action)
	hud.code_entered.connect(func(c): interact("keypad", c))
	hud.leave.connect(to_menu)
	hud.again.connect(play_again)
	hud.overlay_changed.connect(_update_pause)
	hud.settings_changed.connect(_apply_settings)
	net.found.connect(func(ip, _label): hud.add_host(ip))
	multiplayer.connected_to_server.connect(func(): net.hello.rpc_id(1))
	multiplayer.connection_failed.connect(func(): to_menu("Could not reach that host."))
	multiplayer.server_disconnected.connect(func(): to_menu("The host left the game."))
	multiplayer.peer_disconnected.connect(_on_peer_left)
	hud.show_menu()

func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.36, 0.4, 0.52)
	env.ambient_light_energy = 0.22
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.03, 0.03, 0.04)
	env.fog_density = 0.028
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

func _apply_settings() -> void:
	Settings.apply(get_viewport())
	if playing:
		player.light.shadow_enabled = Settings.quality == 2
		hud.vignette.visible = Settings.quality > 0

# ---------- starting and stopping ----------

func start_solo() -> void:
	net.close()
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
	slots.clear()
	_start_world(rng.randi())

func start_join(ip: String) -> void:
	net.close()
	if net.join(ip) != OK:
		hud.status.text = "Could not start the connection."
		return
	online = true
	is_host = false
	hud.status.text = "Connecting to %s..." % ip

func play_again() -> void:
	if is_host:
		_start_world(rng.randi())

# clients pass the state the host sent
func _start_world(seed_value: int, state: Dictionary = {}) -> void:
	_clear_world()
	var generation := _generation
	loading = true
	_pending = state
	hud.show_loading()
	Trace.mark("world:begin", Settings.QUALITY[Settings.quality])
	# let the loading screen reach the glass before the phone gets busy
	await get_tree().process_frame
	await get_tree().process_frame
	if generation != _generation:
		return
	if _pending.is_empty():
		logic.new_game(seed_value)
		logic.state["slots"] = slots.duplicate()
	else:
		logic.state = _pending
	building = Building.new()
	world.add_child(building)
	building.build()
	Trace.mark("world:building")
	creature = Creature.new()
	creature.building = building
	creature.remote = not is_host
	world.add_child(creature)
	creature.rng.seed = logic.state.run
	creature.grabbing.connect(_on_grabbing)
	creature.caught.connect(_on_caught)
	creature.open_door.connect(func(id): _host_apply("door:" + id, "", 0))
	creature.spotted.connect(func(peer): _event_to(peer, "spotted", {}))
	player = Player.new()
	world.add_child(player)
	player.light.shadow_enabled = Settings.quality == 2
	Settings.apply(get_viewport())
	player.teleport(SPAWNS[_my_slot()], PI)
	player.step.connect(_on_step)
	player.noise.connect(_on_noise)
	building.sync(logic.state)
	if logic.state.power and is_host:
		creature.wake(Creature.RETREAT)
	loading = false
	playing = true
	_scare = 25.0
	_look_time.clear()
	hud.crouch_on = false
	hud.show_game()
	hud.say("Find Mira. Read the note on the floor.", 6.0)
	_ambient.stream = Assets.sound("ambience")
	_ambient.volume_db = -8.0
	_ambient.play()
	_buzz.stream = Assets.sound("buzz")
	if logic.state.power:
		_buzz.play()
	if online and is_host:
		net.world.rpc(logic.state)
		var ips := Net.local_ips()
		hud.say("Hosting. Friends can join now.  Your IP: %s" % (", ".join(ips) if ips.size() > 0 else "not on Wi-Fi"), 10.0)
	Trace.mark("world:ready")
	_watch_start()

# proves frames are really being drawn after the world opens
func _watch_start() -> void:
	for i in 30:
		await get_tree().process_frame
		if not playing:
			return
	Trace.mark("world:running", "%d fps" % Engine.get_frames_per_second())

func _clear_world() -> void:
	_generation += 1
	playing = false
	loading = false
	peers.clear()
	ghosts.clear()
	world.process_mode = Node.PROCESS_MODE_INHERIT
	for c in world.get_children():
		world.remove_child(c)
		c.queue_free()
	for p in [_ambient, _chase, _local, _pulse, _buzz]:
		p.stop()
	for v in _voices:
		v.stop()

func to_menu(note: String = "") -> void:
	net.close()
	online = false
	is_host = true
	slots.clear()
	_clear_world()
	Trace.mark("menu")
	hud.show_menu(note)

# only a solo game can stop the clock
func paused() -> bool:
	return playing and not online and hud.kind in ["pause", "settings", "journal", "note"]

func _update_pause() -> void:
	world.process_mode = Node.PROCESS_MODE_DISABLED if paused() else Node.PROCESS_MODE_INHERIT

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			if playing and not hud.overlay_open():
				_on_action("menu")
			Trace.mark("background")
		NOTIFICATION_APPLICATION_RESUMED:
			Trace.mark("resumed")
		NOTIFICATION_WM_CLOSE_REQUEST:
			Trace.mark("quit")
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# the phone's Back button must never drop someone out of a game
			if hud.kind in ["settings", "note", "join", "end"]:
				hud.back()
			elif hud.kind in ["pause", "journal", "keypad"]:
				hud._close_overlays()
			elif playing:
				_on_action("menu")
			elif not loading:
				Trace.mark("quit")
				get_tree().quit()

# ---------- input and interaction ----------

func _unhandled_key_input(event: InputEvent) -> void:
	if not playing or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_E: _on_action("use")
		KEY_F: _on_action("light")
		KEY_C: _on_action("crouch")
		KEY_J: _on_action("notes")
		KEY_ESCAPE: _on_action("menu")

func _on_action(name: String) -> void:
	# nothing but the pause menu works while it has hold of you
	if not playing or (player.frozen and name != "menu"):
		return
	match name:
		"light":
			if player.hidden_in == "":
				player.set_light(not player.light_on)
				_play_local("beep", -20.0)
		"crouch":
			player.crouching = not player.crouching
			hud.crouch_on = player.crouching
		"menu":
			var info := "Paused."
			if online:
				info = "The game keeps running while this is open."
				if is_host:
					info += "\nHost IP: " + ", ".join(Net.local_ips())
			hud.show_pause(info)
		"notes":
			_open_journal()
		"key":
			_play_local("beep", -14.0)
		"use":
			_use()

func note_text(id: String) -> Array:
	if id != "order":
		return NOTES[id]
	var names := []
	for room in logic.state.order:
		names.append(Logic.SYMBOLS[room])
	return ["Torn page, 402", "\"The safe in 401 wants three numbers. I painted them where we lived, so I would not forget.\n\nFirst %s, then %s, then %s.\"" % names]

func _open_journal() -> void:
	var notes := []
	for id in logic.state.notes:
		notes.append(note_text(id))
	var found := []
	for room in Logic.ROOMS_WITH_DIGITS:
		found.append("%s %s" % [Logic.SYMBOLS[room].substr(4), str(logic.state.digits[room]) if logic.state.seen.has(room) else "?"])
	hud.show_journal(notes, "     ".join(found), logic.hint())

func _use() -> void:
	if player.hidden_in != "":
		building.animate_hide(player.hidden_in)
		player.leave_hide(building.hides[player.hidden_in])
		_play_local("wardrobe", -8.0)
		return
	if target == "":
		return
	if target.begins_with("hide:"):
		var id := target.substr(5)
		building.animate_hide(id)
		player.enter_hide(id, building.hides[id])
		_play_local("wardrobe", -8.0)
		_on_noise(2.0)
	elif target.begins_with("note:"):
		var id := target.substr(5)
		var text := note_text(id)
		hud.show_note(text[0], text[1])
		_play_local("paper", -8.0)
		interact(target)
	elif target == "keypad":
		if logic.state.power:
			hud.show_keypad()
		else:
			hud.say("The keypad is dead.")
	else:
		interact(target)

func interact(action: String, arg: String = "") -> void:
	if not playing:
		return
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
		if not building.available(id):
			continue
		var at: Vector3 = building.interactables[id].pos
		var to := at - from
		var dist := to.length()
		if dist > 2.3:
			continue
		var score := fwd.dot(to / maxf(dist, 0.01))
		if score > best_score and _reachable(from, at):
			best = id
			best_score = score
	return best

func _reachable(from: Vector3, to: Vector3) -> bool:
	# stop a little short so the object's own collision does not count
	var q := PhysicsRayQueryParameters3D.create(from, from.lerp(to, 1.0 - minf(0.5, 0.45 / maxf(from.distance_to(to), 0.01))), 1)
	return building.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# a painted number is learnt by looking at it for a moment
func _look_for_numbers(delta: float) -> void:
	var from := player.camera.global_position
	var fwd := -player.camera.global_transform.basis.z
	for room in building.digit_labels:
		if logic.state.seen.has(room) or (room == "405" and not logic.state.painting) \
				or (room == "406" and player.light.visible) or player.hidden_in != "":
			_look_time[room] = 0.0
			continue
		var to: Vector3 = building.digit_labels[room].global_position - from
		var dist := to.length()
		if dist > 5.0 or fwd.dot(to / dist) < 0.93 or not _reachable(from, from + to):
			_look_time[room] = 0.0
			continue
		_look_time[room] = _look_time.get(room, 0.0) + delta
		if _look_time[room] >= 0.5:
			_look_time[room] = -2.0
			interact("see", room)

# ---------- host ----------

func _my_id() -> int:
	return multiplayer.get_unique_id() if online else 1

func _my_slot() -> int:
	if is_host:
		return 0
	return clampi(logic.state.get("slots", {}).get(_my_id(), 1), 0, SPAWNS.size() - 1)

func _my_info() -> Dictionary:
	return {"pos": player.global_position, "yaw": player.yaw, "light": player.light.visible, "crouch": player.crouching, "hidden": player.hidden_in}

func on_hello(peer: int) -> void:
	if not is_host:
		return
	var used := slots.values()
	for n in range(1, SPAWNS.size()):
		if not used.has(n):
			slots[peer] = n
			break
	if playing:
		logic.state["slots"] = slots.duplicate()
		net.world.rpc_id(peer, logic.state)
		hud.say("A friend joined.")

func on_player_info(peer: int, info: Dictionary) -> void:
	if not playing or not (info.get("pos") is Vector3 and info.get("yaw") is float and info.get("light") is bool
			and info.get("crouch") is bool and info.get("hidden") is String):
		return
	if not info.pos.is_finite() or (info.hidden != "" and not building.hides.has(info.hidden)):
		return
	peers[peer] = info
	_show_ghost(peer, info)

func on_request(peer: int, action: String, arg: String) -> void:
	if not playing:
		return
	# a client may only use things it is standing next to
	if peer != _my_id():
		if not peers.has(peer):
			return
		var at: Vector3 = peers[peer].pos
		if action == "see":
			if not building.digit_labels.has(arg) or at.distance_to(building.digit_labels[arg].global_position) > 6.0:
				return
		else:
			if not building.interactables.has(action) or at.distance_to(building.interactables[action].pos) > 3.5:
				return
	_host_apply(action, arg, peer)

func on_noise_request(peer: int, pos: Vector3, radius: float) -> void:
	if playing and peers.has(peer) and pos.is_finite() and pos.distance_to(peers[peer].pos) < 3.0:
		creature.hear(pos, clampf(radius, 0.0, 10.0))

# peer 0 means the creature or the building did it
func _host_apply(action: String, arg: String, peer: int) -> void:
	if not playing:
		return
	var had_power: bool = logic.state.power
	var result := logic.apply(action, arg)
	if result.sound != "":
		var at: Vector3 = building.interactables.get(action, {}).get("pos", player.global_position)
		if result.sound == "recording":
			_broadcast("voice", {})
		else:
			_broadcast("sound", {"kind": result.sound, "pos": at})
		if peer != 0:
			creature.hear(at, 7.0)
	if result.msg != "" and peer != 0:
		_event_to(peer, "say", {"text": result.msg})
	if result.ok:
		_publish()
		if not had_power and logic.state.power:
			_broadcast("sound", {"kind": "power", "pos": Vector3(12, 2, 0)})
			creature.wake(Creature.RETREAT)

func _publish() -> void:
	if online:
		net.world.rpc(logic.state)
	apply_world(logic.state)

func _on_grabbing(peer: int) -> void:
	_event_to(peer, "grabbed", {"at": creature.position})

func _on_caught(peer: int) -> void:
	logic.caught()
	_event_to(peer, "caught", {"left": Logic.MAX_CATCHES - logic.state.catches})
	_publish()

func _on_step() -> void:
	_play_at("step%d" % (randi() % 4 + 1), player.global_position, -16.0 if player.crouching else -9.0)

func _on_noise(radius: float) -> void:
	if is_host:
		creature.hear(player.global_position, radius)
	elif radius > 1.0:
		net.request_noise.rpc_id(1, player.global_position, radius)

func _scare_now() -> void:
	var kinds := ["knock", "whisper", "flicker", "door", "glimpse", "tv"]
	var kind: String = kinds[rng.randi() % kinds.size()]
	var rooms := ["401", "402", "403", "405", "406", "utility"]
	var room: String = rooms[rng.randi() % rooms.size()]
	var door_at: Vector3 = building.doors[room].pos + Vector3(0, 1.4, 0)
	match kind:
		"knock":
			_broadcast("sound", {"kind": "knock", "pos": door_at})
		"door":
			_host_apply("door:" + room, "", 0)
		"flicker":
			_broadcast("flicker", {})
		"glimpse":
			_broadcast("glimpse", {})
		"tv":
			if logic.state.power:
				_broadcast("tv", {})
		"whisper":
			_broadcast("whisper", {})

func _broadcast(kind: String, data: Dictionary) -> void:
	if online:
		net.event.rpc(kind, data)
	on_event(kind, data)

func _event_to(peer: int, kind: String, data: Dictionary) -> void:
	if peer == _my_id():
		on_event(kind, data)
	elif online and multiplayer.get_peers().has(peer):
		net.event.rpc_id(peer, kind, data)

func _on_peer_left(peer: int) -> void:
	peers.erase(peer)
	slots.erase(peer)
	if ghosts.has(peer):
		ghosts[peer].queue_free()
		ghosts.erase(peer)
		if playing and is_host:
			hud.say("A friend left.")

# ---------- everyone ----------

func apply_world(state: Dictionary) -> void:
	if loading:
		_pending = state
		return
	if not playing or state.run != logic.state.get("run"):
		_start_world(0, state)
		return
	var had_power: bool = building.powered
	logic.state = state
	building.sync(state)
	if state.power and not had_power:
		_buzz.play()
		building.flicker(1.2)
	if state.finished and hud.kind != "end":
		creature.banish()
		hud.show_end("CHAPTER 1 COMPLETE", "The recorder plays your own voice:\n\n\"Don't open 405.\"\n\nYou never recorded that. Behind you, Room 404 is no longer the only door with that number.\n\nTo be continued in Chapter 2.", is_host)
	elif state.over and hud.kind != "end":
		creature.banish()
		hud.show_end("IT KEPT YOU", "Three times was enough.", is_host)

func apply_snapshot(c: Array, others: Dictionary) -> void:
	if not playing:
		return
	creature.net_pos = c[0]
	creature.net_yaw = c[1]
	creature.visible = c[2]
	creature.mode = c[3]
	creature.awareness = c[4]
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
		var model := Assets.model("survivor")
		model.name = "Model"
		model.rotation.y = PI
		g.add_child(model)
		var anim: AnimationPlayer = model.find_child("AnimationPlayer", true, false)
		if anim:
			for a in anim.get_animation_list():
				anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		var torch := SpotLight3D.new()
		torch.name = "Torch"
		torch.position = Vector3(0, 1.35, -0.35)
		torch.spot_range = 10.0
		torch.spot_angle = 28.0
		torch.light_energy = 2.0
		g.add_child(torch)
		world.add_child(g)
		g.position = info.pos
		ghosts[peer] = g
	var n: Node3D = ghosts[peer]
	n.set_meta("to", info.pos)
	n.set_meta("yaw", info.yaw)
	n.set_meta("crouch", info.crouch)
	n.visible = info.hidden == ""
	n.get_node("Torch").visible = info.light

func _move_ghosts(delta: float) -> void:
	for peer in ghosts:
		var g: Node3D = ghosts[peer]
		var to: Vector3 = g.get_meta("to")
		var speed := Vector2(to.x - g.position.x, to.z - g.position.z).length() * 12.0
		g.position = to if g.position.distance_to(to) > 3.0 else g.position.lerp(to, 1.0 - exp(-delta * 12.0))
		g.rotation.y = lerp_angle(g.rotation.y, g.get_meta("yaw"), 1.0 - exp(-delta * 14.0))
		var anim: AnimationPlayer = g.get_node("Model").find_child("AnimationPlayer", true, false)
		if anim == null:
			continue
		var want := "crouch" if g.get_meta("crouch") else ("run" if speed > 2.6 else ("walk" if speed > 0.25 else "idle"))
		if anim.assigned_animation != want and anim.has_animation(want):
			anim.play(want, 0.2)

func on_event(kind: String, data: Dictionary) -> void:
	if not playing:
		return
	match kind:
		"say":
			hud.say(data.text)
		"sound":
			_play_at(data.kind, data.pos, 0.0)
		"voice":
			_play_local("recording", 2.0)
		"flicker":
			building.flicker(1.8)
		"tv":
			building.tv_flash()
			_play_at("buzz_burst", Vector3(5.5, 1.0, 3.6), 0.0)
		"whisper":
			# always just behind whoever hears it
			var behind := player.global_position + player.global_transform.basis.z * 1.2 + Vector3(0, 1.6, 0)
			_play_at("whisper%d" % (randi() % 3 + 1), behind, -2.0)
		"glimpse":
			_glimpse()
		"spotted":
			_play_local("sting", -4.0)
			_play_at("growl%d" % (randi() % 2 + 1), creature.position + Vector3(0, 1.8, 0), 4.0)
			_play_at("screech", creature.position + Vector3(0, 1.8, 0), 2.0)
			Settings.buzz(200)
		"grabbed":
			if player.hidden_in != "":
				building.animate_hide(player.hidden_in)
				player.leave_hide(building.hides[player.hidden_in])
			hud._close_overlays()
			player.frozen = true
			player.set_light(true)
			player.face(data.at + Vector3(0, 1.9, 0))
			_play_local("screech", 2.0)
			Settings.buzz(700)
		"caught":
			player.teleport(SPAWNS[_my_slot()], PI)
			hud.flash(Color(0.3, 0.0, 0.0, 1.0))
			if data.left > 0:
				hud.say("It caught you. %d more and it keeps you." % data.left, 5.0)

# a figure at the end of the corridor that is gone when you look twice
func _glimpse() -> void:
	var fake := Creature.new()
	fake.silent = true
	world.add_child(fake)
	var west := player.global_position.x > 12.0
	fake.position = Vector3(1.0 if west else 23.0, 0, 0)
	fake.rotation.y = -PI / 2.0 if west else PI / 2.0
	fake.visible = true
	_play_local("whisper1", -12.0)
	get_tree().create_timer(1.1).timeout.connect(func():
		if is_instance_valid(fake):
			fake.queue_free())

func _play_at(kind: String, pos: Vector3, db: float) -> void:
	var v := _voices[_voice]
	_voice = (_voice + 1) % _voices.size()
	if kind == "buzz_burst":
		kind = "buzz"
		get_tree().create_timer(2.0).timeout.connect(func():
			if v.stream == Assets.sound("buzz"):
				v.stop())
	v.stream = Assets.sound(kind)
	v.volume_db = db
	v.position = pos
	v.play()

func _play_local(kind: String, db: float) -> void:
	_local.stream = Assets.sound(kind)
	_local.volume_db = db
	_local.play()

func _physics_process(delta: float) -> void:
	if not playing or not is_host or paused() or logic.state.finished or logic.state.over:
		return
	var everyone := peers.duplicate()
	everyone[_my_id()] = _my_info()
	creature.think(delta, everyone)
	_scare -= delta
	if _scare <= 0.0:
		_scare = rng.randf_range(20.0, 40.0)
		_scare_now()
	if online:
		_send -= delta
		if _send <= 0.0 and multiplayer.get_peers().size() > 0:
			_send = 0.05
			net.snapshot.rpc([creature.position, creature.rotation.y, creature.visible, creature.mode, creature.awareness], everyone)

func _process(delta: float) -> void:
	if not playing:
		return
	if online and not is_host:
		_send -= delta
		if _send <= 0.0:
			_send = 0.05
			net.player_info.rpc_id(1, _my_info())
	_move_ghosts(delta)
	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 30.0
		Trace.mark("fps", "%d %s" % [Engine.get_frames_per_second(), Settings.QUALITY[Settings.quality]])
	var key := Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var busy := hud.overlay_open()
	player.move = Vector2.ZERO if busy else (hud.move + key)
	player.running = hud.run_on or Input.is_physical_key_pressed(KEY_SHIFT)
	player.look(hud.look_delta)
	hud.look_delta = Vector2.ZERO
	building.update_zones(player.global_position, delta)
	building.spin_reels = logic.state.finished
	building.digit_labels["406"].visible = not player.light.visible
	target = _find_target()
	if player.hidden_in != "":
		hud.verb = "LEAVE"
		hud.prompt.text = "Hidden"
	elif target == "":
		hud.verb = ""
		hud.prompt.text = ""
	else:
		var p := building.prompt(target)
		hud.verb = p[0]
		hud.prompt.text = p[1]
	hud.objective.text = logic.objective()
	hud.stamina = player.stamina
	hud.awareness = creature.awareness.get(_my_id(), 0.0) if creature.visible else 0.0
	if not busy:
		_look_timer -= delta
		if _look_timer <= 0.0:
			_look_timer = 0.15
			_look_for_numbers(0.15)
	_mood(delta)

# heartbeat, chase music, red edges and the failing torch
func _mood(delta: float) -> void:
	var near := creature.position.distance_to(player.global_position) if creature.visible else 99.0
	var dread := clampf(1.0 - (near - 2.0) / 8.0, 0.0, 1.0)
	var hunted := creature.visible and creature.mode in [Creature.Mode.CHASE, Creature.Mode.ATTACK]
	player.dread = dread
	hud.set_fear(maxf(dread * 0.6, 0.8 if hunted else 0.0))
	if hunted and not _chase.playing:
		_chase.stream = Assets.sound("chase")
		_chase.volume_db = -20.0
		_chase.play()
	if _chase.playing:
		_chase.volume_db = move_toward(_chase.volume_db, -6.0 if hunted else -45.0, delta * (40.0 if hunted else 10.0))
		if not hunted and _chase.volume_db <= -44.0:
			_chase.stop()
	_heart -= delta
	if near < 9.0 and _heart <= 0.0:
		_heart = clampf(near / 7.0, 0.45, 1.3)
		_pulse.stream = Assets.sound("heart")
		_pulse.volume_db = clampf(-near * 1.5, -20.0, 0.0)
		_pulse.play()
