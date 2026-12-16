"""Tests for the isolated-copy tooling and export configuration of the language world."""
import json
import re
import tempfile
import unittest
from pathlib import Path

from scripts.tools import verify_language_isolation as iso

ROOT = Path(__file__).resolve().parents[1]
SAMPLE = '''config_version=5

[application]

config/name="Camiel"
config/custom_user_dir_name="godot/app_userdata/Camiel alpha-v0.0.3"
config/custom_user_dir_name.windows="Godot/app_userdata/Camiel alpha-v0.0.3"
config/custom_user_dir_name.macos="Godot/app_userdata/Camiel alpha-v0.0.3"
'''


class IsolationTests(unittest.TestCase):
    def test_every_platform_variant_is_rewritten_and_unique(self):
        text, mapping = iso.rewrite_user_dir(SAMPLE, "uniq-1")
        self.assertEqual(set(mapping), {"config/custom_user_dir_name", "config/custom_user_dir_name.windows",
                                        "config/custom_user_dir_name.macos"})
        self.assertTrue(all(v.endswith("uniq-1") for v in mapping.values()))
        self.assertNotIn("alpha-v0.0.3", text)
        self.assertIn('config/name="Camiel"', text)  # unrelated lines intact

    def test_validation_rejects_unchanged_or_partial_rewrites(self):
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp) / "project.godot"
            project.write_text(SAMPLE, encoding="utf-8")
            with self.assertRaises(iso.IsolationError):
                iso.validate_copy(project, "uniq-1")
            text, _ = iso.rewrite_user_dir(SAMPLE, "uniq-1")
            project.write_text(text.replace('macos="Godot/app_userdata/uniq-1"', 'macos="Godot/app_userdata/Camiel alpha-v0.0.3"'), encoding="utf-8")
            with self.assertRaises(iso.IsolationError):
                iso.validate_copy(project, "uniq-1")

    def test_expected_user_dir_per_platform(self):
        with tempfile.TemporaryDirectory() as tmp:
            project = Path(tmp) / "project.godot"
            project.write_text(SAMPLE, encoding="utf-8")
            values = iso.read_user_dir_values(project)
        win = iso.expected_user_data_dir(values, "win32", {"APPDATA": "C:/Users/x/AppData/Roaming"})
        self.assertEqual(win.as_posix(), "C:/Users/x/AppData/Roaming/Godot/app_userdata/Camiel alpha-v0.0.3")
        lin = iso.expected_user_data_dir(values, "linux", {"HOME": "/home/x"})
        self.assertEqual(lin.as_posix(), "/home/x/.local/share/godot/app_userdata/Camiel alpha-v0.0.3")

    def test_prepared_copy_is_clean_and_isolated(self):
        with tempfile.TemporaryDirectory() as tmp:
            src = Path(tmp) / "src"
            for rel, data in {"project.godot": SAMPLE, ".godot/cache.bin": "x", "builds/old.zip": "x",
                              "Camiel.exe": "x", "model.blend": "x", "scripts/a.gd": "extends Node"}.items():
                f = src / rel
                f.parent.mkdir(parents=True, exist_ok=True)
                f.write_text(data, encoding="utf-8")
            info = iso.prepare(Path(tmp) / "out", source=src, unique="uniq-2")
            copy = Path(info["copy"])
            self.assertTrue((copy / "scripts/a.gd").is_file())
            for gone in (".godot", "builds", "Camiel.exe", "model.blend"):
                self.assertFalse((copy / gone).exists(), gone)
            self.assertIn("uniq-2", (copy / "project.godot").read_text(encoding="utf-8"))
            self.assertIn("alpha-v0.0.3", (src / "project.godot").read_text(encoding="utf-8"))  # source untouched
            with self.assertRaises(iso.IsolationError):
                iso.prepare(Path(tmp) / "out", source=src, unique="uniq-2")  # destination must be new

    def test_destination_inside_checkout_is_refused(self):
        with self.assertRaises(iso.IsolationError):
            iso.prepare(ROOT / "tmp_language_copy", source=ROOT, unique="never")
        self.assertFalse((ROOT / "tmp_language_copy" / "never").exists())

    def test_snapshot_detects_changes(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp)
            self.assertEqual(iso.snapshot_dir(p / "missing"), "absent")
            (p / "a.json").write_text("1")
            first = iso.snapshot_dir(p)
            (p / "a.json").write_text("22")
            self.assertNotEqual(first, iso.snapshot_dir(p))


class ExportPresetTests(unittest.TestCase):
    def test_every_preset_includes_voice_and_language_json(self):
        text = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        filters = re.findall(r'^include_filter="([^"]*)"', text, re.M)
        self.assertEqual(len(filters), 5)
        for value in filters:
            parts = value.split(",")
            self.assertIn("assets/audio/speech_nl/catalog.json", parts)
            self.assertIn("assets/audio/speech_nl/mouth.json", parts)
            self.assertTrue(any(p.startswith("scripts/language/content/") and p.endswith(".json") for p in parts))

    def test_presets_still_export_all_resources_without_builds(self):
        text = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        self.assertEqual(text.count('export_filter="all_resources"'), 5)
        self.assertEqual(text.count('exclude_filter="builds/*"'), 5)


class ToolingContractTests(unittest.TestCase):
    def test_writing_probes_are_guarded_and_helper_is_not_a_probe(self):
        tools = ROOT / "scripts/tools"
        self.assertFalse((tools / "probe_language_guard.gd").exists())  # a probe-named helper would be run as a script
        for name in ("storage", "interaction"):
            source = (tools / f"probe_language_{name}.gd").read_text(encoding="utf-8")
            self.assertIn("language_probe_guard.gd", source)
            self.assertIn('"skip"', source)

    def test_user_dir_probe_compares_against_expected_env(self):
        source = (ROOT / "scripts/tools/probe_language_user_dir.gd").read_text(encoding="utf-8")
        self.assertIn("OS.get_user_data_dir()", source)
        self.assertIn("CAMIEL_EXPECT_USER_DIR", (ROOT / "scripts/tools/language_probe_guard.gd").read_text(encoding="utf-8"))

    def test_routes_file_is_valid_and_not_falsely_calibrated(self):
        routes = json.loads((ROOT / "scripts/tools/verify_language_web_routes.json").read_text(encoding="utf-8"))
        if not routes["calibrated"]:
            return
        for orient in ("landscape", "short_landscape", "portrait"):
            for adv in ("bal_kwijt", "honger", "dieren_verstopt", "regen", "opruimen", "slapen"):
                self.assertTrue(routes["orientations"][orient].get(adv), f"{orient}/{adv}")


if __name__ == "__main__":
    unittest.main()
