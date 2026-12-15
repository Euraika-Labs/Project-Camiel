#!/usr/bin/env python3
"""Build Camiel's language-world content and its offline Dutch speech.

From scripts/language/content/source_nl.py this tool
  1. validates the content (40 words, two or more contexts per word, slots,
     targets, every spoken line present),
  2. writes scripts/language/content/data.gd (read by catalog.gd),
  3. adds or updates only the tw_* lines in assets/audio/speech_nl/catalog.json,
  4. renders each new or changed tw_* line with a local Piper model,
  5. adds only the tw_* envelopes to mouth.json and a .wav.import per new clip.

Nothing outside the tw_* namespace is touched. Rendering is local and offline.

  python scripts/tools/generate_language_voice.py --check        # validate + report
  python scripts/tools/generate_language_voice.py --data         # data.gd + catalog.json
  <venv-with-piper>/python scripts/tools/generate_language_voice.py --render MODEL.onnx
"""
import argparse
import hashlib
import importlib.util
import json
from pathlib import Path
import random
import re
import sys
import tempfile
import wave

sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "scripts/language/content/source_nl.py"
DATA_GD = ROOT / "scripts/language/content/data.gd"
AUDIO = ROOT / "assets/audio/speech_nl"
PREFIX = "tw_"
SAMPLE_RATE = 22050
MOUTH_RATE = 30

CORE_WORDS = ["hond", "kat", "vogel", "konijn", "bal", "beer", "auto", "pop", "appel", "banaan", "brood",
              "water", "deur", "raam", "tafel", "stoel", "boom", "bloem", "gras", "plas", "neus", "oor", "oog",
              "poot", "lopen", "springen", "eten", "drinken", "slapen", "zitten", "zoeken", "spelen", "groot",
              "klein", "nat", "droog", "in", "op", "onder", "naast"]
ADVENTURE_IDS = ["bal_kwijt", "honger", "dieren_verstopt", "regen", "opruimen", "slapen"]
WORLDS = {"home", "garden"}
MODES = {"explore", "point", "find", "give", "story"}
ACTIONS = {"approach", "give", "eat", "drink", "sleep", "jump", "sit", "shake", "play"}
SHARED_CUES = ["tw_welcome", "tw_explore", "tw_repeat", "tw_try_saying", "tw_help", "tw_finished"]
CUE_ID = re.compile(r"^tw_[a-z0-9_]+$")


def load_source():
    spec = importlib.util.spec_from_file_location("camiel_language_source", SOURCE)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def item_cue(src, word, visual, variant):
    if word == visual and word in src.NOUN_LINES and (variant == "" or word in src.BODY_OWNERS):
        return f"tw_i_{word}", src.NOUN_LINES[word]
    key = (word, visual, variant)
    if key not in src.COMBO_LINES:
        raise ValueError(f"no spoken line for item {key}")
    parts = [word, visual] + ([variant] if variant and variant != visual else [])
    return "tw_i_" + "_".join(parts), src.COMBO_LINES[key]


