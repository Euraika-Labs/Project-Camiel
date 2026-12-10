# probe_progress_persistence.gd
# Headless proof that ProgressTracker satisfies PROGRESS-01 and PROGRESS-02.
# A missing progress file must start a fresh tracker silently with an empty
# history (PROGRESS-01); one recorded completion must round-trip through the
# real user://progress.json file on disk with all four required fields when
# re-read from disk, never proved only by a signal firing (D-42). This probe
# deletes and rewrites a path a real child's saved history could live at, so
# it moves any existing file aside before its cases and restores it
# afterward on both the success and the failure path. Run by
# scripts/tools/run_headless_check.sh.
extends SceneTree

const PROGRESS_PATH := "user://progress.json"
const PROGRESS_TMP_PATH := "user://progress.json.tmp"
const BACKUP_PATH := "user://progress.json.probe_backup"

var _failed := false
var _cases_run := 0
var _took_backup := false


func _initialize() -> void:
	_take_progress_backup()

	await _case_first_run_is_silent()
	if _failed:
		return
	await _case_write_then_reread()
	if _failed:
		return
	await _case_second_write_replaces_and_keeps_both()
	if _failed:
		return
	await _case_trackers_open_at_the_same_time()
	if _failed:
		return
	await _case_corrupt_file_recovers_silently()
	if _failed:
		return
	await _case_garden_completion()
	if _failed:
		return
	await _case_garden_cheer()
	if _failed:
		return

	if _cases_run == 0:
		_fail("non_vacuity", "no case ran; the probe would verify nothing")
		return

	_restore_progress_backup()
	print("Progress persistence probe passed.")
	quit(0)


func _case_garden_completion() -> void:
	var case_name := "garden_completion"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS_PATH))
	var tracker := root.get_node("ProgressTracker")
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
	var picker_scene: PackedScene = load("res://scenes/lesson_select.tscn")
	var menu := menu_scene.instantiate()
	var picker := picker_scene.instantiate()
	root.add_child(menu)
	root.add_child(picker)
	await process_frame
	var start: Button = menu.get_node("%StartButton")
	var celebration: Button = picker.get_node("%CelebrationButton")
	var grid: GridContainer = picker.get_node("%LessonGrid")
	var first_lesson: Button = grid.get_node("lesson_1")
	var first_badge: Control = first_lesson.get_node("%Completed")
	if first_badge.visible or celebration.visible:
		_fail(case_name, "the open lesson picker should begin without completed lessons")
		return
	var second_lesson: Button = grid.get_node("lesson_2")
	if not second_lesson.is_locked() or second_lesson.locked_text != "Je moet eerst les 1 afmaken.":
		_fail(case_name, "lesson 2 should be locked until lesson 1 is finished, it shows '%s'" % second_lesson.locked_text)
		return
	var catalog := preload("res://scripts/lesson_catalog.gd")
	var every_but_two: Array[String] = ["lesson_1", "lesson_1", "unknown"]
	for entry: Dictionary in catalog.LESSONS:
		if entry["id"] != "lesson_2":
			every_but_two.append(String(entry["id"]))
	every_but_two.append("lesson_6")
	for id: String in every_but_two:
		var result: Dictionary = tracker.record_lesson_result(id, 1.0)
		if not result["saved"] or result["garden_completed"]:
			_fail(case_name, "a replay, unknown lesson or incomplete garden triggered the celebration")
			return
	var lesson_total: int = catalog.LESSONS.size()
	if tracker.completed_lesson_ids().size() != lesson_total - 1:
		_fail(case_name, "the completion count did not match the %d distinct lessons" % (lesson_total - 1))
		return
	if second_lesson.is_locked():
		_fail(case_name, "lesson 2 stayed locked after lesson 1 was finished")
		return
	if not first_badge.visible or not start.caption.begins_with("Les 2") or celebration.visible:
		_fail(case_name, "the open menus did not update after %d distinct lessons" % (lesson_total - 1))
		return
	var last: Dictionary = tracker.record_lesson_result("lesson_2", 1.0)
	if not last["saved"] or not last["garden_completed"]:
		_fail(case_name, "the last missing lesson did not trigger the celebration")
		return
	var back: Button = picker.get_node("%BackButton")
	if start.label_text != "Tuinfeest" or not celebration.visible or back.get_node(back.focus_next) != celebration:
		_fail(case_name, "the open menus should offer the garden immediately, including by keyboard")
		return
	menu.queue_free()
	picker.queue_free()
	tracker = await _make_tracker()
	if tracker.completed_lesson_ids().size() != preload("res://scripts/lesson_catalog.gd").LESSONS.size():
		_fail(case_name, "the full garden did not remain complete after reopening the save")
		return
	var replay: Dictionary = tracker.record_lesson_result("lesson_2", 1.0)
	if not replay["saved"] or replay["garden_completed"]:
		_fail(case_name, "replaying a lesson triggered a second final completion")
		return
	_free_tracker(tracker)
	_cases_run += 1
	print("PASS %s" % case_name)


