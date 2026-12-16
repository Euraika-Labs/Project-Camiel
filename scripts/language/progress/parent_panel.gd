extends Control
## Parent overview of the language world: profile choice, progress per word,
## home tips and home activities. Works fully offline inside the game.

signal closed

const HOME_TIPS := preload("res://scripts/language/progress/home_tips.gd")
const ART_PATH := "res://scripts/language/world/art.gd"
const PROFILE_ICONS := {"p1": "hond", "p2": "kat", "p3": "konijn"}
const STATUS_TEXT := {
	"recognized": "Herkent zelf",
	"supported": "Oefent nog",
	"explored": "Verkend",
	"new": "Nog niet gezien",
}
const STATUS_HELP := {
	"recognized": "Zelf aangewezen in minstens twee verschillende situaties.",
	"supported": "Al geoefend, soms met hulp of in één situatie.",
	"explored": "Gezien tijdens vrij spelen of een verhaaltje.",
	"new": "Komt nog aan bod.",
}
const STATUS_COLORS := {
	"recognized": Color("2f7d4f"),
	"supported": Color("c27a12"),
	"explored": Color("3b6fa8"),
	"new": Color("7b8a86"),
}
const CATEGORY_TEXT := {
	"dier": "Dieren", "dieren": "Dieren", "animal": "Dieren", "animals": "Dieren",
	"ding": "Dingen", "dingen": "Dingen", "object": "Dingen", "objects": "Dingen", "toy": "Speelgoed",
	"speelgoed": "Speelgoed", "eten": "Eten en drinken", "food": "Eten en drinken",
	"huis": "In huis", "home": "In huis", "tuin": "In de tuin", "garden": "In de tuin", "natuur": "In de tuin",
	"lichaam": "Lichaam", "body": "Lichaam", "doen": "Doe-woorden", "werkwoord": "Doe-woorden",
	"verb": "Doe-woorden", "verbs": "Doe-woorden", "eigenschap": "Hoe is het?",
	"adjective": "Hoe is het?", "plaats": "Waar is het?", "ruimte": "Waar is het?",
	"preposition": "Waar is het?", "spatial": "Waar is het?",
}
const INK := Color("172f35")
const MUTED := Color("4d625c")
const PAPER := Color("f1f5f2")
const CARD := Color("ffffff")
const ACCENT := Color("386352")
const RESET_CONFIRM_SECONDS := 4.0

# Untyped on purpose: any node with the store API works (see store.gd).
var _store = null
var _words := {}
var _art: Variant = null
var _content: VBoxContainer
var _profile_buttons := {}
var _close_button: Button
var _reset_button: Button
var _export_label: Label
var _reset_armed := false
var _word_grids: Array[GridContainer] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if ResourceLoader.exists(ART_PATH):
		_art = load(ART_PATH)
	_build_frame()
	resized.connect(_update_columns)
	_refresh()
	_close_button.grab_focus.call_deferred()


func configure(store: Node, words: Dictionary) -> void:
	if _store != null and _store.changed.is_connected(_refresh):
		_store.changed.disconnect(_refresh)
	_store = store
	_words = words
	if _store != null:
		_store.changed.connect(_refresh)
	if is_node_ready():
		_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()


# --- Frame -------------------------------------------------------------------

func _build_frame() -> void:
	var background := ColorRect.new()
	background.color = PAPER
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(_label("CAMIEL · TAALWERELD", 15, ACCENT))
	titles.add_child(_label("Voor ouders", 34, INK))
	_close_button = _button("Terug naar het spel", "back")
	_close_button.name = "CloseButton"
	_close_button.pressed.connect(_close)
	header.add_child(_close_button)

	var profiles := HBoxContainer.new()
	profiles.name = "Profiles"
	profiles.add_theme_constant_override("separation", 10)
	column.add_child(profiles)
	var group := ButtonGroup.new()
	for index in 3:
		var id := "p%d" % (index + 1)
		var button := _button("Speler %d" % (index + 1), PROFILE_ICONS[id])
		button.name = "Profile_" + id
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_profile_pressed.bind(id))
		profiles.add_child(button)
		_profile_buttons[id] = button

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 16)
	scroll.add_child(_content)