def build(src):
    """Return (words, adventures, rounds, cues) in the frozen contract shape."""
    cues = dict(src.SHARED)
    words = {}
    for wid, (label, category, name, example, tip) in src.WORDS.items():
        words[wid] = {"label": label, "category": category, "name_cue": f"tw_w_{wid}",
                      "example_cue": f"tw_e_{wid}", "tip": tip}
        cues[f"tw_w_{wid}"] = name
        cues[f"tw_e_{wid}"] = example

    def make_round(spec, adventure):
        rid = spec["id"]
        items = []
        for word, visual, variant, slot in spec["items"]:
            cue, line = item_cue(src, word, visual, variant)
            cues[cue] = line
            items.append({"id": word, "word": word, "visual": visual, "variant": variant,
                          "slot": slot, "cue": cue})
        mode = spec.get("mode", "explore")
        round_data = {"id": rid, "context": spec["context"], "world": spec["world"], "mode": mode,
                      "target": spec.get("target", ""), "prompt": f"tw_{rid}_p",
                      "success": f"tw_{rid}_s", "retry": f"tw_{rid}_r",
                      "action": spec.get("action", "approach"), "adventure": adventure, "items": items}
        cues[f"tw_{rid}_p"] = spec["prompt"]
        if mode == "explore":
            round_data["success"] = round_data["retry"] = "tw_ex_more"
            cues["tw_ex_more"] = src.EXPLORE_SUCCESS
        else:
            cues[f"tw_{rid}_s"] = spec["success"]
            cues[f"tw_{rid}_r"] = spec["retry"]
        return round_data

    adventures, rounds = [], []
    for adv in src.ADVENTURES:
        ids = []
        for spec in adv["rounds"]:
            rounds.append(make_round(spec, adv["id"]))
            ids.append(spec["id"])
        adventures.append({"id": adv["id"], "title": adv["title"], "icon": adv["id"],
                           "intro_cue": f"tw_a_{adv['id']}_in", "outro_cue": f"tw_a_{adv['id']}_out",
                           "rounds": ids})
        cues[f"tw_a_{adv['id']}_in"] = adv["intro"]
        cues[f"tw_a_{adv['id']}_out"] = adv["outro"]
    for spec in src.PRACTICE:
        rounds.append(make_round(spec, ""))
    for spec in src.EXPLORE:
        rounds.append(make_round(dict(spec, mode="explore", target=""), ""))
    return words, adventures, rounds, cues


def validate(words, adventures, rounds, cues):
    errors = []
    if sorted(words) != sorted(CORE_WORDS):
        errors.append(f"word set differs: {sorted(set(words) ^ set(CORE_WORDS))}")
    if [a["id"] for a in adventures] != ADVENTURE_IDS:
        errors.append("adventure ids differ from contract")
    seen = set()
    target_contexts = {w: set() for w in words}
    for r in rounds:
        rid = r["id"]
        if rid in seen:
            errors.append(f"duplicate round {rid}")
        seen.add(rid)
        if r["world"] not in WORLDS or r["mode"] not in MODES or r["action"] not in ACTIONS:
            errors.append(f"bad world/mode/action in {rid}")
        items = r["items"]
        if not 1 <= len(items) <= 4:
            errors.append(f"{rid}: {len(items)} items")
        if len({i["slot"] for i in items}) != len(items) or any(not 0 <= i["slot"] <= 3 for i in items):
            errors.append(f"{rid}: bad slots")
        if len({i["id"] for i in items}) != len(items):
            errors.append(f"{rid}: duplicate item ids")
        for i in items:
            if i["word"] not in words or i["visual"] not in words:
                errors.append(f"{rid}: unknown word/visual {i}")
            if i["variant"] and i["variant"] not in words:
                errors.append(f"{rid}: unknown variant {i['variant']}")
        if r["mode"] == "explore":
            if r["target"]:
                errors.append(f"{rid}: explore has a target")
        else:
            ids = [i["id"] for i in items]
            if r["target"] not in ids:
                errors.append(f"{rid}: target {r['target']} not an item")
            elif r["mode"] != "story":
                if len(items) < 2:
                    errors.append(f"{rid}: a choice round needs two or more items")
                target_contexts[next(i["word"] for i in items if i["id"] == r["target"])].add(r["context"])
            if r["mode"] == "story" and len(items) != 1:
                errors.append(f"{rid}: story rounds show exactly one item")
    story_only = {"zoeken"}
    for w, ctx in target_contexts.items():
        if w in story_only:
            continue
        if len(ctx) < 2:
            errors.append(f"word {w} is a choice target in {len(ctx)} context(s)")
    story_contexts = {r["context"] for r in rounds if r["mode"] == "story" and r["target"] == "zoeken"}
    if len(story_contexts) < 2:
        errors.append("zoeken needs two story contexts")
    referenced = set(SHARED_CUES)
    for w in words.values():
        referenced.update((w["name_cue"], w["example_cue"]))
    for a in adventures:
        referenced.update((a["intro_cue"], a["outro_cue"]))
        for rid in a["rounds"]:
            if rid not in seen:
                errors.append(f"adventure {a['id']} references missing round {rid}")
    for r in rounds:
        referenced.update((r["prompt"], r["success"], r["retry"]))
        referenced.update(i["cue"] for i in r["items"])
    for cue in referenced:
        if cue not in cues or not cues[cue].strip():
            errors.append(f"missing line {cue}")
        if not CUE_ID.match(cue):
            errors.append(f"bad cue id {cue}")
    for cue in set(cues) - referenced:
        errors.append(f"unused line {cue}")
    return errors, target_contexts


