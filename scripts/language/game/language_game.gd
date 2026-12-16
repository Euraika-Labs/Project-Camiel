extends Control

signal transition_requested(target_path: String)
signal round_started(round_id: String)
signal round_finished(round_id: String, assisted: bool)

const Catalog := preload("res://scripts/language/content/catalog.gd")
const Tile := preload("res://scripts/language/game/tile.gd")
const World := preload("res://scenes/language/world/world.tscn")
const ParentPanel := preload("res://scenes/language/progress/parent_panel.tscn")
## The Taalwereld lives in the Lessen screen as its own tab; leaving returns there.
const MENU := "res://scenes/lesson_select.tscn"

## What to open straight away, set by the Lessen screen just before it changes
## scene: "adventure:<id>", "explore:home", "explore:garden", "practice" or
## "parent". Empty shows the overview. Read once, then cleared.
static var launch := ""
## Set on the way out so the Lessen screen reopens its Taalwereld tab.
static var returning := false

enum Phase { OVERVIEW, PROMPT, WAIT, RESPONSE, SAY, FINISHED, PARENT, LEAVING }

const STORE := preload("res://scripts/language/progress/store.gd")
## Made in _ready(): a node made here would leak if the scene is freed unused.
var _store: STORE
var _world: Variant
var _panel: Variant
var _phase := Phase.OVERVIEW
var _round: Dictionary = {}
var _route: Array[Dictionary] = []
var _story: Dictionary = {}
var _index := 0
var _help := 0
var _elapsed := 0.0
var _generation := 0
var _moving_to := ""
var _advance := false
var _title: Label
## Opened from a Lessen card: back goes straight back to Lessen.
var _launched := false
var _repeat: Button
var _parents: Button
var _next: Button
var _again: Button


func _ready() -> void:
	_store = STORE.new()
	_title = Label.new()
	_store.name = "LanguageStore"
	add_child(_store)
	for adventure in Catalog.adventures():
		var button := Tile.make(adventure.icon, adventure.title, start_adventure.bind(adventure.id))
		button.name = adventure.id
		$Overview.add_child(button)
	$Overview.add_child(Tile.make("home", "Thuis", start_explore.bind("home"), Color("ffe49a")))
	$Overview.add_child(Tile.make("garden", "Tuin", start_explore.bind("garden"), Color("c4efa5")))
	$Overview.add_child(Tile.make("play", "Oefenen", _practice, Color("ffccba")))
	var back := Tile.make("back", "", _back)
	_repeat = Tile.make("repeat", "", repeat_prompt)
	_parents = Tile.make("parent", "", _open_parent)
	_next = Tile.make("play", "", _next_page, Color("ffe49a"))
	_again = Tile.make("play", "Nog eens", _restart, Color("ffe49a"))
	_again.name = "Replay"
	for control in [back, _repeat, _parents, _next, _again, _title]:
		add_child(control)
	ScreenLayout.place(back, Vector4.ZERO, Vector4(16, 10, 106, 96))
	ScreenLayout.place(_repeat, Vector4(1, 0, 1, 0), Vector4(-204, 10, -114, 96))
	for button in [_parents, _next]:
		ScreenLayout.place(button, Vector4(1, 0, 1, 0), Vector4(-106, 10, -16, 96))
	ScreenLayout.place(_again, Vector4(0.5, 0.5, 0.5, 0.5), Vector4(-148, -86, 148, 166))
	ScreenLayout.place(_title, Vector4(0, 0, 1, 0), Vector4(114, 10, -212, 96))
	_title.add_theme_font_size_override("font_size", 30)
	_title.add_theme_color_override("font_color", Color("20455a"))
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.clip_text = true
	_overview()
	VoiceManager.bind_scene(self, "tw_welcome")
	if not launch.is_empty():
		_launched = true
		# Deferred after bind_scene's own deferred welcome: _present() stops it.
		_open_launch.call_deferred(launch)
		launch = ""


