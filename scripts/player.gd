class_name Player
extends CharacterBody3D

signal noise(radius: float)
signal step

var yaw := 0.0
var pitch := 0.0
var move := Vector2.ZERO
var running := false
var crouching := false
var hidden_in := ""
var frozen := false
var stamina := 1.0
var sensitivity := 1.0
var camera := Camera3D.new()
var light := SpotLight3D.new()
var _shape := CollisionShape3D.new()
var _bob := 0.0
var _eye := 1.6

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
	camera.position.y = _eye
	add_child(camera)
	light.position = Vector3(0.18, -0.15, 0.05)
	light.spot_range = 14.0
	light.spot_angle = 30.0
	light.spot_attenuation = 1.3
	light.light_energy = 3.2
	light.light_color = Color(1.0, 0.95, 0.82)
	light.shadow_enabled = true
	camera.add_child(light)
	camera.make_current()

func look(delta_px: Vector2) -> void:
	yaw -= delta_px.x * 0.0042 * sensitivity
	pitch = clampf(pitch - delta_px.y * 0.0042 * sensitivity, -1.35, 1.35)

func teleport(pos: Vector3, facing: float) -> void:
	global_position = pos
	velocity = Vector3.ZERO
	yaw = facing
	pitch = 0.0
	rotation.y = yaw
	camera.rotation.x = 0.0

func enter_hide(id: String, spot: Dictionary) -> void:
	hidden_in = id
	_shape.disabled = true
	teleport(spot.inside, spot.yaw)
	light.visible = false

func leave_hide(spot: Dictionary) -> void:
	hidden_in = ""
	teleport(spot.exit, yaw)
	_shape.disabled = false

func _physics_process(delta: float) -> void:
	rotation.y = yaw
	camera.rotation.x = pitch
	_eye = lerpf(_eye, 1.0 if crouching else 1.6, minf(1.0, delta * 9.0))
	camera.position.y = _eye
	if frozen or hidden_in != "":
		return
	var input := move.limit_length(1.0)
	var sprint := running and not crouching and input.length() > 0.5 and stamina > 0.05
	stamina = clampf(stamina + delta * (-0.22 if sprint else 0.12), 0.0, 1.0)
	var speed := 1.1 if crouching else (3.6 if sprint else 2.0)
	var dir := (Basis(Vector3.UP, yaw) * Vector3(input.x, 0, input.y)) * speed
	velocity = Vector3(dir.x, 0, dir.z)
	move_and_slide()
	global_position.y = 0.0
	var moved := Vector2(velocity.x, velocity.z).length()
	if moved > 0.2:
		var before := floori(_bob / PI)
		_bob += delta * moved * 3.2
		camera.position.y += sin(_bob * 2.0) * 0.025
		if floori(_bob / PI) != before:
			step.emit()
			noise.emit(0.8 if crouching else (9.0 if sprint else 3.5))
