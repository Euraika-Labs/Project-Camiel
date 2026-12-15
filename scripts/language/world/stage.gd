## The two places of the language world, built from simple shapes and
## generated textures (no imports, no downloads): a cosy living room ("home")
## and a sunny garden ("garden"). Neither place contains any of the 40
## vocabulary objects, so the only door, flower or ball on screen is one that
## can be tapped. Rain and evening are moods laid over either place.
extends Node3D

const Art := preload("res://scripts/language/world/art.gd")
## The front of the living-room wall (its box is 0.3 thick at z -3.9).
const HOME_WALL_Z := -3.75
## The front of the garden house, just before the picket fence.
const HOUSE_FRONT_Z := -4.1

var world_id := ""
var raining := false
var evening := false

var _place: Node3D
var _environment: WorldEnvironment
var _sun: DirectionalLight3D
var _lamp: OmniLight3D
var _rain: CPUParticles3D
var _backdrop: StandardMaterial3D
var _sun_card: MeshInstance3D
var _clouds: Array[Node3D] = []
var _mood_tween: Tween
var _house: Node3D


func _ready() -> void:
	_environment = WorldEnvironment.new()
	_environment.environment = Environment.new()
	add_child(_environment)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-52, -32, 0)
	_sun.shadow_enabled = true
	_sun.shadow_blur = 2.0
	_sun.directional_shadow_max_distance = 30.0
	add_child(_sun)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.82, 0.58)
	_lamp.omni_range = 9.0
	add_child(_lamp)
	_rain = _make_rain()
	add_child(_rain)


func build(id: String) -> void:
	if id == world_id and _place != null:
		return
	world_id = "garden" if id == "garden" else "home"
	if _place != null:
		_place.queue_free()
	_clouds.clear()
	_house = null
	_backdrop = null
	_sun_card = null
	_place = Node3D.new()
	_place.name = world_id.capitalize()
	add_child(_place)
	if world_id == "garden":
		_build_garden()
	else:
		_build_home()
	_apply_mood(0.0)


func set_mood(rain: bool, late: bool) -> void:
	if rain == raining and late == evening:
		return
	raining = rain
	evening = late
	_apply_mood(1.2)


func _apply_mood(seconds: float) -> void:
	var env := _environment.environment
	var outdoor := world_id == "garden"
	var sun_energy := 0.85
	var ambient := Color(1.0, 0.95, 0.86)
	var ambient_energy := 0.4
	var lamp_energy := 0.0
	if not outdoor:
		sun_energy = 0.4
		lamp_energy = 0.3
		ambient_energy = 0.35
	if raining:
		sun_energy *= 0.45
		ambient = Color(0.82, 0.88, 0.98)
	if evening:
		sun_energy *= 0.25
		ambient = Color(0.62, 0.66, 0.95)
		ambient_energy *= 0.7
		lamp_energy = 1.6
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.75, 0.88, 0.98) if outdoor else Color(0.98, 0.92, 0.8)
	_rain.emitting = raining and outdoor
	if _mood_tween != null and _mood_tween.is_valid():
		_mood_tween.kill()
	var tween := create_tween().set_parallel(true)
	var t := maxf(seconds, 0.01)
	tween.tween_property(_sun, "light_energy", sun_energy, t)
	tween.tween_property(_lamp, "light_energy", lamp_energy, t)
	tween.tween_property(env, "ambient_light_color", ambient, t)
	tween.tween_property(env, "ambient_light_energy", ambient_energy, t)
	if outdoor and _backdrop != null:
		var tint := Color(1, 1, 1)
		if raining:
			tint = Color(0.7, 0.74, 0.8)
		if evening:
			tint = Color(0.42, 0.42, 0.7)
		tween.tween_property(_backdrop, "albedo_color", tint, t)
	if _sun_card != null:
		tween.tween_property(_sun_card, "transparency", 1.0 if (raining or evening) else 0.0, t)
	for cloud in _clouds:
		for child in cloud.get_children():
			var mesh := child as MeshInstance3D
			if mesh != null:
				tween.tween_property(mesh.material_override, "albedo_color", Color(0.72, 0.76, 0.82) if raining else Color(1, 1, 1), t)
	_mood_tween = tween


