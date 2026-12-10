"""Validate bundled offline narration bytes against the shipped cue catalog."""
import json
from pathlib import Path
import struct
import unittest
import wave

ROOT = Path(__file__).resolve().parents[1]
AUDIO = ROOT / "assets/audio/speech_nl"


class VoiceAssets(unittest.TestCase):
    def test_required_cues_are_bundled_and_audible_pcm(self):
        catalog = json.loads((AUDIO / "catalog.json").read_text())
        cues = catalog["clips"]
        required = {"title", "main_menu", "lesson_select", "intro", "correct",
                    "retry", "complete", *(f"correct_{n}" for n in range(2, 10)), "garden_complete", "intro_complete", "intro_finish", "collected"}
        required.update(("intro_touch", "intro_ball", "move_keyboard", "move_touch"))
        required.update(f"lesson_{i}" for i in range(1, 51))
        required.update(f"goal_{shape}" for shape in ("circle", "square", "triangle", "ball"))
        required.update(f"goal_step_{i}" for i in range(1, 11))
        required.update(f"color_{color}" for color in ("red", "blue", "yellow", "green", "orange", "purple"))
        required.update(f"goal_{color}" for color in ("red", "blue", "yellow", "green", "orange", "purple"))
        required.update(f"goal_{name}" for name in ("red_circle", "blue_square", "yellow_triangle", "big", "medium", "small", "huge", "tiny",
                                                  "green_triangle", "red_square", "blue_circle", "yellow_ball"))
        required.update(f"counted_{i}" for i in range(1, 11))
        required.add("locked")
        required.update(("rain_start", "mud", "shake_dry", "shake_hint"))
        required.add("goal_stones")
        required.update(("menu_continue", "menu_garden", "lesson_continue", "garden_ready"))
        self.assertTrue(required.issubset(cues))
        for cue, text in cues.items():
            with self.subTest(cue=cue):
                self.assertTrue(text.strip())
                with wave.open(str(AUDIO / f"{cue}.wav")) as wav:
                    self.assertEqual((wav.getnchannels(), wav.getsampwidth()), (1, 2))
                    self.assertEqual(wav.getframerate(), 22050)
                    self.assertGreater(wav.getnframes() / wav.getframerate(), 0.5)
                    raw = wav.readframes(wav.getnframes())
                samples = struct.unpack(f"<{len(raw)//2}h", raw)
                self.assertGreater(max(abs(s) for s in samples), 1000)
                self.assertGreater(sum(s*s for s in samples)/len(samples), 10000)

    def test_every_clip_has_a_matching_mouth_envelope(self):
        """Camiel's jaw follows mouth.json; it must cover each clip for its whole length."""
        catalog = json.loads((AUDIO / "catalog.json").read_text(encoding="utf-8"))
        mouth = json.loads((AUDIO / "mouth.json").read_text(encoding="utf-8"))
        rate = mouth["rate"]
        self.assertEqual(set(mouth["clips"]), set(catalog["clips"]))
        for cue, levels in mouth["clips"].items():
            with self.subTest(cue=cue):
                self.assertRegex(levels, r"^[0-9]+$")
                self.assertIn("9", levels)
                with wave.open(str(AUDIO / f"{cue}.wav")) as wav:
                    seconds = wav.getnframes() / wav.getframerate()
                self.assertLessEqual(abs(len(levels) / rate - seconds), 2 / rate)
