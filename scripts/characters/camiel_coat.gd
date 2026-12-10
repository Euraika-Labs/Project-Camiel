## How wet and muddy Camiel's coat is. Rain soaks him unless he stands under a
## shelter; mud puddles add mud that climbs from his paws. A shake-off dries
## him and sprays drops around. Pushes both values to the fur materials.
extends Node3D

## Seconds of rain to soak through, and to dry by himself after the rain.
const SOAK_SECONDS := 7.0
const AIR_DRY_SECONDS := 40.0

var raining := false
var sheltered := false
var wetness := 0.0:
	set(value):
		wetness = clampf(value, 0.0, 1.0)
		_push()
var mud := 0.0:
	set(value):
		mud = clampf(value, 0.0, 1.0)
		_push()

var _materials: Array[ShaderMaterial] = []
var _drips: CPUParticles3D
var _spray: CPUParticles3D


func bind(materials: Array[ShaderMaterial]) -> void:
	_materials = materials
	_push()


func _ready() -> void:
	_drips = _make_drops(36, 0.9, false)
	_drips.position = Vector3(0, 0.42, 0)
	_drips.emission_box_extents = Vector3(0.16, 0.02, 0.32)
	_drips.direction = Vector3.DOWN
	_drips.initial_velocity_min = 0.2
	_drips.initial_velocity_max = 0.6
	_drips.emitting = false
	_spray = _make_drops(160, 0.7, true)
	_spray.position = Vector3(0, 0.55, 0)
	_spray.emission_box_extents = Vector3(0.18, 0.12, 0.3)
	_spray.direction = Vector3.UP
	_spray.spread = 95.0
	_spray.initial_velocity_min = 1.6
	_spray.initial_velocity_max = 3.2
	_spray.emitting = false


func _make_drops(amount: int, lifetime: float, one_shot: bool) -> CPUParticles3D:
	var drops := CPUParticles3D.new()
	drops.amount = amount
	drops.lifetime = lifetime
	drops.one_shot = one_shot
	drops.explosiveness = 0.85 if one_shot else 0.0
	drops.local_coords = false
	drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drops.gravity = Vector3(0, -9.8, 0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.012
	mesh.height = 0.03
	mesh.radial_segments = 6
	mesh.rings = 3
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.78, 0.86, 0.95, 0.75)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	drops.mesh = mesh
	add_child(drops)
	return drops


func _process(delta: float) -> void:
	if raining and not sheltered:
		wetness += delta / SOAK_SECONDS
	elif not raining and wetness > 0.0:
		wetness -= delta / AIR_DRY_SECONDS
	if _drips != null:
		_drips.emitting = wetness > 0.3


func add_mud(amount: float) -> void:
	mud += amount


## Sprays the water off. Returns how long the shake-off lasts.
func shake_dry(seconds: float) -> void:
	if _spray != null:
		_spray.restart()
	var tween := create_tween()
	tween.tween_property(self, "wetness", 0.04, seconds).set_trans(Tween.TRANS_SINE)


func _push() -> void:
	for material in _materials:
		material.set_shader_parameter("wetness", wetness)
		material.set_shader_parameter("mud", mud)
