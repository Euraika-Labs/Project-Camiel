## Rain for a lesson: a grey sky, a wet garden, falling rain around Camiel,
## mud puddles that slow him down and get him muddy, and shelters where he
## shakes himself dry. Add it to a lesson scene; it sets itself up once the
## lesson has placed its targets.
extends Node3D

const RAIN_SHADER := preload("res://assets/materials/rain_drop.gdshader")
const PUDDLE_SHADER := preload("res://assets/materials/mud_puddle.gdshader")
const SHELTER_MODEL := preload("res://assets/environment/shelter.glb")
const SHAKE_BUTTON := preload("res://scenes/ui/menu_button.tscn")
const RAIN_SOUND := "res://assets/audio/sfx_rain.wav"
const SPLASH_SOUND := "res://assets/audio/sfx_splash.wav"
## Mud makes Camiel walk at this share of his speed, for this many seconds.
const MUD_SLOW_FACTOR := 0.5
const MUD_SLOW_SECONDS := 3.0
const MUD_PER_PUDDLE := 0.3
## The shake button shows under a shelter once Camiel is at least this wet.
const SHAKE_WETNESS := 0.2

@export var puddle_count := 7
@export var shelter_count := 2

var puddles: Array[Area3D] = []
var shelters: Array[Area3D] = []

var _camiel: CharacterBody3D
var _rain: CPUParticles3D
var _splashes: CPUParticles3D
var _rain_material: ShaderMaterial
var _sound: AudioStreamPlayer
var _said_mud := false
var _said_shake_hint := false
var _shake_button: Button


func _ready() -> void:
	_set_up.call_deferred()


func _set_up() -> void:
	var lesson := get_parent()
	_camiel = lesson.get_node_or_null("Camiel") as CharacterBody3D
	var room := lesson.get_node_or_null("LessonRoom")
	var half_extent: float = float(room.get("half_extent")) if room != null else 6.0
	_darken_world(room)
	_place_puddles_and_shelters(lesson, half_extent)
	_make_rain()
	_make_sound()
	_make_shake_button()
	var coat := _coat()
	if coat != null:
		coat.raining = true
	# After the lesson's own introduction has started.
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(VoiceManager):
		VoiceManager.enqueue("rain_start")


func _coat() -> Node:
	if _camiel == null:
		return null
	var visual := _camiel.get_node_or_null("Visual")
	return visual.get("coat") if visual != null else null


func _process(_delta: float) -> void:
	if _camiel == null or _rain == null:
		return
	var coat := _coat()
	var visual := _camiel.get_node_or_null("Visual")
	if _shake_button != null and coat != null:
		_shake_button.visible = coat.sheltered and coat.wetness >= SHAKE_WETNESS 			and not (visual != null and visual.is_shaking())
	# Rain falls around the camera, so the drops pass right in front of it.
	var at := _camiel.global_position
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		at = at.lerp(camera.global_position, 0.6)
	_rain.global_position = Vector3(at.x, 7.5, at.z)
	_splashes.global_position = Vector3(_camiel.global_position.x, 0.03, _camiel.global_position.z)


# ── The look of rain ─────────────────────────────────────────────

func _darken_world(room: Node) -> void:
	if room == null:
		return
	for world: WorldEnvironment in room.find_children("*", "WorldEnvironment", false, false):
		var environment := world.environment
		if environment.sky != null and environment.sky.sky_material is ProceduralSkyMaterial:
			var sky := environment.sky.sky_material as ProceduralSkyMaterial
			sky.sky_top_color = Color("#7d8b96")
			sky.sky_horizon_color = Color("#b9c1c4")
			sky.ground_horizon_color = Color("#b9c1c4")
		environment.ambient_light_energy *= 0.75
		environment.adjustment_saturation = 0.9
		environment.fog_light_color = Color("#b8c2c4")
		environment.fog_density = 0.03
	for sun: DirectionalLight3D in room.find_children("*", "DirectionalLight3D", false, false):
		sun.light_energy *= 0.45
		sun.light_color = Color("#dfe6ee")
	# Wet ground is darker and shinier.
	for mesh: MeshInstance3D in room.find_children("*", "MeshInstance3D", true, false):
		var material := mesh.material_override as StandardMaterial3D
		if material == null and mesh.mesh is PlaneMesh:
			material = (mesh.mesh as PlaneMesh).material as StandardMaterial3D
		if material == null or not (mesh.name == "Mesh" or mesh.mesh is PlaneMesh):
			continue
		var wet := material.duplicate() as StandardMaterial3D
		wet.albedo_color = wet.albedo_color.darkened(0.28)
		wet.roughness = 0.35
		if mesh.material_override != null:
			mesh.material_override = wet
		else:
			(mesh.mesh as PlaneMesh).material = wet