func _case_garden_cheer() -> void:
	var case_name := "garden_cheer"
	var previous_save := FileAccess.get_file_as_string(PROGRESS_PATH)
	var garden := (load("res://scenes/garden_celebration.tscn") as PackedScene).instantiate()
	root.add_child(garden)
	await process_frame
	var effect: Control = garden.get_node("%PartyConfetti")
	var cheer: Button = garden.get_node("%CheerButton")
	var menu: Button = garden.get_node("%MenuButton")
	var lessons: Button = garden.get_node("%LessonsButton")
	if not effect.is_processing() or root.gui_get_focus_owner() != lessons:
		_fail(case_name, "the party should begin with the return to lessons focused")
		return
	if menu.get_node(menu.focus_next) != cheer or cheer.get_node(cheer.focus_next) != lessons:
		_fail(case_name, "the party button was left out of the keyboard focus order")
		return
	for frame in 64:
		await process_frame
	cheer.pressed.emit()
	for frame in 103:
		await process_frame
	if effect.is_processing():
		_fail(case_name, "pressing during the party prolonged the same celebration")
		return
	cheer.pressed.emit()
	if not effect.is_processing() or FileAccess.get_file_as_string(PROGRESS_PATH) != previous_save:
		_fail(case_name, "the party should replay without changing the saved lessons")
		return
	garden.queue_free()
	await process_frame
	_cases_run += 1
	print("PASS %s" % case_name)


func _fail(case_name: String, detail: String) -> void:
	_failed = true
	_restore_progress_backup()
	push_error("%s: %s" % [case_name, detail])
	quit(1)


# ── Save-file hygiene ────────────────────────────────────────────

## Moves any real user://progress.json aside before this probe's cases run,
## so a real child's saved history is never touched by this check.
func _take_progress_backup() -> void:
	if FileAccess.file_exists(BACKUP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP_PATH))
	_took_backup = false
	if FileAccess.file_exists(PROGRESS_PATH):
		DirAccess.rename_absolute(
			ProjectSettings.globalize_path(PROGRESS_PATH),
			ProjectSettings.globalize_path(BACKUP_PATH)
		)
		_took_backup = true


## Removes whatever this probe left behind and puts the real file back, if
## one was backed up. Called immediately before the success exit and as the
## first statement of _fail(), so the failure path restores the save just as
## reliably as the success path does.
func _restore_progress_backup() -> void:
	if FileAccess.file_exists(PROGRESS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS_PATH))
	if FileAccess.file_exists(PROGRESS_TMP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROGRESS_TMP_PATH))
	if _took_backup:
		DirAccess.rename_absolute(
			ProjectSettings.globalize_path(BACKUP_PATH),
			ProjectSettings.globalize_path(PROGRESS_PATH)
		)
		_took_backup = false


# ── Helpers ──────────────────────────────────────────────────────

## Builds a fresh tracker from the script and settles it in the tree. A
## fresh instance rather than the registered autoload, because the autoload
## already loaded its history at process start, before this probe moved the
## real file aside — only a fresh instance can observe a genuine first run.
func _make_tracker() -> Node:
	var script: GDScript = load("res://scripts/progress_tracker.gd")
	var tracker: Node = script.new()
	tracker.name = "ProgressTrackerProbeInstance"
	root.add_child(tracker)
	await process_frame
	return tracker


func _free_tracker(tracker: Node) -> void:
	root.remove_child(tracker)
	tracker.free()


