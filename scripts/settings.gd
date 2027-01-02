# Player preferences, kept on the phone between runs.
class_name Settings
extends RefCounted

const PATH := "user://settings.cfg"
const QUALITY := ["Low", "Medium", "High"]
const SCALE := [0.6, 0.75, 1.0]

static var sensitivity := 1.0
static var volume := 0.9
static var quality := 1
static var fps_cap := 60
static var show_fps := false
static var vibrate := true

static func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(PATH) != OK:
		return
	sensitivity = clampf(c.get_value("s", "sensitivity", sensitivity), 0.3, 2.5)
	volume = clampf(c.get_value("s", "volume", volume), 0.0, 1.0)
	quality = clampi(c.get_value("s", "quality", quality), 0, 2)
	fps_cap = 30 if c.get_value("s", "fps_cap", fps_cap) == 30 else 60
	show_fps = c.get_value("s", "show_fps", show_fps)
	vibrate = c.get_value("s", "vibrate", vibrate)

static func save_file() -> void:
	var c := ConfigFile.new()
	for key in ["sensitivity", "volume", "quality", "fps_cap", "show_fps", "vibrate"]:
		c.set_value("s", key, {"sensitivity": sensitivity, "volume": volume, "quality": quality,
			"fps_cap": fps_cap, "show_fps": show_fps, "vibrate": vibrate}[key])
	c.save(PATH)

static func apply(viewport: Viewport) -> void:
	viewport.scaling_3d_scale = SCALE[quality]
	Engine.max_fps = fps_cap
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))

static func buzz(ms: int) -> void:
	if vibrate:
		Input.vibrate_handheld(ms)