def gd_literal(value, indent=0):
    pad = "\t" * indent
    if isinstance(value, dict):
        if not value:
            return "{}"
        inner = ",\n".join(f"{pad}\t{json.dumps(k, ensure_ascii=False)}: {gd_literal(v, indent + 1)}"
                           for k, v in value.items())
        return "{\n" + inner + f",\n{pad}}}"
    if isinstance(value, list):
        if not value:
            return "[]"
        if all(isinstance(v, str) for v in value):
            return "[" + ", ".join(json.dumps(v, ensure_ascii=False) for v in value) + "]"
        inner = ",\n".join(f"{pad}\t{gd_literal(v, indent + 1)}" for v in value)
        return "[\n" + inner + f",\n{pad}]"
    return json.dumps(value, ensure_ascii=False)


def write_data(words, adventures, rounds):
    text = ("# GENERATED by scripts/tools/generate_language_voice.py from source_nl.py.\n"
            "# Do not edit by hand: change source_nl.py and run the tool with --data.\n"
            "extends RefCounted\n\n"
            f"const WORDS := {gd_literal(words)}\n\n"
            f"const ADVENTURES := {gd_literal(adventures)}\n\n"
            f"const ROUNDS := {gd_literal(rounds)}\n")
    DATA_GD.write_text(text, encoding="utf-8", newline="\n")


def merge_catalog(cues):
    """Add/refresh tw_* lines; return the cues whose text is new or changed."""
    path = AUDIO / "catalog.json"
    catalog = json.loads(path.read_text(encoding="utf-8"))
    clips = catalog["clips"]
    changed = [c for c, t in cues.items() if clips.get(c) != t]
    stale = [c for c in clips if c.startswith(PREFIX) and c not in cues]
    kept = {c: t for c, t in clips.items() if not c.startswith(PREFIX)}
    kept.update(dict(sorted(cues.items())))
    catalog["clips"] = kept
    path.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
    return changed, stale


def godot_uid():
    chars = "abcdefghijklmnopqrstuvwxyz0123456789"
    value = random.SystemRandom().randrange(1, 2 ** 63 - 1)
    out = ""
    while value:
        value, digit = divmod(value, 36)
        out = chars[digit] + out
    return "uid://" + out


IMPORT_TEMPLATE = """[remap]

importer="wav"
type="AudioStreamWAV"
uid="{uid}"
path="res://.godot/imported/{name}-{digest}.sample"

[deps]

source_file="res://assets/audio/speech_nl/{name}"
dest_files=["res://.godot/imported/{name}-{digest}.sample"]

[params]

force/8_bit=false
force/mono=false
force/max_rate=false
force/max_rate_hz=44100
edit/trim=false
edit/normalize=false
edit/loop_mode=0
edit/loop_begin=0
edit/loop_end=-1
compress/mode=2
"""


def write_import(cue):
    target = AUDIO / f"{cue}.wav.import"
    if target.exists():
        return
    name = f"{cue}.wav"
    digest = hashlib.md5(f"res://assets/audio/speech_nl/{name}".encode()).hexdigest()
    target.write_text(IMPORT_TEMPLATE.format(uid=godot_uid(), name=name, digest=digest),
                      encoding="utf-8", newline="\n")


