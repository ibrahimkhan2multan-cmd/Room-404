# godot --headless --path . -s res://tests/test_game.gd
extends SceneTree

var fails := 0
var main: Node

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func _initialize() -> void:
	_run()

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func until(cond: Callable, max_frames: int = 900) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await physics_frame
	return false

func start() -> void:
	main.start_solo()
	await until(func(): return main.playing)
	await frames(3)
	main._scare = 1e9

# every free cell that can be walked to from the start
func reachable_cells() -> Dictionary:
	var b: Building = main.building
	var out := {b.cell_of(Building.START): true}
	var queue: Array[Vector2i] = [b.cell_of(Building.START)]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if b.grid.is_in_boundsv(n) and not out.has(n) and not b.grid.is_point_solid(n):
				out[n] = true
				queue.append(n)
	return out

func aim(p: Vector3, at: Vector3) -> void:
	var to := at - (p + Vector3(0, 1.6, 0))
	main.player.teleport(p, atan2(-to.x, -to.z))
	main.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())

# Walk the grid for a standing spot near the object, aim at it, and ask the game what is targeted.
func stand_at(id: String) -> bool:
	var b: Building = main.building
	var at: Vector3 = b.interactables[id].pos
	var spots := []
	for c in reachable_cells():
		var p := b.point_of(c)
		var d := Vector2(p.x - at.x, p.z - at.z).length()
		if d < 1.8:
			spots.append([d, p])
	spots.sort_custom(func(a, z): return a[0] < z[0])
	for s in spots:
		aim(s[1], at)
		for i in 3:
			await physics_frame
			await process_frame
			if main.target == id:
				return true
	return false

func use(id: String) -> void:
	var ok: bool = await stand_at(id)
	check(ok, "can walk to and aim at " + id)
	if ok:
		main._use()
		await frames(3)

func read(id: String) -> void:
	await use("note:" + id)
	check(main.hud.kind == "note" and main.logic.state.notes.has(id), "note %s opens and is kept" % id)
	main.hud._close_overlays()
	await frames(2)

