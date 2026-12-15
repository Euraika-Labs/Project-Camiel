## Camiel in the language world: no joystick, no camera. The world tells him
## where to walk and what to do; camiel_visual.gd (the existing adapter) reads
## his real velocity and floor contact and picks idle, walk and jump by itself.
extends CharacterBody3D

signal reached

## camiel_visual.gd scales the trot clip by speed / walk_speed.
@export var walk_speed := 2.3
@export var acceleration := 14.0
@export var turn_speed := 9.0
## Camiel is the star of a picture-book stage: drawn a bit larger than in the lessons.
const VISUAL_SCALE := 1.3

## The eyes lead the body toward where he is heading (read by camiel_visual.gd).
var steer_yaw := 0.0

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _target := Vector3.ZERO
var _walking := false
var _speed := 0.0
var _face_yaw := PI
var _hold := 0.0
var _hops := 0
var _circle_left := 0.0
var _circle_center := Vector3.ZERO
var _circle_radius := 0.8
var _circle_angle := 0.0
var _pose_tween: Tween

@onready var visual: Node3D = $Visual
@onready var _player: AnimationPlayer = $Visual/CamielModel/AnimationPlayer


func _ready() -> void:
	visual.scale = Vector3.ONE * VISUAL_SCALE
	rotation.y = PI
	steer_yaw = PI
	_face_yaw = PI
	for clip: StringName in [&"cheer", &"shake"]:
		if _player.has_animation(clip):
			_player.get_animation(clip).loop_mode = Animation.LOOP_NONE
	_player.animation_finished.connect(_on_clip_finished)


## Puts him somewhere at once (first round, layout changes).
func place_at(point: Vector3, yaw := PI) -> void:
	stop_moving()
	global_position = Vector3(point.x, 0.0, point.z)
	velocity = Vector3.ZERO
	rotation.y = yaw
	_face_yaw = yaw
	steer_yaw = yaw


func go_to(point: Vector3, speed := -1.0) -> void:
	_circle_left = 0.0
	_target = Vector3(point.x, 0.0, point.z)
	_speed = walk_speed if speed <= 0.0 else speed
	_walking = true
	reset_pose()


func stop_moving() -> void:
	_walking = false
	_circle_left = 0.0
	velocity.x = 0.0
	velocity.z = 0.0


func is_walking() -> bool:
	return _walking or _circle_left > 0.0


## Turns toward a point (his model looks down -Z).
func face(point: Vector3) -> void:
	var to := point - global_position
	if Vector2(to.x, to.z).length() > 0.01:
		_face_yaw = atan2(-to.x, -to.z)
		steer_yaw = _face_yaw


func hop(times := 1) -> void:
	_hops = maxi(_hops, times)


## A happy run around something (play).
func run_around(center: Vector3, radius: float, seconds: float) -> void:
	_walking = false
	_circle_center = Vector3(center.x, 0.0, center.z)
	_circle_radius = radius
	var from := global_position - _circle_center
	_circle_angle = atan2(from.z, from.x)
	_circle_left = seconds


## camiel_visual.gd calls this while he shakes himself dry.
func hold_still(seconds: float) -> void:
	_hold = maxf(_hold, seconds)
	stop_moving()


func cheer() -> void:
	if _player.has_animation(&"cheer") and not _walking:
		_player.play(&"cheer", 0.12)


func wet(amount: float) -> void:
	var coat = visual.get("coat")
	if coat != null:
		coat.wetness = maxf(coat.wetness, amount)


func set_raining(raining: bool) -> void:
	var coat = visual.get("coat")
	if coat != null:
		coat.raining = raining


func shake() -> void:
	wet(0.9)
	if visual.has_method("play_shake"):
		visual.play_shake()


## Nose down toward food or water a few times.
func nod(times: int, seconds_each := 0.5) -> void:
	_kill_pose()
	_pose_tween = create_tween()
	for i in times:
		_pose_tween.tween_property(visual, "rotation:x", deg_to_rad(-22.0), seconds_each * 0.45).set_trans(Tween.TRANS_SINE)
		_pose_tween.tween_property(visual, "rotation:x", 0.0, seconds_each * 0.55).set_trans(Tween.TRANS_SINE)