def envelope(path):
    import numpy as np
    with wave.open(str(path), "rb") as source:
        samples = np.frombuffer(source.readframes(source.getnframes()), "<i2").astype(np.float32) / 32768
    window = SAMPLE_RATE // MOUTH_RATE
    frames = max(1, len(samples) // window)
    rms = np.sqrt(np.mean(samples[: frames * window].reshape(frames, window) ** 2, axis=1))
    peak = float(rms.max()) or 1.0
    levels = np.where(rms < peak * 0.12, 0, np.clip(np.rint(rms / peak * 9), 1, 9))
    return "".join(str(int(level)) for level in levels)


def render(cues, model, only, stale):
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from generate_voice_assets import render_clip  # same trimming, padding and peak as the lessons
    from piper import PiperVoice, SynthesisConfig
    catalog = json.loads((AUDIO / "catalog.json").read_text(encoding="utf-8"))
    voice = PiperVoice.load(model)
    settings = SynthesisConfig(length_scale=catalog["length_scale"],
                               noise_scale=catalog.get("noise_scale", 0.25),
                               noise_w_scale=catalog.get("noise_w_scale", 0.25), normalize_audio=False)
    pending = [c for c in sorted(cues) if c in only or not (AUDIO / f"{c}.wav").exists()]
    with tempfile.TemporaryDirectory(prefix="camiel-tw-", dir=AUDIO) as directory:
        staging = Path(directory)
        for cue in pending:
            render_clip(voice, cues[cue], settings, staging / f"{cue}.wav")
        for clip in staging.iterdir():
            clip.replace(AUDIO / clip.name)
    for cue in stale:
        for suffix in (".wav", ".wav.import"):
            (AUDIO / f"{cue}{suffix}").unlink(missing_ok=True)
    mouth_path = AUDIO / "mouth.json"
    mouth = json.loads(mouth_path.read_text(encoding="utf-8"))
    clips = {c: v for c, v in mouth["clips"].items() if not c.startswith(PREFIX)}
    for cue in sorted(cues):
        clips[cue] = mouth["clips"][cue] if cue not in pending and cue in mouth["clips"] else envelope(AUDIO / f"{cue}.wav")
        write_import(cue)
    mouth["clips"] = clips
    mouth_path.write_text(json.dumps(mouth, indent=2) + "\n", encoding="utf-8", newline="\n")
    return pending


def report(words, adventures, rounds, cues, contexts):
    modes = {}
    for r in rounds:
        modes[r["mode"]] = modes.get(r["mode"], 0) + 1
    print(f"words={len(words)} adventures={len(adventures)} rounds={len(rounds)} modes={modes} lines={len(cues)}")
    for w in CORE_WORDS:
        print(f"  {w:9s} {len(contexts[w])} choice contexts: {', '.join(sorted(contexts[w]))}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--check", action="store_true", help="validate and print coverage only")
    parser.add_argument("--data", action="store_true", help="write data.gd and the tw_* catalog lines")
    parser.add_argument("--render", type=Path, metavar="MODEL", help="local Piper .onnx (with .onnx.json)")
    parser.add_argument("--voice-name", default="", help="voice id recorded in catalog.json language_world")
    parser.add_argument("--force", action="store_true", help="re-render every tw_* line")
    args = parser.parse_args()
    words, adventures, rounds, cues = build(load_source())
    errors, contexts = validate(words, adventures, rounds, cues)
    report(words, adventures, rounds, cues, contexts)
    if errors:
        print("\n".join("ERROR " + e for e in errors))
        sys.exit(1)
    if args.check:
        return
    write_data(words, adventures, rounds)
    changed, stale = merge_catalog(cues)
    print(f"catalog: {len(changed)} new/changed tw_ lines, {len(stale)} stale")
    if args.render:
        only = set(cues) if args.force else set(changed)
        done = render(cues, args.render, only, stale)
        if args.voice_name:
            path = AUDIO / "catalog.json"
            catalog = json.loads(path.read_text(encoding="utf-8"))
            catalog["language_world"] = {"prefix": PREFIX, "voice": args.voice_name,
                                         "note": "tw_* lines; the other clips keep the voice above"}
            clips = catalog.pop("clips")
            catalog["clips"] = clips
            path.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
        print(f"rendered {len(done)} clips")


if __name__ == "__main__":
    main()
