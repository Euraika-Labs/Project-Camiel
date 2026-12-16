extends Button

const Art := preload("res://scripts/language/world/art.gd")


static func make(id: String, caption: String, callback: Callable, tint := Color("fffaf0"), horizontal := false) -> Button:
	var button := Button.new()
	button.name = id
	button.accessibility_name = caption if not caption.is_empty() else str({
		"repeat": "Nog eens", "parent": "Voor ouders", "back": "Terug", "play": "Volgende"
	}.get(id, id))
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var box := StyleBoxFlat.new()
	box.bg_color = tint
	box.set_corner_radius_all(26)
	box.border_width_bottom = 5
	box.border_color = tint.darkened(0.18)
	button.add_theme_stylebox_override("normal", box)
	button.add_theme_stylebox_override("disabled", box)
	var hover := box.duplicate() as StyleBoxFlat
	hover.bg_color = tint.lightened(0.35)
	button.add_theme_stylebox_override("hover", hover)
	var down := box.duplicate() as StyleBoxFlat
	down.bg_color = tint.darkened(0.12)
	down.border_width_bottom = 0
	button.add_theme_stylebox_override("pressed", down)
	var icon_view := TextureRect.new()
	icon_view.texture = Art.icon(id)
	icon_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon_view)
	var bottom := -14 if caption.is_empty() or horizontal else -42
	ScreenLayout.place(icon_view, Vector4(0, 0, 0.39 if horizontal else 1.0, 1), Vector4(9, 9, -9, bottom))
	if not caption.is_empty():
		var label := Label.new()
		label.text = caption
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.clip_text = true
		label.add_theme_color_override("font_color", Color("223e4d"))
		label.add_theme_font_size_override("font_size", 22)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(label)
		if horizontal:
			ScreenLayout.place(label, Vector4(0.36, 0, 1, 1), Vector4(0, 0, -9, -5))
		else:
			ScreenLayout.place(label, Vector4(0, 1, 1, 1), Vector4(5, -44, -5, -8))
	button.pressed.connect(callback)
	return button