func _refresh() -> void:
	if _content == null:
		return
	for child: Node in _content.get_children():
		_content.remove_child(child)
		child.queue_free()
	_word_grids.clear()
	if _store == null:
		_content.add_child(_card_with("Voortgang", [_label("De voortgang is nog niet geladen.", 18, MUTED)]))
		return
	var active: String = _store.active_profile()
	for id: String in _profile_buttons:
		var button: Button = _profile_buttons[id]
		button.set_pressed_no_signal(id == active)
		var plays: int = _store.activity_count(id)
		button.tooltip_text = "Nog niet gespeeld" if plays == 0 else "%d keer getikt" % plays
	var summary: Dictionary = _store.summary()
	_content.add_child(_overview(summary))
	_content.add_child(_tips(summary))
	_content.add_child(_activity(summary))
	_content.add_child(_word_list(summary))
	_content.add_child(_footer())
	_update_columns()


func _overview(summary: Dictionary) -> Control:
	var counts: Dictionary = _store.status_counts(_words.keys())
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	for status: String in ["recognized", "supported", "explored", "new"]:
		var tile := _panel(CARD, STATUS_COLORS[status])
		tile.custom_minimum_size = Vector2(220, 0)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var box := VBoxContainer.new()
		tile.add_child(box)
		box.add_child(_label(str(counts.get(status, 0)), 34, STATUS_COLORS[status]))
		box.add_child(_label(STATUS_TEXT[status], 18, INK))
		box.add_child(_label(STATUS_HELP[status], 14, MUTED))
		row.add_child(tile)
	var parts: Array[Control] = [row]
	if summary.is_empty():
		parts.append(_label("Speler %s heeft nog niet in de taalwereld gespeeld." % _store.active_profile().trim_prefix("p"), 16, MUTED))
	return _card_with("Overzicht van %d woorden" % _words.size(), parts)


func _tips(summary: Dictionary) -> Control:
	var parts: Array[Control] = []
	var tips: Array[Dictionary] = HOME_TIPS.word_tips(summary, _words, 3)
	if tips.is_empty():
		parts.append(_label("Alle woorden worden zelf herkend. Gebruik ze in nieuwe situaties: buiten, in een boekje, bij het eten.", 17, INK))
	for tip: Dictionary in tips:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 12)
		line.add_child(_icon_rect(tip["word"], 48))
		var text := VBoxContainer.new()
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.add_child(_label("%s · %s" % [tip["label"], STATUS_TEXT[tip["status"]]], 18, INK))
		text.add_child(_label(tip["tip"], 16, MUTED))
		line.add_child(text)
		parts.append(line)
	var general: Array[String] = HOME_TIPS.GENERAL_TIPS
	var index := int(_store.activity_count(_store.active_profile())) % general.size()
	parts.append(_label(general[index], 15, ACCENT))
	return _card_with("Thuistips", parts)


func _activity(summary: Dictionary) -> Control:
	var activity: Dictionary = HOME_TIPS.best_activity(summary)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	line.add_child(_icon_rect(activity["id"], 64))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_child(_label(activity["title"], 20, INK))
	text.add_child(_label(activity["text"], 16, MUTED))
	var labels: Array[String] = []
	for word: String in activity["words"]:
		labels.append(str(_words.get(word, {}).get("label", word)))
	text.add_child(_label("Woorden: " + ", ".join(labels), 14, ACCENT))
	line.add_child(text)
	return _card_with("Samen thuis spelen", [line])


func _word_list(summary: Dictionary) -> Control:
	var groups := {}
	var order: Array[String] = []
	for word: Variant in _words:
		var info: Dictionary = _words[word] if _words[word] is Dictionary else {}
		var category := str(info.get("category", ""))
		var group := str(CATEGORY_TEXT.get(category, category.capitalize() if category != "" else "Woorden"))
		if not groups.has(group):
			groups[group] = []
			order.append(group)
		groups[group].append(str(word))
	var parts: Array[Control] = []
	for group: String in order:
		parts.append(_label(group, 18, ACCENT))
		var grid := GridContainer.new()
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		for word: String in groups[group]:
			grid.add_child(_word_tile(word, summary.get(word, {})))
		_word_grids.append(grid)
		parts.append(grid)
	if order.is_empty():
		parts.append(_label("De woordenlijst is niet beschikbaar.", 16, MUTED))
	return _card_with("Alle woorden", parts)


