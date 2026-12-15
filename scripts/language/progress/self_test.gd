extends SceneTree
## Headless self-test for the language store, home tips and parent panel.
## Writes only to its own test file, and only when Godot's user data
## directory equals CAMIEL_EXPECT_USER_DIR (an isolated copy). Otherwise it
## skips without touching anything.
##   godot --headless --path <isolated copy> --script res://scripts/language/progress/self_test.gd

const STORE := preload("res://scripts/language/progress/store.gd")
const HOME_TIPS := preload("res://scripts/language/progress/home_tips.gd")
const PANEL := preload("res://scenes/language/progress/parent_panel.tscn")
const TEST_PATH := "user://language_progress_selftest.json"
const WORDS := {
	"hond": {"label": "de hond", "category": "dier", "tip": "Wijs honden aan op straat."},
	"kat": {"label": "de kat", "category": "dier", "tip": "Zoek samen een kat in een boekje."},
	"bal": {"label": "de bal", "category": "speelgoed", "tip": "Rol de bal en zeg: bal!"},
	"onder": {"label": "onder", "category": "plaats", "tip": "Verstop iets onder een kussen."},
}

var _failures := 0
var _checks := 0


func _initialize() -> void:
	var want := OS.get_environment("CAMIEL_EXPECT_USER_DIR").replace("\\", "/").trim_suffix("/").to_lower()
	var have := OS.get_user_data_dir().replace("\\", "/").trim_suffix("/").to_lower()
	if want == "":
		print("Language self-test skipped: CAMIEL_EXPECT_USER_DIR is not set.")
		quit(0)
		return
	if want != have:
		push_error("Language self-test refused: user dir %s is not %s" % [have, want])
		quit(1)
		return
	print("Isolated user dir: ", OS.get_user_data_dir())
	await process_frame
	_wipe()
	_test_rules()
	_test_persistence_and_profiles()
	_test_damaged_and_newer()
	_test_choose_round()
	_test_tips()
	await _test_panel()
	_wipe()
	if _failures > 0:
		push_error("Language self-test failed: %d of %d checks" % [_failures, _checks])
		quit(1)
		return
	print("Language self-test passed: %d checks." % _checks)
	quit(0)


func _test_rules() -> void:
	var s := _store()
	_check(s.summary().is_empty(), "empty store has no words")
	_check(s.active_profile() == "p1", "default profile")
	_check(s.record(_event("hond", "keuken", "explore", true, 0)), "explore saved")
	_check(s.summary()["hond"]["status"] == "explored", "explore => explored")
	_check(s.summary()["hond"]["independent"] == 0, "explore is not independent")
	s.record(_event("hond", "keuken", "story", true, 0))
	_check(s.summary()["hond"]["status"] == "explored", "story => explored")
	s.record(_event("hond", "keuken", "point", true, 0))
	_check(s.summary()["hond"]["status"] == "supported", "one context => supported")
	s.record(_event("hond", "keuken", "find", true, 0))
	_check(s.summary()["hond"]["status"] == "supported", "same context twice is still one")
	s.record(_event("hond", "tuin", "give", true, 0, true))
	_check(s.summary()["hond"]["status"] == "supported", "demonstration does not count")
	s.record(_event("hond", "tuin", "find", true, 2))
	_check(s.summary()["hond"]["status"] == "supported", "help does not count")
	_check(s.summary()["hond"]["assisted"] == 1, "assisted counted")
	# A wrong choice first, then the right one in the same round: success with help.
	s.record(_event("hond", "tuin", "find", false, 0))
	s.record(_event("hond", "tuin", "find", true, 0))
	_check(s.summary()["hond"]["status"] == "supported", "correct after miss is assisted")
	_check(s.summary()["hond"]["assisted"] == 2, "miss then correct => assisted")
	s.record(_event("hond", "tuin", "find", true, 0))
	_check(s.summary()["hond"]["status"] == "recognized", "two independent contexts => recognized")
	_check(s.summary()["hond"]["independent_contexts"] == ["keuken", "tuin"], "independent contexts listed")
	_check(s.summary()["hond"]["last"] > 0, "timestamp stored")
	# Invalid events are refused and change nothing.
	var before: String = s.export_json()
	for bad: Dictionary in [
		{}, {"word": "Hond", "mode": "find"}, {"word": "hond", "mode": "spreken"},
		{"word": "hond", "mode": "find", "help": 4}, {"word": "hond", "mode": "find", "correct": 1},
		{"word": "hond", "mode": "find", "context": "../x"},
	]:
		_check(not s.record(bad), "invalid event refused: %s" % bad)
	_check(s.export_json() == before, "invalid events change nothing")
	s.free()


