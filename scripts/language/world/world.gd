## The language world: a 3D picture-book stage with Camiel and at most four
## large tappable pictures. The game (role C) owns the rules; this node only
## shows, reacts and moves. One finger tap is enough; nothing needs reading.
##
## Contract (frozen):
##   signal item_tapped(item_id), signal arrived(item_id)
##   present(round), approach(item_id, action), highlight(item_id, level),
##   clear_hint(), set_interactive(enabled), hit_rect(item_id) -> Rect2 (local)
## Additive extras: signal action_finished(item_id, action), signal camiel_tapped,
##   is_busy(), celebrate(), wonder(), set_mood(rain, evening), item_ids().
extends Control

signal item_tapped(item_id: String)
signal arrived(item_id: String)
## After the action that follows arrived(): the apple is eaten, the ball given.
signal action_finished(item_id: String, action: String)
## The child tapped Camiel himself (free fun, not an answer).
signal camiel_tapped

const Art := preload("res://scripts/language/world/art.gd")
const STAGE_SCRIPT := preload("res://scripts/language/world/stage.gd")
const COMPANION_SCENE := preload("res://scenes/language/world/companion.tscn")
const Companion := preload("res://scripts/language/world/companion.gd")

const ACTIONS: Array[String] = ["approach", "give", "eat", "drink", "sleep", "jump", "sit", "shake", "play"]
const MAX_ITEMS := 4
## Ignore a second activation this soon after the first (touch + emulated mouse).
const TAP_DEBOUNCE_MS := 280
## Picture textures are drawn at this size; cards are scaled with pixel_size.
const CARD_PIXELS := 512
## How much of its cell a picture may fill.
const FILL_HEIGHT := 0.8
const FILL_WIDTH := 0.86
## Where Camiel waits, as a fraction of the stage (centre, toward the back).
## Just in front of the wall or fence, above the row of pictures.
const HOME_POINT := Vector2(0.5, 0.44)
## Modelled props (scripts/tools/build_language_props.py); a word without one
## keeps its card.
const MODEL_DIR := "res://assets/language/models/"
## How far each prop turns from facing the camera, in degrees.
const MODEL_TURN := {"deur": 0.0, "raam": 0.0, "bal": 0.0, "appel": -15.0, "banaan": 0.0, "water": 0.0, "boom": 0.0, "bloem": 0.0, "auto": -28.0,
	"neus": 0.0, "oog": 0.0, "poot": 0.0, "slapen": -8.0, "vogel": -15.0}
## The door and window are set into the wall (or the garden house front)
## instead of standing on the floor: x in metres, the height of their bottom
## edge and their size. Their spots are kept clear of wall decoration in stage.gd.
const WALL_SLOTS := {
	"deur": {"x": -2.6, "y": 0.0, "height": 2.6},
	"raam": {"x": 2.6, "y": 1.0, "height": 1.65},
}
## Tap areas of wall items reach a little past their edges: small fingers.
const WALL_TAP_MARGIN := 0.12
## How much of the card height each prop may fill: props have depth, and a
## tree should stand tall beside a flower. Words not listed use MODEL_FILL.
const MODEL_FILL := 0.7
## How far Camiel keeps from a prop's footprint when he walks around it.
const WALK_CLEARANCE := 0.2
## Near where a walk starts and ends he may brush the prop he stands beside.
const WALK_FREE_END := 0.5
const MODEL_FILL_BY_WORD := {"boom": 1.0, "stoel": 0.85, "bloem": 0.8, "gras": 0.55, "plas": 0.6, "water": 0.6, "appel": 0.55,
	"hond": 0.8, "kat": 0.8, "konijn": 0.8, "beer": 0.8, "pop": 0.85, "vogel": 0.7, "slapen": 0.75}
## How much of its cell "klein" fills, compared with the carrier on its own.
const SMALL_FILL := 0.42
## Body-part close-ups lean back toward the lens like a card, so the part
## faces the child instead of the ceiling.
const CLOSE_UPS := ["neus", "oor", "oog", "poot"]

## Where a place word puts its object on each reference, as a fraction of the
## reference: x and z of its half width and half depth (+z toward the lens), y
## of its height. "size" is the object's height as a fraction of the
## reference's. "naast" needs no anchor: the object stands beside it.
const PLACE := {
	"tafel": {"size": 0.62, "op": Vector3(0.0, 1.0, 0.0), "onder": Vector3(0.0, 0.0, 0.45)},
	"stoel": {"size": 0.34, "op": Vector3(0.0, 0.43, 0.25), "onder": Vector3(0.0, 0.0, 0.85)},
	"boom": {"size": 0.34, "in": Vector3(0.15, 0.5, 0.95), "onder": Vector3(0.45, 0.0, 0.9)},
	"auto": {"size": 0.62, "in": Vector3(-0.3, 0.3, 0.0)},
}

var interactive := true

var _view: SubViewportContainer
var _viewport: SubViewport
var _camera: Camera3D
var _stage: STAGE_SCRIPT
var _camiel: Companion
var _items := {}
var _order: Array[String] = []
var _round := {}
var _generation := 0
var _busy := false
var _last_tap_ms := -100000
var _hint_id := ""
var _hint_tween: Tween
var _arrow: Sprite3D
var _ring: MeshInstance3D
var _sparkle: Sprite3D
var _carried_id := ""
var _layout_pending := false
var _placed_camiel := false


func _exit_tree() -> void:
	# A pending SceneTreeTimer can still fire between remove_child and queue_free.
	# Invalidate all suspended actions before they can start another timer.
	_generation += 1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_view = $View
	_viewport = $View/Viewport
	_camera = $View/Viewport/Camera3D
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage = STAGE_SCRIPT.new()
	_stage.name = "Stage"
	_viewport.add_child(_stage)
	_stage.build("home")
	_camiel = COMPANION_SCENE.instantiate() as Companion
	_viewport.add_child(_camiel)
	_make_markers()
	resized.connect(_queue_layout)
	_queue_layout()


# --- contract ----------------------------------------------------------------

