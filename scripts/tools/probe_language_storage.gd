# probe_language_storage.gd
# Behaviour probe for the language progress store: persistence across a new
# instance, empty/corrupt storage, separated profiles, recognition rule (two
# independent contexts), and that lesson progress is never touched. Only runs in
# an isolated user dir (see language_probe_guard.gd).
extends SceneTree

const GUARD := preload("res://scripts/tools/language_probe_guard.gd")
const STORE := preload("res://scripts/language/progress/store.gd")
const PATH := "user://language_progress.json"

var _failures := 0


func _initialize() -> void:
	var decision: String = GUARD.decision()
	if decision == "skip":
		print("Language storage probe skipped (no isolation).")
		quit(0)
		return
	if decision == "abort":
		push_error("user dir mismatch; refusing to write")
		quit(1)
		return
	await process_frame
	var lesson_before := _read("user://progress.json")
	_wipe()
	# empty storage
	var s: Node = _new_store()
	_check(s.active_profile() == "p1", "default profile p1")
	_check(s.summary().is_empty() or s.summary().get("hond", {}).get("status", "new") == "new", "empty summary is new")
	# recognition rule
	s.record(_event("hond", "ctx_a", true, 0, false, "explore"))
	_check(s.summary()["hond"]["status"] == "explored", "explore => explored")
	s.record(_event("hond", "ctx_a", true, 0, false, "point"))
	_check(s.summary()["hond"]["status"] != "recognized", "one context is not recognized")
	s.record(_event("hond", "ctx_b", true, 2, true, "point"))
	_check(s.summary()["hond"]["status"] != "recognized", "demonstrated success does not count")
	_check(s.summary()["hond"]["demonstrated"] == 1, "demo counted separately")
	s.record(_event("hond", "ctx_b", true, 2, false, "point"))
	_check(s.summary()["hond"]["assisted"] == 1, "assisted counted")
	s.record(_event("hond", "ctx_b", true, 0, false, "find"))
	_check(s.summary()["hond"]["status"] == "recognized", "two independent contexts => recognized")
	_check(s.summary()["hond"]["contexts"].size() == 2, "two contexts listed")
	# wrong choice never punishes
	s.record(_event("kat", "ctx_a", false, 1, false, "point"))
	_check(s.summary()["kat"]["status"] != "recognized", "wrong answer not recognized")
	# profiles separated
	s.select_profile("p2")
	_check(s.active_profile() == "p2", "profile switch")
	_check(s.summary().get("hond", {}).get("status", "new") == "new", "p2 starts clean")
	s.select_profile("p9")
	_check(s.active_profile() == "p2", "invalid profile ignored")
	s.record(_event("bal", "ctx_a", true, 0, false, "find"))
	s.free()
	# restart
	var again: Node = _new_store()
	_check(again.active_profile() == "p2", "active profile persisted")
	_check(again.summary().has("bal"), "p2 data persisted")
	again.select_profile("p1")
	_check(again.summary()["hond"]["status"] == "recognized", "p1 recognized persisted")
	_check(not again.summary().has("bal") or again.summary()["bal"]["seen"] == 0, "p1 has no p2 data")
	# choose_round prefers unknown / assisted words and is deterministic about candidates
	var cands: Array[Dictionary] = [{"id": "r_hond", "word": "hond", "context": "ctx_a"}, {"id": "r_poot", "word": "poot", "context": "ctx_a"}]
	var picked: Dictionary = again.choose_round(cands)
	_check(picked.get("id", "") == "r_poot", "unknown word preferred over recognized")
	_check(again.choose_round(Array([], TYPE_DICTIONARY, "", null)).is_empty(), "no candidates => empty")
	again.free()
	# corrupt storage
	for bad in ["", "{", "[1,2]", "{\"version\":99}", "{\"version\":1,\"active\":\"zz\",\"profiles\":7}"]:
		_write(PATH, bad)
		var c: Node = _new_store()
		_check(c.active_profile() in ["p1", "p2", "p3"], "safe profile for corrupt: " + bad)
		_check(c.record(_event("beer", "ctx_a", true, 0, false, "find")) in [true, false], "record survives corrupt")
		c.free()
	_check(_read("user://progress.json") == lesson_before, "lesson progress untouched")
	_wipe()
	if _failures > 0:
		push_error("Language storage probe failed: %d" % _failures)
		quit(1)
		return
	print("Language storage probe passed.")
	quit(0)


func _new_store() -> Node:
	var node: Node = STORE.new()
	root.add_child(node)
	return node


func _event(word: String, context: String, correct: bool, help: int, demo: bool, mode: String) -> Dictionary:
	return {"word": word, "context": context, "round_id": "r_%s_%s" % [word, context], "mode": mode,
		"selected": word if correct else "x", "correct": correct, "help": help, "demonstrated": demo}


func _read(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _wipe() -> void:
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _check(ok: bool, label: String) -> void:
	if not ok:
		_failures += 1
		push_error("FAIL " + label)
