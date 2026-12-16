# language_probe_guard.gd
# Shared safety gate for the language probes. A probe that writes progress may
# only run when Godot's user data directory is the unique directory announced by
# the isolation tool (CAMIEL_EXPECT_USER_DIR). Without that variable (for example
# in the plain shared-checkout headless check) writing probes skip themselves.
extends RefCounted

const ENV_EXPECTED := "CAMIEL_EXPECT_USER_DIR"


static func normalize(path: String) -> String:
	return path.replace("\\", "/").trim_suffix("/").to_lower()


static func expected() -> String:
	return OS.get_environment(ENV_EXPECTED)


static func isolated() -> bool:
	var want := expected()
	return want != "" and normalize(OS.get_user_data_dir()) == normalize(want)


# Returns "run", "skip" (no isolation requested) or "abort" (mismatch).
static func decision() -> String:
	var want := expected()
	if want == "":
		return "skip"
	if normalize(OS.get_user_data_dir()) != normalize(want):
		return "abort"
	return "run"
