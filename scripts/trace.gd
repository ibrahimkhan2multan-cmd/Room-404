# Breadcrumbs on disk, so a crash on a phone with no computer attached still leaves a report.
class_name Trace
extends RefCounted

const PATH := "user://trace.log"
# a session that stops on one of these lines ended normally
const CLEAN := ["menu", "background", "quit"]

static var previous := ""   # report from a run that died, or ""
static var _lines := PackedStringArray()

static func boot() -> void:
	previous = ""
	if FileAccess.file_exists(PATH):
		var old := FileAccess.get_file_as_string(PATH).strip_edges().split("\n")
		var last := old[old.size() - 1].get_slice(" ", 1)
		if not CLEAN.has(last):
			previous = "\n".join(old)
	_lines = PackedStringArray()
	mark("boot", "%s | %s | Android/OS %s | GPU %s | %s | v%s" % [
		OS.get_model_name(), OS.get_name(), OS.get_version(),
		RenderingServer.get_video_adapter_name(),
		ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile" if OS.has_feature("mobile") else "rendering/renderer/rendering_method"),
		ProjectSettings.get_setting("application/config/version")])

static func mark(stage: String, detail: String = "") -> void:
	var line := "%.1f %s %s" % [Time.get_ticks_msec() / 1000.0, stage, detail]
	_lines.append(line.strip_edges())
	if _lines.size() > 60:
		_lines.remove_at(1)
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_lines))
		f.close()
	print("TRACE ", line)
