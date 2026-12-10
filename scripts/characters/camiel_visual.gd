# Visual-only adapter: movement, InputMap, collisions and camera stay controller-owned.
extends Node3D

const EYE_LOOK := preload("res://scripts/characters/eye_look_modifier.gd")
const JAW_TALK := preload("res://scripts/characters/jaw_talk_modifier.gd")
const FUR := preload("res://scripts/characters/fur_shells.gd")
const COAT := preload("res://scripts/characters/camiel_coat.gd")
## The shake-off clip, and how long Camiel stands still for it.
const SHAKE_SECONDS := 1.45
## Camiel shakes when the player presses E (the "shake" action), if he is wet.
const SHAKE_ACTION := &"shake"
const SHAKE_WETNESS := 0.2
const SHAKE_SOUND := "res://assets/audio/sfx_shake.wav"
## How far the eyes may turn toward the heading, and how fast they follow.
const EYE_MAX_YAW := deg_to_rad(25.0)
const EYE_FOLLOW_SPEED := 8.0
## The walk clip is one trot stride of 16 frames; at full walking speed the
## dog takes about 3.4 strides a second and the paws keep pace with the ground,
## so the clip plays faster than authored.
const WALK_CLIP_RATE := 2.25

@onready var _body: CharacterBody3D = get_parent() as CharacterBody3D
@onready var _player: AnimationPlayer = $CamielModel/AnimationPlayer

var animation_state: StringName = &"idle"
var _eyes: EYE_LOOK
var _jaw: JAW_TALK
## How wet and muddy Camiel is; lesson_weather.gd drives it.
var coat: COAT
var _shake_left := 0.0
var _said_shake := false


func _ready() -> void:
	for clip: StringName in [&"idle", &"walk", &"jump"]:
		assert(_player.has_animation(clip), "Camiel model is missing animation: " + clip)
		_player.get_animation(clip).loop_mode = Animation.LOOP_LINEAR if clip != &"jump" else Animation.LOOP_NONE
	_player.play(&"idle")
	_ensure_shake_action()
	coat = COAT.new()
	coat.name = "Coat"
	add_child(coat)
	coat.bind(FUR.apply($CamielModel))
	var skeletons := $CamielModel.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_eyes = EYE_LOOK.new()
		skeletons[0].add_child(_eyes)
		_jaw = JAW_TALK.new()
		skeletons[0].add_child(_jaw)
		skeletons[0].add_child(_make_springs())


## Ears and tail swing after the body with real spring physics, so they bounce,
## flop and settle on their own instead of moving like a robot's.
func _make_springs() -> SpringBoneSimulator3D:
	var springs := SpringBoneSimulator3D.new()
	springs.name = "EarAndTailSprings"
	var chains := [["ear.L", "ear.L", 0.2, 1.6, 0.35], ["ear.R", "ear.R", 0.2, 1.6, 0.35], ["tail1", "tail2", 0.12, 2.4, 0.45]]
	springs.setting_count = chains.size()
	for index in chains.size():
		var chain: Array = chains[index]
		springs.set_root_bone_name(index, chain[0])
		springs.set_end_bone_name(index, chain[1])
		springs.set_extend_end_bone(index, true)
		springs.set_end_bone_direction(index, SkeletonModifier3D.BONE_DIRECTION_PLUS_Y)
		springs.set_end_bone_length(index, chain[2])
		springs.set_stiffness(index, chain[3])
		springs.set_drag(index, chain[4])
		springs.set_gravity(index, 0.0)
	return springs


## E shakes the water off; the action is added here so no project setting is needed.
static func _ensure_shake_action() -> void:
	if InputMap.has_action(SHAKE_ACTION):
		return
	InputMap.add_action(SHAKE_ACTION)
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	InputMap.action_add_event(SHAKE_ACTION, key)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(SHAKE_ACTION) and _body.is_physics_processing():
		shake_off()


## The player asked Camiel to shake: only when he is wet enough to bother.
## Returns whether he shakes.
func shake_off() -> bool:
	if coat == null or coat.wetness < SHAKE_WETNESS or is_shaking():
		return false
	play_shake()
	if is_instance_valid(AudioManager):
		AudioManager.play_sfx("shake", SHAKE_SOUND)
	if not _said_shake and is_instance_valid(VoiceManager):
		_said_shake = true
		VoiceManager.enqueue("shake_dry")
	return true


## A shake-off from head to tail. Camiel stands still while he shakes.
func play_shake() -> void:
	if _shake_left > 0.0 or not _player.has_animation(&"shake"):
		return
	_shake_left = SHAKE_SECONDS
	animation_state = &"shake"
	_player.speed_scale = 1.0
	_player.play(&"shake", 0.1)
	if _body.has_method("hold_still"):
		_body.hold_still(SHAKE_SECONDS)
	coat.shake_dry(SHAKE_SECONDS)


func is_shaking() -> bool:
	return _shake_left > 0.0


func _process(delta: float) -> void:
	if _jaw != null:
		_jaw.follow_voice(delta)
	if _eyes == null:
		return
	# Look toward where the player steers while the body is still turning:
	# left while turning left, right while turning right, ahead otherwise.
	var steer: float = _body.get("steer_yaw") if "steer_yaw" in _body else _body.rotation.y
	var target := clampf(wrapf(steer - _body.rotation.y, -PI, PI) * 1.6, -EYE_MAX_YAW, EYE_MAX_YAW)
	_eyes.look_yaw = lerpf(_eyes.look_yaw, target, clampf(EYE_FOLLOW_SPEED * delta, 0.0, 1.0))


func _physics_process(delta: float) -> void:
	if _shake_left > 0.0:
		_shake_left -= delta
		return
	# Real displacement prevents walking in place against a wall; no raw input polling.
	var movement := _body.get_real_velocity()
	var speed := Vector2(movement.x, movement.z).length()
	var next: StringName = &"idle"
	if _body.is_physics_processing():
		if not _body.is_on_floor():
			next = &"jump"
		elif speed > 0.08:
			next = &"walk"
	if next != animation_state:
		animation_state = next
		_player.play(next, 0.12)
	_player.speed_scale = clampf(speed / maxf(_body.walk_speed, 0.01), 0.25, 1.5) * WALK_CLIP_RATE if next == &"walk" else 1.0