# --- home --------------------------------------------------------------------

func _build_home() -> void:
	_lamp.position = Vector3(-4.2, 2.6, -2.2)
	var floor_mat := _textured(_plank_texture(), Vector3(4, 3, 1))
	_box(Vector3(18, 0.2, 14), Vector3(0, -0.1, 2.5), floor_mat, true)
	var wall_mat := _textured(_dot_texture(Color(0.95, 0.8, 0.58), Color(0.92, 0.66, 0.5)), Vector3(6, 2, 1))
	_box(Vector3(18, 7, 0.3), Vector3(0, 3.5, -3.9), wall_mat)
	_box(Vector3(18, 0.35, 0.12), Vector3(0, 0.17, -3.72), _flat(Color(0.98, 0.98, 0.96)))
	# Round rug in the middle of the stage.
	var rug := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 3.2
	disc.bottom_radius = 3.2
	disc.height = 0.02
	disc.radial_segments = 48
	rug.mesh = disc
	rug.material_override = _flat(Color(0.36, 0.66, 0.66))
	rug.position = Vector3(0, 0.012, 0.6)
	rug.scale = Vector3(1.0, 1.0, 0.62)
	_place.add_child(rug)
	var ring := rug.duplicate() as MeshInstance3D
	ring.scale = Vector3(0.78, 1.2, 0.48)
	ring.material_override = _flat(Color(0.93, 0.72, 0.4))
	_place.add_child(ring)
	# Bunting across the wall.
	var colors := [Color(0.94, 0.31, 0.31), Color(1.0, 0.82, 0.25), Color(0.25, 0.53, 0.84), Color(0.36, 0.72, 0.36), Color(0.94, 0.44, 0.66)]
	for i in 15:
		var flag := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.55, 0.6, 0.04)
		flag.mesh = prism
		flag.material_override = _flat(colors[i % colors.size()])
		var x := -7.0 + i * 1.0
		flag.position = Vector3(x, 3.75 - 0.22 * sin(PI * (i % 5) / 4.0), -3.7)
		flag.rotation_degrees = Vector3(0, 0, 180)
		_place.add_child(flag)
	# A framed picture of a sunny meadow, a shelf with blocks and a floor lamp.
	# They keep clear of the door and window spots in the wall (WALL_SLOTS).
	_card("_picture", Vector3(5.1, 1.55, -3.72), 1.4)
	_box(Vector3(1.8, 0.14, 0.5), Vector3(-4.75, 1.75, -3.5), _flat(Color(0.66, 0.41, 0.23)))
	for i in 3:
		_box(Vector3(0.42, 0.42, 0.42), Vector3(-5.33 + i * 0.58, 2.04, -3.45), _flat(colors[(i + 1) % colors.size()]))
	_box(Vector3(0.12, 2.6, 0.12), Vector3(-6.6, 1.3, -3.0), _flat(Color(0.3, 0.25, 0.22)))
	var shade := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.35
	cone.bottom_radius = 0.65
	cone.height = 0.7
	shade.mesh = cone
	var glow := _flat(Color(1.0, 0.86, 0.55))
	glow.emission_enabled = true
	glow.emission = Color(1.0, 0.8, 0.45)
	glow.emission_energy_multiplier = 0.6
	shade.material_override = glow
	shade.position = Vector3(-6.6, 2.75, -3.0)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place.add_child(shade)


# --- garden ------------------------------------------------------------------

