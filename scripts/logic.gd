# Rules of Chapter 1. No nodes here, so it can be tested and run by the host only.
class_name Logic
extends RefCounted

const ROOMS_WITH_DIGITS := ["403", "405", "406"]
const SYMBOLS := {"403": "the MOTH", "405": "the EYE", "406": "the HAND"}
const MAX_CATCHES := 3

var state := {}

func new_game(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var digits := {}
	for room in ROOMS_WITH_DIGITS:
		digits[room] = rng.randi_range(0, 9)
	var order: Array = ROOMS_WITH_DIGITS.duplicate()
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = order[i]
		order[i] = order[j]
		order[j] = t
	state = {
		"digits": digits, "order": order, "doors": {},
		"has_fuse": false, "power": false, "safe_open": false,
		"has_key": false, "unlocked": false, "finished": false,
		"catches": 0, "over": false,
	}

func code() -> String:
	var s := ""
	for room in state.order:
		s += str(state.digits[room])
	return s

func door_open(id: String) -> bool:
	return state.doors.get(id, false)

func objective() -> String:
	if state.finished: return "Chapter 1 complete"
	if state.over: return "It has you"
	if not state.power:
		if state.has_fuse: return "Fit the fuse in the utility room (south-east)"
		return "The power is out. Find a fuse"
	if not state.safe_open: return "Open the safe in 401"
	if not state.has_key: return "Take what is inside the safe"
	if not state.unlocked: return "Open Room 404"
	return "Find Mira's recorder"

# Returns {"ok": bool, "msg": String, "sound": String}
func apply(action: String, arg: String = "") -> Dictionary:
	if state.over or state.finished:
		return _r(false, "")
	if action.begins_with("door:"):
		var id := action.substr(5)
		if id == "404" and not state.unlocked:
			if not state.has_key:
				return _r(false, "Locked. Someone on the other side tries the handle too.", "knock")
			state.unlocked = true
			state.doors[id] = true
			return _r(true, "The brass key turns.", "creak")
		state.doors[id] = not door_open(id)
		return _r(true, "", "creak" if state.doors[id] else "slam")
	match action:
		"fuse":
			if state.has_fuse or state.power: return _r(false, "")
			state.has_fuse = true
			return _r(true, "A ceramic fuse. Still warm.", "pickup")
		"fusebox":
			if state.power: return _r(false, "The fuse holds.")
			if not state.has_fuse: return _r(false, "One slot is empty. It needs a fuse.")
			state.has_fuse = false
			state.power = true
			return _r(true, "The lights come back. Something else wakes up.", "power")
		"keypad":
			if state.safe_open: return _r(false, "")
			if not state.power: return _r(false, "The keypad is dead.")
			if arg != code(): return _r(false, "Wrong code.", "deny")
			state.safe_open = true
			return _r(true, "The safe clicks open.", "beep")
		"key":
			if not state.safe_open or state.has_key or state.unlocked: return _r(false, "")
			state.has_key = true
			return _r(true, "A brass key tagged 404.", "pickup")
		"recorder":
			if not state.unlocked: return _r(false, "")
			state.finished = true
			return _r(true, "", "static")
	return _r(false, "")

func caught() -> void:
	state.catches += 1
	if state.catches >= MAX_CATCHES:
		state.over = true

func _r(ok: bool, msg: String, sound: String = "") -> Dictionary:
	return {"ok": ok, "msg": msg, "sound": sound}