func _open_launch(target: String) -> void:
	var kind := target.get_slice(":", 0)
	var id := target.get_slice(":", 1)
	match kind:
		"adventure":
			start_adventure(id)
		"explore":
			start_explore(id)
		"practice":
			_practice()
		"parent":
			_open_parent()


func current_round() -> Dictionary:
	return _round.duplicate(true)


func help_level() -> int:
	return _help


func _reset() -> void:
	_generation += 1
	VoiceManager.stop()
	_moving_to = ""
	_help = 0
	_round = {}
	_elapsed = 0.0
	_advance = false
	if is_instance_valid(_world):
		remove_child(_world)
		_world.queue_free()
		_world = null
	$Overview.hide()
	_parents.hide()
	_next.hide()
	_again.hide()
	_repeat.disabled = false


func _overview() -> void:
	_reset()
	_phase = Phase.OVERVIEW
	_title.text = "Taalwereld"
	$Overview.show()
	_parents.show()


func start_adventure(id: String) -> void:
	for adventure in Catalog.adventures():
		if adventure.id != id:
			continue
		_story = adventure
		_route.clear()
		for key in adventure.rounds:
			_route.append(Catalog.round_by_id(key))
		_present(0)
		return


func start_explore(world: String) -> void:
	_story = {}
	_route.clear()
	for entry in Catalog.rounds():
		if entry.mode == "explore" and entry.world == world:
			_route.append(entry)
	_present(0)


func _practice() -> void:
	var candidates := Catalog.practice_rounds()
	_story = {}
	_route.clear()
	if not candidates.is_empty():
		_route.append(_store.choose_round(candidates))
	_present(0)


func _present(index: int) -> void:
	if index >= _route.size() or _route[index].is_empty():
		_overview()
		return
	_reset()
	_index = index
	_round = _route[index]
	_phase = Phase.PROMPT
	var free_play: bool = _round.mode == "explore"
	_next.visible = free_play and _route.size() > 1
	_title.text = _story.get("title", "Ontdekken" if free_play else "Oefenen")
	_world = World.instantiate()
	_world.name = "World"
	add_child(_world)
	ScreenLayout.place(_world, Vector4(0, 0, 1, 1), Vector4(0, 106, 0, 0))
	_world.item_tapped.connect(_tap.bind(_generation))
	_world.arrived.connect(_arrived.bind(_generation))
	_world.present(_round)
	_world.set_interactive(true)
	if index == 0 and not _story.is_empty():
		VoiceManager.enqueue(_story.intro_cue)
	VoiceManager.enqueue(_round.prompt)
	round_started.emit(_round.id)


func _next_page() -> void:
	if _next.visible:
		_present((_index + 1) % _route.size())


func _restart() -> void:
	if _story.is_empty():
		_practice()
	else:
		_present(0)


func repeat_prompt() -> void:
	match _phase:
		Phase.OVERVIEW:
			VoiceManager.play("tw_welcome")
		Phase.PROMPT, Phase.WAIT:
			_phase = Phase.PROMPT
			_elapsed = 0.0
			VoiceManager.play(_round.prompt)
		Phase.FINISHED:
			VoiceManager.play(_story.get("outro_cue", "tw_finished"))


# One clock owned by this scene: no timer callbacks survive navigation.
func _process(delta: float) -> void:
	match _phase:
		Phase.PROMPT:
			if not VoiceManager.is_playing():
				_phase = Phase.WAIT
		Phase.WAIT:
			if _round.mode == "explore":
				return
			_elapsed += delta
			if _elapsed < 5.0:
				return
			_elapsed = 0.0
			_help += 1
			match _help:
				1:
					VoiceManager.play(_round.prompt)
				2:
					_world.highlight(_round.target, 2)
					VoiceManager.play("tw_help")
				3:
					_respond(_round.target, true)
		Phase.RESPONSE, Phase.SAY:
			if VoiceManager.is_playing() or not _moving_to.is_empty():
				return
			_elapsed += delta
			if _phase == Phase.SAY:
				if _elapsed >= 2.5:
					_complete()
			elif _elapsed >= 0.35:
				_after_response()