func _build_garden() -> void:
	_lamp.position = Vector3(0, 4.0, 3.0)
	var lawn := _textured(_speckle_texture(Color(0.49, 0.78, 0.36), Color(0.42, 0.7, 0.3), Color(0.6, 0.86, 0.44)), Vector3(8, 4, 1))
	_box(Vector3(40, 0.2, 16), Vector3(0, -0.1, 0.8), lawn, true)
	# A painted sky backdrop, like a picture-book stage: the camera looks down
	# at the floor, so a real horizon would leave almost no sky in view.
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.33, 0.6, 0.92))
	gradient.set_color(1, Color(0.84, 0.94, 1.0))
	var sky := GradientTexture2D.new()
	sky.gradient = gradient
	sky.fill_from = Vector2(0.5, 0.0)
	sky.fill_to = Vector2(0.5, 1.0)
	sky.width = 8
	sky.height = 128
	_backdrop = StandardMaterial3D.new()
	_backdrop.albedo_texture = sky
	_backdrop.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var back := _box(Vector3(44, 12, 0.1), Vector3(0, 5.6, -7.4), _backdrop)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun_card = _card("_sun", Vector3(-6.5, 3.6, -7.3), 1.6)
	for hill in [[Vector3(-9, -1.6, -7.0), 4.0, Color(0.55, 0.78, 0.42)], [Vector3(-1, -2.2, -7.1), 4.6, Color(0.5, 0.74, 0.4)], [Vector3(8, -1.8, -7.0), 4.2, Color(0.6, 0.82, 0.48)]]:
		var mound := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = hill[1]
		sphere.height = hill[1] * 2.0
		mound.mesh = sphere
		mound.material_override = _flat(hill[2])
		mound.position = hill[0]
		mound.scale = Vector3(1.6, 0.7, 0.15)
		mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_place.add_child(mound)
	_house = _make_house()
	_place.add_child(_house)
	# Hedge with a white picket fence in front of it.
	var hedge := _flat(Color(0.2, 0.52, 0.27))
	for i in 21:
		var bush := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.75
		ball.height = 1.3
		bush.mesh = ball
		bush.material_override = hedge
		bush.position = Vector3(-14.0 + i * 1.4, 0.55 + 0.12 * sin(i * 2.1), -5.8)
		_place.add_child(bush)
	var white := _flat(Color(0.98, 0.97, 0.93))
	for i in 31:
		_box(Vector3(0.22, 1.0, 0.08), Vector3(-15.0 + i * 1.0, 0.5, -4.7), white)
	_box(Vector3(31, 0.12, 0.06), Vector3(0, 0.72, -4.66), white)
	_box(Vector3(31, 0.12, 0.06), Vector3(0, 0.32, -4.66), white)
	for spot in [Vector3(-2.5, 3.4, -7.2), Vector3(4.5, 3.9, -7.2), Vector3(10, 3.2, -7.2)]:
		var cloud := Node3D.new()
		cloud.position = spot
		var puff := _flat(Color(1, 1, 1))
		puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		for offset in [Vector3(-0.8, 0, 0), Vector3(0, 0.35, 0), Vector3(0.8, 0, 0), Vector3(0.3, -0.1, 0.1)]:
			var blob := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.7
			sphere.height = 1.4
			blob.mesh = sphere
			blob.material_override = puff
			blob.position = offset
			blob.scale = Vector3(1, 0.8, 0.2)
			blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cloud.add_child(blob)
		_place.add_child(cloud)
		_clouds.append(cloud)
		var drift := cloud.create_tween().set_loops()
		drift.tween_property(cloud, "position:x", spot.x + 1.5, 8.0).set_trans(Tween.TRANS_SINE)
		drift.tween_property(cloud, "position:x", spot.x, 8.0).set_trans(Tween.TRANS_SINE)


## The z of the surface a door or window is set into: the living-room wall,
## or in the garden the front of the little house.
func wall_z() -> float:
	return HOUSE_FRONT_Z if world_id == "garden" else HOME_WALL_Z


## The garden only shows its house when a round has a door or window in it, so
## the only door on screen is one that can be tapped. Home always has its wall.
func show_house(visible: bool) -> void:
	if is_instance_valid(_house):
		_house.visible = visible and world_id == "garden"


