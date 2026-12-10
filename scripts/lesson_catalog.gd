extends RefCounted

const CELEBRATION_PATH := "res://scenes/garden_celebration.tscn"
const SELECT_PATH := "res://scenes/lesson_select.tscn"

const COLOR_NAMES := {
	"red": "rood",
	"blue": "blauw",
	"yellow": "geel",
	"green": "groen",
	"orange": "oranje",
	"purple": "paars",
}

## Paint colours for the colour names a lesson can use.
const COLORS := {
	"red": Color(0.86, 0.16, 0.16),
	"blue": Color(0.13, 0.35, 0.82),
	"yellow": Color(0.98, 0.82, 0.18),
	"green": Color(0.2, 0.65, 0.28),
	"orange": Color(0.96, 0.5, 0.1),
	"purple": Color(0.55, 0.3, 0.75),
}

## Lessons come in chapters: chapter 1 stays within five, chapter 2 goes to ten.
## Chapter-2 lessons play on a bigger field, and in some of them it rains.
const CHAPTERS := [
	{"title": "Hoofdstuk 1", "subtitle": "Makkelijk", "first": 0, "count": 25},
	{"title": "Hoofdstuk 2", "subtitle": "Moeilijker", "first": 25, "count": 25, "half_extent": 9.0},
]

const ORDERED_PROMPTS := {
	"circle": "Loop naar de cirkel.",
	"square": "Loop naar het vierkant.",
	"triangle": "Loop naar de driehoek.",
	"ball": "Loop naar de bal.",
	"step_1": "Loop naar 1.",
	"step_2": "Loop naar 2.",
	"step_3": "Loop naar 3.",
	"step_4": "Loop naar 4.",
	"step_5": "Loop naar 5.",
	"red": "Loop naar rood.",
	"yellow": "Loop naar geel.",
	"green": "Loop naar groen.",
	"blue": "Loop naar blauw.",
	"red_circle": "Loop naar de rode cirkel.",
	"blue_square": "Loop naar het blauwe vierkant.",
	"yellow_triangle": "Loop naar de gele driehoek.",
	"big": "Loop naar de grote bal.",
	"medium": "Loop naar de middelste bal.",
	"small": "Loop naar de kleine bal.",
	"step_6": "Loop naar 6.",
	"step_7": "Loop naar 7.",
	"step_8": "Loop naar 8.",
	"step_9": "Loop naar 9.",
	"step_10": "Loop naar 10.",
	"orange": "Loop naar oranje.",
	"purple": "Loop naar paars.",
	"huge": "Loop naar de heel grote bal.",
	"tiny": "Loop naar de heel kleine bal.",
	"green_triangle": "Loop naar de groene driehoek.",
	"red_square": "Loop naar het rode vierkant.",
	"blue_circle": "Loop naar de blauwe cirkel.",
	"yellow_ball": "Loop naar de gele bal.",
}


## A target id may repeat inside one lesson (a pattern such as red, blue, red);
## the repeat carries a "__2" suffix and shares the prompt and cue of its base.
static func goal_key(task_id: String) -> String:
	return task_id.get_slice("__", 0)

