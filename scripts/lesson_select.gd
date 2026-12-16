# lesson_select.gd
# The lesson-select screen the archived game never had (D-31). Its reason to
# exist is a recorded defect: lessons 2 through 5 existed as scenes and were
# unreachable, because the main menu only ever linked lesson 1. The fix is
# structural rather than a second hardcoded link -- one typed table below is
# the single source of truth for every lesson's identifier, scene path, label
# and icon (D-33), and the buttons, the transitions and the headless probe all
# read that same table. A lesson that is in the table is reachable; a lesson
# that is not in the table does not pretend to exist.
extends Control

# ── Signals ──────────────────────────────────────────────────────

# Observability-only, emitted one line before the deferred engine call it
# shadows -- the same seam the title screen, the main menu and the intro level
# already carry, because a deferred scene change cannot be counted from
# outside.
signal transition_requested(target_path: String)

# ── Constants ────────────────────────────────────────────────────

## Every lesson this screen offers. Plans 03-04 and 03-05 append their own
## entries as each lesson's scene lands; an entry whose scene does not exist
## yet fails the lesson-select probe loudly, which is the whole point -- the
## probe iterates this table and loads every path, so the table can never
## advertise a lesson that is not there.
const LESSON_CATALOG := preload("res://scripts/lesson_catalog.gd")
const LESSONS := LESSON_CATALOG.LESSONS

const LESSON_CARD := preload("res://scenes/ui/lesson_card.tscn")
const MAIN_MENU_PATH := "res://scenes/main_menu.tscn"

## The Taalwereld (language world) is the last tab, after the chapters. Its
## cards open one activity straight away; they are not lessons, so they live
## outside LESSONS and %LessonGrid and never touch lesson progress.
const LANGUAGE_GAME := preload("res://scripts/language/game/language_game.gd")
const LANGUAGE_PATH := "res://scenes/language/game/language_game.tscn"
const LANGUAGE_CATALOG := preload("res://scripts/language/content/catalog.gd")
const LANGUAGE_ART := preload("res://scripts/language/world/art.gd")
## The tab index of the Taalwereld: one past the last chapter.
const LANGUAGE_TAB := 2  # == LESSON_CATALOG.CHAPTERS.size(); checked in _ready()

# ── Private state ────────────────────────────────────────────────

var _transitioning := false
## Every lesson card, in lesson order; only the open chapter's cards are shown.
var _buttons: Array[Button] = []
## The cards of the chapter on screen, which the arrow keys move between.
var _shown: Array[Button] = []
var _chapter_tabs: Array[Button] = []
var _chapter := 0
## The Taalwereld cards, in their own scroll window beside the lesson grid.
const LANGUAGE_TITLE_SIZE := 24  # the lesson cards' title size
const LANGUAGE_TITLE_MIN := 18
var _language_buttons: Array[Button] = []
var _language_scroll: ScrollContainer
var _language_grid: GridContainer


# ── Lifecycle ────────────────────────────────────────────────────

func _ready() -> void:
	VoiceManager.bind_scene(self, "lesson_select")
	assert(LANGUAGE_TAB == LESSON_CATALOG.CHAPTERS.size(), "the Taalwereld tab follows the last chapter")
	_build_buttons()
	_build_chapter_tabs()
	_build_language_cards()
	_chapter = _start_chapter()
	_show_chapter(_chapter, false)
	_refresh_progress()
	ProgressTracker.progress_changed.connect(_refresh_progress)
	ScreenLayout.layout_changed.connect(_layout_screen)
	# The scroll window's height follows every window size, not only rotation.
	get_viewport().size_changed.connect(func() -> void: _layout_screen(ScreenLayout.portrait))
	_layout_screen(ScreenLayout.portrait)
	%BackButton.pressed.connect(_on_back_button_pressed)
	%CelebrationButton.pressed.connect(_on_lesson_button_pressed.bind(LESSON_CATALOG.CELEBRATION_PATH))
	if not _shown.is_empty():
		_shown[0].grab_focus()


# ── Internal helpers ─────────────────────────────────────────────

## Builds one button per table entry. Each button's node name is its lesson's
## identifier, so a probe can find a lesson's button without knowing the grid's
## child order, and each entry's path is carried into the handler through bound
## context rather than a wrapper lambda (this project's convention).
func _build_buttons() -> void:
	var grid: GridContainer = %LessonGrid
	for lesson: Dictionary in LESSONS:
		var button := LESSON_CARD.instantiate() as Button
		button.name = String(lesson["id"])
		# Safe before the node enters the tree: menu_button.gd stores both
		# exported values and applies them in its own ready callback.
		button.label_text = String(lesson["label"])
		button.icon_kind = String(lesson["icon"])
		button.icon_colors = PackedColorArray(lesson.get("icon_colors", []))
		button.caption = String(lesson["caption"])
		button.accessibility_name = "%s, %s" % [button.label_text, button.caption]
		var illustration: TextureRect = button.get_node("%Illustration")
		illustration.texture = load(String(lesson["preview"])) as Texture2D
		grid.add_child(button)
		button.pressed.connect(_on_lesson_card_pressed.bind(button, String(lesson["path"])))
		_buttons.append(button)


