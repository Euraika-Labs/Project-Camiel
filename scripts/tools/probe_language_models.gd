# probe_language_models.gd
# Read-only check of the language world's 3D props and what each item shows:
# every prop loads with visible geometry, a plain noun stands as a model, a
# verb shows the object its round names (zoeken -> the chair), every item of
# every round stands as a model whose parts move, and the door and window sit in the
# wall (the garden shows its house for them) with their own tap areas. Writes nothing, so it also runs in the
# shared checkout.
extends SceneTree

const WORLD := "res://scenes/language/world/world.tscn"
const MODEL_DIR := "res://assets/language/models/"
const PROPS := ["bal", "appel", "banaan", "brood", "water", "stoel", "tafel", "boom", "bloem", "auto", "gras", "plas", "deur", "raam",
	"hond", "kat", "vogel", "konijn", "beer", "pop", "slapen", "neus", "neus_konijn", "oor", "oor_konijn", "oog", "poot", "poot_konijn",
	"wolk", "zon"]
## The parts each animated prop must keep as their own nodes, so they can move.
const MOVING := {
	"hond": ["Head", "Tail"], "kat": ["Head", "Tail"], "vogel": ["Head", "WingL", "WingR"], "konijn": ["EarL", "EarR"],
	"beer": ["Head", "ArmL", "ArmR"], "pop": ["Head", "ArmL", "ArmR"], "slapen": ["Head", "Blanket", "Zzz"],
	"neus": ["Nose"], "neus_konijn": ["Nose"], "oor": ["FlopL", "FlopR"], "oor_konijn": ["EarL", "EarR"], "oog": ["Eye"],
	"poot": ["Paw"], "poot_konijn": ["Paw"], "wolk": ["Drop1", "Drop4"], "zon": ["Rays"], "deur": ["Leaf"],
}
const CATALOG := preload("res://scripts/language/content/catalog.gd")

var _failures := 0


func _initialize() -> void:
	for word: String in PROPS:
		var path := MODEL_DIR + word + ".glb"
		_check(ResourceLoader.exists(path), "prop exists: " + word)
		var scene := load(path) as PackedScene
		_check(scene != null, "prop loads: " + word)
		if scene == null:
			continue
		var prop := scene.instantiate()
		_check(_has_mesh(prop), "prop has a mesh: " + word)
		for part: String in MOVING.get(word, []):
			_check(prop.find_child(part, true, false) != null, "%s keeps its moving part %s" % [word, part])
		prop.free()
	_check_world.call_deferred()


func _check_world() -> void:
	var host := Control.new()
	host.size = Vector2(1280, 614)
	root.add_child(host)
	var world: Control = (load(WORLD) as PackedScene).instantiate()
	host.add_child(world)
	world.present({
		"id": "probe_models", "world": "home", "context": "probe", "mode": "story", "action": "approach",
		"items": [
			{"id": "zoeken", "word": "zoeken", "visual": "stoel", "variant": "", "slot": 0},
			{"id": "appel", "word": "appel", "visual": "appel", "variant": "", "slot": 1},
			{"id": "groot", "word": "groot", "visual": "bal", "variant": "bal", "slot": 2},
			{"id": "hond", "word": "hond", "visual": "hond", "variant": "", "slot": 3},
		],
	})
	await process_frame
	await process_frame
	var items: Dictionary = world.get("_items")
	_check(String(items["zoeken"].visual) == "stoel", "verb shows its object (zoeken -> stoel)")
	_check(items["zoeken"].model != null, "verb object stands as a model")
	_check(items["appel"].model != null, "noun with a prop stands as a model")
	_check(items["groot"].model != null, "a property word stands as a model too")
	_check(items["hond"].model != null, "the dog stands as a model")
	_check(_all_models(world), "every item of every round stands as a 3D model")
	for id: String in ["zoeken", "appel"]:
		_check(float(items[id].height) > 0.05 and float(items[id].width) > 0.05, "model sized to its cell: " + id)
		_check(world.hit_rect(id).has_area(), "model has a tap area: " + id)
	for world_id: String in ["home", "garden"]:
		world.present({
			"id": "probe_wall_" + world_id, "world": world_id, "context": "probe", "mode": "point", "action": "approach",
			"items": [
				{"id": "deur", "word": "deur", "visual": "deur", "variant": "", "slot": 0},
				{"id": "tafel", "word": "tafel", "visual": "tafel", "variant": "", "slot": 1},
				{"id": "raam", "word": "raam", "visual": "raam", "variant": "", "slot": 3},
			],
		})
		await process_frame
		await process_frame
		items = world.get("_items")
		var stage: Node3D = world.get("_stage")
		for id: String in ["deur", "raam"]:
			_check(bool(items[id].wall), "%s sits in the wall (%s)" % [id, world_id])
			var root: Node3D = items[id].root
			_check(absf(root.global_position.z - (float(stage.wall_z()) + 0.01)) < 0.01, "%s is at the wall (%s)" % [id, world_id])
			var tap: Rect2 = world.hit_rect(id)
			_check(tap.has_area() and tap.size.x > 40.0, "%s has a finger-sized tap area (%s): %s" % [id, world_id, tap])
			_check(not tap.intersects(world.hit_rect("tafel")), "%s tap area stays off the floor items (%s)" % [id, world_id])
			_check(Rect2(Vector2.ZERO, world.size).encloses(tap), "%s tap area is on screen (%s)" % [id, world_id])
		_check(not bool(items["tafel"].wall), "the table stands on the floor (%s)" % world_id)
		_check((items["deur"].model as Node3D).find_child("Leaf", true, false) != null, "the door has a leaf that can open")
		if world_id == "garden":
			var house := stage.get("_house") as Node3D
			_check(house != null and house.visible, "the garden shows its house for a door or window")
	await _check_motion(world)
	host.queue_free()
	await process_frame
	await _check_lessons_tab()
	if _failures == 0:
		print("probe_language_models: OK")
	quit(1 if _failures > 0 else 0)