## Building blocks for the data-driven lessons (lesson 7 onward). Each ordered
## target is {id, shape, color, text, scale}; colour lessons list colour names.
const _ORANGE := Color(0.93, 0.62, 0.30)
const _TEAL := Color(0.16, 0.55, 0.65)
const _PLUM := Color(0.62, 0.24, 0.45)
const _CIRCLE := {"id": "circle", "shape": "cylinder", "color": _ORANGE}
const _SQUARE := {"id": "square", "shape": "box", "color": _ORANGE}
const _TRIANGLE := {"id": "triangle", "shape": "prism", "color": _ORANGE}
const _BALL := {"id": "ball", "shape": "sphere", "color": _ORANGE}
const _S1 := {"id": "step_1", "shape": "cylinder", "color": _TEAL, "text": "1"}
const _S2 := {"id": "step_2", "shape": "cylinder", "color": _TEAL, "text": "2"}
const _S3 := {"id": "step_3", "shape": "cylinder", "color": _TEAL, "text": "3"}
const _S4 := {"id": "step_4", "shape": "cylinder", "color": _TEAL, "text": "4"}
const _S5 := {"id": "step_5", "shape": "cylinder", "color": _TEAL, "text": "5"}
const _P1 := {"id": "step_1", "shape": "cylinder", "color": _PLUM, "text": "1"}
const _P2 := {"id": "step_2", "shape": "cylinder", "color": _PLUM, "text": "2"}
const _P3 := {"id": "step_3", "shape": "cylinder", "color": _PLUM, "text": "3"}
const _P4 := {"id": "step_4", "shape": "cylinder", "color": _PLUM, "text": "4"}
const _P5 := {"id": "step_5", "shape": "cylinder", "color": _PLUM, "text": "5"}
const _RED_BOX := {"id": "red", "shape": "box", "color": Color(0.86, 0.16, 0.16), "painted": true}
const _YELLOW_BOX := {"id": "yellow", "shape": "box", "color": Color(0.98, 0.82, 0.18), "painted": true}
const _GREEN_BOX := {"id": "green", "shape": "box", "color": Color(0.2, 0.65, 0.28), "painted": true}
const _BLUE_BOX := {"id": "blue", "shape": "box", "color": Color(0.13, 0.35, 0.82), "painted": true}
const _RED_CIRCLE := {"id": "red_circle", "shape": "cylinder", "color": Color(0.86, 0.16, 0.16), "painted": true}
const _BLUE_SQUARE := {"id": "blue_square", "shape": "box", "color": Color(0.13, 0.35, 0.82), "painted": true}
const _YELLOW_TRIANGLE := {"id": "yellow_triangle", "shape": "prism", "color": Color(0.98, 0.82, 0.18), "painted": true}
const _BIG := {"id": "big", "shape": "sphere", "color": _ORANGE, "scale": 1.45}
const _MEDIUM := {"id": "medium", "shape": "sphere", "color": _ORANGE, "scale": 1.0}
const _SMALL := {"id": "small", "shape": "sphere", "color": _ORANGE, "scale": 0.62}
const _S6 := {"id": "step_6", "shape": "cylinder", "color": _TEAL, "text": "6"}
const _S7 := {"id": "step_7", "shape": "cylinder", "color": _TEAL, "text": "7"}
const _S8 := {"id": "step_8", "shape": "cylinder", "color": _TEAL, "text": "8"}
const _S9 := {"id": "step_9", "shape": "cylinder", "color": _TEAL, "text": "9"}
const _S10 := {"id": "step_10", "shape": "cylinder", "color": _TEAL, "text": "10"}
const _P6 := {"id": "step_6", "shape": "cylinder", "color": _PLUM, "text": "6"}
const _P7 := {"id": "step_7", "shape": "cylinder", "color": _PLUM, "text": "7"}
const _P8 := {"id": "step_8", "shape": "cylinder", "color": _PLUM, "text": "8"}
const _P9 := {"id": "step_9", "shape": "cylinder", "color": _PLUM, "text": "9"}
const _P10 := {"id": "step_10", "shape": "cylinder", "color": _PLUM, "text": "10"}
const _ORANGE_BOX := {"id": "orange", "shape": "box", "color": Color(0.96, 0.5, 0.1), "painted": true}
const _PURPLE_BOX := {"id": "purple", "shape": "box", "color": Color(0.55, 0.3, 0.75), "painted": true}
const _HUGE := {"id": "huge", "shape": "sphere", "color": _ORANGE, "scale": 1.8}
const _TINY := {"id": "tiny", "shape": "sphere", "color": _ORANGE, "scale": 0.45}
const _GREEN_TRIANGLE := {"id": "green_triangle", "shape": "prism", "color": Color(0.2, 0.65, 0.28), "painted": true}
const _RED_SQUARE := {"id": "red_square", "shape": "box", "color": Color(0.86, 0.16, 0.16), "painted": true}
const _BLUE_CIRCLE := {"id": "blue_circle", "shape": "cylinder", "color": Color(0.13, 0.35, 0.82), "painted": true}
const _YELLOW_BALL := {"id": "yellow_ball", "shape": "sphere", "color": Color(0.98, 0.82, 0.18), "painted": true}
## Second and third copies for patterns.
const _RED_BOX_2 := {"id": "red__2", "shape": "box", "color": Color(0.86, 0.16, 0.16), "painted": true}
const _BLUE_BOX_2 := {"id": "blue__2", "shape": "box", "color": Color(0.13, 0.35, 0.82), "painted": true}
const _YELLOW_BOX_2 := {"id": "yellow__2", "shape": "box", "color": Color(0.98, 0.82, 0.18), "painted": true}
const _CIRCLE_2 := {"id": "circle__2", "shape": "cylinder", "color": _ORANGE}
const _CIRCLE_3 := {"id": "circle__3", "shape": "cylinder", "color": _ORANGE}
const _TRIANGLE_2 := {"id": "triangle__2", "shape": "prism", "color": _ORANGE}

