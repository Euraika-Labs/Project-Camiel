## Opens Camiel's jaw on top of the running animation while he speaks.
## camiel_visual.gd and camiel_portrait.gd call follow_voice() every frame.
extends SkeletonModifier3D

## Extra opening at full loudness. Negative X opens this rig's jaw.
const MAX_OPEN := deg_to_rad(22.0)
## Open quickly on a syllable, close a little slower, like a real mouth.
const OPEN_SPEED := 28.0
const CLOSE_SPEED := 14.0

## 0 closed, 1 fully open.
var open_amount := 0.0

var _jaw := -1


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton != null:
		_jaw = skeleton.find_bone(&"jaw")


func follow_voice(delta: float) -> void:
	var target := VoiceManager.speech_level() if is_instance_valid(VoiceManager) else 0.0
	var speed := OPEN_SPEED if target > open_amount else CLOSE_SPEED
	open_amount = move_toward(open_amount, target, speed * delta)


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _jaw < 0 or open_amount <= 0.001:
		return
	var posed := skeleton.get_bone_pose_rotation(_jaw)
	skeleton.set_bone_pose_rotation(_jaw, posed * Quaternion(Vector3.RIGHT, -MAX_OPEN * open_amount))
