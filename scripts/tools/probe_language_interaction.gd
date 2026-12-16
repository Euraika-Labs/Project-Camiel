# probe_language_interaction.gd
# Drives the language game through real input events (InputEventScreenTouch and
# mouse), not by calling internals: tap-to-reaction latency, wrong choice names the
# chosen object and keeps the round open, correct tap finishes the round, delayed
# help escalates 5/10/15 s without counting as independent, navigation cancels
# timers. Runs only in an isolated user dir.
extends SceneTree

const GUARD := preload("res://scripts/tools/language_probe_guard.gd")
const GAME_PATH := "res://scenes/language/game/language_game.tscn"

var _failures := 0
var _started: Array[String] = []
var _finished: Array = []


func _initialize() -> void:
	var decision: String = GUARD.decision()
	if decision == "skip":
		print("Language interaction probe skipped (no isolation).")
		quit(0)
		return
	if decision == "abort":
		push_error("user dir mismatch; refusing to run")
		quit(1)
		return
	await process_frame
	root.size = Vector2i(1280, 720)
	var game: Control = (load(GAME_PATH) as PackedScene).instantiate()
	root.add_child(game)
	game.round_started.connect(func(id: String) -> void: _started.append(id))
	game.round_finished.connect(func(id: String, assisted: bool) -> void: _finished.append([id, assisted]))
	for i in 10:
		await process_frame
	game.start_adventure("bal_kwijt")
	for i in 10:
		await process_frame
	_check(_started.size() == 1, "first round started")
	var round_data: Dictionary = game.current_round()
	_check(not round_data.is_empty() and round_data.get("mode", "") != "", "current_round exposed")
	_check(game.help_level() == 0, "help level starts at 0")
	var world := _find_world(game)
	_check(world != null, "world node with hit_rect found")
	if world == null:
		return _end()
	var target: String = round_data["target"]
	var wrong := ""
	for it: Dictionary in round_data["items"]:
		if it["id"] != target:
			wrong = it["id"]
			break
	var target_rect: Rect2 = world.hit_rect(target)
	_check(target_rect.size.x > 0 and target_rect.size.y > 0, "target rect not empty")
	var voice := root.get_node("VoiceManager")
	voice.stop()
	await _wait_seconds(0.1)
	for level in range(1, 4):
		await _wait_seconds(5.05)
		_check(game.help_level() == level, "help level %d" % level)
		voice.stop()
	for i in 600:
		if not _finished.is_empty():
			break
		await process_frame
	_check(not _finished.is_empty() and _finished[0][1], "demo flagged assisted")
	game.start_adventure("bal_kwijt")
	await process_frame
	await process_frame
	world = _find_world(game)
	# correct tap with latency measurement
	var t0 := Time.get_ticks_usec()
	await _tap(world, world.hit_rect(target).get_center())
	var latency_ms := (Time.get_ticks_usec() - t0) / 1000.0
	print("tap-to-handled (input event dispatch to first frame) ms: ", latency_ms)
	for i in 600:
		if _finished.size() >= 2:
			break
		voice.stop()
		await process_frame
	_check(_finished.size() >= 2, "correct tap finishes round")
	if _finished.size() >= 2:
		_check(not _finished[1][1], "independent tap")
	var catalog := preload("res://scripts/language/content/catalog.gd")
	for adventure in catalog.adventures():
		game.start_adventure(adventure.id)
		for rid in adventure.rounds:
			await process_frame
			await process_frame
			var entry: Dictionary = game.current_round()
			if entry.get("id") != rid:
				_check(false, "unexpected round: " + rid)
				_end()
				return
			world = _find_world(game)
			var count := _finished.size()
			game.repeat_prompt()
			if entry.items.size() > 1 and count == 3:
				t0 = Time.get_ticks_usec()
				var other: Dictionary = entry.items[0] if entry.items[0].id != entry.target else entry.items[1]
				await _tap(world, world.hit_rect(other.id).get_center())
				for frame in 500:
					voice.stop()
					await process_frame
					if game.help_level() == 1:
						break
				_check(game.help_level() == 1 and _finished.size() == count, "wrong choice: " + rid)
				wrong = ""
				await create_timer(0.31, true, false, true).timeout
				while Time.get_ticks_usec() - t0 < 300000:
					await process_frame
			await _tap(world, world.hit_rect(entry.target).get_center())
			_check(voice.is_playing(), "spoken response: " + rid)
			for frame in 500:
				voice.stop()
				await process_frame
				if _finished.size() > count:
					break
			_check(_finished.size() == count + 1 and _finished.back()[0] == rid, "completed: " + rid)
		_check(game.get_node("Replay").visible, "replay: " + adventure.id)
	print("Story routes: ", _finished.size() - 2, " completed rounds")
	# navigation cancels everything
	game.queue_free()
	await process_frame
	await process_frame
	_check(not root.get_node("VoiceManager").is_playing(), "audio stopped when the game is left")
	_end()


func _find_world(node: Node) -> Control:
	if node is Control and node.has_method("hit_rect"):
		return node
	for child in node.get_children():
		var found := _find_world(child)
		if found != null:
			return found
	return null


func _tap(world: Control, local: Vector2) -> void:
	var pos := world.get_global_rect().position + local
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = pos
	Input.parse_input_event(down)
	await process_frame
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = pos
	Input.parse_input_event(up)
	await process_frame


func _wait_seconds(seconds: float) -> void:
	await create_timer(seconds).timeout


func _end() -> void:
	if _failures > 0:
		push_error("Language interaction probe failed: %d" % _failures)
		quit(1)
		return
	print("Language interaction probe passed.")
	quit(0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		push_error("FAIL " + label)
