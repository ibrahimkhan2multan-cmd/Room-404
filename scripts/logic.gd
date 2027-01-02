# Rules of Chapter 1. No nodes here, so it can be tested and run by the host only.
class_name Logic
extends RefCounted

const ROOMS_WITH_DIGITS := ["403", "405", "406"]
const SYMBOLS := {"403": "the MOTH", "405": "the EYE", "406": "the HAND"}
const MAX_CATCHES := 3
const NOTE_IDS := ["start", "order", "diary", "torn", "landlord"]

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
		"run": seed_value, "digits": digits, "order": order, "doors": {}, "notes": [], "seen": {},
		"drawer": false, "fuse_taken": false, "has_fuse": false, "cover": false, "fuse_in": false, "power": false,
		"painting": false, "safe_open": false, "has_key": false, "unlocked": false, "finished": false,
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
		if state.fuse_in: return "Pull the lever on the fuse box"
		if state.has_fuse: return "Fit the fuse in the utility room (south-east)"
		return "The power is out. Find a fuse"
	if not state.safe_open: return "Open the safe in 401   (numbers found: %d/3)" % state.seen.size()
	if not state.has_key and not state.unlocked: return "Take what is inside the safe"
	if not state.unlocked: return "Open Room 404"
	return "Find Mira's recorder"

func hint() -> String:
	if state.finished or state.over: return ""
	if not state.power:
		if state.fuse_in: return "The fuse is in. The lever is still up."
		if state.has_fuse: return "The fuse box is in the utility room, at the south-east end of the floor."
		if state.drawer: return "The fuse is in the open drawer in 402."
		return "Flat 402 kept spares. Look for the nightstand beside the bed."
	if not state.safe_open:
		if not state.notes.has("order"): return "A torn page in 402 says how to read the numbers."
		if not state.seen.has("403"): return "403: look at the far wall."
		if not state.seen.has("405"): return "405: something hangs where nothing should. Move the painting."
		if not state.seen.has("406"): return "406: some paint only shows when your torch is OFF."
		return "Enter the numbers on the safe in 401, in the order written on the torn page."
	if not state.has_key and not state.unlocked: return "The safe in 401 is open."
	if not state.unlocked: return "Room 404 is between 402 and 406."
	return "The recorder is on the table inside 404."

# Returns {"ok": bool, "msg": String, "sound": String}
func apply(action: String, arg: String = "") -> Dictionary:
	if state.over or state.finished:
		return _r(false, "")
	if action.begins_with("door:"):
		var id := action.substr(5)
		if id == "404" and not state.unlocked:
			if not state.has_key:
				return _r(false, "Locked. Someone on the other side tries the handle too.", "locked")
			state.unlocked = true
			state.has_key = false
			state.doors[id] = true
			return _r(true, "The brass key turns.", "creak1")
		state.doors[id] = not door_open(id)
		return _r(true, "", ("creak1" if id.to_int() % 2 else "creak2") if state.doors[id] else "slam")
	if action.begins_with("note:"):
		var note := action.substr(5)
		if not NOTE_IDS.has(note) or state.notes.has(note): return _r(false, "")
		state.notes.append(note)
		return _r(true, "")
	match action:
		"see":
			if not ROOMS_WITH_DIGITS.has(arg) or state.seen.has(arg): return _r(false, "")
			if arg == "405" and not state.painting: return _r(false, "")
			state.seen[arg] = true
			return _r(true, "%s : %d" % [SYMBOLS[arg].substr(4), state.digits[arg]])
		"drawer":
			if state.drawer: return _r(false, "")
			state.drawer = true
			return _r(true, "", "drawer")
		"fuse":
			if not state.drawer or state.fuse_taken: return _r(false, "")
			state.fuse_taken = true
			state.has_fuse = true
			return _r(true, "A ceramic fuse. Still warm.", "pickup")
		"fusebox":
			if state.power: return _r(false, "The fuse holds.")
			if not state.cover:
				state.cover = true
				return _r(true, "One slot is empty.", "drawer")
			if not state.fuse_in:
				if not state.has_fuse: return _r(false, "One slot is empty. It needs a fuse.")
				state.has_fuse = false
				state.fuse_in = true
				return _r(true, "The fuse clicks into place.", "fuse")
			state.power = true
			return _r(true, "The lights come back. Something else wakes up.", "lever")
		"painting":
			if state.painting: return _r(false, "")
			state.painting = true
			return _r(true, "The nail gives way.", "slam")
		"keypad":
			if state.safe_open: return _r(false, "")
			if not state.power: return _r(false, "The keypad is dead.")
			if arg != code(): return _r(false, "Wrong code.", "deny")
			state.safe_open = true
			return _r(true, "The safe clicks open.", "safe")
		"key":
			if not state.safe_open or state.has_key or state.unlocked: return _r(false, "")
			state.has_key = true
			return _r(true, "A brass key tagged 404.", "pickup")
		"recorder":
			if not state.unlocked: return _r(false, "")
			state.finished = true
			return _r(true, "", "recording")
	return _r(false, "")

func caught() -> void:
	state.catches += 1
	if state.catches >= MAX_CATCHES:
		state.over = true

func _r(ok: bool, msg: String, sound: String = "") -> Dictionary:
	return {"ok": ok, "msg": msg, "sound": sound}
