# camiel_controller.gd
# Camiel's 3D movement controller: InputMap-driven walking and jumping
# (D-07), camera-relative and turn-and-walk steering models (D-11 playtest
# switch), a follow camera with a stable heading, and a
# soft fall-and-return to the last safe spot (D-06).
extends CharacterBody3D

signal returned_to_safe_spot(position: Vector3)
signal jumped

enum SteeringMode { CAMERA_RELATIVE, TURN_AND_WALK }

# Camera-relative is the shipped steering mode: the stick direction is the
# direction Camiel goes, which is what a five-year-old expects from a pad.
# Turn-and-walk stays available behind --steering=turn_and_walk because it is
# easier for a child who steers with two hands on a keyboard, but it is not the
# default. probe_camiel_movement.gd's steering_default case pins this value, so
# it cannot drift back silently -- it already did once.
@export var steering_mode: SteeringMode = SteeringMode.CAMERA_RELATIVE
@export var walk_speed := 2.5
@export var acceleration := 12.0
@export var deceleration := 16.0
@export var jump_velocity := 4.5
@export var turn_to_face_speed := 10.0
@export var turn_speed := 2.2
@export var max_fall_speed := 30.0
@export var safe_spot_margin := 0.75
@export var safe_spot_sample_interval := 0.2

@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var _return_sound: AudioStreamPlayer = $ReturnSound

## The facing the player is steering toward; the visual turns the eyes to it.
var steer_yaw := 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _camera_heading := 0.0
var _last_safe_position: Vector3
var _safe_spot_timer := 0.0
var _is_returning := false
var _touch_controls: Control
## Mud slows Camiel down for a while (slow_down); a shake holds him still.
var _slow_factor := 1.0
var _slow_timer := 0.0
var _hold_timer := 0.0


func _ready() -> void:
	add_to_group("player")
	_spring_arm.add_excluded_object(get_rid())
	_camera_heading = global_rotation.y
	steer_yaw = rotation.y
	_last_safe_position = global_position
	apply_steering_arguments(OS.get_cmdline_user_args())
	_return_sound.stream = _build_return_tone()
	_update_camera()
	ScreenLayout.layout_changed.connect(_frame_camera)
	_frame_camera(ScreenLayout.portrait)
	# Frame the spawn before the spring arm's first physics tick.
	_camera.position.z = _spring_arm.spring_length
	reset_physics_interpolation()
	var touch_layer := CanvasLayer.new()
	touch_layer.name = "TouchLayer"
	touch_layer.layer = 5
	add_child(touch_layer)
	_touch_controls = preload("res://scripts/ui/touch_controller.gd").new()
	_touch_controls.name = "TouchControls"
	touch_layer.add_child(_touch_controls)


func _process(_delta: float) -> void:
	# Win panels disable player physics without pausing the scene tree.
	_touch_controls.visible = _touch_controls.available and is_physics_processing()


func has_touch_controls() -> bool:
	return _touch_controls.available


func show_touch_hints(walk: bool, jump: bool) -> void:
	if has_touch_controls():
		_touch_controls.set_hints(walk, jump)


## Walks at factor times the normal speed for the given seconds (mud).
func slow_down(factor: float, seconds: float) -> void:
	_slow_factor = clampf(factor, 0.1, 1.0)
	_slow_timer = maxf(_slow_timer, seconds)


func is_slowed() -> bool:
	return _slow_timer > 0.0


## Ignores movement and jump input for the given seconds (a shake-off).
func hold_still(seconds: float) -> void:
	_hold_timer = maxf(_hold_timer, seconds)


func is_holding_still() -> bool:
	return _hold_timer > 0.0


func current_walk_speed() -> float:
	return walk_speed * (_slow_factor if _slow_timer > 0.0 else 1.0)


func _physics_process(delta: float) -> void:
	_slow_timer = maxf(0.0, _slow_timer - delta)
	_hold_timer = maxf(0.0, _hold_timer - delta)
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	input_dir = (input_dir + _touch_controls.movement).limit_length(1.0)
	# Consume every tick, including in the air, so a tap never queues a stale jump.
	var touch_jump: bool = _touch_controls.consume_jump()
	if _hold_timer > 0.0:
		input_dir = Vector2.ZERO
		touch_jump = false

	if steering_mode == SteeringMode.TURN_AND_WALK:
		_process_turn_and_walk(input_dir, delta)
	else:
		_process_camera_relative(input_dir, delta)

	if not is_on_floor():
		velocity.y = max(velocity.y - _gravity * delta, -max_fall_speed)
	elif (Input.is_action_just_pressed("jump") and _hold_timer <= 0.0) or touch_jump:
		velocity.y = jump_velocity
		jumped.emit()

	move_and_slide()
	_sample_safe_spot(delta)

	_update_camera()


