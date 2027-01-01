# Every texture and sound is generated at start-up; the repository ships no third-party assets.
class_name Assets
extends RefCounted

const RATE := 22050
static var _mats := {}
static var _sounds := {}

static func material(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var size := 256
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	var height := Image.create(size, size, false, Image.FORMAT_L8)
	var noise := FastNoiseLite.new()
	noise.seed = hash(kind)
	noise.frequency = 0.02
	var fine := FastNoiseLite.new()
	fine.seed = hash(kind) + 1
	fine.frequency = 0.25
	var rough := 0.85
	var metal := 0.0
	var scale := 0.5
	for y in size:
		for x in size:
			var n := noise.get_noise_2d(x, y)
			var f := fine.get_noise_2d(x, y)
			var c := Color.GRAY
			var h := 0.5 + f * 0.15
			match kind:
				"wallpaper":
					var stripe := 1.0 if (x % 64) < 6 else 0.0
					c = Color(0.36, 0.33, 0.26).lerp(Color(0.25, 0.23, 0.18), stripe)
					c = c.lerp(Color(0.16, 0.10, 0.05), clampf(n * 1.8 - 0.25, 0.0, 0.8))
				"corridor":
					c = Color(0.24, 0.30, 0.27).lerp(Color(0.12, 0.11, 0.09), clampf(n * 2.0, 0.0, 0.85))
					h += clampf(n, 0.0, 1.0) * 0.3
				"wood":
					var plank := x / 51
					var grain := noise.get_noise_2d(x * 6.0, y * 0.4 + plank * 97.0)
					c = Color(0.23, 0.14, 0.08) * (1.0 + grain * 0.5 + float(plank % 3) * 0.08)
					h = 0.55 + grain * 0.2
					if x % 51 < 2 or (y + plank * 83) % 256 < 2:
						c = Color(0.03, 0.02, 0.01)
						h = 0.1
					rough = 0.6
				"plaster":
					c = Color(0.38, 0.37, 0.34).lerp(Color(0.19, 0.16, 0.10), clampf(n * 1.6 - 0.1, 0.0, 0.9))
				"door":
					var g := noise.get_noise_2d(x * 5.0, y * 0.3)
					c = Color(0.20, 0.08, 0.06) * (1.0 + g * 0.45 + f * 0.2)
					rough = 0.5
				"furniture":
					var g2 := noise.get_noise_2d(x * 0.4, y * 6.0)
					c = Color(0.16, 0.10, 0.06) * (1.0 + g2 * 0.6)
					rough = 0.55
				"fabric":
					c = Color(0.30, 0.27, 0.25) * (1.0 + f * 0.3)
					c = c.lerp(Color(0.20, 0.05, 0.03), clampf(n * 2.2 - 0.6, 0.0, 0.9))
					rough = 1.0
				"metal":
					c = Color(0.22, 0.23, 0.24).lerp(Color(0.28, 0.13, 0.05), clampf(n * 2.0, 0.0, 1.0))
					rough = 0.45
					metal = 0.7
			img.set_pixel(x, y, c)
			height.set_pixel(x, y, Color(h, h, h))
	img.generate_mipmaps()
	height.convert(Image.FORMAT_RGBA8)
	height.bump_map_to_normal_map(3.0)
	height.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.normal_enabled = true
	m.normal_texture = ImageTexture.create_from_image(height)
	m.roughness = rough
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_world_triplanar = kind != "door"
	m.uv1_scale = Vector3(scale, scale, scale)
	_mats[kind] = m
	return m

static func flat(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m

static func sound(kind: String) -> AudioStreamWAV:
	if _sounds.has(kind):
		return _sounds[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	var lengths := {"step": 0.16, "knock": 1.1, "creak": 0.9, "slam": 0.6, "pickup": 0.25, "power": 1.6,
		"deny": 0.3, "beep": 0.2, "static": 2.5, "screech": 1.3, "whisper": 2.2, "heart": 0.8, "drone": 8.0}
	var length: float = lengths.get(kind, 0.3)
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var w := rng.randf_range(-1.0, 1.0)
		var v := 0.0
		match kind:
			"step":
				low += (w - low) * 0.12
				v = low * exp(-t * 30.0) * 1.6
			"knock":
				for k in 3:
					var d := t - k * 0.32
					if d >= 0.0:
						v += (sin(TAU * 95.0 * d) + w * 0.3) * exp(-d * 28.0) * 0.8
			"creak":
				phase += (70.0 + 45.0 * sin(t * 7.0) + 30.0 * t) / RATE
				v = (fmod(phase, 1.0) - 0.5) * (0.35 + 0.3 * w) * sin(PI * t / length)
			"slam":
				low += (w - low) * 0.3
				v = (low + sin(TAU * 60.0 * t)) * exp(-t * 11.0) * 0.8
			"pickup":
				v = sin(TAU * (500.0 + 900.0 * t) * t) * exp(-t * 14.0) * 0.5
			"power":
				v = (sin(TAU * 100.0 * t) * 0.5 + sin(TAU * 200.0 * t) * 0.2 + w * exp(-t * 9.0)) * minf(1.0, t * 3.0) * exp(-t * 1.2)
			"deny":
				v = signf(sin(TAU * 130.0 * t)) * 0.3
			"beep":
				v = sin(TAU * 1100.0 * t) * 0.35
			"static":
				low += (w - low) * 0.5
				v = (w - low) * (0.3 + 0.25 * sin(t * 23.0)) + sin(TAU * 440.0 * t) * 0.04
			"screech":
				phase += (380.0 + 700.0 * t + 90.0 * sin(t * 55.0)) / RATE
				v = ((fmod(phase, 1.0) - 0.5) * 1.4 + w * 0.35) * minf(1.0, t * 20.0) * (1.0 - t / length)
			"whisper":
				low += (w - low) * 0.35
				v = (w - low) * maxf(0.0, sin(t * 11.0) * sin(t * 3.7)) * 0.7 * sin(PI * t / length)
			"heart":
				for d2 in [t, t - 0.22]:
					if d2 >= 0.0:
						v += sin(TAU * 52.0 * d2) * exp(-d2 * 22.0)
			"drone":
				low += (w - low) * 0.008
				# whole cycles per loop, so the seam is silent
				v = sin(TAU * 41.0 * t) * 0.16 + sin(TAU * 41.5 * t) * 0.14 + sin(TAU * 61.0 * t) * 0.05 + low * 0.7 * sin(PI * t / length)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	if kind == "drone":
		# The mixer reads a few samples beyond loop_end. Without real samples there
		# Android crashed on the audio thread the first time the loop wrapped.
		data.append_array(data.slice(0, 128))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	if kind == "drone":
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = count
	_sounds[kind] = s
	return s
