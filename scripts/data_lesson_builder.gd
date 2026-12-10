extends RefCounted
## Builds the targets of a data-driven lesson (lesson 7 onward) from its
## catalog "setup", so a new lesson needs a catalog entry and a tiny scene only.

const LESSON_CATALOG := preload("res://scripts/lesson_catalog.gd")
const LESSON_TARGET := preload("res://scenes/lesson_target.tscn")

## Spots for ordered targets, clear of the player spawn at (0, 4.5).
const ORDERED_SPOTS: Array[Vector2] = [
	Vector2(-3.6, 2.4), Vector2(2.8, 3.0), Vector2(-1.2, -1.0),
	Vector2(3.4, -3.6), Vector2(-3.6, -3.6), Vector2(0.6, -3.9), Vector2(3.8, 0.4),
]
## A wider grid for chapter-2 lessons with more than seven targets.
const WIDE_SPOTS: Array[Vector2] = [
	Vector2(-4.4, -4.2), Vector2(-1.5, -4.4), Vector2(1.5, -4.4), Vector2(4.4, -4.2),
	Vector2(-4.6, -1.3), Vector2(-1.6, -1.5), Vector2(1.6, -1.5), Vector2(4.6, -1.3),
	Vector2(-4.4, 1.6), Vector2(-1.8, 1.4), Vector2(1.8, 1.4), Vector2(4.4, 1.6),
	Vector2(-3.4, 3.9), Vector2(3.4, 3.9),
]
## Counting stones per row; more stones start a second row behind the first.
const STONES_PER_ROW := 5


static func lesson(lesson_id: String) -> Dictionary:
	var index := LESSON_CATALOG.index_for_id(lesson_id)
	assert(index >= 0, "Unknown lesson: " + lesson_id)
	return LESSON_CATALOG.LESSONS[index]


static func title(lesson_id: String) -> String:
	var index := LESSON_CATALOG.index_for_id(lesson_id)
	return "Les %d - %s" % [index + 1, String(LESSON_CATALOG.LESSONS[index]["caption"])]


## How much bigger this lesson's field is than the standard 12 by 12 garden.
static func field_scale(lesson_root: Node) -> float:
	var room := lesson_root.get_node_or_null("LessonRoom")
	return float(room.get("half_extent")) / 6.0 if room != null else 1.0


static func make_target(spec: Dictionary, at: Vector3, ordered: bool) -> Area3D:
	var target := LESSON_TARGET.instantiate() as Area3D
	target.name = String(spec["id"]).to_pascal_case() + "Target"
	target.task_id = String(spec["id"])
	target.target_color = spec["color"]
	target.shape_kind = String(spec.get("shape", "cylinder"))
	target.display_text = String(spec.get("text", ""))
	target.requires_activation = ordered
	target.painted = not ordered or bool(spec.get("painted", false))
	target.position = at
	target.scale = Vector3.ONE * float(spec.get("scale", 1.0))
	return target


## Ordered targets on spots that differ per lesson, but stay the same every
## time the same lesson is played.
static func place_ordered(parent: Node, lesson_id: String) -> Array[NodePath]:
	var specs: Array = lesson(lesson_id)["setup"]["targets"]
	var spots := (ORDERED_SPOTS if specs.size() <= ORDERED_SPOTS.size() else WIDE_SPOTS).duplicate()
	assert(specs.size() <= spots.size(), "Too many targets for one lesson: " + lesson_id)
	var random := RandomNumberGenerator.new()
	random.seed = hash(lesson_id)
	for index in range(spots.size() - 1, 0, -1):
		var swap := random.randi_range(0, index)
		var held: Vector2 = spots[index]
		spots[index] = spots[swap]
		spots[swap] = held
	var paths: Array[NodePath] = []
	var scale_by := field_scale(parent)
	for index in specs.size():
		var spot: Vector2 = spots[index] * scale_by
		var target := make_target(specs[index], Vector3(spot.x, 0.5, spot.y), true)
		parent.add_child(target)
		paths.append(target.get_path())
	return paths


## Colour blocks along the back and counting stones in a row in the middle.
static func place_colors(parent: Node, stones_parent: Node, lesson_id: String) -> Array[Area3D]:
	var setup: Dictionary = lesson(lesson_id)["setup"]
	var colors: Array = setup["colors"]
	var placed: Array[Area3D] = []
	for index in colors.size():
		var color_id := String(colors[index])
		var spread := (4.2 if colors.size() <= 4 else 4.8) * field_scale(parent)
		var x := lerpf(-spread, spread, (index + 0.5) / colors.size()) if colors.size() > 1 else 0.0
		var spec := {"id": color_id, "shape": "box", "color": LESSON_CATALOG.COLORS[color_id]}
		var target := make_target(spec, Vector3(x, 0.5, -3.5 * field_scale(parent)), false)
		parent.add_child(target)
		placed.append(target)
	var stones := int(setup.get("stones", 0))
	for index in stones:
		var row := floori(float(index) / STONES_PER_ROW)
		var in_row := mini(stones - row * STONES_PER_ROW, STONES_PER_ROW)
		var x := (index % STONES_PER_ROW - (in_row - 1) * 0.5) * 1.35
		var spec := {"id": "count_%d" % (index + 1), "shape": "sphere", "color": setup["stone_color"]}
		stones_parent.add_child(make_target(spec, Vector3(x, 0.5, row * 1.5), false))
	return placed