func present(round_data: Dictionary) -> void:
	_generation += 1
	_busy = false
	_carried_id = ""
	clear_hint()
	_clear_items()
	_round = round_data.duplicate(true)
	_stage.build(String(_round.get("world", "home")))
	var context := String(_round.get("context", "")).to_lower()
	var rain := _stage.world_id == "garden" and (context.contains("regen") or context.contains("rain") or context.contains("plas"))
	var late := context.contains("slaap") or context.contains("slapen") or context.contains("nacht") or context.contains("avond") or String(_round.get("action", "")) == "sleep"
	_stage.set_mood(rain, late)
	_camiel.set_raining(rain)
	_camiel.reset_pose()
	var entries: Array = _round.get("items", [])
	var sorted: Array = entries.duplicate()
	sorted.sort_custom(func(a, b): return int(a.get("slot", 0)) < int(b.get("slot", 0)))
	if sorted.size() > MAX_ITEMS:
		push_warning("Language world shows at most %d items; round %s has %d" % [MAX_ITEMS, _round.get("id", "?"), sorted.size()])
		sorted.resize(MAX_ITEMS)
	for entry in sorted:
		var data: Dictionary = entry
		var id := String(data.get("id", ""))
		if id.is_empty() or _items.has(id):
			continue
		_items[id] = _make_item(data)
		_order.append(id)
	var on_wall := false
	for id in _order:
		on_wall = on_wall or bool(_items[id].wall)
	_stage.show_house(on_wall)
	_layout(true)
	_send_camiel_home()


func approach(item_id: String, action: String) -> void:
	if not _items.has(item_id):
		push_warning("Language world: no item '%s' to approach" % item_id)
		return
	_generation += 1
	var generation := _generation
	clear_hint()
	_busy = true
	_drop_carried()
	var item: Dictionary = _items[item_id]
	var root: Node3D = item.root
	if not await _walk(_beside(item), generation):
		return
	_camiel.face(root.global_position)
	arrived.emit(item_id)
	await _perform(item_id, action if action in ACTIONS else "approach", generation)
	if generation != _generation:
		return
	_busy = false
	action_finished.emit(item_id, action)


## 0 nothing, 1 glow, 2 glow + bouncing arrow + Camiel looks,
## 3 Camiel also walks over and points with his nose (no arrived signal).
func highlight(item_id: String, level: int) -> void:
	clear_hint()
	if level <= 0 or not _items.has(item_id):
		return
	_hint_id = item_id
	var item: Dictionary = _items[item_id]
	var root: Node3D = item.root
	var pivot: Node3D = item.pivot
	_ring.visible = true
	_ring.global_position = root.global_position + Vector3(0, 0.03, 0)
	if item.wall:
		# On the floor in front of the wall, not floating at the window sill.
		_ring.global_position = Vector3(root.global_position.x, 0.03, _stage.wall_z() + 0.6)
	var radius: float = item.width * 0.62
	_ring.scale = Vector3(radius, 1.0, radius * 0.8)
	_hint_tween = create_tween().set_loops()
	_hint_tween.tween_property(_ring, "transparency", 0.55, 0.55).set_trans(Tween.TRANS_SINE)
	_hint_tween.parallel().tween_property(pivot, "rotation:z", deg_to_rad(5.0), 0.27).set_trans(Tween.TRANS_SINE)
	_hint_tween.tween_property(_ring, "transparency", 0.0, 0.55).set_trans(Tween.TRANS_SINE)
	_hint_tween.parallel().tween_property(pivot, "rotation:z", deg_to_rad(-5.0), 0.55).set_trans(Tween.TRANS_SINE)
	if level >= 2:
		_arrow.visible = true
		var top := root.global_position + Vector3(0, item.height + 0.45, 0)
		_arrow.global_position = top
		var bob := _arrow.create_tween().set_loops()
		bob.tween_property(_arrow, "global_position:y", top.y + 0.3, 0.4).set_trans(Tween.TRANS_SINE)
		bob.tween_property(_arrow, "global_position:y", top.y, 0.4).set_trans(Tween.TRANS_SINE)
		_arrow.set_meta("bob", bob)
		if not _busy:
			_camiel.face(root.global_position)
	if level >= 3 and not _busy:
		_generation += 1
		var generation := _generation
		var there: bool = await _walk(_beside(item), generation)
		if there and _hint_id == item_id:
			_camiel.face(root.global_position)
			_camiel.nod(2, 0.6)


func clear_hint() -> void:
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_hint_tween = null
	if _arrow != null:
		if _arrow.has_meta("bob"):
			var bob = _arrow.get_meta("bob")
			if bob is Tween and bob.is_valid():
				bob.kill()
			_arrow.remove_meta("bob")
		_arrow.visible = false
	if _ring != null:
		_ring.visible = false
		_ring.transparency = 0.0
	if _items.has(_hint_id):
		(_items[_hint_id].pivot as Node3D).rotation.z = 0.0
	_hint_id = ""


func set_interactive(enabled: bool) -> void:
	interactive = enabled


## The tap target of an item in this Control's local coordinates.
func hit_rect(item_id: String) -> Rect2:
	if not _items.has(item_id):
		return Rect2()
	return _items[item_id].cell


# --- extras ------------------------------------------------------------------

func is_busy() -> bool:
	return _busy or _camiel.is_walking()


func item_ids() -> Array[String]:
	return _order.duplicate()


func celebrate() -> void:
	_camiel.hop(1)
	_camiel.cheer()


func wonder() -> void:
	_camiel.wonder()


func set_mood(rain: bool, evening: bool) -> void:
	_stage.set_mood(rain, evening)
	_camiel.set_raining(rain and _stage.world_id == "garden")


# --- input -------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	var at := Vector2.INF
	if event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
			at = button.position
	elif event is InputEventScreenTouch:
		# With mouse emulation on, the same touch also arrives as a mouse click.
		var touch := event as InputEventScreenTouch
		if touch.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true):
			at = touch.position
	if at == Vector2.INF:
		return
	accept_event()
	var now := Time.get_ticks_msec()
	if now - _last_tap_ms < TAP_DEBOUNCE_MS:
		return
	_last_tap_ms = now
	_tap(at)


