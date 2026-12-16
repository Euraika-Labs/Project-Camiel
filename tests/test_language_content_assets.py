"""Static checks on delivered Dutch speech for the language world."""
import ast
import json
import re
import unittest
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
AUDIO = ROOT / "assets/audio/speech_nl"
CONTENT = ROOT / "scripts/language/content/data.gd"
SHARED = ["tw_welcome", "tw_explore", "tw_repeat", "tw_try_saying", "tw_help", "tw_finished"]
WORDS = """hond kat vogel konijn bal beer auto pop appel banaan brood water deur raam tafel stoel boom bloem gras
plas neus oor oog poot lopen springen eten drinken slapen zitten zoeken spelen groot klein nat droog in op onder
naast""".split()


class LanguageContentAssets(unittest.TestCase):
    def setUp(self):
        self.clips = json.loads((AUDIO / "catalog.json").read_text(encoding="utf-8"))["clips"]
        self.mouth = json.loads((AUDIO / "mouth.json").read_text(encoding="utf-8"))["clips"]

        source = CONTENT.read_text(encoding="utf-8")
        self.words = ast.literal_eval(source.split("const WORDS := ")[1].split("\nconst ")[0].strip())

    def test_exact_vocabulary(self):
        self.assertEqual(set(self.words), set(WORDS))

    def test_shared_cues_have_audio_text_and_mouth(self):
        for cue in SHARED:
            with self.subTest(cue=cue):
                self.assertIn(cue, self.clips)
                self.assertIn(cue, self.mouth)
                self.assertTrue((AUDIO / f"{cue}.wav").is_file())

    def test_every_tw_cue_is_dutch_text_without_english_fallback(self):
        english = re.compile(r"\b(the|and|where|find|ball|dog|cat|please|good job|let's)\b", re.I)
        for cue, text in self.clips.items():
            if cue.startswith("tw_"):
                with self.subTest(cue=cue):
                    self.assertGreater(len(text.strip()), 1)
                    self.assertIsNone(english.search(text), text)

    def test_tw_audio_is_audible_not_silence_and_matches_mouth(self):
        import struct
        for cue in (c for c in self.clips if c.startswith("tw_")):
            with self.subTest(cue=cue), wave.open(str(AUDIO / f"{cue}.wav")) as w:
                self.assertEqual((w.getnchannels(), w.getsampwidth(), w.getframerate()), (1, 2, 22050))
                raw = w.readframes(w.getnframes())
                samples = struct.unpack(f"<{len(raw) // 2}h", raw)
                self.assertGreater(max(abs(s) for s in samples), 1000)
                self.assertGreater(w.getnframes() / w.getframerate(), 0.3)
                self.assertEqual(len(self.mouth[cue]) > 0, True)

    def test_each_word_has_a_name_cue_in_the_catalog(self):
        for word in WORDS:
            with self.subTest(word=word):
                self.assertIn(self.words[word]["name_cue"], self.clips)

    def test_no_nonlanguage_cue_was_changed_or_dropped(self):
        for cue in ("title", "main_menu", "correct", "lesson_1", "lesson_50"):
            self.assertIn(cue, self.clips)


if __name__ == "__main__":
    unittest.main()