## Opens the real progress file, parses it with the instance parser, and
## returns the parsed dictionary. Fails the case with a clear message if the
## file is absent or does not parse.
func _read_progress_file(case_name: String) -> Dictionary:
	if not FileAccess.file_exists(PROGRESS_PATH):
		_fail(case_name, "%s was not created" % PROGRESS_PATH)
		return {}

	var f := FileAccess.open(PROGRESS_PATH, FileAccess.READ)
	if f == null:
		_fail(case_name, "could not open %s for reading" % PROGRESS_PATH)
		return {}
	var text := f.get_as_text()
	f.close()

	var json := JSON.new()
	if json.parse(text) != OK:
		_fail(case_name, "%s is not valid JSON: %s" % [PROGRESS_PATH, json.get_error_message()])
		return {}

	var data: Variant = json.get_data()
	if not (data is Dictionary):
		_fail(case_name, "%s did not parse to a Dictionary" % PROGRESS_PATH)
		return {}
	return data


## Writes text directly to a real path with a file handle, bypassing the
## tracker entirely, to simulate a write that was interrupted or made by a
## different version of the game.
func _write_raw(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


# ── Cases ────────────────────────────────────────────────────────

func _case_first_run_is_silent() -> void:
	var case_name := "first_run_is_silent"
	if FileAccess.file_exists(PROGRESS_PATH):
		_fail(case_name, "%s exists right after the backup was taken" % PROGRESS_PATH)
		return

	var tracker := await _make_tracker()
	var entries: Array[Dictionary] = tracker.get_entries()
	if not entries.is_empty():
		_fail(case_name, "a fresh tracker with no file on disk reported %d entries, expected 0" % entries.size())
		return

	_free_tracker(tracker)
	_cases_run += 1
	print("PASS %s" % case_name)


func _case_write_then_reread() -> void:
	var case_name := "write_then_reread"
	var tracker := await _make_tracker()
	tracker.record_lesson_complete("lesson_1", 42.5)

	var data := _read_progress_file(case_name)
	if _failed:
		return

	if int(data.get("version", -1)) != 1:
		_fail(case_name, "version was %s, expected 1" % [data.get("version")])
		return
	if not (data.has("entries") and data["entries"] is Array):
		_fail(case_name, "entries missing or not an Array")
		return

	var entries: Array = data["entries"]
	if entries.size() != 1:
		_fail(case_name, "entries has %d elements, expected 1" % entries.size())
		return

	var entry: Dictionary = entries[0]
	var keys: Array = entry.keys()
	keys.sort()
	var expected_keys: Array = ["completed_at", "lesson_id", "stars", "time_seconds"]
	if keys != expected_keys:
		_fail(case_name, "entry keys were %s, expected %s" % [keys, expected_keys])
		return
	if entry["lesson_id"] != "lesson_1":
		_fail(case_name, "lesson_id was %s, expected lesson_1" % entry["lesson_id"])
		return
	if entry["stars"] != 3:
		_fail(case_name, "stars was %s, expected 3" % entry["stars"])
		return
	if not (entry["time_seconds"] is float or entry["time_seconds"] is int) or absf(float(entry["time_seconds"]) - 42.5) > 0.001:
		_fail(case_name, "time_seconds was %s, expected 42.5" % entry["time_seconds"])
		return
	if String(entry["completed_at"]).is_empty():
		_fail(case_name, "completed_at was empty")
		return
	if FileAccess.file_exists(PROGRESS_TMP_PATH):
		_fail(case_name, "%s still exists after a successful write" % PROGRESS_TMP_PATH)
		return

	print("[probe_progress_persistence] user data dir: %s" % OS.get_user_data_dir())
	print("[probe_progress_persistence] progress.json after write_then_reread: %s" % JSON.stringify(data, "\t"))

	_free_tracker(tracker)
	_cases_run += 1
	print("PASS %s" % case_name)


func _case_second_write_replaces_and_keeps_both() -> void:
	var case_name := "second_write_replaces_and_keeps_both"

	# Starting from the file write_then_reread left on disk: a fresh tracker
	# loads the existing one entry, which is a read-back-what-we-wrote
	# assertion in its own right.
	var tracker := await _make_tracker()
	var entries: Array[Dictionary] = tracker.get_entries()
	if entries.size() != 1:
		_fail(case_name, "a fresh tracker loading the existing file reported %d entries, expected 1" % entries.size())
		return

	tracker.record_lesson_complete("lesson_2", 7.25)

	var data := _read_progress_file(case_name)
	if _failed:
		return
	if int(data.get("version", -1)) != 1:
		_fail(case_name, "version was %s, expected 1" % [data.get("version")])
		return
	if not (data.has("entries") and data["entries"] is Array):
		_fail(case_name, "entries missing or not an Array")
		return

	# This is what proves the atomic rename replaces rather than merges, and
	# that nothing silently dropped the earlier history: the file on disk
	# now holds both entries, in order.
	var entries_on_disk: Array = data["entries"]
	if entries_on_disk.size() != 2:
		_fail(case_name, "entries has %d elements, expected 2" % entries_on_disk.size())
		return

	var first: Dictionary = entries_on_disk[0]
	if first["lesson_id"] != "lesson_1" or absf(float(first["time_seconds"]) - 42.5) > 0.001:
		_fail(case_name, "first entry was %s, expected the original lesson_1 entry unchanged" % [first])
		return

	var second: Dictionary = entries_on_disk[1]
	if second["lesson_id"] != "lesson_2" or absf(float(second["time_seconds"]) - 7.25) > 0.001:
		_fail(case_name, "second entry was %s, expected the new lesson_2 entry" % [second])
		return

	_free_tracker(tracker)
	_cases_run += 1
	print("PASS %s" % case_name)


func _case_trackers_open_at_the_same_time() -> void:
	var case_name := "trackers_open_at_the_same_time"
	var first := await _make_tracker()
	var second := await _make_tracker()
	if first.get_entries().size() != 2 or second.get_entries().size() != 2:
		_fail(case_name, "both trackers must start from the same existing history")
		return

	first.record_lesson_complete("lesson_3", 3.0)
	second.record_lesson_complete("lesson_4", 4.0)
	var data := _read_progress_file(case_name)
	if _failed:
		return
	var entries: Array = data["entries"]
	if entries.size() != 4 or entries[2]["lesson_id"] != "lesson_3" or entries[3]["lesson_id"] != "lesson_4":
		_fail(case_name, "a second tracker overwrote another tracker's new lesson")
		return
	if FileAccess.get_file_as_string(PROGRESS_PATH).contains("\"stars\": 3.0"):
		_fail(case_name, "rewriting a prior result changed the dashboard's integer star field")
		return
	_free_tracker(first)
	_free_tracker(second)
	_cases_run += 1
	print("PASS %s" % case_name)


func _case_corrupt_file_recovers_silently() -> void:
	var case_name := "corrupt_file_recovers_silently"

	# A deliberately truncated write, as if interrupted mid-write. Written
	# directly with a file handle -- not through the tracker -- to simulate
	# the corruption, not the tracker's own atomic write path.
	_write_raw(PROGRESS_PATH, "{\"version\": 1, \"entries\": [ { \"lesson_id\": \"x\"")

	var tracker_a := await _make_tracker()
	var entries_a: Array[Dictionary] = tracker_a.get_entries()
	if not entries_a.is_empty():
		_fail(case_name, "a fresh tracker over a truncated file reported %d entries, expected 0" % entries_a.size())
		return
	_free_tracker(tracker_a)

	# Well-formed JSON, wrong top-level shape. A shape check that only
	# catches malformed text would still crash on a well-formed file written
	# by a different version.
	_write_raw(PROGRESS_PATH, "[1, 2, 3]")

	var tracker_b := await _make_tracker()
	var entries_b: Array[Dictionary] = tracker_b.get_entries()
	if not entries_b.is_empty():
		_fail(case_name, "a fresh tracker over a wrong-shaped file reported %d entries, expected 0" % entries_b.size())
		return

	# A child whose save was damaged must keep playing and start saving
	# again, not be stuck with a tracker that can never write again.
	tracker_b.record_lesson_complete("lesson_3", 5.0)

	var data := _read_progress_file(case_name)
	if _failed:
		return
	if int(data.get("version", -1)) != 1:
		_fail(case_name, "version after recovery was %s, expected 1" % [data.get("version")])
		return
	if not (data.has("entries") and data["entries"] is Array) or data["entries"].size() != 1:
		_fail(case_name, "entries after recovery were %s, expected exactly one" % [data.get("entries")])
		return

	_free_tracker(tracker_b)
	_cases_run += 1
	print("PASS %s" % case_name)