## The Taalwereld is a tab in the Lessen screen (not a separate menu button):
## ten activity cards outside the lesson grid, each opening its activity.
func _check_lessons_tab() -> void:
	var screen: Control = (load("res://scenes/lesson_select.tscn") as PackedScene).instantiate()
	root.add_child(screen)
	await process_frame
	var tab := screen.find_child("LanguageTab", true, false) as Button
	_check(tab != null, "the Lessen screen has a Taalwereld tab")
	var grid := screen.find_child("LanguageGrid", true, false) as GridContainer
	_check(grid != null and grid.get_child_count() == 10, "the Taalwereld tab holds ten activity cards")
	_check(screen.find_child("LessonGrid", true, false).get_child_count() == 50, "the lesson grid still holds the 50 lessons only")
	if tab != null and grid != null:
		tab.pressed.emit()
		await process_frame
		_check(grid.is_visible_in_tree(), "the Taalwereld tab shows its cards")
		_check(not (screen.find_child("LessonScroll", true, false) as Control).visible, "the Taalwereld tab hides the lessons")
		# Both layouts: wide (three columns) and a narrow phone (two columns).
		for portrait: bool in [false, true]:
			screen.call("_layout_screen", portrait)
			await process_frame
			await process_frame
			_check_language_titles(grid, "portrait" if portrait else "landscape")
		screen.call("_layout_screen", false)
		await process_frame
		var game: GDScript = load("res://scripts/language/game/language_game.gd")
		var card := grid.get_node("Language_honger") as Button
		_check(card != null, "the honger adventure has a card")
		if card != null:
			screen.set("_transitioning", true)  # record the launch without changing scene
			screen.call("_on_language_card_pressed", "adventure:honger")
			_check(String(game.get("launch")) == "", "a busy screen launches nothing")
			screen.set("_transitioning", false)
	var menu: Control = (load("res://scenes/main_menu.tscn") as PackedScene).instantiate()
	root.add_child(menu)
	await process_frame
	_check(menu.find_child("LanguageButton", true, false) == null, "the main menu has no separate Taalwereld button")
	menu.queue_free()
	screen.queue_free()
	await process_frame


func _check_language_titles(grid: GridContainer, layout: String) -> void:
	for each: Button in grid.get_children():
		var title := each.get_node("%Caption") as Label
		var card := each.get_global_rect()
		var box := title.get_global_rect()
		var inside := box.end.x <= card.end.x - 6.0 and box.end.y <= card.end.y and card.size.y <= each.custom_minimum_size.y + 0.5
		_check(inside and title.get_line_count() <= 2, "%s (%s): title '%s' stays inside its card" % [each.name, layout, title.text])