func _test_persistence_and_profiles() -> void:
	var s := _store()
	var signals := [0]
	s.changed.connect(func() -> void: signals[0] += 1)
	s.select_profile("p2")
	s.select_profile("p7")
	_check(s.active_profile() == "p2", "only p1-p3 can be chosen")
	_check(signals[0] == 1, "changed emitted once for profile switch")
	_check(s.summary().is_empty(), "p2 starts clean")
	s.record(_event("bal", "tuin", "find", true, 0))
	_check(signals[0] == 2, "changed emitted after record")
	s.free()
	var again := _store()
	_check(again.active_profile() == "p2", "active profile survives restart")
	_check(again.summary().has("bal") and not again.summary().has("hond"), "p2 data separate")
	_check(again.summary_for("p1")["hond"]["status"] == "recognized", "p1 survives restart")
	_check(again.activity_count("p1") == 9 and again.activity_count("p3") == 0, "activity counts")
	var stored: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(TEST_PATH))
	_check(int(stored["version"]) == 1 and stored["profiles"].size() == 3, "schema version 1, three profiles")
	_check(stored["profiles"]["p1"]["log"].size() == 9, "log kept")
	_check(stored["profiles"]["p1"]["log"][0]["profile"] == "p1", "profile added to event")
	_check(not FileAccess.file_exists(TEST_PATH + ".tmp"), "no temp file left")
	_check(again.reset_profile("p2") and again.summary().is_empty(), "reset clears only p2")
	_check(again.summary_for("p1").has("hond"), "reset leaves p1")
	again.free()


func _test_damaged_and_newer() -> void:
	for bad: String in ["{", "[1,2]", "{\"version\":1,\"active\":\"zz\",\"profiles\":7}", "\"x\""]:
		_write(TEST_PATH, bad)
		var s := _store()
		_check(s.active_profile() == "p1", "damaged file => safe start (%s)" % bad)
		_check(s.last_error != "", "damaged file reported")
		_check(FileAccess.get_file_as_string(TEST_PATH + ".damaged") == bad, "damaged copy kept")
		_check(s.record(_event("kat", "tuin", "find", true, 0)), "damaged file recovers on save")
		s.free()
		var reread := _store()
		_check(reread.summary().has("kat"), "recovered save readable")
		reread.free()
	_write(TEST_PATH, "")
	var empty := _store()
	_check(empty.last_error == "" and empty.summary().is_empty(), "empty file => fresh, no error")
	empty.free()
	var future := "{\"version\":2,\"active\":\"p1\",\"profiles\":{}}"
	_write(TEST_PATH, future)
	var newer := _store()
	newer.active_profile()
	_check(newer.read_only, "newer version is read-only")
	_check(not newer.record(_event("kat", "tuin", "find", true, 0)), "newer version not overwritten")
	newer.free()
	_check(FileAccess.get_file_as_string(TEST_PATH) == future, "newer file untouched")
	# Partly damaged values are cleaned, valid ones kept.
	_write(TEST_PATH, JSON.stringify({"version": 1, "active": "p3", "profiles": {"p3": {
		"seq": 5, "words": {"kat": {"seen": 3, "independent": -4, "contexts": ["tuin", "../x", 7]},
		"BAD": {"seen": 1}}, "rounds": {"r1": 2}, "recent": ["r1", 5], "log": [{"word": "kat"}]}}}))
	var partial := _store()
	_check(partial.active_profile() == "p3", "active kept")
	var kat: Dictionary = partial.summary().get("kat", {})
	_check(kat.get("seen") == 3 and kat.get("independent") == 0, "counters cleaned")
	_check(kat.get("contexts") == ["tuin"], "invalid contexts dropped")
	_check(not partial.summary().has("BAD"), "invalid word id dropped")
	partial.free()
	_wipe()


