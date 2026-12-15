# probe_language_catalog.gd
# Read-only check of the language content contract (words, adventures, rounds,
# cues, audio, mouth data). Writes nothing, so it also runs in the shared checkout.
extends SceneTree

const CATALOG_PATH := "res://scripts/language/content/catalog.gd"
const WORDS := ["hond", "kat", "vogel", "konijn", "bal", "beer", "auto", "pop", "appel", "banaan", "brood",
	"water", "deur", "raam", "tafel", "stoel", "boom", "bloem", "gras", "plas", "neus", "oor", "oog", "poot",
	"lopen", "springen", "eten", "drinken", "slapen", "zitten", "zoeken", "spelen", "groot", "klein", "nat",
	"droog", "in", "op", "onder", "naast"]
const ADVENTURES := ["bal_kwijt", "honger", "dieren_verstopt", "regen", "opruimen", "slapen"]
const SHARED := ["tw_welcome", "tw_explore", "tw_repeat", "tw_try_saying", "tw_help", "tw_finished"]
const MODES := ["explore", "point", "find", "give", "story"]
const ACTIONS := ["approach", "give", "eat", "drink", "sleep", "jump", "sit", "shake", "play"]

var _failures := 0


func _initialize() -> void:
	if not ResourceLoader.exists(CATALOG_PATH):
		push_error("language catalog missing: " + CATALOG_PATH)
		quit(1)
		return
	var catalog: GDScript = load(CATALOG_PATH)
	var words: Dictionary = catalog.words()
	var voice: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/speech_nl/catalog.json"))
	var mouth: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/speech_nl/mouth.json"))
	var clips: Dictionary = voice["clips"]
	_check(words.size() == 40, "exactly 40 words, got %d" % words.size())
	for id: String in WORDS:
		_check(words.has(id), "word present: " + id)
		if not words.has(id):
			continue
		var w: Dictionary = words[id]
		for key: String in ["label", "category", "name_cue", "example_cue", "tip"]:
			_check(w.has(key) and str(w[key]).strip_edges() != "", "%s.%s filled" % [id, key])
		_check(str(w.get("name_cue", "")) in clips, "name_cue has audio: " + id)
	for cue in SHARED:
		_check(cue in clips and ResourceLoader.exists("res://assets/audio/speech_nl/" + cue + ".wav"), "shared cue: " + cue)
	var adventures: Array = catalog.adventures()
	var adventure_ids: Array = adventures.map(func(a: Dictionary) -> String: return a["id"])
	for id in ADVENTURES:
		_check(id in adventure_ids, "adventure present: " + id)
	var contexts_per_word: Dictionary = {}
	var rounds: Array = catalog.rounds()
	var seen_ids: Dictionary = {}
	for r: Dictionary in rounds:
		var rid: String = r["id"]
		_check(not seen_ids.has(rid), "unique round id " + rid)
		seen_ids[rid] = true
		_check(r["world"] in ["home", "garden"], "world valid " + rid)
		_check(r["mode"] in MODES, "mode valid " + rid)
		_check(r["action"] in ACTIONS, "action valid " + rid)
		var items: Array = r["items"]
		_check(items.size() <= 4 and (items.size() >= 1), "1-4 items " + rid)
		var slots: Dictionary = {}
		var item_ids: Array = []
		for it: Dictionary in items:
			_check(int(it["slot"]) >= 0 and int(it["slot"]) <= 3 and not slots.has(it["slot"]), "slot unique/valid %s/%s" % [rid, it["id"]])
			slots[it["slot"]] = true
			item_ids.append(it["id"])
			_check(words.has(it["word"]) and words.has(it["visual"]), "item word/visual known %s/%s" % [rid, it["id"]])
			_check(str(it["cue"]) in clips, "item cue has audio %s/%s" % [rid, it["id"]])
			if words.has(it["word"]) and it["id"] == r["target"]:
				var ctx: Array = contexts_per_word.get(it["word"], [])
				if not r["context"] in ctx:
					ctx.append(r["context"])
				contexts_per_word[it["word"]] = ctx
		if r["mode"] == "explore":
			_check(r["target"] == "", "explore has empty target " + rid)
		else:
			_check(r["target"] in item_ids, "target is an item " + rid)
		for key: String in ["prompt", "success", "retry"]:
			_check(str(r[key]) in clips, "%s cue has audio %s" % [key, rid])
	for id in WORDS:
		_check(contexts_per_word.get(id, []).size() >= 2, "word in >=2 contexts: " + id)
	for a: Dictionary in adventures:
		for rid: String in a["rounds"]:
			_check(seen_ids.has(rid), "adventure %s round exists %s" % [a["id"], rid])
		for key: String in ["intro_cue", "outro_cue"]:
			_check(str(a[key]) in clips, "%s audio %s" % [key, a["id"]])
	for cue: String in clips:
		if cue.begins_with("tw_"):
			_check(mouth["clips"].has(cue), "mouth data " + cue)
			var stream := load("res://assets/audio/speech_nl/" + cue + ".wav") as AudioStreamWAV
			_check(stream != null and stream.get_length() > 0.3, "decodable " + cue)
	if _failures > 0:
		push_error("Language catalog probe failed: %d" % _failures)
		quit(1)
		return
	print("Language catalog probe passed: %d words, %d rounds." % [words.size(), rounds.size()])
	quit(0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		push_error("FAIL " + label)
