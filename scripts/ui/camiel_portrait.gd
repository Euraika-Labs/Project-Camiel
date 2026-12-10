extends SubViewportContainer
## A live portrait of the playable character in the same 3D garden.

const CAMIEL := preload("res://assets/characters/berner_lowpoly/berner_lowpoly.glb")
const GARDEN := preload("res://scripts/world/garden_scenery.gd")
const GOLDEN_BALL := preload("res://assets/materials/golden_ball.tres")
const LOOPING: Array[StringName] = [&"idle", &"title"]
const JAW_TALK := preload("res://scripts/characters/jaw_talk_modifier.gd")
const FUR := preload("res://scripts/characters/fur_shells.gd")

@export var celebrate := false
@export var show_golden_ball := false
## The resting clip: the title screen uses the long, lively "title" clip.
@export var idle_animation: StringName = &"idle"

var _camiel: Node3D
var _animation: AnimationPlayer
var _jaw: JAW_TALK


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var view := SubViewport.new()
	view.size = Vector2i(640, 720)
	view.own_world_3d = true
	view.gui_disable_input = true
	view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	view.msaa_3d = Viewport.MSAA_2X
	add_child(view)

	var garden := GARDEN.new()
	garden.show_fence = false
	garden.half_extent = 4.5
	garden.show_pennants = celebrate
	garden.rotation.y = PI
	view.add_child(garden)

	if show_golden_ball:
		# Drawing the pickup here prepares the material shared by the glowing goals.
		var ball := MeshInstance3D.new()
		ball.mesh = GOLDEN_BALL
		var portrait_material := GOLDEN_BALL.material.duplicate() as StandardMaterial3D
		portrait_material.emission_energy_multiplier = 0.35
		ball.material_override = portrait_material
		ball.position = Vector3(-0.56, 0.16, -0.27)
		ball.scale = Vector3.ONE * 0.52
		view.add_child(ball)

	_camiel = CAMIEL.instantiate() as Node3D
	view.add_child(_camiel)
	_animation = _camiel.get_node("AnimationPlayer") as AnimationPlayer
	for clip in LOOPING:
		if _animation.has_animation(clip):
			_animation.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	if not _animation.has_animation(idle_animation):
		idle_animation = &"idle"
	_animation.play(idle_animation)
	FUR.apply(_camiel)
	var skeletons := _camiel.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		_jaw = JAW_TALK.new()
		skeletons[0].add_child(_jaw)

	var camera := Camera3D.new()
	camera.fov = 52.0 if celebrate else 43.0
	camera.position = Vector3(1.02, 1.16, -2.46) if celebrate else Vector3(1.13, 1.09, -2.37)
	view.add_child(camera)
	camera.look_at(Vector3(0.0, 0.62 if celebrate else 0.60, -0.06))
	camera.current = true


## Returns the running hop tween so a caller can wait for it, or null when
## no portrait is drawn (headless runs).
func play_cheer() -> Tween:
	if _camiel == null:
		return null
	if _animation.has_animation(&"cheer"):
		# The model's own cheer clip: two happy hops with a fast wag.
		_animation.play(&"cheer", 0.12)
		var cheer := _camiel.create_tween()
		cheer.tween_interval(_animation.get_animation(&"cheer").length)
		cheer.tween_callback(_animation.play.bind(idle_animation, 0.2))
		return cheer
	var hops := _camiel.create_tween().set_trans(Tween.TRANS_SINE)
	for height: float in [0.27, 0.18]:
		hops.tween_callback(_start_cheer_hop)
		hops.tween_property(_camiel, "position:y", height, 0.25).set_ease(Tween.EASE_OUT)
		hops.tween_property(_camiel, "position:y", 0.0, 0.29).set_ease(Tween.EASE_IN)
		hops.tween_callback(_animation.play.bind(idle_animation, 0.14))
		hops.tween_interval(0.14)
	return hops


func _start_cheer_hop() -> void:
	_animation.play(&"jump", 0.10)


func _process(delta: float) -> void:
	if _jaw != null:
		_jaw.follow_voice(delta)