func _test_choose_round() -> void:
	var s := _store()
	s.set_seed(7)
	_check(s.choose_round(Array([], TYPE_DICTIONARY, "", null)).is_empty(), "no candidates => empty")
	var hond_a := _round("r_hond_a", "hond", "keuken")
	var hond_b := _round("r_hond_b", "hond", "tuin")
	var kat := _round("r_kat", "kat", "keuken")
	var bal := _round("r_bal", "bal", "tuin")
	# hond recognized, kat practised with help, bal new.
	for context: String in ["keuken", "tuin"]:
		s.record(_event("hond", context, "find", true, 0, false, "r_hond_" + context))
	s.record(_event("kat", "keuken", "find", true, 2, false, "r_kat"))
	var candidates: Array[Dictionary] = [hond_a, hond_b, kat, bal]
	var picked: Dictionary = s.choose_round(candidates)
	_check(picked["id"] == "r_bal", "new word first (got %s)" % picked.get("id"))
	s.record(_event("bal", "tuin", "find", true, 0, false, "r_bal"))
	picked = s.choose_round(candidates)
	_check(picked["id"] == "r_kat", "helped word next, just-played round rests (got %s)" % picked.get("id"))
	# Over many picks every word comes back, recognized words least.
	var counts := {}
	for i in 40:
		var choice: Dictionary = s.choose_round(candidates)
		var w: String = choice["items"][0]["word"]
		counts[w] = counts.get(w, 0) + 1
		s.record(_event(w, choice["context"], "find", true, 1, false, choice["id"]))
	_check(counts.size() >= 3, "variety over 40 picks: %s" % counts)
	_check(counts.get("hond", 0) < counts.get("kat", 0), "recognized word less often: %s" % counts)
	var last_two: Array = []
	var repeats := 0
	for i in 12:
		var choice: Dictionary = s.choose_round(candidates)
		if not last_two.is_empty() and last_two[-1] == choice["id"]:
			repeats += 1
		last_two.append(choice["id"])
		s.record(_event(choice["items"][0]["word"], choice["context"], "find", true, 0, false, choice["id"]))
	_check(repeats == 0, "never the same round twice in a row")
	s.free()
	_wipe()


func _test_tips() -> void:
	var summary := {
		"hond": {"status": "recognized", "last": 5},
		"kat": {"status": "supported", "last": 3},
		"bal": {"status": "explored", "last": 9},
	}
	var tips: Array[Dictionary] = HOME_TIPS.word_tips(summary, WORDS, 3)
	var order: Array = tips.map(func(t: Dictionary) -> String: return t["word"])
	_check(order == ["kat", "bal", "onder"], "tips: helped, explored, new; recognized left out (%s)" % [order])
	_check(tips[0]["tip"] == WORDS["kat"]["tip"], "tip text from catalog")
	_check(HOME_TIPS.activities().size() == 6, "six home activities")
	_check(HOME_TIPS.best_activity({"bal": {"status": "supported"}})["id"] == "bal_kwijt", "best activity follows practised words")


func _test_panel() -> void:
	var s := _store()
	s.record(_event("kat", "tuin", "find", true, 1))
	var panel: Control = PANEL.instantiate()
	var closed := [false]
	panel.closed.connect(func() -> void: closed[0] = true)
	panel.configure(s, WORDS)
	root.add_child(panel)
	panel.size = Vector2(640, 920)
	await process_frame
	await process_frame
	_check(panel.find_child("Word_kat", true, false) != null, "word tile rendered")
	_check(panel.find_child("Word_onder", true, false) != null, "unseen catalog word shown")
	var p2: Button = panel.find_child("Profile_p2", true, false)
	_check(p2 != null and not p2.button_pressed, "p2 not active")
	p2.pressed.emit()
	await process_frame
	_check(s.active_profile() == "p2", "profile button switches profile")
	var reset: Button = panel.find_child("ResetButton", true, false)
	s.select_profile("p1")
	await process_frame
	reset = panel.find_child("ResetButton", true, false)
	reset.pressed.emit()
	_check(s.summary().has("kat"), "first reset tap only arms")
	reset.pressed.emit()
	await process_frame
	_check(s.summary().is_empty(), "second tap clears profile")
	var close: Button = panel.find_child("CloseButton", true, false)
	close.pressed.emit()
	_check(closed[0], "close emits closed")
	panel.size = Vector2(1280, 720)
	await process_frame
	panel.queue_free()
	s.free()
	await process_frame


func _store() -> Node:
	var s: Node = STORE.new()
	s.storage_path = TEST_PATH
	s.use_browser = false
	root.add_child(s)
	return s


func _round(id: String, word: String, context: String) -> Dictionary:
	return {"id": id, "context": context, "world": "home", "mode": "find", "target": id + "_t",
		"items": [{"id": id + "_t", "word": word, "visual": word, "variant": "", "slot": 0, "cue": ""}]}


func _event(word: String, context: String, mode: String, correct: bool, help: int,
		demonstrated := false, round_id := "") -> Dictionary:
	return {"word": word, "context": context, "round_id": round_id if round_id != "" else "r_%s_%s" % [word, context],
		"mode": mode, "selected": word if correct else "iets_anders", "correct": correct,
		"help": help, "demonstrated": demonstrated}


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _wipe() -> void:
	for suffix: String in ["", ".tmp", ".bak", ".damaged"]:
		if FileAccess.file_exists(TEST_PATH + suffix):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_PATH + suffix))


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("FAIL " + label)