func _process_camera_relative(input_dir: Vector2, delta: float) -> void:
	var forward: Vector3 = -_camera_pivot.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right: Vector3 = _camera_pivot.global_basis.x
	right.y = 0.0
	right = right.normalized()
	var direction: Vector3 = right * input_dir.x - forward * input_dir.y

	var moving := direction.length_squared() > 0.0001
	_apply_horizontal_velocity(direction * current_walk_speed(), moving, delta)
	steer_yaw = rotation.y
	if moving:
		var target_yaw := atan2(-direction.x, -direction.z)
		steer_yaw = target_yaw
		rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_to_face_speed * delta, 0.0, 1.0))


func _process_turn_and_walk(input_dir: Vector2, delta: float) -> void:
	rotation.y -= input_dir.x * turn_speed * delta
	steer_yaw = rotation.y - input_dir.x * 0.6

	var forward: Vector3 = -global_basis.z
	var target_velocity := forward * (-input_dir.y) * current_walk_speed()
	_apply_horizontal_velocity(target_velocity, absf(input_dir.y) > 0.01, delta)


func _apply_horizontal_velocity(target_velocity: Vector3, has_input: bool, delta: float) -> void:
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	if has_input:
		horizontal_velocity = horizontal_velocity.move_toward(target_velocity, acceleration * delta)
	else:
		horizontal_velocity = horizontal_velocity.move_toward(Vector3.ZERO, deceleration * delta)
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z


func _update_camera() -> void:
	_camera_pivot.global_position = global_position + Vector3(0, 1.0, 0)
	# Directional input uses this same view, so chasing Camiel's facing would
	# rotate the input direction while a child held a single key or the stick.
	_camera_pivot.rotation.y = global_rotation.y if steering_mode == SteeringMode.TURN_AND_WALK else _camera_heading


func _frame_camera(portrait: bool) -> void:
	_camera.keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
	_camera.fov = 67.0 if portrait else 61.0
	_camera.rotation_degrees.x = 0.0 if portrait else 9.0
	_spring_arm.rotation_degrees.x = -43.0 if portrait else -30.0
	_spring_arm.spring_length = 5.15 if portrait else 4.65
	_camera_pivot.reset_physics_interpolation()


func _sample_safe_spot(_delta: float) -> void:
	_safe_spot_timer += _delta
	if _safe_spot_timer < safe_spot_sample_interval or not is_on_floor():
		return
	_safe_spot_timer = 0.0

	var offsets := [
		Vector3(safe_spot_margin, 0.5, safe_spot_margin),
		Vector3(safe_spot_margin, 0.5, -safe_spot_margin),
		Vector3(-safe_spot_margin, 0.5, safe_spot_margin),
		Vector3(-safe_spot_margin, 0.5, -safe_spot_margin),
	]
	var space_state := get_world_3d().direct_space_state
	for offset: Vector3 in offsets:
		var from := global_position + offset
		var to := from + Vector3(0, -1.5, 0)
		var params := PhysicsRayQueryParameters3D.create(from, to)
		params.exclude = [get_rid()]
		var result := space_state.intersect_ray(params)
		if result.is_empty():
			return

	_last_safe_position = global_position


func _on_fall_boundary_body_entered(body: Node3D) -> void:
	if body != self or _is_returning:
		return
	_is_returning = true
	return_to_safe_spot.call_deferred()


func return_to_safe_spot() -> void:
	teleport_to(_last_safe_position)
	_return_sound.play()
	returned_to_safe_spot.emit(global_position)
	_is_returning = false


func apply_steering_arguments(args: PackedStringArray) -> void:
	for arg: String in args:
		if arg == "--steering=turn_and_walk":
			steering_mode = SteeringMode.TURN_AND_WALK
		elif arg == "--steering=camera_relative":
			steering_mode = SteeringMode.CAMERA_RELATIVE
		elif arg.begins_with("--steering="):
			push_warning("[CamielController] Unknown steering mode: ", arg)


func teleport_to(target: Vector3) -> void:
	global_position = target
	velocity = Vector3.ZERO
	_update_camera()
	reset_physics_interpolation()


func _build_return_tone() -> AudioStreamWAV:
	const SAMPLE_RATE := 22050
	const DURATION := 0.35
	const ATTACK_TIME := 0.015
	const START_FREQ := 660.0
	const END_FREQ := 440.0
	const AMPLITUDE := 0.25

	var sample_count := int(SAMPLE_RATE * DURATION)
	var data := PackedByteArray()
	data.resize(sample_count * 2)

	var phase := 0.0
	for i in range(sample_count):
		var t := float(i) / SAMPLE_RATE
		var progress := float(i) / float(sample_count - 1)
		var freq := lerpf(START_FREQ, END_FREQ, progress)
		phase += freq / SAMPLE_RATE
		var envelope: float
		if t < ATTACK_TIME:
			envelope = t / ATTACK_TIME
		else:
			var decay_progress := (t - ATTACK_TIME) / (DURATION - ATTACK_TIME)
			envelope = exp(-4.0 * decay_progress)
		var sample_value := sin(phase * TAU) * AMPLITUDE * envelope
		var sample_int := int(clampf(sample_value, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, sample_int)

	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.data = data
	return stream
