## A lesson with colours and counting stones in any order, built from its catalog entry.
extends "res://scripts/color_lesson.gd"

const BUILDER := preload("res://scripts/data_lesson_builder.gd")

@export var lesson_id := ""


func _ready() -> void:
	var colors := BUILDER.place_colors(self, %CountGroup, lesson_id)
	_configure_color_lesson(lesson_id, BUILDER.title(lesson_id), colors)
