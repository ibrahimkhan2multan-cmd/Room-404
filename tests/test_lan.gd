# Two real processes over localhost: run with "-- host" and "-- join".
extends SceneTree

var fails := 0
var main: Node

func check(ok: bool, what: String) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1

func until(cond: Callable, seconds: float = 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return false

func wait(seconds: float) -> void:
	await create_timer(seconds).timeout

func _initialize() -> void:
	_run()

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.name = "Main"
	root.add_child(main)
	await process_frame
	if OS.get_cmdline_user_args()[0] == "host":
		await _host()
	else:
		await _join()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)

# both sides step through the same numbered scenes; doors are the signals between them
func _host() -> void:
	main.start_host()
	check(await until(func(): return main.playing and main.online), "host started")
	main._scare = 1e9
	check(await until(func(): return main.peers.size() == 1), "host receives the friend's position")
	var friend: int = main.peers.keys()[0]
	check(main.ghosts.has(friend), "host sees the friend's avatar")
	check(main.slots.get(friend) == 1, "friend is given their own starting spot")
	main.hud.show_pause("test")
	check(not main.paused() and main.world.process_mode == Node.PROCESS_MODE_INHERIT, "a Wi-Fi game does not pause")
	main.hud._close_overlays()

	main.interact("door:401")
	check(await until(func(): return main.logic.door_open("402")), "friend's door request applied on host")
	check(not main.logic.state.has_key and not main.logic.state.safe_open, "request from across the floor was refused")
	check(not main.logic.state.seen.has("403"), "a number cannot be read from the corridor")

	# power on, then let the friend see the creature move
	main.logic.state.drawer = true
	main._host_apply("fuse", "", 1)
	for i in 3:
		main._host_apply("fusebox", "", 1)
	check(main.logic.state.power, "host restores power")
	main.creature.wake(Vector3(4, 0, 0), 0.0)
	main.creature.visible = true
	main.creature.rotation.y = PI / 2.0
	main.creature.mode = Creature.Mode.PATROL
	check(await until(func(): return main.logic.door_open("405")), "friend is ready for the attack")
	main.creature.wake(main.peers[friend].pos + Vector3(0.8, 0, 0), 0.0)
	main.creature.visible = true
	main.creature.rotation.y = PI / 2.0
	check(await until(func(): return main.logic.state.catches == 1), "creature attacks the friend")
	main.creature.banish()
	check(await until(func(): return main.logic.door_open("406")), "friend reports back")

	main.play_again()
	check(await until(func(): return main.playing and not main.logic.state.power), "host restarts")
	main._scare = 1e9
	check(await until(func(): return main.logic.door_open("403"), 25.0), "friend follows into the new game")
	check(await until(func(): return main.peers.is_empty()), "host notices the friend leaving")
	check(main.ghosts.is_empty() and main.slots.is_empty(), "their avatar and spot are freed")

func _join() -> void:
	var found := []
	main.net.found.connect(func(ip, _l): found.append(ip))
	main.net.search()
	print("  info discovery answered: ", await until(func(): return not found.is_empty(), 5.0))
	main.net.stop_search()
	main.start_join("127.0.0.1")
	check(await until(func(): return main.playing), "joined and received the world")
	check(main.player.global_position.distance_to(main.SPAWNS[1]) < 0.3, "starts in the second spot")
	check(await until(func(): return main.logic.door_open("401")), "sees the door the host opened")
	check(await until(func(): return main.ghosts.has(1)), "sees the host's avatar")
	# walk up to 402 and open it, and also try to cheat from here
	main.player.teleport(Vector3(3, 0, 0.3), PI)
	await wait(0.5)
	main.interact("key")
	main.interact("see", "403")
	main.interact("door:402")
	check(await until(func(): return main.logic.door_open("402")), "own door request comes back")
	check(await until(func(): return main.logic.state.power), "power state synced")
	check(await until(func(): return main.building.lamps[0].light.visible), "lights on for the friend")
	check(await until(func(): return main.creature.visible, 25.0), "creature is visible to the friend")

	# stand next to the shut door of 405 and open it: "ready"
	main.player.teleport(Vector3(15, 0, -0.4), 0.0)
	await wait(0.5)
	main.interact("door:405")
	check(await until(func(): return main.player.frozen), "friend is grabbed on their own screen")
	check(await until(func(): return main.logic.state.catches == 1 and not main.player.frozen), "then released at the stairs")
	await wait(0.2)
	check(main.player.global_position.distance_to(main.SPAWNS[1]) < 0.3, "back at their own spot")
	main.player.teleport(Vector3(15, 0, 0.4), PI)
	await wait(0.5)
	main.interact("door:406")

	check(await until(func(): return main.playing and not main.logic.state.power, 25.0), "follows the host into a new game")
	await wait(0.5)
	main.player.teleport(Vector3(9, 0, -0.4), 0.0)
	await wait(0.5)
	main.interact("door:403")
	check(await until(func(): return main.logic.door_open("403")), "can act in the new game")
	await wait(0.5)
	main.to_menu()