func _word_tile(word: String, stats: Dictionary) -> Control:
	var status := str(stats.get("status", "new"))
	var tile := _panel(CARD, STATUS_COLORS[status])
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.name = "Word_" + word
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	tile.add_child(line)
	line.add_child(_icon_rect(word, 40))
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(text)
	var info: Dictionary = _words.get(word, {}) if _words.get(word) is Dictionary else {}
	text.add_child(_label(str(info.get("label", word)), 18, INK))
	text.add_child(_label(STATUS_TEXT[status], 14, STATUS_COLORS[status]))
	if not stats.is_empty():
		var detail := "zelf %d · met hulp %d · %d situatie%s" % [
			int(stats.get("independent", 0)),
			int(stats.get("assisted", 0)) + int(stats.get("demonstrated", 0)),
			stats.get("contexts", []).size(),
			"" if stats.get("contexts", []).size() == 1 else "s",
		]
		text.add_child(_label(detail, 13, MUTED))
	return tile


func _footer() -> Control:
	var parts: Array[Control] = []
	parts.append(_label("Zelf herkennen telt pas als je kind het woord zonder hulp aanwijst in twee verschillende situaties. Vrij ontdekken, voordoen en nazeggen tellen niet als zelf herkennen. Er wordt geen microfoon gebruikt en niets verlaat dit apparaat.", 15, MUTED))
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 10)
	actions.add_theme_constant_override("v_separation", 10)
	var export_button := _button("Bewaar voor het ouderdashboard", "parent")
	export_button.name = "ExportButton"
	export_button.pressed.connect(_on_export_pressed)
	actions.add_child(export_button)
	_reset_button = _button("Wis taalvoortgang van deze speler", "")
	_reset_button.name = "ResetButton"
	_reset_button.pressed.connect(_on_reset_pressed)
	_reset_armed = false
	actions.add_child(_reset_button)
	parts.append(actions)
	_export_label = _label("", 14, MUTED)
	_export_label.visible = false
	parts.append(_export_label)
	return _card_with("Privacy en beheer", parts)


func _update_columns() -> void:
	var columns := clampi(int(size.x / 300.0), 1, 4)
	for grid: GridContainer in _word_grids:
		grid.columns = columns


# --- Actions -----------------------------------------------------------------

func _on_profile_pressed(id: String) -> void:
	if _store != null:
		_store.select_profile(id)
		_refresh()


func _on_reset_pressed() -> void:
	if _store == null:
		return
	if not _reset_armed:
		_reset_armed = true
		_reset_button.text = "Tik nog eens om te wissen"
		var button := _reset_button
		get_tree().create_timer(RESET_CONFIRM_SECONDS).timeout.connect(func() -> void:
			if is_instance_valid(button) and button == _reset_button and _reset_armed:
				_reset_armed = false
				button.text = "Wis taalvoortgang van deze speler")
		return
	_reset_armed = false
	_store.reset_profile(_store.active_profile())
	_refresh()


func _on_export_pressed() -> void:
	if _store == null:
		return
	var text: String = _store.export_json()
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), "language_progress.json", "application/json")
		_export_label.text = "Het bestand language_progress.json staat in je downloads. Open het in het ouderdashboard."
	else:
		var path := ProjectSettings.globalize_path(str(_store.get("storage_path")))
		_export_label.text = "Open dit bestand in het ouderdashboard: " + path
	_export_label.visible = true


# --- Building blocks ---------------------------------------------------------

func _card_with(title: String, parts: Array) -> Control:
	var card := _panel(CARD, Color("cbd9d0"))
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	box.add_child(_label(title, 24, INK))
	for part: Variant in parts:
		box.add_child(part)
	return card


func _panel(fill: Color, border: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _button(text: String, icon_id: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 64)
	button.add_theme_font_size_override("font_size", 20)
	button.focus_mode = Control.FOCUS_ALL
	var texture := _icon(icon_id)
	if texture != null:
		button.icon = texture
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 44)
	return button


func _icon_rect(id: String, edge: int) -> Control:
	var rect := TextureRect.new()
	rect.custom_minimum_size = Vector2(edge, edge)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture = _icon(id)
	return rect


func _icon(id: String) -> Texture2D:
	if _art == null or id == "":
		return null
	var texture: Variant = _art.icon(id)
	return texture if texture is Texture2D else null
