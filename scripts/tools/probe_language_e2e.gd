# probe_language_e2e.gd
# End-to-end: starts at the title screen and plays like a child would, only with
# real mouse and touch events: Spelen -> Lessen -> tab "Taalwereld", then every
# story from its card: all rounds (one wrong tap first, then the right one), the finish
# screen, the saved word progress, back to the Taalwereld tab, the parent card and
# back to the main menu. Writes progress, so it runs only in an isolated user dir.
extends SceneTree

const GUARD := preload("res://scripts/tools/language_probe_guard.gd")
const CATALOG := preload("res://scripts/language/content/catalog.gd")
const STORE := preload("res://scripts/language/progress/store.gd")
const TITLE := "res://scenes/title_screen.tscn"
const MENU := "res://scenes/main_menu.tscn"
const SELECT := "res://scenes/lesson_select.tscn"
const GAME := "res://scenes/language/game/language_game.tscn"
const LANGUAGE_TAB := 2

var _failures := 0
var _finished: Array[String] = []


func _initialize() -> void:
	var decision: String = GUARD.decision()
	if decision == "skip":
		print("Language end-to-end probe skipped (no isolation).")
		quit(0)
		return
	if decision == "abort":
		push_error("user dir mismatch; refusing to run")
		quit(1)
		return
	await process_frame
	root.size = Vector2i(1280, 720)
	change_scene_to_file(TITLE)
	if not await _reach(TITLE, "title screen"):
		return _end()
	await _click(current_scene.find_child("PlayButton", true, false), "Spelen")
	if not await _reach(MENU, "main menu after Spelen"):
		return _end()
	await _click(current_scene.find_child("LessonsButton", true, false), "Lessen")
	if not await _reach(SELECT, "lesson select after Lessen"):
		return _end()
	await _click(current_scene.find_child("LanguageTab", true, false), "tab Taalwereld")
	_check(current_scene.get("_chapter") == LANGUAGE_TAB, "Taalwereld tab is open")
	var words: Array[String] = []
	for adventure: Dictionary in CATALOG.adventures():
		if not await _play_story(adventure, words):
			return _end()
	# The progress is on disk: a fresh store reads every target word back.
	var store := STORE.new()
	var summary: Dictionary = store.summary()
	store.free()
	for word in words:
		_check(summary.has(word) and int(summary[word]["seen"]) > 0, "word saved: " + word)
	await _click(current_scene.find_child("Language_parent", true, false), "Woordvoortgang")
	if not await _reach(GAME, "parent view"):
		return _end()
	var panel: Node = null
	for frame in 30:
		await process_frame
		for child in current_scene.get_children():
			if child.has_signal("closed") and child.has_method("configure"):
				panel = child
		if panel != null:
			break
	_check(panel != null, "parent panel opens")
	current_scene.call("_back")
	if not await _reach(SELECT, "lesson select after the parent view"):
		return _end()
	await _click(current_scene.find_child("BackButton", true, false), "Naar menu")
	await _reach(MENU, "main menu at the end")
	print("Language end-to-end: %d stories, %d rounds, %d target words saved." % [CATALOG.adventures().size(), _finished.size(), words.size()])
	_end()


## Opens one story from its card in the Taalwereld tab, plays every round (one
## wrong tap first, then the right one), checks the finish screen and goes back.
func _play_story(adventure: Dictionary, words: Array[String]) -> bool:
	var id := String(adventure.id)
	var card: Control = current_scene.find_child("Language_" + id, true, false)
	await _click(card, "card " + id)
	if not await _reach(GAME, "story " + id):
		return false
	var game := current_scene
	var voice := root.get_node("VoiceManager")
	var on_finished := func(rid: String, _assisted: bool) -> void: _finished.append(rid)
	game.round_finished.connect(on_finished)
	var wrong_done := false
	for rid: String in adventure.rounds:
		var entry: Dictionary = {}
		for frame in 120:
			await process_frame
			entry = game.current_round()
			if entry.get("id", "") == rid:
				break
		if not _check(entry.get("id", "") == rid, "round opened: " + rid):
			return false
		var world := _find_world(game)
		for item: Dictionary in entry.items:
			if item.id == entry.target and not words.has(String(item.word)):
				words.append(String(item.word))
		var count := _finished.size()
		if not wrong_done and entry.items.size() > 1:
			wrong_done = true
			var other: Dictionary = entry.items[0] if entry.items[0].id != entry.target else entry.items[1]
			await _tap(world, world.hit_rect(other.id).get_center())
			for frame in 500:
				voice.stop()
				await process_frame
				if game.help_level() == 1:
					break
			_check(game.help_level() == 1 and _finished.size() == count, "wrong tap keeps the round open: " + rid)
			# The world ignores a second tap within 280 ms of real time (a child's
			# double tap). Block real time on purpose, so no game time (help timers)
			# passes meanwhile.
			OS.delay_msec(320)
		await _tap(world, world.hit_rect(entry.target).get_center())
		_check(voice.is_playing(), "Camiel answers aloud: " + rid)
		for frame in 600:
			voice.stop()
			await process_frame
			if _finished.size() > count:
				break
		if not _check(_finished.size() == count + 1 and _finished.back() == rid, "round finished: " + rid):
			return false
	_check(wrong_done, "a wrong choice was tried in " + id)
	for frame in 10:
		await process_frame
	_check(game.get_node("Replay").is_visible_in_tree(), "finish screen shows Nog eens: " + id)
	await _click(game.find_child("back", false, false), "Terug from " + id)
	if not await _reach(SELECT, "lesson select after " + id):
		return false
	return _check(current_scene.get("_chapter") == LANGUAGE_TAB, "back in the Taalwereld tab after " + id)


## Waits until the scene at path is current and has had a few frames to settle.
func _reach(path: String, label: String) -> bool:
	for frame in 300:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			for settle in 12:
				await process_frame
			return true
	return _check(false, "reached " + label)


## Clicks the middle of a control with a real mouse press and release.
func _click(control: Control, label: String) -> void:
	if not _check(control != null and control.is_visible_in_tree(), "visible: " + label):
		return
	# Like a child: scroll a card that sits below the fold into view first.
	var parent := control.get_parent()
	while parent != null and not parent is ScrollContainer:
		parent = parent.get_parent()
	if parent != null:
		(parent as ScrollContainer).ensure_control_visible(control)
		for frame in 3:
			await process_frame
	var pos := control.get_global_rect().get_center()
	var view := Rect2(Vector2.ZERO, Vector2(root.size))
	_check(view.has_point(pos), "on screen: " + label)
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	Input.parse_input_event(move)
	await process_frame
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = pressed
		click.position = pos
		click.global_position = pos
		Input.parse_input_event(click)
		await process_frame


func _tap(world: Control, local: Vector2) -> void:
	var pos := world.get_global_rect().position + local
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 0
		touch.pressed = pressed
		touch.position = pos
		Input.parse_input_event(touch)
		await process_frame


func _find_world(node: Node) -> Control:
	if node is Control and node.has_method("hit_rect"):
		return node
	for child in node.get_children():
		var found := _find_world(child)
		if found != null:
			return found
	return null


func _end() -> void:
	if _failures > 0:
		push_error("Language end-to-end probe failed: %d" % _failures)
		quit(1)
		return
	print("Language end-to-end probe passed.")
	quit(0)


func _check(ok: bool, label: String) -> bool:
	if not ok:
		_failures += 1
		push_error("FAIL " + label)
	return ok
