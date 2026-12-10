## Rain lessons: rain falls, mud puddles slow Camiel for three seconds and make
## him muddy, rain soaks him, and under a shelter he shakes himself dry.
extends SceneTree

const RAIN_LESSON := "res://scenes/lesson_26.tscn"
const DRY_LESSON := "res://scenes/lesson_27.tscn"

var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition and not _failed:
		_failed = true
		push_error(message)
		quit(1)


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _run() -> void:
	var lesson: Node = load(RAIN_LESSON).instantiate()
	root.add_child(lesson)
	await _frames(10)
	var room := lesson.get_node("LessonRoom")
	_check(is_equal_approx(float(room.get("half_extent")), 9.0), "Chapter-2 lessons use the bigger field")
	var weather := lesson.get_node_or_null("Weather")
	_check(weather != null, "A rain lesson has weather")
	if _failed:
		return
	var rain := weather.get_node_or_null("Rain") as CPUParticles3D
	_check(rain != null and rain.emitting and rain.amount >= 1000, "Rain falls, densely enough to see")
	_check(weather.puddles.size() >= 4, "A rain lesson has mud puddles")
	_check(weather.shelters.size() >= 1, "A rain lesson has a shelter")
	var camiel := lesson.get_node("Camiel") as CharacterBody3D
	var visual := camiel.get_node("Visual")
	var coat: Node = visual.coat
	_check(coat.raining, "Rain soaks Camiel")
	if _failed:
		return

	# Mud: slower for three seconds, and muddier.
	var puddle: Area3D = weather.puddles[0]
	camiel.teleport_to(puddle.global_position + Vector3(0, 0.1, 0))
	await _frames(8)
	_check(camiel.is_slowed(), "Stepping in mud slows Camiel down")
	_check(is_equal_approx(camiel.current_walk_speed(), camiel.walk_speed * weather.MUD_SLOW_FACTOR), "Mud halves the walking speed")
	_check(coat.mud > 0.2, "Mud sticks to Camiel's coat")
	camiel.teleport_to(Vector3(0, 0.1, 4.5))
	await _frames(int(60 * 3.2))
	_check(not camiel.is_slowed(), "The mud slowdown ends after three seconds")
	_check(is_equal_approx(camiel.current_walk_speed(), camiel.walk_speed), "Full speed again after the mud")

	# Rain soaks him; a shelter keeps him dry and he shakes the water off.
	_check(coat.wetness > 0.3, "Standing in the rain makes Camiel wet")
	coat.wetness = 1.0
	var shelter: Area3D = weather.shelters[0]
	camiel.teleport_to(shelter.global_position + Vector3(0, 0.1, 0))
	await _frames(6)
	_check(coat.sheltered, "Under the roof counts as sheltered")
	_check(not visual.is_shaking(), "Camiel does not shake until the player presses E")
	await process_frame
	var button := weather.get_node("ShakeLayer").find_child("ShakeButton", true, false) as Button
	_check(button != null and button.visible, "Under a shelter a wet Camiel shows the shake button")
	_check(InputMap.has_action("shake") and InputMap.action_get_events("shake").any(func(e: InputEvent) -> bool: return e is InputEventKey and (e as InputEventKey).physical_keycode == KEY_E), "E is the shake key")
	var press := InputEventKey.new()
	press.physical_keycode = KEY_E
	press.pressed = true
	Input.parse_input_event(press)
	await _frames(3)
	var release := InputEventKey.new()
	release.physical_keycode = KEY_E
	Input.parse_input_event(release)
	_check(visual.is_shaking(), "Pressing E makes a wet Camiel shake")
	_check(camiel.is_holding_still(), "Camiel stands still while he shakes")
	await _frames(100)
	_check(coat.wetness < 0.15, "The shake-off dries Camiel")
	await process_frame
	_check(not button.visible, "The shake button hides once Camiel is dry")
	_check(not visual.shake_off(), "A dry Camiel does not shake")
	var dry_wetness: float = coat.wetness
	await _frames(60)
	_check(coat.wetness <= dry_wetness + 0.001, "It stays dry under the shelter")
	lesson.queue_free()
	await _frames(2)

	# A chapter-2 lesson without rain: bigger field, no weather.
	var dry: Node = load(DRY_LESSON).instantiate()
	root.add_child(dry)
	await _frames(4)
	_check(dry.get_node_or_null("Weather") == null, "Not every chapter-2 lesson rains")
	_check(is_equal_approx(float(dry.get_node("LessonRoom").get("half_extent")), 9.0), "Every chapter-2 lesson has the bigger field")
	if _failed:
		return
	print("Weather probe passed.")
	quit(0)
