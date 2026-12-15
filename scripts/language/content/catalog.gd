# Language world (Taalwereld) content: 40 core Dutch words, six adventures,
# practice rounds and free exploration. Read-only; every call returns a copy.
#
# Data comes from data.gd, generated from source_nl.py by
# scripts/tools/generate_language_voice.py, which also renders every tw_* line.
#
# Round:  {id, context, world: home|garden, mode: explore|point|find|give|story,
#          target: item id ("" for explore), prompt, success, retry: cue ids,
#          action: approach|give|eat|drink|sleep|jump|sit|shake|play,
#          adventure: adventure id or "" for practice/explore, items}
# Item:   {id (== word, unique per round), word, visual, variant, slot 0-3, cue}
#
# How to show an item (visual and variant are always one of the 40 word ids):
#   noun       word == visual, variant ""                 -> that object
#   body part  word == visual (neus/oor/oog/poot)        -> that part, on variant (the owner: hond = Camiel)
#   verb       word is a verb, visual = its object         -> water=drinken, plas=springen, gras/deur=lopen,
#              stoel=zitten, bal=spelen, brood/appel/banaan=eten, boom/stoel=zoeken,
#              visual "slapen" = Camiel's sleeping basket (the only non-noun visual)
#   property   word groot/klein/nat/droog, visual == variant = the carrier, shown big/small/wet/dry
#   relation   word in/op/onder/naast, visual = reference object, variant = the object placed in/on/under/next to it
#
# Each item cue names exactly what was tapped ("Dat is de kat.", "De pop zit naast de auto.").
# After a wrong tap: play the item cue, then the round's retry cue.
# Story rounds hold one item; they are exposure, not a recognition test.
extends RefCounted

const Data := preload("res://scripts/language/content/data.gd")

const SHARED_CUES := {
	"welcome": "tw_welcome",
	"explore": "tw_explore",
	"repeat": "tw_repeat",
	"try_saying": "tw_try_saying",
	"help": "tw_help",
	"finished": "tw_finished",
}


static func words() -> Dictionary:
	return Data.WORDS.duplicate(true)


static func word(id: String) -> Dictionary:
	var entry: Dictionary = Data.WORDS.get(id, {})
	return entry.duplicate(true)


static func adventures() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for adventure: Dictionary in Data.ADVENTURES:
		out.append(adventure.duplicate(true))
	return out


static func adventure_by_id(id: String) -> Dictionary:
	for adventure: Dictionary in Data.ADVENTURES:
		if adventure["id"] == id:
			return adventure.duplicate(true)
	return {}


static func rounds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for round_data: Dictionary in Data.ROUNDS:
		out.append(round_data.duplicate(true))
	return out


static func round_by_id(id: String) -> Dictionary:
	for round_data: Dictionary in Data.ROUNDS:
		if round_data["id"] == id:
			return round_data.duplicate(true)
	return {}


## The rounds of one adventure, in story order.
static func adventure_rounds(id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for round_id: String in adventure_by_id(id).get("rounds", []):
		out.append(round_by_id(round_id))
	return out


## Free-exploration rounds for "home" or "garden" (target is "").
static func explore_rounds(world: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for round_data: Dictionary in Data.ROUNDS:
		if round_data["mode"] == "explore" and round_data["world"] == world:
			out.append(round_data.duplicate(true))
	return out


## Stand-alone choice rounds outside the stories: candidates for adaptive practice.
static func practice_rounds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for round_data: Dictionary in Data.ROUNDS:
		if round_data["adventure"] == "" and round_data["mode"] != "explore":
			out.append(round_data.duplicate(true))
	return out


## The word a round asks for ("" for explore rounds).
static func target_word(round_data: Dictionary) -> String:
	for item: Dictionary in round_data.get("items", []):
		if item["id"] == round_data.get("target", ""):
			return item["word"]
	return ""


static func item_by_id(round_data: Dictionary, item_id: String) -> Dictionary:
	for item: Dictionary in round_data.get("items", []):
		if item["id"] == item_id:
			return item.duplicate(true)
	return {}


## Every cue the content refers to, for coverage checks.
static func all_cues() -> PackedStringArray:
	var cues := {}
	for cue: String in SHARED_CUES.values():
		cues[cue] = true
	for entry: Dictionary in Data.WORDS.values():
		cues[entry["name_cue"]] = true
		cues[entry["example_cue"]] = true
	for adventure: Dictionary in Data.ADVENTURES:
		cues[adventure["intro_cue"]] = true
		cues[adventure["outro_cue"]] = true
	for round_data: Dictionary in Data.ROUNDS:
		for key: String in ["prompt", "success", "retry"]:
			cues[round_data[key]] = true
		for item: Dictionary in round_data["items"]:
			cues[item["cue"]] = true
	return PackedStringArray(cues.keys())
