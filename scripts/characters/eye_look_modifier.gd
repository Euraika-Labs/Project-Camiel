## Turns both eye bones sideways after the animation has posed the skeleton,
## so Camiel looks where he is heading. camiel_visual.gd sets `look_yaw`.
extends SkeletonModifier3D

const EYE_BONES: Array[StringName] = [&"eye.L", &"eye.R"]

## Radians around the eye's own up axis; positive looks to the dog's left.
var look_yaw := 0.0

var _bones: PackedInt32Array = []
var _rest: Array[Quaternion] = []


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for bone_name in EYE_BONES:
		var index := skeleton.find_bone(bone_name)
		if index >= 0:
			_bones.append(index)
			_rest.append(skeleton.get_bone_rest(index).basis.get_rotation_quaternion())


func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var turn := Quaternion(Vector3.BACK, look_yaw)
	for i in _bones.size():
		skeleton.set_bone_pose_rotation(_bones[i], _rest[i] * turn)
