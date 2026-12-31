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

func _host() -> void:
	main.start_host()
	check(main.playing and main.online, "host started")
	main._scare = 1e9
	check(await until(func(): return main.peers.size() == 1), "host receives the friend's position")
	main.interact("door:401")
	check(await until(func(): return main.logic.door_open("402")), "friend's door request applied on host")
	check(not main.logic.state.has_key and not main.logic.state.safe_open, "request from across the floor was refused")
	main._host_apply("fuse", "", 1)
	main._host_apply("fusebox", "", 1)
	check(await until(func(): return main.peers.is_empty()), "host notices the friend leaving")

func _join() -> void:
	main.net.search()
	var found := []
	main.net.found.connect(func(ip, _l): found.append(ip))
	print("  info discovery broadcast received: ", await until(func(): return not found.is_empty(), 4.0))
	main.net.stop_search()
	main.start_join("127.0.0.1")
	check(await until(func(): return main.playing), "joined and received the world")
	check(await until(func(): return main.logic.door_open("401")), "sees the door the host opened")
	check(await until(func(): return main.ghosts.has(1)), "sees the host's avatar")
	# walk up to 402 and open it, and also try to cheat from here
	main.player.teleport(Vector3(3, 0, 0.3), PI)
	await create_timer(0.5).timeout
	main.interact("key")
	main.interact("door:402")
	check(await until(func(): return main.logic.door_open("402")), "own door request comes back")
	check(await until(func(): return main.logic.state.power), "power state synced")
	check(await until(func(): return main.building.lamps[0].visible), "lights on for the friend")
	check(await until(func(): return main.creature.visible, 25.0), "creature is visible to the friend")
	var p: Vector3 = main.creature.position
	check(await until(func(): return main.creature.position.distance_to(p) > 0.5), "creature movement is synced")
	main.to_menu()
