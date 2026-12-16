extends Node
## Local, per-profile word progress for the language world.
##
## Kept apart from the lesson history (ProgressTracker): own file on desktop,
## own localStorage key on the Web. Profiles are fixed slots without names.
## Recognition only counts independent taps in point/find/give rounds; free
## exploring, stories, demonstrations and speaking never count as recognition.

signal changed

const SCHEMA_VERSION := 1
const DEFAULT_PATH := "user://language_progress.json"
const WEB_KEY := "camiel.language.v1"
const PROFILES: Array[String] = ["p1", "p2", "p3"]
const MODES: Array[String] = ["explore", "point", "find", "give", "story"]
const GRADED_MODES: Array[String] = ["point", "find", "give"]
const STATUSES: Array[String] = ["new", "explored", "supported", "recognized"]
const RECOGNITION_CONTEXTS := 2
const MAX_LOG := 300
const MAX_RECENT := 6
const MAX_HELP := 3
const COUNTERS: Array[String] = ["seen", "independent", "assisted", "demonstrated", "explored", "misses"]

## Storage location; change before the first call (tests use their own file).
var storage_path := DEFAULT_PATH
## Web builds keep the state in localStorage under WEB_KEY.
var use_browser := OS.has_feature("web")
## Last load/save problem in plain words, empty when everything is fine.
var last_error := ""
## True when the stored data comes from a newer game version. The store then
## works in memory only and never overwrites that file.
var read_only := false

var _data := {}
var _loaded := false
var _rng := RandomNumberGenerator.new()
var _id_regex := RegEx.create_from_string("^[a-z0-9_]{1,64}$")
# Rounds in this session where the child first chose something else. A later
# correct tap in the same round counts as success with help, not independent.
var _missed := {}


func _init() -> void:
	_rng.randomize()


## Makes the choice jitter reproducible (tests, probes).
func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


func select_profile(id: String) -> void:
	_ensure_loaded()
	if not PROFILES.has(id) or _data["active"] == id:
		return
	_data["active"] = id
	_missed.clear()
	_save()
	changed.emit()


func active_profile() -> String:
	_ensure_loaded()
	return _data["active"]


## Records one interaction. Returns true when it is stored persistently.
## Event: {word, context, round_id, mode, selected, correct, help, demonstrated}.
func record(event: Dictionary) -> bool:
	_ensure_loaded()
	var clean := _clean_event(event)
	if clean.is_empty():
		push_warning("[LanguageStore] Ignored an invalid event.")
		return false
	var profile: Dictionary = _profile()
	profile["seq"] = int(profile["seq"]) + 1
	var seq: int = profile["seq"]
	var now := _now()
	clean["t"] = now
	clean["profile"] = _data["active"]

	var word: String = clean["word"]
	var stats: Dictionary = profile["words"].get(word, _new_word())
	profile["words"][word] = stats
	var context: String = clean["context"] if clean["context"] != "" else clean["round_id"]
	var miss_key := "%s|%s|%s" % [_data["active"], clean["round_id"], word]
	stats["seen"] += 1
	if context != "" and not stats["contexts"].has(context):
		stats["contexts"].append(context)
	if not GRADED_MODES.has(clean["mode"]):
		stats["explored"] += 1
	elif clean["demonstrated"]:
		stats["demonstrated"] += 1
		_missed.erase(miss_key)
	elif clean["correct"]:
		if clean["help"] == 0 and not _missed.has(miss_key):
			stats["independent"] += 1
			if context != "" and not stats["independent_contexts"].has(context):
				stats["independent_contexts"].append(context)
		else:
			stats["assisted"] += 1
		_missed.erase(miss_key)
	else:
		stats["misses"] += 1
		_missed[miss_key] = true
	stats["last"] = now
	stats["last_seq"] = seq

	var round_id: String = clean["round_id"]
	if round_id != "":
		profile["rounds"][round_id] = seq
		var recent: Array = profile["recent"]
		if recent.is_empty() or recent[-1] != round_id:
			recent.append(round_id)
			while recent.size() > MAX_RECENT:
				recent.pop_front()
	var history: Array = profile["log"]
	history.append(clean)
	while history.size() > MAX_LOG:
		history.pop_front()
	var saved := _save()
	changed.emit()
	return saved