const COUNT_PIPS := [
	[Vector2.ZERO],
	[Vector2(-1, -1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2.ZERO, Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(-1, 1), Vector2.ZERO, Vector2(1, -1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 0), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2.ZERO, Vector2(1, -1), Vector2(1, 0), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1)],
	[Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(-1, 0), Vector2.ZERO, Vector2(1, 0), Vector2(-1, 1), Vector2(0, 1), Vector2(1, 1)],
	[Vector2(-1.5, -1), Vector2(-0.5, -1), Vector2(0.5, -1), Vector2(1.5, -1), Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(-1.5, 1), Vector2(-0.5, 1), Vector2(0.5, 1), Vector2(1.5, 1)],
]

const LESSONS: Array[Dictionary] = [
	{
		"id": "lesson_1", "path": "res://scenes/lesson_1.tscn", "label": "Les 1",
		"preview": "res://assets/lessons/previews/lesson_1.webp",
		"caption": "Rood en blauw", "icon": "lesson_colors",
		"icon_colors": [Color(0.86, 0.16, 0.16), Color(0.13, 0.35, 0.82)],
		"prompt": "Raak rood en blauw aan. Pak ook de drie telstenen.",
	},
	{
		"id": "lesson_2", "path": "res://scenes/lesson_2.tscn", "label": "Les 2",
		"preview": "res://assets/lessons/previews/lesson_2.webp",
		"caption": "Vormen zoeken", "icon": "lesson_shapes",
		"prompt": "Eerst de cirkel, dan het vierkant, dan de driehoek.",
	},
	{
		"id": "lesson_3", "path": "res://scenes/lesson_3.tscn", "label": "Les 3",
		"preview": "res://assets/lessons/previews/lesson_3.webp",
		"caption": "Tel tot drie", "icon": "count_3",
		"prompt": "Loop eerst naar 1, dan naar 2 en dan naar 3.",
	},
	{
		"id": "lesson_4", "path": "res://scenes/lesson_4.tscn", "label": "Les 4",
		"preview": "res://assets/lessons/previews/lesson_4.webp",
		"caption": "Geel en groen", "icon": "lesson_colors",
		"icon_colors": [Color(0.98, 0.82, 0.18), Color(0.2, 0.65, 0.28)],
		"prompt": "Raak geel en groen aan. Pak ook de vier telstenen.",
	},
	{
		"id": "lesson_5", "path": "res://scenes/lesson_5.tscn", "label": "Les 5",
		"preview": "res://assets/lessons/previews/lesson_5.webp",
		"caption": "Tel tot vier", "icon": "count_4",
		"prompt": "Loop naar 1, 2, 3 en 4. Volg de volgorde.",
	},
	{
		"id": "lesson_6", "path": "res://scenes/lesson_6.tscn", "label": "Les 6",
		"preview": "res://assets/lessons/previews/lesson_6.webp",
		"caption": "Tel tot vijf", "icon": "count_5",
		"prompt": "Loop naar 1, 2, 3, 4 en 5. Volg de volgorde.",
	},
	{
		"id": "lesson_7", "path": "res://scenes/lesson_7.tscn", "label": "Les 7",
		"preview": "res://assets/lessons/previews/lesson_7.webp",
		"caption": "Drie kleuren", "icon": "lesson_colors",
		"icon_colors": [Color(0.86, 0.16, 0.16), Color(0.98, 0.82, 0.18)],
		"prompt": "Raak rood, geel en blauw aan. Pak ook de vijf telstenen.",
		"setup": {"mode": "color", "colors": ["red", "yellow", "blue"], "stones": 5, "stone_color": _ORANGE},
	},
	{
		"id": "lesson_8", "path": "res://scenes/lesson_8.tscn", "label": "Les 8",
		"preview": "res://assets/lessons/previews/lesson_8.webp",
		"caption": "Vormen andersom", "icon": "lesson_shapes",
		"prompt": "Eerst de driehoek, dan het vierkant, dan de cirkel.",
		"setup": {"mode": "ordered", "targets": [_TRIANGLE, _SQUARE, _CIRCLE]},
	},
	{
		"id": "lesson_9", "path": "res://scenes/lesson_9.tscn", "label": "Les 9",
		"preview": "res://assets/lessons/previews/lesson_9.webp",
		"caption": "Zoek de bal", "icon": "lesson_shapes",
		"prompt": "Eerst de cirkel, dan de bal, dan het vierkant.",
		"setup": {"mode": "ordered", "targets": [_CIRCLE, _BALL, _SQUARE]},
	},
	{
		"id": "lesson_10", "path": "res://scenes/lesson_10.tscn", "label": "Les 10",
		"preview": "res://assets/lessons/previews/lesson_10.webp",
		"caption": "Tel terug", "icon": "count_3",
		"prompt": "Tel terug: loop naar 3, dan 2 en dan 1.",
		"setup": {"mode": "ordered", "targets": [_S3, _S2, _S1]},
	},
	{
		"id": "lesson_11", "path": "res://scenes/lesson_11.tscn", "label": "Les 11",
		"preview": "res://assets/lessons/previews/lesson_11.webp",
		"caption": "Alle kleuren", "icon": "lesson_colors",
		"icon_colors": [Color(0.2, 0.65, 0.28), Color(0.13, 0.35, 0.82)],
		"prompt": "Raak rood, blauw, geel en groen aan. Pak ook de vijf telstenen.",
		"setup": {"mode": "color", "colors": ["red", "blue", "yellow", "green"], "stones": 5, "stone_color": _ORANGE},
	},
	{
		"id": "lesson_12", "path": "res://scenes/lesson_12.tscn", "label": "Les 12",
		"preview": "res://assets/lessons/previews/lesson_12.webp",
		"caption": "Vier telstenen", "icon": "count_4",
		"prompt": "Raak groen aan. Pak ook de vier telstenen.",
		"setup": {"mode": "color", "colors": ["green"], "stones": 4, "stone_color": _PLUM},
	},
	{
		"id": "lesson_13", "path": "res://scenes/lesson_13.tscn", "label": "Les 13",
		"preview": "res://assets/lessons/previews/lesson_13.webp",
		"caption": "Vier vormen", "icon": "lesson_shapes",
		"prompt": "Eerst het vierkant, dan de driehoek, dan de bal, dan de cirkel.",
		"setup": {"mode": "ordered", "targets": [_SQUARE, _TRIANGLE, _BALL, _CIRCLE]},
	},
	{
		"id": "lesson_14", "path": "res://scenes/lesson_14.tscn", "label": "Les 14",
		"preview": "res://assets/lessons/previews/lesson_14.webp",
		"caption": "Van 2 naar 5", "icon": "count_4",
		"prompt": "Loop naar 2, 3, 4 en 5.",
		"setup": {"mode": "ordered", "targets": [_P2, _P3, _P4, _P5]},
	},
	{
		"id": "lesson_15", "path": "res://scenes/lesson_15.tscn", "label": "Les 15",
		"preview": "res://assets/lessons/previews/lesson_15.webp",
		"caption": "Vijf telstenen", "icon": "count_5",
		"prompt": "Raak rood en blauw aan. Pak ook de vijf telstenen.",
		"setup": {"mode": "color", "colors": ["red", "blue"], "stones": 5, "stone_color": _TEAL},
	},
	{
		"id": "lesson_16", "path": "res://scenes/lesson_16.tscn", "label": "Les 16",
		"preview": "res://assets/lessons/previews/lesson_16.webp",
		"caption": "Gekleurde vormen", "icon": "lesson_shapes",
		"prompt": "Eerst de rode cirkel, dan het blauwe vierkant, dan de gele driehoek.",
		"setup": {"mode": "ordered", "targets": [_RED_CIRCLE, _BLUE_SQUARE, _YELLOW_TRIANGLE]},
	},
	{
		"id": "lesson_17", "path": "res://scenes/lesson_17.tscn", "label": "Les 17",
		"preview": "res://assets/lessons/previews/lesson_17.webp",
		"caption": "De raket", "icon": "count_5",
		"prompt": "Tel af voor de raket: 5, 4, 3, 2, 1.",
		"setup": {"mode": "ordered", "targets": [_S5, _S4, _S3, _S2, _S1]},
	},
	{
		"id": "lesson_18", "path": "res://scenes/lesson_18.tscn", "label": "Les 18",
		"preview": "res://assets/lessons/previews/lesson_18.webp",
		"caption": "Het stoplicht", "icon": "lesson_sequence",
		"prompt": "Loop naar rood, dan geel en dan groen.",
		"setup": {"mode": "ordered", "targets": [_RED_BOX, _YELLOW_BOX, _GREEN_BOX]},
	},
	{
		"id": "lesson_19", "path": "res://scenes/lesson_19.tscn", "label": "Les 19",
		"preview": "res://assets/lessons/previews/lesson_19.webp",
		"caption": "Groot naar klein", "icon": "lesson_sequence",
		"prompt": "Eerst de grote bal, dan de middelste, dan de kleine.",
		"setup": {"mode": "ordered", "targets": [_BIG, _MEDIUM, _SMALL]},
	},
	{
		"id": "lesson_20", "path": "res://scenes/lesson_20.tscn", "label": "Les 20",
		"preview": "res://assets/lessons/previews/lesson_20.webp",
		"caption": "Klein naar groot", "icon": "lesson_sequence",
		"prompt": "Eerst de kleine bal, dan de middelste, dan de grote.",
		"setup": {"mode": "ordered", "targets": [_SMALL, _MEDIUM, _BIG]},
	},
	{
		"id": "lesson_21", "path": "res://scenes/lesson_21.tscn", "label": "Les 21",
		"preview": "res://assets/lessons/previews/lesson_21.webp",
		"caption": "De regenboog", "icon": "lesson_colors",
		"icon_colors": [Color(0.86, 0.16, 0.16), Color(0.13, 0.35, 0.82)],
		"prompt": "Loop naar rood, geel, groen en blauw.",
		"setup": {"mode": "ordered", "targets": [_RED_BOX, _YELLOW_BOX, _GREEN_BOX, _BLUE_BOX]},
	},
	{
		"id": "lesson_22", "path": "res://scenes/lesson_22.tscn", "label": "Les 22",
		"preview": "res://assets/lessons/previews/lesson_22.webp",
		"caption": "Tellen en vormen", "icon": "lesson_sequence",
		"prompt": "Eerst 1, dan de cirkel, dan 2, dan het vierkant en dan 3.",
		"setup": {"mode": "ordered", "targets": [_S1, _CIRCLE, _S2, _SQUARE, _S3]},
	},
	{
		"id": "lesson_23", "path": "res://scenes/lesson_23.tscn", "label": "Les 23",
		"preview": "res://assets/lessons/previews/lesson_23.webp",
		"caption": "Kleuren en tellen", "icon": "lesson_colors",
		"icon_colors": [Color(0.98, 0.82, 0.18), Color(0.2, 0.65, 0.28)],
		"prompt": "Raak geel, groen en blauw aan. Pak ook de vier telstenen.",
		"setup": {"mode": "color", "colors": ["yellow", "green", "blue"], "stones": 4, "stone_color": _ORANGE},
	},
	{
		"id": "lesson_24", "path": "res://scenes/lesson_24.tscn", "label": "Les 24",
		"preview": "res://assets/lessons/previews/lesson_24.webp",
		"caption": "Alles door elkaar", "icon": "lesson_sequence",
		"prompt": "De rode cirkel, dan 3, de bal, groen en de grote bal.",
		"setup": {"mode": "ordered", "targets": [_RED_CIRCLE, _S3, _BALL, _GREEN_BOX, _BIG]},
	},
	{
		"id": "lesson_25", "path": "res://scenes/lesson_25.tscn", "label": "Les 25",
		"preview": "res://assets/lessons/previews/lesson_25.webp",
		"caption": "Eindles hoofdstuk 1", "icon": "medal",
		"prompt": "De bal, dan 4, geel, de kleine bal en het vierkant.",
		"setup": {"mode": "ordered", "targets": [_BALL, _S4, _YELLOW_BOX, _SMALL, _SQUARE]},
	},
	{
		"id": "lesson_26", "path": "res://scenes/lesson_26.tscn", "label": "Les 26", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_26.webp",
		"caption": "Tel tot zes", "icon": "count_6",
		"prompt": "Loop naar 1, 2, 3, 4, 5 en 6.",
		"setup": {"mode": "ordered", "targets": [_S1, _S2, _S3, _S4, _S5, _S6]},
	},
	{
		"id": "lesson_27", "path": "res://scenes/lesson_27.tscn", "label": "Les 27",
		"preview": "res://assets/lessons/previews/lesson_27.webp",
		"caption": "Zes telstenen", "icon": "lesson_colors",
		"icon_colors": [Color(0.86, 0.16, 0.16), Color(0.2, 0.65, 0.28)],
		"prompt": "Raak rood, geel en groen aan. Pak ook de zes telstenen.",
		"setup": {"mode": "color", "colors": ["red", "yellow", "green"], "stones": 6, "stone_color": _ORANGE},
	},
	{
		"id": "lesson_28", "path": "res://scenes/lesson_28.tscn", "label": "Les 28", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_28.webp",
		"caption": "Oranje en paars", "icon": "lesson_colors",
		"icon_colors": [Color(0.96, 0.5, 0.1), Color(0.55, 0.3, 0.75)],
		"prompt": "Raak oranje en paars aan. Pak ook de vier telstenen.",
		"setup": {"mode": "color", "colors": ["orange", "purple"], "stones": 4, "stone_color": _TEAL},
	},
	{
		"id": "lesson_29", "path": "res://scenes/lesson_29.tscn", "label": "Les 29",
		"preview": "res://assets/lessons/previews/lesson_29.webp",
		"caption": "Kleurenpatroon", "icon": "lesson_colors",
		"icon_colors": [Color(0.86, 0.16, 0.16), Color(0.13, 0.35, 0.82)],
		"prompt": "Rood, blauw, rood, blauw.",
		"setup": {"mode": "ordered", "targets": [_RED_BOX, _BLUE_BOX, _RED_BOX_2, _BLUE_BOX_2]},
	},
	{
		"id": "lesson_30", "path": "res://scenes/lesson_30.tscn", "label": "Les 30", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_30.webp",
		"caption": "Terug van zes", "icon": "count_6",
		"prompt": "Tel terug: 6, 5, 4, 3, 2 en 1.",
		"setup": {"mode": "ordered", "targets": [_P6, _P5, _P4, _P3, _P2, _P1]},
	},
	{
		"id": "lesson_31", "path": "res://scenes/lesson_31.tscn", "label": "Les 31",
		"preview": "res://assets/lessons/previews/lesson_31.webp",
		"caption": "Zeven telstenen", "icon": "lesson_colors",
		"icon_colors": [Color(0.13, 0.35, 0.82), Color(0.96, 0.5, 0.1)],
		"prompt": "Raak blauw en oranje aan. Pak ook de zeven telstenen.",
		"setup": {"mode": "color", "colors": ["blue", "orange"], "stones": 7, "stone_color": _TEAL},
	},
	{
		"id": "lesson_32", "path": "res://scenes/lesson_32.tscn", "label": "Les 32", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_32.webp",
		"caption": "Vier maten", "icon": "lesson_sequence",
		"prompt": "Heel groot, groot, middel en klein.",
		"setup": {"mode": "ordered", "targets": [_HUGE, _BIG, _MEDIUM, _SMALL]},
	},
	{
		"id": "lesson_33", "path": "res://scenes/lesson_33.tscn", "label": "Les 33",
		"preview": "res://assets/lessons/previews/lesson_33.webp",
		"caption": "Tel tot acht", "icon": "count_8",
		"prompt": "Loop naar 1 tot en met 8.",
		"setup": {"mode": "ordered", "targets": [_S1, _S2, _S3, _S4, _S5, _S6, _S7, _S8]},
	},
	{
		"id": "lesson_34", "path": "res://scenes/lesson_34.tscn", "label": "Les 34", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_34.webp",
		"caption": "Vormenpatroon", "icon": "lesson_shapes",
		"prompt": "Cirkel, driehoek, cirkel, driehoek, cirkel.",
		"setup": {"mode": "ordered", "targets": [_CIRCLE, _TRIANGLE, _CIRCLE_2, _TRIANGLE_2, _CIRCLE_3]},
	},
	{
		"id": "lesson_35", "path": "res://scenes/lesson_35.tscn", "label": "Les 35",
		"preview": "res://assets/lessons/previews/lesson_35.webp",
		"caption": "Zes kleuren", "icon": "lesson_colors",
		"icon_colors": [Color(0.96, 0.5, 0.1), Color(0.55, 0.3, 0.75)],
		"prompt": "Raak alle zes kleuren aan. Pak ook de drie telstenen.",
		"setup": {"mode": "color", "colors": ["red", "orange", "yellow", "green", "blue", "purple"], "stones": 3, "stone_color": _TEAL},
	},
	{
		"id": "lesson_36", "path": "res://scenes/lesson_36.tscn", "label": "Les 36", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_36.webp",
		"caption": "Nieuwe gekleurde vormen", "icon": "lesson_shapes",
		"prompt": "Groene driehoek, rood vierkant, blauwe cirkel en gele bal.",
		"setup": {"mode": "ordered", "targets": [_GREEN_TRIANGLE, _RED_SQUARE, _BLUE_CIRCLE, _YELLOW_BALL]},
	},
	{
		"id": "lesson_37", "path": "res://scenes/lesson_37.tscn", "label": "Les 37",
		"preview": "res://assets/lessons/previews/lesson_37.webp",
		"caption": "Even getallen", "icon": "count_8",
		"prompt": "Met twee tegelijk: 2, 4, 6 en 8.",
		"setup": {"mode": "ordered", "targets": [_S2, _S4, _S6, _S8]},
	},
	{
		"id": "lesson_38", "path": "res://scenes/lesson_38.tscn", "label": "Les 38", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_38.webp",
		"caption": "Acht telstenen", "icon": "lesson_colors",
		"icon_colors": [Color(0.86, 0.16, 0.16), Color(0.13, 0.35, 0.82)],
		"prompt": "Raak rood en blauw aan. Pak ook de acht telstenen.",
		"setup": {"mode": "color", "colors": ["red", "blue"], "stones": 8, "stone_color": _ORANGE},
	},
	{
		"id": "lesson_39", "path": "res://scenes/lesson_39.tscn", "label": "Les 39",
		"preview": "res://assets/lessons/previews/lesson_39.webp",
		"caption": "De grote raket", "icon": "count_10",
		"prompt": "Tel af van 10 tot 1.",
		"setup": {"mode": "ordered", "targets": [_P10, _P9, _P8, _P7, _P6, _P5, _P4, _P3, _P2, _P1]},
	},
	{
		"id": "lesson_40", "path": "res://scenes/lesson_40.tscn", "label": "Les 40", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_40.webp",
		"caption": "Vijf maten", "icon": "lesson_sequence",
		"prompt": "Van heel klein naar heel groot.",
		"setup": {"mode": "ordered", "targets": [_TINY, _SMALL, _MEDIUM, _BIG, _HUGE]},
	},
	{
		"id": "lesson_41", "path": "res://scenes/lesson_41.tscn", "label": "Les 41",
		"preview": "res://assets/lessons/previews/lesson_41.webp",
		"caption": "De hele regenboog", "icon": "lesson_colors",
		"icon_colors": [Color(0.86, 0.16, 0.16), Color(0.55, 0.3, 0.75)],
		"prompt": "Rood, oranje, geel, groen, blauw en paars.",
		"setup": {"mode": "ordered", "targets": [_RED_BOX, _ORANGE_BOX, _YELLOW_BOX, _GREEN_BOX, _BLUE_BOX, _PURPLE_BOX]},
	},
	{
		"id": "lesson_42", "path": "res://scenes/lesson_42.tscn", "label": "Les 42", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_42.webp",
		"caption": "Tel tot tien", "icon": "count_10",
		"prompt": "Loop naar 1 tot en met 10.",
		"setup": {"mode": "ordered", "targets": [_S1, _S2, _S3, _S4, _S5, _S6, _S7, _S8, _S9, _S10]},
	},
	{
		"id": "lesson_43", "path": "res://scenes/lesson_43.tscn", "label": "Les 43",
		"preview": "res://assets/lessons/previews/lesson_43.webp",
		"caption": "Negen telstenen", "icon": "lesson_colors",
		"icon_colors": [Color(0.98, 0.82, 0.18), Color(0.55, 0.3, 0.75)],
		"prompt": "Raak geel, paars en groen aan. Pak ook de negen telstenen.",
		"setup": {"mode": "color", "colors": ["yellow", "purple", "green"], "stones": 9, "stone_color": _TEAL},
	},
	{
		"id": "lesson_44", "path": "res://scenes/lesson_44.tscn", "label": "Les 44", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_44.webp",
		"caption": "Patroon van drie", "icon": "lesson_colors",
		"icon_colors": [Color(0.98, 0.82, 0.18), Color(0.13, 0.35, 0.82)],
		"prompt": "Rood, geel, blauw, en nog eens rood, geel, blauw.",
		"setup": {"mode": "ordered", "targets": [_RED_BOX, _YELLOW_BOX, _BLUE_BOX, _RED_BOX_2, _YELLOW_BOX_2, _BLUE_BOX_2]},
	},
	{
		"id": "lesson_45", "path": "res://scenes/lesson_45.tscn", "label": "Les 45",
		"preview": "res://assets/lessons/previews/lesson_45.webp",
		"caption": "Oneven getallen", "icon": "count_9",
		"prompt": "1, 3, 5, 7 en 9.",
		"setup": {"mode": "ordered", "targets": [_S1, _S3, _S5, _S7, _S9]},
	},
	{
		"id": "lesson_46", "path": "res://scenes/lesson_46.tscn", "label": "Les 46", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_46.webp",
		"caption": "Tien telstenen", "icon": "lesson_colors",
		"icon_colors": [Color(0.96, 0.5, 0.1), Color(0.2, 0.65, 0.28)],
		"prompt": "Raak oranje, groen en paars aan. Pak ook de tien telstenen.",
		"setup": {"mode": "color", "colors": ["orange", "green", "purple"], "stones": 10, "stone_color": _TEAL},
	},
	{
		"id": "lesson_47", "path": "res://scenes/lesson_47.tscn", "label": "Les 47",
		"preview": "res://assets/lessons/previews/lesson_47.webp",
		"caption": "Vormen en getallen", "icon": "lesson_sequence",
		"prompt": "6, de cirkel, 7, het vierkant, 8 en de driehoek.",
		"setup": {"mode": "ordered", "targets": [_S6, _CIRCLE, _S7, _SQUARE, _S8, _TRIANGLE]},
	},
	{
		"id": "lesson_48", "path": "res://scenes/lesson_48.tscn", "label": "Les 48", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_48.webp",
		"caption": "Kleur, vorm en maat", "icon": "lesson_sequence",
		"prompt": "Rode cirkel, grote bal, 9, paars, kleine bal en blauw vierkant.",
		"setup": {"mode": "ordered", "targets": [_RED_CIRCLE, _BIG, _S9, _PURPLE_BOX, _SMALL, _BLUE_SQUARE]},
	},
	{
		"id": "lesson_49", "path": "res://scenes/lesson_49.tscn", "label": "Les 49",
		"preview": "res://assets/lessons/previews/lesson_49.webp",
		"caption": "De grote mix", "icon": "lesson_sequence",
		"prompt": "Groene driehoek, 8, oranje, heel kleine bal, 10, gele bal en 3.",
		"setup": {"mode": "ordered", "targets": [_GREEN_TRIANGLE, _S8, _ORANGE_BOX, _TINY, _S10, _YELLOW_BALL, _S3]},
	},
	{
		"id": "lesson_50", "path": "res://scenes/lesson_50.tscn", "label": "Les 50", "weather": "rain",
		"preview": "res://assets/lessons/previews/lesson_50.webp",
		"caption": "De grote finale", "icon": "medal",
		"prompt": "Rode cirkel, 10, heel grote bal, paars, driehoek, 5, blauw vierkant en heel kleine bal.",
		"setup": {"mode": "ordered", "targets": [_RED_CIRCLE, _S10, _HUGE, _PURPLE_BOX, _TRIANGLE, _S5, _BLUE_SQUARE, _TINY]},
	},
]