## Sits: rear down, nose up. The floor hides the folded hind legs.
func sit() -> void:
	_kill_pose()
	_pose_tween = create_tween().set_parallel(true)
	_pose_tween.tween_property(visual, "rotation:x", deg_to_rad(24.0), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_pose_tween.tween_property(visual, "position:y", -0.12, 0.4)


## Lies down to sleep and breathes slowly until the pose is reset.
func lie_down() -> void:
	_kill_pose()
	_player.play(&"idle", 0.3)
	_player.speed_scale = 0.35
	_pose_tween = create_tween()
	_pose_tween.tween_property(visual, "position:y", -0.36, 0.9).set_trans(Tween.TRANS_SINE)
	_pose_tween.tween_callback(_breathe)


## Tilts his head as if asking "what's this?".
func wonder() -> void:
	_kill_pose()
	_pose_tween = create_tween()
	_pose_tween.tween_property(visual, "rotation:z", deg_to_rad(10.0), 0.25).set_trans(Tween.TRANS_SINE)
	_pose_tween.tween_interval(0.35)
	_pose_tween.tween_property(visual, "rotation:z", 0.0, 0.3).set_trans(Tween.TRANS_SINE)


func reset_pose() -> void:
	_kill_pose()
	if visual.position.y == 0.0 and visual.rotation == Vector3.ZERO:
		return
	_pose_tween = create_tween().set_parallel(true)
	_pose_tween.tween_property(visual, "position:y", 0.0, 0.3)
	_pose_tween.tween_property(visual, "rotation", Vector3.ZERO, 0.3)
	_pose_tween.tween_property(visual, "scale", Vector3.ONE * visual_scale(), 0.3)


func visual_scale() -> float:
	return VISUAL_SCALE


func _breathe() -> void:
	_pose_tween = create_tween().set_loops()
	var base := visual_scale()
	_pose_tween.tween_property(visual, "scale", Vector3(base * 1.03, base * 0.97, base * 1.03), 1.3).set_trans(Tween.TRANS_SINE)
	_pose_tween.tween_property(visual, "scale", Vector3.ONE * base, 1.3).set_trans(Tween.TRANS_SINE)


func _kill_pose() -> void:
	if _pose_tween != null and _pose_tween.is_valid():
		_pose_tween.kill()
	_pose_tween = null
	_player.speed_scale = 1.0


func _on_clip_finished(clip: StringName) -> void:
	if clip == &"cheer":
		_player.play(&"idle", 0.2)


func _physics_process(delta: float) -> void:
	_hold = maxf(0.0, _hold - delta)
	var wanted := Vector3.ZERO
	if _hold <= 0.0 and _circle_left > 0.0:
		_circle_left -= delta
		_circle_angle += delta * (walk_speed * 1.3) / maxf(_circle_radius, 0.2)
		var point := _circle_center + Vector3(cos(_circle_angle), 0.0, sin(_circle_angle)) * _circle_radius
		var to := point - global_position
		to.y = 0.0
		wanted = to.normalized() * walk_speed * 1.3 if to.length() > 0.02 else Vector3.ZERO
		if wanted.length() > 0.01:
			_face_yaw = atan2(-wanted.x, -wanted.z)
	elif _hold <= 0.0 and _walking:
		var to := _target - global_position
		to.y = 0.0
		var distance := to.length()
		if distance < 0.06:
			_walking = false
			reached.emit()
		else:
			# Ease in at the end so he does not overshoot the spot.
			wanted = to / distance * minf(_speed, distance * 3.2 + 0.35)
			_face_yaw = atan2(-to.x, -to.z)
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).move_toward(wanted, acceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	steer_yaw = _face_yaw
	rotation.y = lerp_angle(rotation.y, _face_yaw, clampf(turn_speed * delta, 0.0, 1.0))
	if not is_on_floor():
		velocity.y -= _gravity * delta
	elif _hops > 0 and _hold <= 0.0:
		_hops -= 1
		velocity.y = 3.6
	move_and_slide()