## Picks the next practice round. Unknown and practised-with-help words come
## first, new contexts for a word are preferred, and the last rounds and words
## rest for a while so the child gets variety. Nothing is ever taken away.
func choose_round(candidates: Array[Dictionary]) -> Dictionary:
	_ensure_loaded()
	if candidates.is_empty():
		return {}
	var profile: Dictionary = _profile()
	var seq: int = profile["seq"]
	var recent: Array = profile["recent"]
	var best := -1
	var best_score := -INF
	for index in candidates.size():
		var candidate: Dictionary = candidates[index]
		var score := _round_score(candidate, profile, seq, recent) + _rng.randf() * 0.6
		if score > best_score:
			best_score = score
			best = index
	return candidates[best]


## Per word for the active profile:
## {seen, independent, assisted, contexts, status, last} plus the extra
## fields demonstrated, explored, misses and independent_contexts.
func summary() -> Dictionary:
	_ensure_loaded()
	return summary_for(_data["active"])


func summary_for(profile_id: String) -> Dictionary:
	_ensure_loaded()
	var result := {}
	if not PROFILES.has(profile_id):
		return result
	var words: Dictionary = _data["profiles"][profile_id]["words"]
	for word: String in words:
		var stats: Dictionary = words[word]
		result[word] = {
			"seen": stats["seen"],
			"independent": stats["independent"],
			"assisted": stats["assisted"],
			"demonstrated": stats["demonstrated"],
			"explored": stats["explored"],
			"misses": stats["misses"],
			"contexts": stats["contexts"].duplicate(),
			"independent_contexts": stats["independent_contexts"].duplicate(),
			"status": status_of(stats),
			"last": stats["last"],
		}
	return result


## Counts per status for a profile, over the given word IDs (catalog words not
## yet seen count as new).
func status_counts(word_ids: Array, profile_id := "") -> Dictionary:
	var id := profile_id if profile_id != "" else active_profile()
	var words := summary_for(id)
	var counts := {"new": 0, "explored": 0, "supported": 0, "recognized": 0}
	for word: Variant in word_ids:
		var status: String = words.get(str(word), {}).get("status", "new")
		counts[status] += 1
	return counts


## Number of recorded interactions per profile, for the profile picker.
func activity_count(profile_id: String) -> int:
	_ensure_loaded()
	if not PROFILES.has(profile_id):
		return 0
	return int(_data["profiles"][profile_id]["seq"])


## Clears one profile's language progress. Lesson results are never touched.
func reset_profile(profile_id: String) -> bool:
	_ensure_loaded()
	if not PROFILES.has(profile_id):
		return false
	_data["profiles"][profile_id] = _new_profile()
	_missed.clear()
	var saved := _save()
	changed.emit()
	return saved


## The stored state as JSON, for the parent dashboard export.
func export_json() -> String:
	_ensure_loaded()
	return JSON.stringify(_data, "\t")


static func status_of(stats: Dictionary) -> String:
	if int(stats.get("seen", 0)) <= 0:
		return "new"
	if stats.get("independent_contexts", []).size() >= RECOGNITION_CONTEXTS:
		return "recognized"
	var graded := 0
	for key: String in ["independent", "assisted", "demonstrated", "misses"]:
		graded += int(stats.get(key, 0))
	return "supported" if graded > 0 else "explored"


func _round_score(candidate: Dictionary, profile: Dictionary, seq: int, recent: Array) -> float:
	var word := _target_word(candidate)
	var stats: Dictionary = profile["words"].get(word, {})
	var status := status_of(stats) if not stats.is_empty() else "new"
	var score := 1.0
	match status:
		"new":
			score = 4.0
		"explored":
			score = 3.6
		"supported":
			var graded := int(stats["independent"]) + int(stats["assisted"]) \
				+ int(stats["demonstrated"]) + int(stats["misses"])
			var helped := int(stats["assisted"]) + int(stats["demonstrated"]) + int(stats["misses"])
			score = 3.4 + 1.0 * float(helped) / float(maxi(graded, 1))
		"recognized":
			score = 1.0
	if word == "":
		score = 1.5
	var context := str(candidate.get("context", ""))
	if not stats.is_empty() and context != "":
		score += -0.6 if stats["independent_contexts"].has(context) else 1.2
	if not stats.is_empty():
		var age := seq - int(stats.get("last_seq", 0))
		if age <= 1:
			score -= 2.5
		elif age <= 3:
			score -= 1.0
	var round_id := str(candidate.get("id", ""))
	var position := recent.rfind(round_id)
	if round_id != "" and position >= 0:
		# Most recent round rests longest; older recent rounds less.
		score -= 5.0 if position == recent.size() - 1 else float(position + 1) / float(recent.size())
	return score