## Builds each item of every round the way the world does and checks that
## none falls back to a picture card.
func _all_models(world: Node) -> bool:
	var missing: Array[String] = []
	for round_data: Dictionary in CATALOG.rounds():
		for item: Dictionary in round_data["items"]:
			var model: Node3D = world.call("_make_model", item)
			if model == null:
				missing.append("%s/%s/%s" % [item["word"], item["visual"], item["variant"]])
			else:
				model.free()
	if not missing.is_empty():
		push_error("no model for: " + ", ".join(missing))
	return missing.is_empty()


## Parts move after a while; klein is smaller than groot; places sit right.
func _check_motion(world: Control) -> void:
	world.present({
		"id": "probe_motion", "world": "garden", "context": "probe", "mode": "point", "action": "approach",
		"items": [
			{"id": "hond", "word": "hond", "visual": "hond", "variant": "", "slot": 0},
			{"id": "nat", "word": "nat", "visual": "bal", "variant": "bal", "slot": 1},
			{"id": "groot", "word": "groot", "visual": "bal", "variant": "bal", "slot": 2},
			{"id": "klein", "word": "klein", "visual": "bal", "variant": "bal", "slot": 3},
		],
	})
	await process_frame
	await process_frame
	var items: Dictionary = world.get("_items")
	_check(float(items["klein"].height) < float(items["groot"].height) * 0.6, "klein stands clearly smaller than groot")
	_check(not (items["hond"].parts as Array).is_empty(), "the dog's parts are animated")
	_check(not (items["nat"].parts as Array).is_empty(), "the rain on a wet ball falls")
	var tail := (items["hond"].model as Node3D).find_child("Tail", true, false) as Node3D
	var rest := tail.rotation
	var moved := false
	for frame in 150:
		await process_frame
		if tail.rotation.distance_to(rest) > 0.1:
			moved = true
			break
	_check(moved, "the dog wags its tail")
	world.present({
		"id": "probe_places", "world": "home", "context": "probe", "mode": "point", "action": "approach",
		"items": [
			{"id": "op", "word": "op", "visual": "tafel", "variant": "kat", "slot": 0},
			{"id": "onder", "word": "onder", "visual": "tafel", "variant": "kat", "slot": 1},
		],
	})
	await process_frame
	items = world.get("_items")
	var on_top: Node3D = (items["op"].model as Node3D).get_node("Prop").get_child(1)
	var below: Node3D = (items["onder"].model as Node3D).get_node("Prop").get_child(1)
	_check(on_top.position.y > 0.9 and below.position.y < 0.05, "op puts the cat on the table, onder under it")
	await _check_route(world)


## From right in front of a prop to right behind it, Camiel's way goes
## around the props instead of through them.
func _check_route(world: Control) -> void:
	world.present({
		"id": "probe_route", "world": "home", "context": "probe", "mode": "point", "action": "give",
		"items": [
			{"id": "tafel", "word": "tafel", "visual": "tafel", "variant": "", "slot": 0},
			{"id": "stoel", "word": "stoel", "visual": "stoel", "variant": "", "slot": 1},
			{"id": "brood", "word": "brood", "visual": "brood", "variant": "", "slot": 2},
			{"id": "beer", "word": "beer", "visual": "beer", "variant": "", "slot": 3},
		],
	})
	await process_frame
	await process_frame
	var items: Dictionary = world.get("_items")
	# Straight from just in front of the bread to just behind it would cross it.
	var bread: Vector3 = items["brood"].home
	var front := bread + Vector3(0.0, 0.0, 1.0)
	var goal := bread - Vector3(0.0, 0.0, float(items["brood"].depth) + 0.8)
	var route: Array = world.call("_route", front, goal)
	var through: Array[String] = []
	var at := front
	for point: Vector3 in route:
		for i in 41:
			var p := at.lerp(point, i / 40.0)
			if p.distance_to(goal) < 0.5:
				continue
			for id: String in ["tafel", "stoel", "brood", "beer"]:
				var home: Vector3 = items[id].home
				if absf(p.x - home.x) < float(items[id].width) * 0.5 and p.z < home.z and p.z > home.z - float(items[id].depth):
					if not id in through:
						through.append(id)
		at = point
	_check(through.is_empty(), "Camiel walks around the props, not through them (through: %s)" % [through])


func _has_mesh(node: Node) -> bool:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		return (node as MeshInstance3D).mesh.get_aabb().size.length() > 0.01
	for child in node.get_children():
		if _has_mesh(child):
			return true
	return false


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		push_error("probe_language_models FAILED: " + what)