func _make_rain() -> void:
	_rain_material = ShaderMaterial.new()
	_rain_material.shader = RAIN_SHADER
	var boxes: Array[Vector4] = []
	for shelter in shelters:
		boxes.append(Vector4(shelter.global_position.x, 0.0, shelter.global_position.z, 1.3))
	while boxes.size() < 4:
		boxes.append(Vector4(1000, 0, 1000, 0))
	_rain_material.set_shader_parameter("shelters", boxes)
	_rain_material.set_shader_parameter("shelter_count", shelters.size())

	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 3200
	_rain.lifetime = 0.65
	_rain.preprocess = 0.65
	_rain.local_coords = false
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(8, 0.4, 8)
	_rain.direction = Vector3(0.06, -1, 0.03)
	_rain.spread = 2.0
	_rain.initial_velocity_min = 13.0
	_rain.initial_velocity_max = 16.0
	_rain.gravity = Vector3(0, -6, 0)
	_rain.particle_flag_align_y = true
	var streak := BoxMesh.new()
	streak.size = Vector3(0.015, 0.48, 0.015)
	streak.material = _rain_material
	_rain.mesh = streak
	add_child(_rain)

	_splashes = CPUParticles3D.new()
	_splashes.name = "Splashes"
	_splashes.amount = 240
	_splashes.lifetime = 0.28
	_splashes.local_coords = false
	_splashes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_splashes.emission_box_extents = Vector3(7, 0, 7)
	_splashes.direction = Vector3.UP
	_splashes.spread = 60.0
	_splashes.initial_velocity_min = 0.4
	_splashes.initial_velocity_max = 0.9
	_splashes.gravity = Vector3(0, -9.8, 0)
	var drop := SphereMesh.new()
	drop.radius = 0.01
	drop.height = 0.02
	drop.radial_segments = 4
	drop.rings = 2
	var splash_material := StandardMaterial3D.new()
	splash_material.albedo_color = Color(0.85, 0.9, 0.97, 0.6)
	splash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	splash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = splash_material
	_splashes.mesh = drop
	add_child(_splashes)


func _make_sound() -> void:
	if not ResourceLoader.exists(RAIN_SOUND):
		return
	var stream := load(RAIN_SOUND) as AudioStreamWAV
	if stream == null:
		return
	stream = stream.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	_sound = AudioStreamPlayer.new()
	_sound.name = "RainSound"
	_sound.stream = stream
	_sound.bus = &"SFX"
	_sound.volume_db = -9.0
	add_child(_sound)
	_sound.play()


# ── Puddles and shelters ─────────────────────────────────────────

func _place_puddles_and_shelters(lesson: Node, half_extent: float) -> void:
	var blocked: Array[Vector2] = [Vector2(0, 4.5)]
	for target: Node in lesson.find_children("*", "Area3D", true, false):
		if "task_id" in target:
			blocked.append(Vector2(target.global_position.x, target.global_position.z))
	var random := RandomNumberGenerator.new()
	random.seed = hash(String(lesson.name))
	var reach := half_extent - 1.6
	var taken: Array[Vector2] = []
	for index in shelter_count:
		# A shelter's roof reaches 1.5 m out; keep it clear of the fence.
		var at := _free_spot(random, half_extent - 2.8, blocked, taken, 2.4, 3.6)
		if at.x > 900.0:
			continue
		taken.append(at)
		shelters.append(_build_shelter(at, random.randf_range(-0.4, 0.4)))
	for index in puddle_count:
		var at := _free_spot(random, reach, blocked, taken, 1.7, 2.2)
		if at.x > 900.0:
			continue
		taken.append(at)
		puddles.append(_build_puddle(at, random.randf_range(0.65, 1.05), random.randf() * TAU, random.randf() * 10.0))


func _free_spot(random: RandomNumberGenerator, reach: float, blocked: Array[Vector2], taken: Array[Vector2], clear_targets: float, clear_others: float) -> Vector2:
	for attempt in 80:
		var at := Vector2(random.randf_range(-reach, reach), random.randf_range(-reach, reach))
		var ok := true
		for spot in blocked:
			if at.distance_to(spot) < clear_targets:
				ok = false
				break
		for spot in taken:
			if ok and at.distance_to(spot) < clear_others:
				ok = false
		if ok:
			return at
	return Vector2(1000, 1000)