func _tap(id: String, generation: int) -> void:
	if generation == _generation and _phase in [Phase.PROMPT, Phase.WAIT]:
		_respond(id, false)


func _item(id: String) -> Dictionary:
	for entry in _round.items:
		if entry.id == id:
			return entry
	return {}


func _respond(id: String, demo: bool) -> void:
	var selected := _item(id)
	if selected.is_empty():
		return
	var exploring: bool = _round.mode == "explore"
	var target := selected if exploring else _item(_round.target)
	_advance = not exploring and id == _round.target
	_phase = Phase.RESPONSE
	_repeat.disabled = true
	_elapsed = 0.0
	_world.set_interactive(false)
	_world.clear_hint()
	_moving_to = id
	_world.approach(id, _round.action if _advance else "approach")
	VoiceManager.play(selected.cue)
	if exploring:
		VoiceManager.enqueue(Catalog.words()[selected.word].example_cue)
	elif not _advance:
		VoiceManager.enqueue(_round.retry)
	elif not demo:
		VoiceManager.enqueue(_round.success)
	if not _store.record({
		"word": target.word, "context": _round.context, "round_id": _round.id,
		"mode": _round.mode, "selected": selected.word, "correct": _advance and not demo,
		"help": _help, "demonstrated": demo
	}):
		push_warning("Taalvoortgang niet opgeslagen")


func _arrived(id: String, generation: int) -> void:
	if generation == _generation and id == _moving_to:
		_moving_to = ""


func _after_response() -> void:
	_elapsed = 0.0
	if not _advance:
		_phase = Phase.WAIT
		_repeat.disabled = false
		_world.set_interactive(true)
		if _round.mode != "explore":
			_help = maxi(1, _help)
			if _help == 2:
				_world.highlight(_round.target, 2)
			_phase = Phase.PROMPT
			VoiceManager.play(_round.prompt)
	elif _story.is_empty() and _help < 3:
		_phase = Phase.SAY
		VoiceManager.play("tw_try_saying")
		VoiceManager.enqueue(Catalog.word(_item(_round.target).word).name_cue)
	else:
		_complete()


func _complete() -> void:
	var generation := _generation
	round_finished.emit(_round.id, _help > 0)
	if generation != _generation:
		return
	if _index + 1 < _route.size():
		_present(_index + 1)
		return
	_reset()
	_phase = Phase.FINISHED
	_title.text = "Samen gespeeld!"
	_again.show()
	_parents.show()
	repeat_prompt()


func _open_parent() -> void:
	if _phase not in [Phase.OVERVIEW, Phase.FINISHED]:
		return
	_reset()
	_phase = Phase.PARENT
	_panel = ParentPanel.instantiate()
	add_child(_panel)
	_panel.closed.connect(_close_parent)
	_panel.configure(_store, Catalog.words())


func _close_parent() -> void:
	if _phase == Phase.PARENT:
		if is_instance_valid(_panel):
			_panel.queue_free()
		_panel = null
		if _launched:
			_leave()
			return
		_overview()
		repeat_prompt()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back()


func _back() -> void:
	match _phase:
		Phase.LEAVING:
			return
		Phase.PARENT:
			_close_parent()
		Phase.OVERVIEW:
			_leave()
		_:
			if _launched:
				_leave()
				return
			_overview()
			repeat_prompt()


func _leave() -> void:
	_reset()
	_phase = Phase.LEAVING
	returning = true
	transition_requested.emit(MENU)
	get_tree().change_scene_to_file.call_deferred(MENU)


func _exit_tree() -> void:
	VoiceManager.stop()