static func index_for_id(lesson_id: String) -> int:
	for index in LESSONS.size():
		if LESSONS[index]["id"] == lesson_id:
			return index
	return -1


## Find the next unfinished lesson, wrapping once after the last lesson.
static func next_unfinished_index(completed: Dictionary, after := -1) -> int:
	for offset in range(1, LESSONS.size() + 1):
		var index := (after + offset) % LESSONS.size()
		if index != after and not completed.has(LESSONS[index]["id"]):
			return index
	return -1


## A lesson opens once the lesson before it is finished. The first lesson is
## always open, and a lesson already finished stays open for replaying.
static func is_unlocked(index: int, completed: Dictionary) -> bool:
	if index <= 0 or index >= LESSONS.size():
		return index == 0
	return completed.has(LESSONS[index]["id"]) or completed.has(LESSONS[index - 1]["id"])


## The lesson number a child has to finish first, shown on a locked card.
static func required_lesson_number(index: int) -> int:
	return index


## The chapter (0-based) a lesson index belongs to.
static func chapter_of(index: int) -> int:
	for chapter in CHAPTERS.size():
		var first: int = CHAPTERS[chapter]["first"]
		if index >= first and index < first + int(CHAPTERS[chapter]["count"]):
			return chapter
	return CHAPTERS.size() - 1


static func count_pips(number: int) -> PackedVector2Array:
	if number < 1 or number > COUNT_PIPS.size():
		return PackedVector2Array()
	return PackedVector2Array(COUNT_PIPS[number - 1])
