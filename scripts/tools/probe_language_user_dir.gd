# probe_language_user_dir.gd
# First minimal probe in the isolated copy: Godot's real user data directory must
# equal the unique directory the isolation tool expects. Any difference is fatal
# so that no storage probe can touch real progress. Without
# CAMIEL_EXPECT_USER_DIR (shared checkout) the probe does nothing.
extends SceneTree

const GUARD := preload("res://scripts/tools/language_probe_guard.gd")


func _initialize() -> void:
	match GUARD.decision():
		"skip":
			print("Language user-dir probe skipped (no CAMIEL_EXPECT_USER_DIR).")
			quit(0)
		"abort":
			push_error("user dir mismatch: actual=%s expected=%s" % [OS.get_user_data_dir(), GUARD.expected()])
			quit(1)
		_:
			var real_dir_marker := "Camiel alpha-v0.0.3"
			if OS.get_user_data_dir().contains(real_dir_marker):
				push_error("isolated dir still uses the real folder name")
				quit(1)
				return
			print("Language user-dir probe passed: ", OS.get_user_data_dir())
			quit(0)