func _make_house() -> Node3D:
	var house := Node3D.new()
	house.name = "House"
	house.visible = false
	var keep := _place
	_place = house
	var front := HOUSE_FRONT_Z
	_box(Vector3(8.4, 3.6, 0.3), Vector3(0, 1.8, front - 0.15), _flat(Color(0.98, 0.86, 0.66)))
	_box(Vector3(8.4, 0.3, 0.32), Vector3(0, 0.15, front - 0.14), _flat(Color(0.8, 0.52, 0.36)))
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(9.4, 1.8, 1.2)
	roof.mesh = prism
	roof.material_override = _flat(Color(0.86, 0.33, 0.27))
	roof.position = Vector3(0, 4.5, front - 0.5)
	house.add_child(roof)
	_place = keep
	return house


# --- helpers -----------------------------------------------------------------

func _make_rain() -> CPUParticles3D:
	var rain := CPUParticles3D.new()
	rain.amount = 420
	rain.lifetime = 1.1
	rain.preprocess = 1.0
	rain.emitting = false
	# Only between the pictures and the fence: no giant streaks in front of the lens.
	rain.position = Vector3(0, 7.5, -1.8)
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(10, 0.2, 3.2)
	rain.direction = Vector3(0.1, -1, 0)
	rain.spread = 2.0
	rain.gravity = Vector3(0, -6, 0)
	rain.initial_velocity_min = 6.0
	rain.initial_velocity_max = 7.5
	var streak := BoxMesh.new()
	streak.size = Vector3(0.025, 0.32, 0.025)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.72, 0.85, 1.0, 0.7)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = material
	rain.mesh = streak
	return rain


func _box(size: Vector3, at: Vector3, material: Material, solid := false) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = at
	_place.add_child(mesh)
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var shape := CollisionShape3D.new()
		var extents := BoxShape3D.new()
		extents.size = size
		shape.shape = extents
		body.add_child(shape)
		body.position = at
		_place.add_child(body)
	return mesh


## A flat picture on the wall or backdrop (decor, never a tap target). A quad
## rather than a Sprite3D so it can never throw a shadow onto the wall.
func _card(id: String, at: Vector3, height: float) -> MeshInstance3D:
	var card := MeshInstance3D.new()
	var texture := Art.texture(id, "", 512)
	var quad := QuadMesh.new()
	quad.size = Vector2(height, height)
	card.mesh = quad
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	card.material_override = material
	card.position = at
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_place.add_child(card)
	return card


func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	material.metallic_specular = 0.1
	return material


func _textured(texture: Texture2D, repeat: Vector3) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = texture
	material.uv1_scale = repeat
	material.roughness = 0.85
	material.metallic_specular = 0.1
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return material


func _plank_texture() -> Texture2D:
	var image := Image.create(256, 256, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var base := Color(0.74, 0.5, 0.3)
	for row in 8:
		var shade := base.darkened(rng.randf_range(0.0, 0.12)).lightened(rng.randf_range(0.0, 0.06))
		var seam := rng.randi_range(40, 216)
		for y in range(row * 32, row * 32 + 32):
			for x in 256:
				var c := shade
				if y % 32 < 2 or (absi(x - seam) < 2):
					c = base.darkened(0.35)
				elif (x + y * 3) % 47 == 0:
					c = shade.darkened(0.06)
				image.set_pixel(x, y, c)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _dot_texture(paper: Color, dot: Color) -> Texture2D:
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	image.fill(paper)
	for center in [Vector2(32, 32), Vector2(96, 96)]:
		for y in range(-9, 10):
			for x in range(-9, 10):
				if x * x + y * y <= 81:
					image.set_pixel(int(center.x) + x, int(center.y) + y, dot)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _speckle_texture(base: Color, dark: Color, light: Color) -> Texture2D:
	var image := Image.create(128, 128, false, Image.FORMAT_RGB8)
	image.fill(base)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 900:
		var x := rng.randi_range(0, 127)
		var y := rng.randi_range(0, 126)
		var c := dark if i % 2 == 0 else light
		image.set_pixel(x, y, c)
		image.set_pixel(x, y + 1, c)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