static func _target_word(candidate: Dictionary) -> String:
	var target := str(candidate.get("target", ""))
	var items: Variant = candidate.get("items", [])
	if target != "" and items is Array:
		for item: Variant in items:
			if item is Dictionary and str(item.get("id", "")) == target:
				return str(item.get("word", ""))
	return str(candidate.get("word", ""))


func _clean_event(event: Dictionary) -> Dictionary:
	var word := str(event.get("word", ""))
	var mode := str(event.get("mode", ""))
	if not _valid_id(word) or not MODES.has(mode):
		return {}
	var clean := {"word": word, "mode": mode}
	for key: String in ["context", "round_id", "selected"]:
		var value := str(event.get(key, ""))
		if value != "" and not _valid_id(value):
			return {}
		clean[key] = value
	for key: String in ["correct", "demonstrated"]:
		var flag: Variant = event.get(key, false)
		if not (flag is bool):
			return {}
		clean[key] = flag
	var help: Variant = event.get("help", 0)
	if help is float and help == floorf(help):
		help = int(help)
	if not (help is int) or help < 0 or help > MAX_HELP:
		return {}
	clean["help"] = help
	return clean


func _valid_id(value: String) -> bool:
	return _id_regex.search(value) != null


func _now() -> int:
	return int(Time.get_unix_time_from_system())


func _profile() -> Dictionary:
	return _data["profiles"][_data["active"]]


static func _new_word() -> Dictionary:
	return {
		"seen": 0, "independent": 0, "assisted": 0, "demonstrated": 0,
		"explored": 0, "misses": 0, "contexts": [], "independent_contexts": [],
		"last": 0, "last_seq": 0,
	}


static func _new_profile() -> Dictionary:
	return {"seq": 0, "words": {}, "rounds": {}, "recent": [], "log": []}


static func _fresh() -> Dictionary:
	var profiles := {}
	for id: String in PROFILES:
		profiles[id] = _new_profile()
	return {"version": SCHEMA_VERSION, "active": PROFILES[0], "profiles": profiles}


# --- Loading -----------------------------------------------------------------

func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_data = _fresh()
	var text := _read_text()
	if text.strip_edges() == "":
		return
	var json := JSON.new()
	if json.parse(text) != OK or not (json.get_data() is Dictionary):
		_keep_damaged(text, "De taalvoortgang was beschadigd en is opnieuw begonnen.")
		return
	var raw: Dictionary = json.get_data()
	var version: Variant = raw.get("version")
	if (version is float or version is int) and int(version) > SCHEMA_VERSION:
		read_only = true
		last_error = "De taalvoortgang komt van een nieuwere versie en wordt niet overschreven."
		push_warning("[LanguageStore] " + last_error)
		return
	if not ((version is float or version is int) and int(version) == SCHEMA_VERSION) \
			or not (raw.get("profiles") is Dictionary):
		_keep_damaged(text, "De taalvoortgang had een onbekende vorm en is opnieuw begonnen.")
		return
	var active := str(raw.get("active", ""))
	_data["active"] = active if PROFILES.has(active) else PROFILES[0]
	for id: String in PROFILES:
		var stored: Variant = raw["profiles"].get(id)
		if stored is Dictionary:
			_data["profiles"][id] = _clean_profile(stored)


func _clean_profile(stored: Dictionary) -> Dictionary:
	var profile := _new_profile()
	profile["seq"] = _count(stored.get("seq"))
	var words: Variant = stored.get("words")
	if words is Dictionary:
		for word: Variant in words:
			var stats: Variant = words[word]
			if word is String and _valid_id(word) and stats is Dictionary:
				profile["words"][word] = _clean_word(stats)
	var rounds: Variant = stored.get("rounds")
	if rounds is Dictionary:
		for round_id: Variant in rounds:
			if round_id is String and _valid_id(round_id):
				profile["rounds"][round_id] = _count(rounds[round_id])
	var recent: Variant = stored.get("recent")
	if recent is Array:
		for round_id: Variant in recent.slice(-MAX_RECENT):
			if round_id is String and _valid_id(round_id):
				profile["recent"].append(round_id)
	var history: Variant = stored.get("log")
	if history is Array:
		for entry: Variant in history.slice(-MAX_LOG):
			if entry is Dictionary:
				var clean := _clean_event(entry)
				if not clean.is_empty():
					clean["t"] = _count(entry.get("t"))
					clean["profile"] = str(entry.get("profile", ""))
					profile["log"].append(clean)
	for stats: Dictionary in profile["words"].values():
		profile["seq"] = maxi(profile["seq"], stats["last_seq"])
	return profile