## One tab per chapter, on its own row above the cards.
func _build_chapter_tabs() -> void:
	var tabs := HBoxContainer.new()
	tabs.name = "ChapterTabs"
	tabs.add_theme_constant_override("separation", 12)
	var group := ButtonGroup.new()
	for chapter in LESSON_CATALOG.CHAPTERS.size() + 1:
		var tab := Button.new()
		tab.name = "LanguageTab" if chapter == LANGUAGE_TAB else "Chapter%dTab" % (chapter + 1)
		tab.toggle_mode = true
		tab.button_group = group
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.add_theme_font_size_override("font_size", 18)
		# The open chapter reads as a dark green tab with white text, like the
		# "Afgerond" badge; the other tab stays a light card.
		var chosen := StyleBoxFlat.new()
		chosen.bg_color = Color(0.13, 0.30, 0.23)
		chosen.set_corner_radius_all(26)
		for state in ["pressed", "hover_pressed"]:
			tab.add_theme_stylebox_override(state, chosen)
		for state in ["font_pressed_color", "font_hover_pressed_color"]:
			tab.add_theme_color_override(state, Color.WHITE)
		tab.pressed.connect(_on_chapter_tab_pressed.bind(chapter))
		tabs.add_child(tab)
		_chapter_tabs.append(tab)
	var content: Node = %LessonScroll.get_parent()
	content.add_child(tabs)
	content.move_child(tabs, %LessonScroll.get_index())