func see(room: String) -> void:
	var b: Building = main.building
	var at: Vector3 = b.digit_labels[room].global_position
	var spots := []
	for c in reachable_cells():
		var p := b.point_of(c)
		var d := Vector2(p.x - at.x, p.z - at.z).length()
		if d > 1.0 and d < 3.5 and b.room_of(p) == room:
			spots.append([d, p])
	spots.sort_custom(func(a, z): return a[0] < z[0])
	var got := false
	for s in spots:
		aim(s[1], at)
		for i in 90:
			await process_frame
			if main.logic.state.seen.has(room):
				got = true
				break
		if got:
			break
	check(got, "number in %s is noticed by looking at it" % room)

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	# same game every run; pass "-- <number>" to try another
	var args := OS.get_cmdline_user_args()
	main.rng.seed = args[0].to_int() if args.size() > 0 else 404
	await start()
	var logic: Logic = main.logic
	var creature: Creature = main.creature
	var building: Building = main.building
	var player: Player = main.player

	print("full playthrough")
	await read("start")
	await use("door:402")
	check(logic.door_open("402"), "door 402 opens")
	await read("order")
	check(not building.available("fuse"), "fuse is hidden until the drawer opens")
	await use("drawer")
	check(logic.state.drawer, "drawer opens")
	await use("fuse")
	check(logic.state.has_fuse, "fuse taken")
	main.interact("keypad", logic.code())
	check(not logic.state.safe_open, "safe is dead without power")
	await use("door:utility")
	await use("fusebox")
	check(logic.state.cover and not logic.state.power, "fuse box cover opens")
	await use("fusebox")
	check(logic.state.fuse_in and not logic.state.power, "fuse fitted")
	await use("fusebox")
	check(logic.state.power and building.powered, "lever restores power")
	check(creature.mode != Creature.Mode.DORMANT, "creature wakes with the power")
	creature.banish()
	for room in ["403", "405", "406", "401"]:
		await use("door:" + room)
	await read("diary")
	await see("403")
	player.set_light(true)
	await frames(2)
	check(not building.digit_labels["406"].visible, "406 paint is hidden while the torch is on")
	player.set_light(false)
	await see("406")
	await read("torn")
	player.set_light(true)
	var into_405: Vector3 = building.digit_labels["405"].global_position
	aim(Vector3(16.0, 0, -5.4), into_405)
	for i in 60:
		await process_frame
	check(not logic.state.seen.has("405"), "405 number cannot be read through the painting")
	await use("painting")
	await see("405")
	await read("landlord")
	main._on_action("notes")
	await frames(2)
	check(main.hud.kind == "journal" and main.world.process_mode == Node.PROCESS_MODE_DISABLED, "journal opens and pauses solo")
	var entries: Array = main.hud.overlay.find_children("*", "GridContainer", true, false)
	entries[0].get_child(0).pressed.emit()
	await frames(2)
	check(main.hud.kind == "note" and main.paused(), "a note can be reread from the journal")
	main.hud.back()
	check(main.hud.kind == "journal", "closing it returns to the journal")
	main.hud._close_overlays()
	await frames(2)
	check(main.world.process_mode == Node.PROCESS_MODE_INHERIT, "world resumes")
	await use("keypad")
	check(main.hud.kind == "keypad", "keypad opens")
	main.hud.code_entered.emit("%03d" % ((int(logic.code()) + 1) % 1000))
	check(not logic.state.safe_open, "wrong code rejected")
	main.hud.show_keypad()
	for digit in logic.code():
		main.hud._press(digit)
	check(logic.state.safe_open, "typed code opens the safe")
	await use("key")
	check(logic.state.has_key, "key taken")
	await use("door:404")
	check(logic.state.unlocked and logic.door_open("404"), "404 unlocks")
	for id in ["hide:a", "hide:b", "hide:c", "hide:d"]:
		await use(id)
		check(player.hidden_in == id.substr(5), "inside " + id)
		player.look(Vector2(5000, 0))
		var off := absf(wrapf(player.yaw - building.hides[id.substr(5)].yaw, -PI, PI))
		check(off < 0.6, "cannot spin round inside " + id)
		main._use()
		check(player.hidden_in == "" and player.light.visible, "out of %s with the torch back" % id)
		await frames(2)
		var out: Vector3 = building.hides[id.substr(5)].exit
		check(not building.grid.is_point_solid(building.cell_of(out)), "exit of %s is clear floor" % id)
	await use("recorder")
	check(logic.state.finished, "chapter completes")
	check(main.hud.kind == "end", "ending screen shown")
	var old_run: int = logic.state.run
	main.play_again()
	await until(func(): return main.playing)
	check(main.logic.state.run != old_run and not main.logic.state.power, "play again starts a fresh game")

	print("pause, back and settings")
	await start()
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(main.hud.kind == "pause" and main.paused(), "Back button pauses")
	var at: Vector3 = main.player.global_position
	main.hud.move = Vector2(0, -1)
	await frames(20)
	check(main.player.global_position.is_equal_approx(at), "nothing moves while paused")
	main.hud.move = Vector2.ZERO
	main.hud.show_settings(main.hud.show_pause.bind("Paused."))
	Settings.quality = 0
	Settings.fps_cap = 30
	main._apply_settings()
	check(is_equal_approx(root.scaling_3d_scale, 0.6) and Engine.max_fps == 30, "graphics and frame cap apply")
	check(not main.player.light.shadow_enabled and not main.hud.vignette.visible, "Low turns off shadows and grain")
	Settings.quality = 1
	main._apply_settings()
	check(not main.player.light.shadow_enabled and main.hud.vignette.visible, "Medium keeps the grain without torch shadows")
	Settings.quality = 2
	main._apply_settings()
	check(main.player.light.shadow_enabled, "High adds torch shadows")
	Settings.sensitivity = 1.7
	Settings.save_file()
	Settings.sensitivity = 1.0
	Settings.load_file()
	check(is_equal_approx(Settings.sensitivity, 1.7), "settings are saved")
	Settings.quality = 1
	Settings.fps_cap = 60
	Settings.sensitivity = 1.0
	Settings.save_file()
	main._apply_settings()
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(main.hud.kind == "pause", "Back from settings returns to pause")
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(main.hud.kind == "" and not main.paused(), "Back again resumes")

	print("walking")
	main.player.teleport(Vector3(21, 0, -3), PI)
	at = main.player.global_position
	main.hud.move = Vector2(0, -1)
	await frames(60)
	var walked: float = main.player.global_position.z - at.z
	check(walked > 1.4, "walks (%.1f m in a second)" % walked)
	main.hud.run_on = true
	main.player.teleport(Vector3(2, 0, 0), -PI / 2.0)
	await frames(240)
	check(main.player.stamina < 0.5, "running uses stamina")
	main.hud.run_on = false
	main.hud.move = Vector2(-1, 0)
	await frames(120)
	check(absf(main.player.global_position.z) < 1.5, "walls stop the player")
	main.hud.move = Vector2.ZERO

	print("creature")
	await start()
	creature = main.creature
	logic = main.logic
	building = main.building
	player = main.player
	creature.wake(Vector3(3, 0, 0), 0.0)
	creature.visible = true
	creature.rotation.y = -PI / 2.0
	creature.timer = 100.0
	player.teleport(Vector3(12, 0, 0), PI / 2.0)
	await frames(5)
	check(creature.mode != Creature.Mode.CHASE and creature.awareness.get(1, 0.0) > 0.0, "suspicion builds before it is sure")
	check(await until(func(): return creature.mode == Creature.Mode.CHASE, 240), "then it chases")
	var before := creature.position.x
	await frames(30)
	check(creature.position.x > before + 0.8, "chase moves it towards the player")
	check(await until(func(): return creature.mode == Creature.Mode.ATTACK, 900), "reaches a player who stands still")
	await frames(2)
	check(player.frozen, "victim is held during the attack")
	main.target = "hide:a"
	main._on_action("use")
	check(player.frozen and player.hidden_in == "", "cannot slip into a wardrobe while held")
	check(await until(func(): return logic.state.catches == 1, 200), "catch is counted after the attack")
	await frames(3)
	check(not player.frozen and player.global_position.distance_to(main.SPAWNS[0]) < 0.3, "victim respawns at the stairs")

	creature.wake(Vector3(3, 0, 0), 0.0)
	creature.visible = true
	creature.rotation.y = -PI / 2.0
	creature.timer = 100.0
	player.enter_hide("a", building.hides["a"])
	await frames(30)
	check(creature.awareness.get(1, 0.0) == 0.0 and creature.mode != Creature.Mode.CHASE, "cannot see into a wardrobe")
	player.leave_hide(building.hides["a"])

	# watching someone climb in: it opens the wardrobe
	creature.wake(Vector3(5.2, 0, -3.5), 0.0)
	creature.visible = true
	creature.rotation.y = 0.0
	creature.timer = 100.0
	player.teleport(building.hides["a"].exit, 0.0)
	logic.state.doors["401"] = true
	check(await until(func(): return creature.mode == Creature.Mode.CHASE, 120), "spots you by the wardrobe")
	player.enter_hide("a", building.hides["a"])
	check(await until(func(): return creature.mode == Creature.Mode.ATTACK, 400), "drags you out if it watched you climb in")
	await frames(3)
	check(player.hidden_in == "", "you are out of the wardrobe")
	await until(func(): return logic.state.catches == 2, 200)

	creature.wake(Vector3(2, 0, 0), 0.0)
	player.teleport(Vector3(15, 0, 5), 0.0)
	await frames(3)
	check(not creature.can_see(main._my_info()), "walls block sight")
	creature.hear(Vector3(7, 0, 0), 9.0)
	check(creature.mode == Creature.Mode.INVESTIGATE, "investigates a noise")
	check(await until(func(): return creature.mode == Creature.Mode.SEARCH, 600), "searches where the noise was")
	check(await until(func(): return creature.mode == Creature.Mode.PATROL, 1500), "gives up and patrols again")

	# it opens a shut door to get through
	building.set_door("403", false)
	logic.state.doors["403"] = false
	creature.wake(Vector3(9, 0, 0), 0.0)
	creature.visible = true
	creature.mode = Creature.Mode.INVESTIGATE
	creature.goal = Vector3(9, 0, -4.5)
	creature.route = building.path(creature.position, creature.goal)
	check(await until(func(): return logic.door_open("403"), 600), "opens a shut door")
	check(await until(func(): return creature.position.z < -2.0, 600), "walks through it")

	# it must be able to get into every unlocked room
	for room in ["401", "402", "403", "405", "406", "utility", "stairs"]:
		var z := -4.0 if Building.NORTH.has(room) else 4.0
		var goal := Vector3(Building.ROOM_X[room] + 3.0, 0, z)
		var path: Array = building.path(Vector3(1, 0, 0), goal)
		check(path.size() > 0 and path[-1].distance_to(goal) < 1.2, "path into " + room)

	logic.state.catches = 2
	creature.wake(Vector3(12, 0, 0), 0.0)
	creature.visible = true
	player.teleport(Vector3(12.6, 0, 0), 0.0)
	check(await until(func(): return logic.state.over, 200), "third catch ends the game")
	await frames(3)
	check(main.hud.kind == "end", "game over screen")

	print("network edge")
	await start()
	main.creature.wake(Vector3(12, 0, 0), 0.0)
	main.creature.mode = Creature.Mode.ATTACK
	main.creature.target_peer = 99
	main.creature.timer = 0.1
	await frames(20)
	check(main.logic.state.catches == 0, "a friend leaving mid-attack is not a catch")

	print("long run")
	await start()
	main.creature.wake(Creature.RETREAT, 0.0)
	main.creature.visible = true
	logic = main.logic
	for k in 60:
		main._scare_now()
		await frames(2)
	main.player.teleport(Vector3(21, 0, -4.6), PI)
	var inside := true
	for k in 3600:
		await physics_frame
		var p: Vector3 = main.creature.position
		inside = inside and p.x >= 0.0 and p.x <= 24.0 and absf(p.z) <= 7.5
	check(inside, "a minute of wandering stays inside the floor")

	for kind in ["step1", "knock", "creak1", "slam", "pickup", "power", "deny", "beep", "screech", "whisper1", "heart", "ambience", "chase", "breathing", "buzz", "wardrobe", "paper", "recording"]:
		check(Assets.sound(kind).get_length() > 0.04, "sound " + kind)
	main.to_menu()
	check(main.hud.kind == "menu" and main.world.get_child_count() == 0, "back to menu clears the world")

	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