func _clean_word(stats: Dictionary) -> Dictionary:
	var clean := _new_word()
	for key: String in COUNTERS:
		clean[key] = _count(stats.get(key))
	clean["last"] = _count(stats.get("last"))
	clean["last_seq"] = _count(stats.get("last_seq"))
	for key: String in ["contexts", "independent_contexts"]:
		var values: Variant = stats.get(key)
		if values is Array:
			for value: Variant in values:
				if value is String and _valid_id(value) and not clean[key].has(value):
					clean[key].append(value)
	return clean


static func _count(value: Variant) -> int:
	if (value is float or value is int) and value >= 0 and value < 1e15:
		return int(value)
	return 0


func _keep_damaged(text: String, message: String) -> void:
	last_error = message
	push_warning("[LanguageStore] " + message)
	# Keep the damaged copy for inspection; the next save starts clean.
	if use_browser and _browser() != null:
		_browser().setItem(WEB_KEY + ".damaged", text)
		return
	var copy := FileAccess.open(storage_path + ".damaged", FileAccess.WRITE)
	if copy != null:
		copy.store_string(text)
		copy.close()


func _read_text() -> String:
	if use_browser:
		var storage := _browser()
		if storage != null:
			var value: Variant = storage.getItem(WEB_KEY)
			return value if value is String else ""
	for path: String in [storage_path, storage_path + ".bak"]:
		if FileAccess.file_exists(path):
			var file := FileAccess.open(path, FileAccess.READ)
			if file == null:
				last_error = "De taalvoortgang kon niet worden gelezen."
				push_warning("[LanguageStore] Could not read %s: %s" % [path, error_string(FileAccess.get_open_error())])
				return ""
			var text := file.get_as_text()
			file.close()
			return text
	return ""


func _browser() -> JavaScriptObject:
	if not OS.has_feature("web"):
		return null
	return JavaScriptBridge.get_interface("localStorage")


# --- Saving ------------------------------------------------------------------

func _save() -> bool:
	if read_only:
		return false
	var text := JSON.stringify(_data, "\t")
	if use_browser:
		var storage := _browser()
		if storage != null:
			storage.setItem(WEB_KEY, text)
			# setItem can fail silently on a full quota; read it back to confirm.
			var stored: Variant = storage.getItem(WEB_KEY)
			if stored is String and stored == text:
				last_error = ""
				return true
			last_error = "De browser kon de taalvoortgang niet bewaren."
			return false
	return _save_file(text)


func _save_file(text: String) -> bool:
	var tmp_path := storage_path + ".tmp"
	var tmp := FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp == null:
		last_error = "De taalvoortgang kon niet worden bewaard."
		push_warning("[LanguageStore] Could not open %s: %s" % [tmp_path, error_string(FileAccess.get_open_error())])
		return false
	var stored := tmp.store_string(text)
	tmp.flush()
	tmp.close()
	if not stored:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		last_error = "De taalvoortgang kon niet volledig worden bewaard."
		return false
	var target := ProjectSettings.globalize_path(storage_path)
	var temp := ProjectSettings.globalize_path(tmp_path)
	var backup := ProjectSettings.globalize_path(storage_path + ".bak")
	if DirAccess.rename_absolute(temp, target) != OK:
		# Platforms without replace-on-rename: keep the old file as .bak until
		# the new one is in place, so a crash never leaves nothing behind.
		if FileAccess.file_exists(backup):
			DirAccess.remove_absolute(backup)
		if FileAccess.file_exists(target) and DirAccess.rename_absolute(target, backup) != OK:
			last_error = "De taalvoortgang kon niet worden vervangen."
			return false
		if DirAccess.rename_absolute(temp, target) != OK:
			last_error = "De taalvoortgang kon niet worden vervangen."
			return false
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	last_error = ""
	return true