## One card per Taalwereld activity: the six adventures, free exploring at
## home and in the garden, practice and the parents' view.
func _build_language_cards() -> void:
	_language_scroll = ScrollContainer.new()
	_language_scroll.name = "LanguageScroll"
	_language_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_language_scroll.visible = false
	_language_grid = GridContainer.new()
	_language_grid.name = "LanguageGrid"
	_language_grid.add_theme_constant_override("h_separation", 20)
	_language_grid.add_theme_constant_override("v_separation", 20)
	_language_scroll.add_child(_language_grid)
	var content: Node = %LessonScroll.get_parent()
	content.add_child(_language_scroll)
	content.move_child(_language_scroll, %LessonScroll.get_index() + 1)
	var entries: Array[Dictionary] = []
	for adventure: Dictionary in LANGUAGE_CATALOG.adventures():
		entries.append({"id": String(adventure["id"]), "label": String(adventure["title"]), "caption": "Verhaal",
			"icon": "stars", "art": String(adventure.get("icon", adventure["id"])), "launch": "adventure:" + String(adventure["id"])})
	entries.append({"id": "home", "label": "Thuis", "caption": "Ontdekken", "icon": "home", "art": "home", "launch": "explore:home"})
	entries.append({"id": "garden", "label": "Tuin", "caption": "Ontdekken", "icon": "walk", "art": "garden", "launch": "explore:garden"})
	entries.append({"id": "practice", "label": "Woordjes oefenen", "caption": "Oefenen", "icon": "play", "art": "play", "launch": "practice"})
	entries.append({"id": "parent", "label": "Woordvoortgang", "caption": "Voor ouders", "icon": "medal", "art": "parent", "launch": "parent"})
	for entry in entries:
		var button := LESSON_CARD.instantiate() as Button
		button.name = "Language_" + entry["id"]
		# Like the lesson cards: the small line says what kind ("Les 1" there,
		# "Verhaal" here), the large line is the name.
		button.label_text = entry["caption"]
		button.icon_kind = entry["icon"]
		button.caption = entry["label"]
		button.accessibility_name = "%s, %s" % [entry["label"], entry["caption"]]
		var illustration: TextureRect = button.get_node("%Illustration")
		illustration.texture = LANGUAGE_ART.icon(entry["art"])
		illustration.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		# Story titles are longer than lesson names: they may wrap instead of
		# pushing past the card's edge (_fit_language_titles picks the size).
		(button.get_node("%Caption") as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_language_grid.add_child(button)
		button.pressed.connect(_on_language_card_pressed.bind(String(entry["launch"])))
		_language_buttons.append(button)


## Opens the chapter that holds the next lesson to play.
func _start_chapter() -> int:
	if LANGUAGE_GAME.returning:
		LANGUAGE_GAME.returning = false
		return LANGUAGE_TAB
	var next := LESSON_CATALOG.next_unfinished_index(ProgressTracker.completed_lesson_ids())
	return LESSON_CATALOG.chapter_of(next) if next >= 0 else 0


func _show_chapter(chapter: int, focus_first := true) -> void:
	_chapter = chapter
	_shown.clear()
	var language := chapter == LANGUAGE_TAB
	%LessonScroll.visible = not language
	if _language_scroll != null:
		_language_scroll.visible = language
	for index in _buttons.size():
		var inside := not language and LESSON_CATALOG.chapter_of(index) == chapter
		_buttons[index].visible = inside
		if inside:
			_shown.append(_buttons[index])
	if language:
		_shown.append_array(_language_buttons)
	for tab_index in _chapter_tabs.size():
		_chapter_tabs[tab_index].set_pressed_no_signal(tab_index == chapter)
	%LessonScroll.scroll_vertical = 0
	if _language_scroll != null:
		_language_scroll.scroll_vertical = 0
	_wire_focus_order()
	if focus_first and not _shown.is_empty():
		_shown[0].grab_focus()


func _on_chapter_tab_pressed(chapter: int) -> void:
	if chapter != _chapter:
		_show_chapter(chapter)


func _refresh_progress() -> void:
	var completed := ProgressTracker.completed_lesson_ids()
	for index in _buttons.size():
		var button := _buttons[index]
		button.completed = completed.has(String(button.name))
		var unlocked := LESSON_CATALOG.is_unlocked(index, completed)
		button.locked_text = "" if unlocked else "Je moet eerst les %d afmaken." % LESSON_CATALOG.required_lesson_number(index)
		if not unlocked:
			button.accessibility_description = "Op slot. " + button.locked_text
		else:
			button.accessibility_description = "Afgerond" if button.completed else ""
	%ProgressSummary.text = "%d van %d afgerond" % [completed.size(), LESSONS.size()]
	%ProgressSummary.visible = not completed.is_empty()
	var celebration: Button = %CelebrationButton
	var can_celebrate := completed.size() == LESSONS.size()
	if celebration.visible != can_celebrate:
		celebration.visible = can_celebrate
		_wire_focus_order()


func _layout_screen(portrait: bool) -> void:
	%LessonGrid.columns = 2 if portrait else 3
	var card_size := Vector2(348, 226)
	var photo_height := 142.0
	if portrait:
		card_size = Vector2(276, 194)
		photo_height = 110.0
	elif ScreenLayout.short_landscape:
		card_size.y = 172.0
		photo_height = 86.0
	for chapter in _chapter_tabs.size():
		var info: Dictionary = {"title": "Taalwereld", "subtitle": "Woordjes"} if chapter == LANGUAGE_TAB else LESSON_CATALOG.CHAPTERS[chapter]
		# Two short lines fit a narrow phone; one line reads easier on a wide screen.
		_chapter_tabs[chapter].text = "%s%s%s" % [info["title"], "
" if portrait else " · ", info["subtitle"]]
		_chapter_tabs[chapter].custom_minimum_size = Vector2(0, 60 if portrait else 50)
	for button: Button in _buttons + _language_buttons:
		button.custom_minimum_size = card_size
		button.get_node("%Photo").custom_minimum_size.y = photo_height
	_fit_language_titles(card_size.x, photo_height)
	if _language_grid != null:
		_language_grid.columns = %LessonGrid.columns
	# The grid scrolls inside whatever height is left between heading and footer.
	var columns: int = %LessonGrid.columns
	var footer_room := (104.0 if ScreenLayout.short_landscape else 90.0)
	var tabs_room := (60.0 if portrait else 50.0) + 16.0
	var free_height := get_viewport_rect().size.y - 36.0 - 58.0 - tabs_room - footer_room - 2.0 * 16.0 - 8.0
	%LessonScroll.custom_minimum_size = Vector2(
		columns * card_size.x + (columns - 1) * 20.0 + 18.0,
		maxf(card_size.y, free_height))
	if _language_scroll != null:
		_language_scroll.custom_minimum_size = %LessonScroll.custom_minimum_size
	var footer_height := 104.0 if ScreenLayout.short_landscape else 90.0
	%BackButton.custom_minimum_size.y = footer_height
	%CelebrationButton.custom_minimum_size.y = footer_height
	_wire_focus_order()


## Arrows follow the visible rows. Tab visits every card and the exit.
func _wire_focus_order() -> void:
	var cards := _shown
	var total := cards.size()
	var columns: int = %LessonGrid.columns
	var back: Button = %BackButton
	var celebration: Button = %CelebrationButton
	if total == 0:
		return
	var final_button := celebration if celebration.visible else back
	for i in total:
		var button := cards[i]
		var is_left_edge := i % columns == 0
		var is_right_edge := i % columns == columns - 1 or i == total - 1
		button.focus_neighbor_left = button.get_path_to(button if is_left_edge else cards[i - 1])
		button.focus_neighbor_right = button.get_path_to(button if is_right_edge else cards[i + 1])
		var tab := _chapter_tabs[_chapter] if _chapter < _chapter_tabs.size() else button
		button.focus_neighbor_top = button.get_path_to(cards[i - columns] if i >= columns else tab)
		var bottom := celebration if celebration.visible and i % columns > 0 else back
		button.focus_neighbor_bottom = button.get_path_to(cards[i + columns] if i + columns < total else bottom)
		button.focus_previous = button.get_path_to(final_button if i == 0 else cards[i - 1])
		button.focus_next = button.get_path_to(back if i == total - 1 else cards[i + 1])
	back.focus_neighbor_top = back.get_path_to(cards[maxi(0, total - columns)])
	back.focus_neighbor_bottom = back.get_path_to(cards[0])
	back.focus_previous = back.get_path_to(cards.back())
	back.focus_next = back.get_path_to(celebration if celebration.visible else cards[0])
	back.focus_neighbor_right = back.get_path_to(final_button)
	celebration.focus_previous = celebration.get_path_to(back)
	celebration.focus_next = celebration.get_path_to(cards[0])
	celebration.focus_neighbor_left = celebration.focus_previous
	celebration.focus_neighbor_top = celebration.get_path_to(cards.back())
	celebration.focus_neighbor_bottom = celebration.focus_next
	for tab_index in _chapter_tabs.size():
		var tab := _chapter_tabs[tab_index]
		tab.focus_neighbor_bottom = tab.get_path_to(cards[0])
		tab.focus_neighbor_left = tab.get_path_to(_chapter_tabs[maxi(0, tab_index - 1)])
		tab.focus_neighbor_right = tab.get_path_to(_chapter_tabs[mini(_chapter_tabs.size() - 1, tab_index + 1)])


# ── Signal handlers ──────────────────────────────────────────────

## The same one-shot guard and deferred scene change the two shipped screens
## use (D-15). target_path comes from the table entry this button was built
## from, bound at connection time.
## A locked card explains itself instead of opening its lesson.
func _on_lesson_card_pressed(button: Button, target_path: String) -> void:
	if button.is_locked():
		_nudge_locked(button)
		return
	_on_lesson_button_pressed(target_path)


## Shrinks each Taalwereld title until it fits on one line beside the stars,
## down to a readable floor. A title still too long wraps onto two lines, and
## its picture gives up one line of height so the card keeps its size.
func _fit_language_titles(card_width: float, photo_height: float) -> void:
	# Card padding (12 + 12), the stars icon (51) and the gap after it (9).
	var room := card_width - 24.0 - 51.0 - 9.0
	for button: Button in _language_buttons:
		var title := button.get_node("%Caption") as Label
		var font := title.get_theme_font("font")
		var size := LANGUAGE_TITLE_SIZE
		while size > LANGUAGE_TITLE_MIN and font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room:
			size -= 1
		title.add_theme_font_size_override("font_size", size)
		var wraps := font.get_string_size(title.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > room
		var photo := button.get_node("%Photo") as Control
		photo.custom_minimum_size.y = photo_height - (font.get_height(size) if wraps else 0.0)


## A Taalwereld card tells the language game what to open, then goes there.
func _on_language_card_pressed(target: String) -> void:
	if _transitioning:
		return
	LANGUAGE_GAME.launch = target
	_on_lesson_button_pressed(LANGUAGE_PATH)


func _nudge_locked(button: Button) -> void:
	VoiceManager.play("locked")
	# Shake the picture and the lock inside the card (the card's own layout stays put).
	var shake := button.create_tween().set_parallel(false)
	for part: Control in [button.get_node("%Illustration"), button.get_node("%LockOverlay")]:
		part.position.x = 0.0
	for offset: float in [-7.0, 7.0, -4.0, 0.0]:
		shake.tween_property(button.get_node("%Illustration"), "position:x", offset, 0.06)
		shake.parallel().tween_property(button.get_node("%LockOverlay"), "position:x", offset, 0.06)


func _on_lesson_button_pressed(target_path: String) -> void:
	if _transitioning:
		return
	_transitioning = true
	transition_requested.emit(target_path)
	get_tree().change_scene_to_file.call_deferred(target_path)


func _on_back_button_pressed() -> void:
	if _transitioning:
		return
	_transitioning = true
	transition_requested.emit(MAIN_MENU_PATH)
	get_tree().change_scene_to_file.call_deferred(MAIN_MENU_PATH)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_button_pressed()
