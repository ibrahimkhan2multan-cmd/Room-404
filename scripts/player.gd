class_name Player
extends CharacterBody3D

signal noise(radius: float)
signal step

const TORCH := 3.2

var yaw := 0.0
var pitch := 0.0
var move := Vector2.ZERO
var running := false
var crouching := false
var hidden_in := ""
var frozen := false
var stamina := 1.0
var exhausted := false
var light_on := true
var dread := 0.0        # 0..1, how close the thing is
var camera := Camera3D.new()
var light := SpotLight3D.new()
var _shape := CollisionShape3D.new()
var _bob := 0.0
var _eye := 1.6
var _hide_yaw := 0.0
var _facing := false
var _face := Vector3.ZERO
var _sway := Vector2.ZERO

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.7
	_shape.shape = cap
	_shape.position.y = 0.85
	add_child(_shape)
	camera.fov = 72.0
	camera.near = 0.05
	camera.far = 40.0
	camera.position.y = _eye
	add_child(camera)
	light.position = Vector3(0.18, -0.15, 0.05)
	light.spot_range = 14.0
	light.spot_angle = 31.0
	light.spot_attenuation = 1.2
	light.spot_angle_attenuation = 0.8
	light.light_energy = TORCH
	light.light_color = Color(1.0, 0.95, 0.82)
	light.shadow_enabled = true
	camera.add_child(light)
	camera.make_current()

func look(delta_px: Vector2) -> void:
	if frozen:
		return
	var k := 0.0042 * Settings.sensitivity
	yaw -= delta_px.x * k
	pitch = clampf(pitch - delta_px.y * k, -1.35, 1.35)
	if hidden_in != "":
		# only what the louvres let you see
		yaw = _hide_yaw + clampf(wrapf(yaw - _hide_yaw, -PI, PI), -0.55, 0.55)
		pitch = clampf(pitch, -0.35, 0.35)
	_sway += delta_px * 0.0009

func set_light(on: bool) -> void:
	light_on = on
	light.visible = on and hidden_in == ""

# turn the head towards something, whether the player likes it or not
func face(point: Vector3) -> void:
	_facing = true
	_face = point

func teleport(pos: Vector3, facing: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	yaw = facing
	pitch = 0.0
	frozen = false
	_facing = false
	rotation.y = yaw
	camera.rotation.x = 0.0

func enter_hide(id: String, spot: Dictionary) -> void:
	hidden_in = id
	_hide_yaw = spot.yaw
	_shape.disabled = true
	teleport(spot.inside, spot.yaw)
	light.visible = false

func leave_hide(spot: Dictionary) -> void:
	hidden_in = ""
	teleport(spot.exit, yaw)
	light.visible = light_on
	_shape.disabled = false

func _physics_process(delta: float) -> void:
	if _facing:
		var to := _face - camera.global_position
		yaw = lerp_angle(yaw, atan2(-to.x, -to.z), 1.0 - exp(-delta * 12.0))
		pitch = lerpf(pitch, atan2(to.y, Vector2(to.x, to.z).length()), 1.0 - exp(-delta * 12.0))
	rotation.y = yaw
	camera.rotation.x = pitch
	_eye = lerpf(_eye, 1.0 if crouching else 1.6, minf(1.0, delta * 9.0))
	camera.position.y = _eye
	# the torch trails the head a little and stutters when it is near
	_sway = _sway.lerp(Vector2.ZERO, 1.0 - exp(-delta * 9.0))
	light.rotation = Vector3(clampf(_sway.y, -0.08, 0.08), clampf(_sway.x, -0.1, 0.1), 0)
	var flick := 1.0
	if dread > 0.45 and randf() < dread * 0.12:
		flick = randf_range(0.15, 0.7)
	light.light_energy = TORCH * flick
	if frozen or hidden_in != "":
		velocity = Vector3.ZERO
		stamina = minf(1.0, stamina + delta * 0.14)
		return
	var input := move.limit_length(1.0)
	var sprint := running and not crouching and not exhausted and input.length() > 0.5
	stamina = clampf(stamina + delta * (-0.2 if sprint else 0.14), 0.0, 1.0)
	if stamina <= 0.0:
		exhausted = true
	elif stamina > 0.35:
		exhausted = false
	var speed := 1.1 if crouching else (3.6 if sprint else 2.0)
	var wanted := (Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)) * speed
	velocity = velocity.lerp(Vector3(wanted.x, 0, wanted.z), 1.0 - exp(-delta * 11.0))
	move_and_slide()
	global_position.y = 0.0
	var moved := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	if moved > 0.3:
		var before := floori(_bob / PI)
		_bob += delta * moved * 3.0
		camera.position.y += sin(_bob * 2.0) * 0.022
		if floori(_bob / PI) != before:
			step.emit()
			noise.emit(0.8 if crouching else (9.0 if sprint else 3.5))