func _tap(at: Vector2) -> void:
	if not interactive:
		return
	for id in _order:
		if (_items[id].cell as Rect2).has_point(at):
			_react(id)
			item_tapped.emit(id)
			return
	if _camiel_rect().has_point(at):
		if not _busy:
			_camiel.hop(1)
		camiel_tapped.emit()


## Within the same frame: the picture squashes and springs, sparkles pop and
## Camiel turns his head toward it.
func _react(id: String) -> void:
	var item: Dictionary = _items[id]
	var pivot: Node3D = item.pivot
	if pivot.has_meta("pop"):
		var old = pivot.get_meta("pop")
		if old is Tween and old.is_valid():
			old.kill()
	pivot.scale = Vector3(1.12, 0.86, 1.0)
	var pop := pivot.create_tween()
	pop.tween_property(pivot, "scale", Vector3(0.95, 1.1, 1.0), 0.09)
	pop.tween_property(pivot, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	pivot.set_meta("pop", pop)
	var root: Node3D = item.root
	_sparkle.global_position = root.global_position + Vector3(0, item.height * 0.6, 0.05)
	_sparkle.visible = true
	_sparkle.scale = Vector3.ONE * 0.4
	_sparkle.modulate.a = 1.0
	var burst := _sparkle.create_tween().set_parallel(true)
	burst.tween_property(_sparkle, "scale", Vector3.ONE * float(item.width) * 0.9, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	burst.tween_property(_sparkle, "modulate:a", 0.0, 0.45).set_delay(0.15)
	burst.chain().tween_callback(func(): _sparkle.visible = false)
	if not _busy:
		_camiel.face(root.global_position)


# --- items -------------------------------------------------------------------

func _make_item(data: Dictionary) -> Dictionary:
	# Show what the round names (catalog.gd): a verb shows its object (water for
	# drinken, the chair for zoeken), so "tik op de stoel" finds a chair. Only the
	# property and place words draw their own picture around the carrier.
	var word := String(data.get("word", ""))
	var visual := word if Art.CARRIED.has(word) else String(data.get("visual", word))
	var variant := String(data.get("variant", ""))
	var root := Node3D.new()
	root.name = "Item_" + String(data.get("id", ""))
	_viewport.add_child(root)
	var shadow := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(1, 1)
	shadow.mesh = plane
	shadow.material_override = _shadow_material()
	shadow.position.y = 0.015
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shadow)
	# The face node tips the card toward the lens so it is seen square-on;
	# the pivot under it is free for squash, wiggle and hop animations.
	var face := Node3D.new()
	root.add_child(face)
	var pivot := Node3D.new()
	face.add_child(pivot)
	# A plain object with a modelled prop stands in the room as real 3D; every
	# other picture (and any prop that fails to load) is a picture-book card.
	var model := _make_model(data)
	var sprite: Sprite3D = null
	if model == null:
		sprite = Sprite3D.new()
		sprite.texture = Art.texture(visual, variant, CARD_PIXELS, String(data.get("visual", "")))
		if sprite.texture == null:
			sprite.texture = Art.texture(word, variant, CARD_PIXELS)
		sprite.shaded = false
		sprite.double_sided = true
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Stand the card on the floor: its bottom edge at the pivot.
		sprite.centered = true
		sprite.offset = Vector2(0, CARD_PIXELS * 0.5)
		pivot.add_child(sprite)
	else:
		pivot.add_child(model)
	return {
		data = data, visual = visual, variant = variant, root = root, face = face, pivot = pivot,
		sprite = sprite, model = model, display = sprite if model == null else model, parts = [],
		wall = model != null and WALL_SLOTS.has(visual),
		shadow = shadow, cell = Rect2(), width = 1.0, height = 1.0, depth = 0.2,
		idle = null, home = Vector3.ZERO,
	}


## A holder around the item's 3D prop, or null when it has none. The holder
## is what idles and squashes; the prop inside is scaled by _layout(). Each of
## the 40 words has one: a plain object, a body part close-up (the owner's own
## when that animal has one), a carrier shown big or small, a carrier in the
## rain or in the sun, or an object placed in/on/under/beside a reference.
func _make_model(data: Dictionary) -> Node3D:
	var word := String(data.get("word", ""))
	var visual := String(data.get("visual", word))
	var variant := String(data.get("variant", ""))
	var prop: Node3D = null
	var turn_key := visual
	match word:
		"groot", "klein":
			prop = _prop(variant)
			turn_key = variant
		"nat", "droog":
			prop = _weather(variant, "wolk" if word == "nat" else "zon")
			turn_key = variant
		"in", "op", "onder", "naast":
			prop = _placed(word, visual, variant)
		_:
			if not variant.is_empty():
				prop = _prop(visual + "_" + variant)
			if prop == null:
				prop = _prop(visual)
	if prop == null:
		return null
	var holder := Node3D.new()
	holder.name = "Model"
	prop.name = "Prop"
	# A three-quarter turn shows that it is a real thing with sides.
	prop.rotation.y = deg_to_rad(MODEL_TURN.get(turn_key, -22.0))
	holder.add_child(prop)
	return holder


## One prop scene from the models folder, or null.
func _prop(id: String) -> Node3D:
	if id.is_empty():
		return null
	var path := MODEL_DIR + id + ".glb"
	if not ResourceLoader.exists(path):
		return null
	var scene := load(path) as PackedScene
	return scene.instantiate() as Node3D if scene != null else null


## Adds the prop to the group at `height` metres tall, centred on its
## footprint with its bottom on y = 0. Returns its size after scaling.
func _unit(group: Node3D, prop: Node3D, height := 1.0) -> Vector3:
	group.add_child(prop)
	var bounds := _bounds_in(prop, prop)
	var fit := height / maxf(bounds.size.y, 0.001)
	prop.scale = Vector3.ONE * fit
	var centre := bounds.get_center()
	prop.position = -Vector3(centre.x, bounds.position.y, centre.z) * fit
	return bounds.size * fit


## "nat"/"droog": the carrier under a rain cloud with a puddle, or beside the
## sun. Both weather props are drawn around a carrier one metre tall.
func _weather(carrier: String, weather: String) -> Node3D:
	var thing := _prop(carrier)
	var sky := _prop(weather)
	if thing == null or sky == null:
		return null
	var group := Node3D.new()
	_unit(group, thing)
	group.add_child(sky)
	return group


## "in"/"op"/"onder"/"naast": the object placed on the reference.
func _placed(word: String, reference: String, object: String) -> Node3D:
	var base := _prop(reference)
	var thing := _prop(object)
	if base == null or thing == null:
		return null
	var place: Dictionary = PLACE.get(reference, {})
	var group := Node3D.new()
	var base_size := _unit(group, base)
	var spot := Node3D.new()
	group.add_child(spot)
	var thing_size := _unit(spot, thing, float(place.get("size", 0.45)))
	if word == "naast":
		spot.position = Vector3(base_size.x * 0.5 + 0.06 + thing_size.x * 0.5, 0.0, 0.0)
	else:
		var at: Vector3 = place.get(word, Vector3.ZERO)
		spot.position = Vector3(at.x * base_size.x * 0.5, at.y, at.z * base_size.z * 0.5)
	return group

## The prop's bounds in its holder's space, before layout scaling.
static func _model_bounds(holder: Node3D) -> AABB:
	return _bounds_in(holder.get_node("Prop") as Node3D, holder)


## The meshes under `top`, in `space` (top itself or one of its ancestors).
## Moving parts count at their rest pose so an idle wag never resizes a prop.
static func _bounds_in(top: Node3D, space: Node3D) -> AABB:
	var bounds := AABB()
	var first := true
	var holder := space
	var stack: Array[Node] = [top]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
			var mesh_node := node as MeshInstance3D
			var to_holder := Transform3D.IDENTITY
			var walk: Node = mesh_node
			while walk != holder and walk is Node3D:
				var step: Transform3D = (walk as Node3D).get_meta("rest", (walk as Node3D).transform)
				to_holder = step * to_holder
				walk = walk.get_parent()
			var box := to_holder * mesh_node.mesh.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
	return bounds


func _clear_items() -> void:
	for id in _items:
		var root: Node3D = _items[id].root
		if is_instance_valid(root):
			root.queue_free()
	_items.clear()
	_order.clear()


func _queue_layout() -> void:
	if _layout_pending:
		return
	_layout_pending = true
	_relayout.call_deferred()


func _relayout() -> void:
	_layout_pending = false
	_layout(false)


## Splits the stage into non-overlapping cells and stands each picture on the
## floor right under its cell centre, sized to fill the cell.
func _layout(entrance: bool) -> void:
	if not is_inside_tree() or size.x < 2.0 or size.y < 2.0:
		return
	var floor_ids: Array[String] = []
	for id in _order:
		if _items[id].wall:
			_place_on_wall(_items[id], entrance)
		else:
			floor_ids.append(id)
	var cells := _cells(floor_ids.size())
	for i in floor_ids.size():
		var item: Dictionary = _items[floor_ids[i]]
		var cell: Rect2 = cells[i]
		item.cell = cell
		var root: Node3D = item.root
		var base := _floor_point(Vector2(cell.get_center().x, cell.end.y - cell.size.y * 0.08))
		root.position = base
		item.home = base
		var face: Node3D = item.face
		var depth := (base - _camera.global_position).dot(-_camera.global_basis.z)
		var metres_per_pixel := 2.0 * depth * tan(deg_to_rad(_camera.fov) * 0.5) / size.y
		var target_px := minf(cell.size.y * FILL_HEIGHT, cell.size.x * FILL_WIDTH)
		var height := target_px * metres_per_pixel
		var shadow: MeshInstance3D = item.shadow
		if item.model != null:
			# Upright on the floor, turned toward the lens only around the vertical.
			var look := -_camera.global_basis.z
			face.global_basis = Basis(Vector3.UP, atan2(-look.x, -look.z))
			if String(item.visual) in CLOSE_UPS:
				face.global_basis = _camera.global_basis
			var prop := (item.model as Node3D).get_node("Prop") as Node3D
			prop.scale = Vector3.ONE
			prop.position = Vector3.ZERO
			var bounds := _model_bounds(item.model)
			var across := maxf(maxf(bounds.size.x, bounds.size.z), 0.001)
			var fill := _model_fill(item)
			var fit := minf(height * fill / maxf(bounds.size.y, 0.001),
					cell.size.x * FILL_WIDTH * metres_per_pixel / across)
			var centre := bounds.get_center()
			prop.scale = Vector3.ONE * fit
			# Front edge on the floor point, so the depth runs away from the lens
			# and the prop never hangs below its cell.
			prop.position = -Vector3(centre.x, bounds.position.y, bounds.end.z) * fit
			item.height = bounds.size.y * fit
			item.width = maxf(bounds.size.x * fit, item.height * 0.6)
			item.depth = bounds.size.z * fit
			shadow.scale = Vector3(item.width * 1.1, 1.0, bounds.size.z * fit * 1.1)
			shadow.position.z = -bounds.size.z * fit * 0.5
		else:
			# Parallel to the image plane: square-on and never slanted, even at the edges.
			face.global_basis = _camera.global_basis
			var sprite: Sprite3D = item.sprite
			sprite.pixel_size = height / float(CARD_PIXELS)
			item.height = height
			item.width = height
			item.depth = 0.2
			shadow.scale = Vector3(height * 0.8, 1.0, height * 0.32)
			shadow.position.z = 0.0
		_start_idle(item)
		if entrance:
			var pivot: Node3D = item.pivot
			pivot.scale = Vector3(0.01, 0.01, 1.0)
			var grow := pivot.create_tween()
			grow.tween_interval(0.06 * i)
			grow.tween_property(pivot, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if not _placed_camiel:
		_placed_camiel = true
		_camiel.place_at(_home_point())
	elif not _busy and not _camiel.is_walking():
		_walk(_home_point(), _generation)


## How much of its cell a prop fills: its own share, or for "groot"/"klein"
## the carrier's, filled out or shrunk so the two read as big and small.
func _model_fill(item: Dictionary) -> float:
	var data: Dictionary = item.data
	var word := String(data.get("word", ""))
	match word:
		"groot":
			return 1.0
		"klein":
			return float(MODEL_FILL_BY_WORD.get(String(item.variant), MODEL_FILL)) * SMALL_FILL
		"nat", "droog":
			return 0.95
		"in", "op", "onder", "naast":
			return float(MODEL_FILL_BY_WORD.get(String(data.get("visual", "")), MODEL_FILL))
	return float(MODEL_FILL_BY_WORD.get(String(item.visual), MODEL_FILL))


## A door or window set into the wall at its fixed spot, at its real size. Its
## tap area is its outline on screen, a little enlarged.
func _place_on_wall(item: Dictionary, entrance: bool) -> void:
	var slot: Dictionary = WALL_SLOTS[String(item.visual)]
	var root: Node3D = item.root
	# Its back rests on the wall surface; the frame stands out into the room.
	root.position = Vector3(float(slot.x), float(slot.y), _stage.wall_z() + 0.01)
	item.home = root.position
	(item.face as Node3D).global_basis = Basis.IDENTITY
	var prop := (item.model as Node3D).get_node("Prop") as Node3D
	prop.scale = Vector3.ONE
	prop.position = Vector3.ZERO
	var bounds := _model_bounds(item.model)
	var fit := float(slot.height) / maxf(bounds.size.y, 0.001)
	var centre := bounds.get_center()
	prop.scale = Vector3.ONE * fit
	prop.position = -Vector3(centre.x, bounds.position.y, bounds.position.z) * fit
	item.height = bounds.size.y * fit
	item.width = bounds.size.x * fit
	(item.shadow as MeshInstance3D).visible = false
	var half := float(item.width) * 0.5
	var outline := Rect2(_camera.unproject_position(root.global_position + Vector3(-half, float(item.height), 0)), Vector2.ZERO)
	for corner in [Vector3(half, float(item.height), 0), Vector3(-half, 0, 0), Vector3(half, 0, 0)]:
		outline = outline.expand(_camera.unproject_position(root.global_position + corner))
	item.cell = outline.grow(outline.size.x * WALL_TAP_MARGIN)
	_start_idle(item)
	if entrance:
		var pivot: Node3D = item.pivot
		pivot.scale = Vector3(0.01, 0.01, 1.0)
		var grow := pivot.create_tween()
		grow.tween_property(pivot, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Swings the door leaf open toward the room, shows the sunny outside for a
## moment and closes it again.
func _swing_door(item: Dictionary, generation: int) -> void:
	var leaf := (item.model as Node3D).find_child("Leaf", true, false) as Node3D
	if leaf == null:
		return
	var swing := leaf.create_tween()
	swing.tween_property(leaf, "rotation:y", deg_to_rad(-100.0), 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _wait(1.6)
	if generation != _generation or not is_instance_valid(leaf):
		return
	var shut := leaf.create_tween()
	shut.tween_property(leaf, "rotation:y", 0.0, 0.45).set_trans(Tween.TRANS_SINE)
	await _wait(0.45)


## Cells in local Control pixels. Landscape: one row; portrait: two rows.
func _cells(count: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if count <= 0:
		return out
	var w := size.x
	var h := size.y
	var portrait := w < h * 1.2
	if not portrait:
		var top := h * 0.47
		var bottom := h * 0.97
		var cell_w := minf(w * 0.92 / count, w * 0.3)
		var left := (w - cell_w * count) * 0.5
		for i in count:
			out.append(Rect2(left + cell_w * i, top, cell_w, bottom - top).grow(-cell_w * 0.02))
		return out
	var rows: Array = [[count]] if count <= 2 else [[2], [count - 2]]
	var row_tops := [h * 0.52] if count <= 2 else [h * 0.44, h * 0.71]
	var row_h := h * 0.44 if count <= 2 else h * 0.27
	for r in rows.size():
		var n: int = rows[r][0]
		var cell_w := w * 0.47
		var left := (w - cell_w * n) * 0.5
		for i in n:
			out.append(Rect2(left + cell_w * i, row_tops[r], cell_w, row_h).grow(-w * 0.012))
	return out


func _floor_point(screen: Vector2) -> Vector3:
	var origin := _camera.project_ray_origin(screen)
	var normal := _camera.project_ray_normal(screen)
	if normal.y > -0.01:
		return Vector3(origin.x, 0.0, origin.z - 4.0)
	var t := -origin.y / normal.y
	return origin + normal * t


func _home_point() -> Vector3:
	return _floor_point(Vector2(size.x * HOME_POINT.x, size.y * HOME_POINT.y))


func _send_camiel_home() -> void:
	if _placed_camiel:
		var generation := _generation
		var home: bool = await _walk(_home_point(), generation)
		if home and not _busy:
			_camiel.face(_camera.global_position)


## Walks Camiel to a spot around the things standing on the floor, so he
## never trots straight through them. False when a newer action took over.
func _walk(to: Vector3, generation: int) -> bool:
	for point in _route(_camiel.global_position, to):
		_camiel.go_to(point)
		await _camiel.reached
		if generation != _generation:
			return false
	return true


## The way from one floor spot to another: straight when nothing is in the
## way, otherwise across to the clearest lane between (or beside) the props,
## along it, and on to the spot.
func _route(from: Vector3, to: Vector3) -> Array[Vector3]:
	var blockers: Array[Rect2] = []
	for id in _order:
		var item: Dictionary = _items[id]
		if item.wall or id == _carried_id:
			continue
		var home: Vector3 = item.home
		var half := Vector2(float(item.width) * 0.5, float(item.depth) * 0.5) + Vector2.ONE * WALK_CLEARANCE
		blockers.append(Rect2(Vector2(home.x, home.z - float(item.depth) * 0.5) - half, half * 2.0))
	# Right at the start and the goal he may brush the prop he stands beside.
	var ends: Array[Vector3] = [from, to]
	var straight: Array[Vector3] = [to]
	if not _blocked(from, to, blockers, ends):
		return straight
	var lanes: Array[float] = []
	var sorted := blockers.duplicate()
	sorted.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	for i in sorted.size() - 1:
		if sorted[i + 1].position.x > sorted[i].end.x:
			lanes.append((sorted[i].end.x + sorted[i + 1].position.x) * 0.5)
	lanes.append(sorted[0].position.x - 0.2)
	lanes.append(sorted[-1].end.x + 0.2)
	var best: Array[Vector3] = []
	var best_length := INF
	for x in lanes:
		var path: Array[Vector3] = [Vector3(x, 0.0, from.z), Vector3(x, 0.0, to.z), to]
		var length := 0.0
		var at := from
		var clear := true
		for point in path:
			clear = clear and not _blocked(at, point, blockers, ends)
			length += at.distance_to(point)
			at = point
		if clear and length < best_length:
			best = path
			best_length = length
	return best if not best.is_empty() else straight


static func _blocked(from: Vector3, to: Vector3, blockers: Array[Rect2], ends: Array[Vector3]) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / 0.08))
	for i in steps + 1:
		var at := from.lerp(to, float(i) / steps)
		if at.distance_to(ends[0]) < WALK_FREE_END or at.distance_to(ends[1]) < WALK_FREE_END:
			continue
		for box in blockers:
			if box.has_point(Vector2(at.x, at.z)):
				return true
	return false


## Just behind the picture, on the side toward the middle, so he stays in
## view beside it instead of covering it.
func _beside(item: Dictionary) -> Vector3:
	var root: Node3D = item.root
	if item.wall:
		# In front of the wall, beside the door or window so it stays in view.
		var spot: Vector3 = item.home
		return Vector3(spot.x - signf(spot.x) * (float(item.width) * 0.5 + 0.5), 0.0, _stage.wall_z() + 0.9)
	var at: Vector3 = item.home if item.home != Vector3.ZERO else root.global_position
	var side := -signf(at.x) if absf(at.x) > 0.2 else 1.0
	return at + Vector3(side * (float(item.width) * 0.4 + 0.3), 0.0, -0.9)


func _camiel_rect() -> Rect2:
	var center := _camera.unproject_position(_camiel.global_position + Vector3(0, 0.6, 0))
	var reach := size.y * 0.12
	return Rect2(center - Vector2(reach * 1.3, reach), Vector2(reach * 2.6, reach * 2.0))


## Every picture keeps moving a little; verbs act their action out.
func _start_idle(item: Dictionary) -> void:
	var old = item.idle
	if old is Tween and old.is_valid():
		old.kill()
	var pivot: Node3D = item.pivot
	# The card or the model holder; both are Node3Ds with the same handles.
	var sprite: Node3D = item.display
	sprite.position = Vector3.ZERO
	sprite.rotation = Vector3.ZERO
	sprite.scale = Vector3.ONE
	if item.wall:
		item.idle = null
		pivot.rotation = Vector3.ZERO
		return
	var tween := sprite.create_tween().set_loops()
	var lift := float(item.height)
	match String(item.visual):
		"lopen":
			tween.tween_property(sprite, "position:x", lift * 0.12, 0.7).set_trans(Tween.TRANS_SINE)
			tween.parallel().tween_property(sprite, "position:y", lift * 0.03, 0.35).set_trans(Tween.TRANS_SINE)
			tween.tween_property(sprite, "position:x", -lift * 0.12, 1.4).set_trans(Tween.TRANS_SINE)
			tween.tween_property(sprite, "position:x", 0.0, 0.7).set_trans(Tween.TRANS_SINE)
		"springen", "konijn", "vogel":
			var high := 0.22 if item.visual == "springen" else 0.08
			tween.tween_interval(0.6 if item.visual == "springen" else 1.8)
			tween.tween_property(sprite, "position:y", lift * high, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(sprite, "position:y", 0.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		"slapen":
			tween.tween_property(sprite, "scale", Vector3(1.02, 0.97, 1.0), 1.4).set_trans(Tween.TRANS_SINE)
			tween.tween_property(sprite, "scale", Vector3.ONE, 1.4).set_trans(Tween.TRANS_SINE)
		"eten", "drinken":
			tween.tween_property(sprite, "rotation:z", deg_to_rad(-4.0), 0.35).set_trans(Tween.TRANS_SINE)
			tween.tween_property(sprite, "rotation:z", 0.0, 0.35).set_trans(Tween.TRANS_SINE)
			tween.tween_interval(0.5)
		"zoeken":
			tween.tween_interval(1.0)
			tween.tween_property(sprite, "scale:x", -1.0, 0.18)
			tween.tween_interval(1.0)
			tween.tween_property(sprite, "scale:x", 1.0, 0.18)
		"spelen", "bal":
			tween.tween_interval(1.4)
			tween.tween_property(sprite, "position:y", lift * 0.1, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tween.tween_property(sprite, "position:y", 0.0, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		"hond", "kat", "beer", "pop":
			tween.tween_property(sprite, "rotation:z", deg_to_rad(3.0), 0.9).set_trans(Tween.TRANS_SINE)
			tween.tween_property(sprite, "rotation:z", deg_to_rad(-3.0), 1.8).set_trans(Tween.TRANS_SINE)
			tween.tween_property(sprite, "rotation:z", 0.0, 0.9).set_trans(Tween.TRANS_SINE)
		"boom", "bloem", "gras":
			tween.tween_property(sprite, "rotation:z", deg_to_rad(2.5), 1.6).set_trans(Tween.TRANS_SINE)
			tween.tween_property(sprite, "rotation:z", deg_to_rad(-2.5), 1.6).set_trans(Tween.TRANS_SINE)
		_:
			tween.tween_property(sprite, "scale", Vector3(1.015, 1.015, 1.0), 1.5).set_trans(Tween.TRANS_SINE)
			tween.tween_property(sprite, "scale", Vector3.ONE, 1.5).set_trans(Tween.TRANS_SINE)
	item.idle = tween
	pivot.rotation = Vector3.ZERO
	_animate_parts(item)


## The moving parts of a prop each do their own little thing, named in the
## props script (build_language_props.py): tails wag, wings flap, ears twitch,
## an arm waves, an eye blinks, a nose sniffs, rain falls, the sun's rays turn.
func _animate_parts(item: Dictionary) -> void:
	for old in item.parts:
		if old is Tween and (old as Tween).is_valid():
			(old as Tween).kill()
	item.parts = []
	if item.model == null or item.wall:
		return
	var stack: Array[Node] = [item.model]
	var index := 0
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		stack.append_array(node.get_children())
		if not node is Node3D or node == item.model:
			continue
		var part := node as Node3D
		var motion := _part_motion(part.name)
		if motion.is_empty():
			continue
		if part.has_meta("rest"):
			part.transform = part.get_meta("rest")
		else:
			part.set_meta("rest", part.transform)
		item.parts.append(_loop_part(part, motion, index))
		index += 1


## The kind of motion for a part name, or "" for a part that keeps still.
static func _part_motion(part_name: String) -> String:
	for prefix: String in ["Tail", "Head", "WingL", "WingR", "EarL", "EarR", "Ear", "FlopL", "FlopR", "ArmL", "ArmR", "Eye", "Nose", "Paw", "Blanket", "Zzz", "Drop", "Rays"]:
		if part_name.begins_with(prefix):
			return prefix
	return ""


func _loop_part(part: Node3D, motion: String, index: int) -> Tween:
	var rest: Transform3D = part.get_meta("rest")
	var turn := rest.basis.get_euler()
	var tween := part.create_tween().set_loops()
	match motion:
		"Tail":
			tween.tween_interval(0.5 + 0.2 * index)
			for i in 3:
				tween.tween_property(part, "rotation:y", turn.y + 0.5, 0.13).set_trans(Tween.TRANS_SINE)
				tween.tween_property(part, "rotation:y", turn.y - 0.5, 0.13).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:y", turn.y, 0.12)
		"Head":
			tween.tween_property(part, "rotation:z", turn.z + 0.13, 1.1).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:z", turn.z - 0.13, 2.2).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:z", turn.z, 1.1).set_trans(Tween.TRANS_SINE)
		"WingL", "WingR":
			var up := -0.7 if motion == "WingL" else 0.7
			tween.tween_interval(1.2)
			for i in 3:
				tween.tween_property(part, "rotation:z", turn.z + up, 0.1).set_trans(Tween.TRANS_SINE)
				tween.tween_property(part, "rotation:z", turn.z, 0.1).set_trans(Tween.TRANS_SINE)
		"EarL", "EarR":
			tween.tween_interval(1.4 + (0.15 if motion == "EarR" else 0.0))
			tween.tween_property(part, "rotation:x", turn.x - 0.35, 0.12).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:x", turn.x, 0.2).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:x", turn.x - 0.2, 0.1).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:x", turn.x, 0.18).set_trans(Tween.TRANS_SINE)
		"FlopL", "FlopR":
			var out := -0.35 if motion == "FlopL" else 0.35
			tween.tween_interval(0.9)
			for i in 2:
				tween.tween_property(part, "rotation:z", turn.z + out, 0.16).set_trans(Tween.TRANS_SINE)
				tween.tween_property(part, "rotation:z", turn.z, 0.2).set_trans(Tween.TRANS_SINE)
		"Ear":
			tween.tween_property(part, "rotation:z", turn.z + 0.22, 0.45).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:z", turn.z - 0.12, 0.6).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:z", turn.z, 0.45).set_trans(Tween.TRANS_SINE)
			tween.tween_interval(0.6)
		"ArmR":
			tween.tween_interval(1.2)
			tween.tween_property(part, "rotation:z", turn.z + 2.0, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			for i in 2:
				tween.tween_property(part, "rotation:z", turn.z + 1.6, 0.2).set_trans(Tween.TRANS_SINE)
				tween.tween_property(part, "rotation:z", turn.z + 2.0, 0.2).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:z", turn.z, 0.4).set_trans(Tween.TRANS_SINE)
		"ArmL":
			tween.tween_property(part, "rotation:z", turn.z - 0.15, 1.2).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:z", turn.z, 1.2).set_trans(Tween.TRANS_SINE)
		"Eye":
			tween.tween_interval(2.2)
			tween.tween_property(part, "scale:y", 0.08, 0.08)
			tween.tween_property(part, "scale:y", 1.0, 0.12)
		"Nose":
			tween.tween_interval(1.0)
			for i in 2:
				tween.tween_property(part, "scale", Vector3.ONE * 1.15, 0.14).set_trans(Tween.TRANS_SINE)
				tween.tween_property(part, "scale", Vector3.ONE, 0.14).set_trans(Tween.TRANS_SINE)
		"Paw":
			tween.tween_property(part, "rotation:z", turn.z + 0.3, 0.35).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:z", turn.z - 0.3, 0.7).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "rotation:z", turn.z, 0.35).set_trans(Tween.TRANS_SINE)
			tween.tween_interval(0.8)
		"Blanket":
			tween.tween_property(part, "scale:y", 1.07, 1.4).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "scale:y", 1.0, 1.4).set_trans(Tween.TRANS_SINE)
		"Zzz":
			tween.tween_property(part, "position:y", rest.origin.y + 0.12, 1.4).set_trans(Tween.TRANS_SINE)
			tween.parallel().tween_property(part, "scale", Vector3.ONE * 1.12, 1.4).set_trans(Tween.TRANS_SINE)
			tween.tween_property(part, "position:y", rest.origin.y, 1.4).set_trans(Tween.TRANS_SINE)
			tween.parallel().tween_property(part, "scale", Vector3.ONE, 1.4).set_trans(Tween.TRANS_SINE)
		"Drop":
			# Fall to the puddle, then start again at the cloud, each drop in turn.
			tween.tween_interval(0.22 * index)
			tween.tween_property(part, "position:y", 0.05, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tween.tween_callback(func(): part.position.y = rest.origin.y)
			tween.tween_interval(0.5)
		"Rays":
			tween.tween_property(part, "rotation:z", turn.z + TAU, 8.0)
			tween.tween_callback(func(): part.rotation.z = turn.z)
	return tween


# --- actions -----------------------------------------------------------------

func _perform(item_id: String, action: String, generation: int) -> void:
	var item: Dictionary = _items[item_id]
	var root: Node3D = item.root
	var pivot: Node3D = item.pivot
	match action:
		"give":
			_camiel.nod(1, 0.4)
			await _wait(0.4)
			if generation != _generation:
				return
			_carried_id = item_id
			var lift := pivot.create_tween()
			lift.tween_property(pivot, "scale", Vector3.ONE * 0.45, 0.25)
			var front := _floor_point(Vector2(size.x * 0.5, size.y * 0.8))
			if not await _walk(front, generation):
				return
			_camiel.face(_camera.global_position)
			_carried_id = ""
			var offer := pivot.create_tween()
			offer.tween_property(root, "global_position", front + Vector3(0, 0, 0.9), 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			offer.parallel().tween_property(pivot, "scale", Vector3.ONE * 0.8, 0.35)
			_camiel.cheer()
			await _wait(1.3)
			if generation != _generation:
				return
			var back := pivot.create_tween().set_parallel(true)
			back.tween_property(root, "global_position", item.home, 0.5).set_trans(Tween.TRANS_SINE)
			back.tween_property(pivot, "scale", Vector3.ONE, 0.5)
			await _wait(0.5)
		"eat", "drink":
			var bites := 3
			for i in bites:
				_camiel.nod(1, 0.5)
				await _wait(0.3)
				if generation != _generation:
					return
				var nibble := pivot.create_tween()
				nibble.tween_property(pivot, "scale", Vector3.ONE * (1.0 - 0.3 * (i + 1)), 0.18).set_trans(Tween.TRANS_BACK)
				await _wait(0.35)
				if generation != _generation:
					return
			_camiel.cheer()
			await _wait(1.0)
			if generation != _generation:
				return
			var regrow := pivot.create_tween()
			regrow.tween_property(pivot, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			await _wait(0.4)
		"sleep":
			_camiel.lie_down()
			_moon_over(root.global_position + Vector3(0, item.height * 1.1, 0))
			await _wait(3.0)
			if generation != _generation:
				return
			_camiel.reset_pose()
			await _wait(0.4)
		"jump":
			_camiel.hop(1)
			await _wait(0.75)
			if generation != _generation:
				return
			_camiel.hop(1)
			await _wait(0.9)
		"sit":
			_camiel.sit()
			await _wait(1.8)
			if generation != _generation:
				return
			_camiel.reset_pose()
			await _wait(0.35)
		"shake":
			_camiel.shake()
			await _wait(1.6)
		"play":
			_camiel.run_around(root.global_position, float(item.width) * 0.5 + 0.75, 2.4)
			var bounce := pivot.create_tween().set_loops(3)
			bounce.tween_property(pivot, "position:y", float(item.height) * 0.15, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			bounce.tween_property(pivot, "position:y", 0.0, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			await _wait(2.5)
			if generation != _generation:
				return
			pivot.position.y = 0.0
			_camiel.stop_moving()
			_camiel.face(root.global_position)
			_camiel.cheer()
			await _wait(0.8)
		_:
			if item.wall and item.visual == "deur":
				await _swing_door(item, generation)
				if generation != _generation:
					return
			_camiel.nod(1, 0.5)
			_camiel.cheer()
			await _wait(1.0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _drop_carried() -> void:
	if _carried_id.is_empty() or not _items.has(_carried_id):
		_carried_id = ""
		return
	var item: Dictionary = _items[_carried_id]
	(item.root as Node3D).global_position = item.home
	(item.pivot as Node3D).scale = Vector3.ONE
	_carried_id = ""


func _process(_delta: float) -> void:
	if _carried_id.is_empty() or not _items.has(_carried_id):
		return
	# The carried picture rides in front of Camiel's head.
	var root: Node3D = _items[_carried_id].root
	var forward := -_camiel.global_basis.z
	root.global_position = _camiel.global_position + forward * 0.95 + Vector3(0, 0.55, 0)


func _moon_over(at: Vector3) -> void:
	var moon := Sprite3D.new()
	moon.texture = Art.texture("_moon", "", 256)
	moon.shaded = false
	moon.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	moon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	moon.pixel_size = 0.9 / 256.0
	moon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_viewport.add_child(moon)
	moon.global_position = at
	moon.modulate.a = 0.0
	var float_up := moon.create_tween()
	float_up.tween_property(moon, "modulate:a", 1.0, 0.4)
	float_up.parallel().tween_property(moon, "global_position:y", at.y + 0.6, 2.6).set_trans(Tween.TRANS_SINE)
	float_up.tween_property(moon, "modulate:a", 0.0, 0.4)
	float_up.tween_callback(moon.queue_free)


# --- markers -----------------------------------------------------------------

func _make_markers() -> void:
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	torus.rings = 48
	_ring.mesh = torus
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(1.0, 0.85, 0.2)
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring.material_override = glow
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_viewport.add_child(_ring)
	_arrow = _marker_sprite("_arrow", 0.9)
	_sparkle = _marker_sprite("_sparkle", 1.0)


func _marker_sprite(id: String, height: float) -> Sprite3D:
	var marker := Sprite3D.new()
	marker.texture = Art.texture(id, "", 256)
	marker.pixel_size = height / 256.0
	marker.shaded = false
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	marker.no_depth_test = true
	marker.render_priority = 10
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	_viewport.add_child(marker)
	return marker


static var _shadow_mat: StandardMaterial3D


static func _shadow_material() -> StandardMaterial3D:
	if _shadow_mat != null:
		return _shadow_mat
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.1, 0.07, 0.05, 0.35))
	gradient.set_color(1, Color(0.1, 0.07, 0.05, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	_shadow_mat = StandardMaterial3D.new()
	_shadow_mat.albedo_texture = texture
	_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _shadow_mat