func _build_puddle(at: Vector2, radius: float, turn: float, pattern: float) -> Area3D:
	var area := Area3D.new()
	area.name = "MudPuddle%d" % puddles.size()
	area.add_to_group("mud_puddle")
	area.position = Vector3(at.x, 0.0, at.y)
	area.rotation.y = turn
	add_child(area)
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(radius * 2.0, radius * 1.6)
	var material := ShaderMaterial.new()
	material.shader = PUDDLE_SHADER
	material.set_shader_parameter("seed", pattern)
	plane.material = material
	mesh.mesh = plane
	mesh.position.y = 0.012
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	area.add_child(mesh)
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius * 0.72
	cylinder.height = 0.6
	shape.shape = cylinder
	shape.position.y = 0.3
	area.add_child(shape)
	area.body_entered.connect(_on_puddle_entered.bind(area))
	return area


func _build_shelter(at: Vector2, turn: float) -> Area3D:
	var shelter := Node3D.new()
	shelter.name = "Shelter%d" % shelters.size()
	shelter.position = Vector3(at.x, 0.0, at.y)
	shelter.rotation.y = turn
	add_child(shelter)
	shelter.add_child(SHELTER_MODEL.instantiate())
	# Camiel bumps into the four posts, not into the roof above him.
	var posts := StaticBody3D.new()
	posts.collision_layer = 4
	shelter.add_child(posts)
	for corner in [Vector2(-1.05, -0.9), Vector2(1.05, -0.9), Vector2(-1.05, 0.9), Vector2(1.05, 0.9)]:
		var hit := CollisionShape3D.new()
		var post := CylinderShape3D.new()
		post.radius = 0.09
		post.height = 1.7
		hit.shape = post
		hit.position = Vector3(corner.x, 0.85, corner.y)
		posts.add_child(hit)
	var area := Area3D.new()
	area.name = "Dry"
	area.add_to_group("shelter")
	shelter.add_child(area)
	var shape := CollisionShape3D.new()
	var dry := BoxShape3D.new()
	dry.size = Vector3(2.0, 1.4, 1.7)
	shape.shape = dry
	shape.position.y = 0.7
	area.add_child(shape)
	area.body_entered.connect(_on_shelter_entered)
	area.body_exited.connect(_on_shelter_exited)
	return area


## A big "Schudden (E)" button that shows under a shelter while Camiel is
## wet; tapping it does the same as pressing E.
func _make_shake_button() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ShakeLayer"
	layer.layer = 4
	add_child(layer)
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(holder)
	_shake_button = SHAKE_BUTTON.instantiate() as Button
	_shake_button.name = "ShakeButton"
	_shake_button.label_text = "Schudden (E)"
	_shake_button.icon_kind = "paw"
	_shake_button.accessibility_name = "Schudden. Druk op E."
	_shake_button.focus_mode = Control.FOCUS_NONE
	_shake_button.custom_minimum_size = Vector2(240, 112)
	_shake_button.anchor_left = 0.5
	_shake_button.anchor_right = 0.5
	_shake_button.anchor_top = 1.0
	_shake_button.anchor_bottom = 1.0
	_shake_button.offset_left = -120
	_shake_button.offset_right = 120
	_shake_button.offset_top = -136
	_shake_button.offset_bottom = -24
	_shake_button.visible = false
	holder.add_child(_shake_button)
	_shake_button.pressed.connect(_on_shake_button_pressed)


func _on_shake_button_pressed() -> void:
	var visual := _camiel.get_node_or_null("Visual") if _camiel != null else null
	if visual != null and visual.has_method("shake_off"):
		visual.shake_off()


func _on_puddle_entered(body: Node3D, puddle: Area3D) -> void:
	if body != _camiel:
		return
	if _camiel.has_method("slow_down"):
		_camiel.slow_down(MUD_SLOW_FACTOR, MUD_SLOW_SECONDS)
	var coat := _coat()
	if coat != null:
		coat.add_mud(MUD_PER_PUDDLE)
	if is_instance_valid(AudioManager):
		AudioManager.play_sfx("splash", SPLASH_SOUND)
	if not _said_mud and is_instance_valid(VoiceManager):
		_said_mud = true
		VoiceManager.enqueue("mud")
	puddle.set_meta("stepped_in", true)


func _on_shelter_entered(body: Node3D) -> void:
	if body != _camiel:
		return
	var coat := _coat()
	if coat == null:
		return
	coat.sheltered = true
	# Camiel does not shake by himself: the player presses E (or the button).
	if coat.wetness >= SHAKE_WETNESS and not _said_shake_hint and is_instance_valid(VoiceManager):
		_said_shake_hint = true
		VoiceManager.enqueue("shake_hint")


func _on_shelter_exited(body: Node3D) -> void:
	if body == _camiel:
		var coat := _coat()
		if coat != null:
			coat.sheltered = false
