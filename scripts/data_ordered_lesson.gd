## A lesson whose targets must be touched in order, built from its catalog entry.
extends "res://scripts/ordered_lesson.gd"

const BUILDER := preload("res://scripts/data_lesson_builder.gd")

@export var lesson_id := ""


func _ready() -> void:
	var paths := BUILDER.place_ordered(self, lesson_id)
	_configure_lesson(lesson_id, BUILDER.title(lesson_id), paths)
