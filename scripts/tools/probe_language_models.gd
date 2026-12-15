# probe_language_models.gd
# Read-only check of the language world's 3D props and what each item shows:
# every prop loads with visible geometry, a plain noun stands as a model, a
# verb shows the object its round names (zoeken -> the chair), and property or
# place words keep their picture card. Writes nothing, so it also runs in the
# shared checkout.
extends SceneTree

const WORLD := "res://scenes/language/world/world.tscn"
const MODEL_DIR := "res://assets/language/models/"
const PROPS := ["bal", "appel", "banaan", "brood", "water", "stoel", "tafel", "boom", "bloem", "auto", "gras", "plas"]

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
			{"id": "raam", "word": "raam", "visual": "raam", "variant": "", "slot": 3},
		],
	})
	await process_frame
	await process_frame
	var items: Dictionary = world.get("_items")
	_check(String(items["zoeken"].visual) == "stoel", "verb shows its object (zoeken -> stoel)")
	_check(items["zoeken"].model != null, "verb object stands as a model")
	_check(items["appel"].model != null, "noun with a prop stands as a model")
	_check(items["groot"].model == null and items["groot"].sprite != null, "property word keeps its card")
	_check(items["raam"].model == null and items["raam"].sprite != null, "word without a prop keeps its card")
	for id: String in ["zoeken", "appel"]:
		_check(float(items[id].height) > 0.05 and float(items[id].width) > 0.05, "model sized to its cell: " + id)
		_check(world.hit_rect(id).has_area(), "model has a tap area: " + id)
	host.queue_free()
	await process_frame
	if _failures == 0:
		print("probe_language_models: OK")
	quit(1 if _failures > 0 else 0)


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
