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

# Walk the grid for a standing spot near the object, aim at it, and ask the game what is targeted.
func stand_at(id: String) -> bool:
	var b: Building = main.building
	var item: Dictionary = b.interactables[id]
	var reachable := {}
	var queue: Array[Vector2i] = [b.cell_of(Building.START)]
	reachable[queue[0]] = true
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if b.grid.is_in_boundsv(n) and not reachable.has(n) and not b.grid.is_point_solid(n):
				reachable[n] = true
				queue.append(n)
	var spots := []
	for c in reachable:
		var p := b.point_of(c)
		var d := Vector2(p.x - item.pos.x, p.z - item.pos.z).length()
		if d < 1.8:
			spots.append([d, p])
	spots.sort_custom(func(a, z): return a[0] < z[0])
	for s in spots:
		var p: Vector3 = s[1]
		var to: Vector3 = item.pos - (p + Vector3(0, 1.6, 0))
		main.player.teleport(p, atan2(-to.x, -to.z))
		main.player.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await frames(3)
		if main.target == id:
			return true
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

func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	main.start_solo()
	await frames(3)
	var logic: Logic = main.logic
	var creature: Creature = main.creature
	main._scare = 1e9

	print("full playthrough")
	await use("note:start")
	main.hud._close_overlays()
	await use("door:402")
	check(logic.door_open("402"), "door 402 opens")
	await use("note:order")
	main.hud._close_overlays()
	await use("fuse")
	check(logic.state.has_fuse, "fuse taken")
	main.interact("keypad", logic.code())
	check(not logic.state.safe_open, "safe is dead without power")
	await use("door:utility")
	await use("fusebox")
	check(logic.state.power, "power restored")
	check(creature.mode != Creature.Mode.DORMANT, "creature wakes with the power")
	creature.banish()
	for room in ["403", "405", "406", "401"]:
		await use("door:" + room)
	await use("note:diary")
	main.hud._close_overlays()
	await use("keypad")
	check(main.hud.keypad != null, "keypad opens")
	main.hud.code_entered.emit("%03d" % ((int(logic.code()) + 1) % 1000))
	check(not logic.state.safe_open, "wrong code rejected")
	for digit in logic.code():
		main.hud.show_keypad() if main.hud.keypad == null else null
		main.hud._press(digit)
	check(logic.state.safe_open, "typed code opens the safe")
	await use("key")
	check(logic.state.has_key, "key taken")
	await use("door:404")
	check(logic.state.unlocked and logic.door_open("404"), "404 unlocks")
	for id in ["hide:a", "hide:b", "hide:c", "hide:d"]:
		await use(id)
		check(main.player.hidden_in == id.substr(5), "inside " + id)
		main._use()
		check(main.player.hidden_in == "", "out of " + id)
		await frames(2)
	await use("recorder")
	check(logic.state.finished, "chapter completes")
	check(main.hud.end_screen != null, "ending screen shown")

	print("creature")
	main.start_solo()
	await frames(3)
	creature = main.creature
	logic = main.logic
	main._scare = 1e9
	var player: Player = main.player
	creature.wake(Vector3(3, 0, 0), 0.0)
	creature.visible = true
	creature.rotation.y = -PI / 2.0
	player.teleport(Vector3(12, 0, 0), PI / 2.0)
	await frames(4)
	check(creature.mode == Creature.Mode.CHASE, "sees a player down the corridor")
	var before := creature.position.x
	await frames(30)
	check(creature.position.x > before + 0.8, "chases")
	for i in 600:
		if logic.state.catches > 0:
			break
		await physics_frame
	check(logic.state.catches == 1, "catches a player who stands still")
	await frames(3)
	check(player.global_position.distance_to(main.SPAWNS[0]) < 0.3, "victim respawns at the stairs")

	creature.wake(Vector3(3, 0, 0), 0.0)
	creature.rotation.y = -PI / 2.0
	player.enter_hide("a", main.building.hides["a"])
	await frames(10)
	check(creature.mode != Creature.Mode.CHASE, "cannot see into a wardrobe")
	player.leave_hide(main.building.hides["a"])

	creature.wake(Vector3(2, 0, 0), 0.0)
	player.teleport(Vector3(15, 0, 5), 0.0)
	await frames(3)
	check(not creature.can_see(main._my_info()), "walls block sight")
	creature.hear(Vector3(9, 0, 0), 9.0)
	check(creature.mode == Creature.Mode.INVESTIGATE, "investigates a noise")

	# it must be able to get into every unlocked room
	for room in ["401", "402", "403", "405", "406", "utility"]:
		var z := -4.0 if Building.NORTH.has(room) else 4.0
		var goal := Vector3(Building.ROOM_X[room] + 3.0, 0, z)
		var path: Array = main.building.path(Vector3(1, 0, 0), goal)
		check(path.size() > 0 and path[-1].distance_to(goal) < 1.0, "path into " + room)

	logic.state.catches = 2
	creature.wake(Vector3(12, 0, 0), 0.0)
	creature.visible = true
	player.teleport(Vector3(12.6, 0, 0), 0.0)
	await frames(30)
	check(logic.state.over, "third catch ends the game")

	for kind in ["step", "knock", "creak", "slam", "pickup", "power", "deny", "beep", "static", "screech", "whisper", "heart", "drone"]:
		check(Assets.sound(kind).data.size() > 1000, "sound " + kind)
	main._glimpse()
	for k in 40:
		main._scare_now()
		await physics_frame

	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
