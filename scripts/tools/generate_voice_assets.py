#!/usr/bin/env python3
"""Regenerate the bundled Flemish narration from a local Piper voice model."""
import argparse
import json
from pathlib import Path
import tempfile
import wave

import numpy as np
from piper import PiperVoice, SynthesisConfig


AUDIO_DIRECTORY = Path(__file__).resolve().parents[2] / "assets/audio/speech_nl"
SAMPLE_RATE = 22050
PEAK = 0.72


def render_clip(voice, text, settings, output):
    pieces = []
    for chunk in voice.synthesize(text, syn_config=settings):
        if chunk.sample_rate != SAMPLE_RATE:
            raise RuntimeError(f"Expected {SAMPLE_RATE} Hz from the voice model")
        samples = chunk.audio_float_array.astype(np.float32, copy=False)
        spoken = np.flatnonzero(np.abs(samples) > 0.003)
        if spoken.size:
            margin = round(0.035 * SAMPLE_RATE)
            start = max(0, int(spoken[0]) - margin)
            end = min(len(samples), int(spoken[-1]) + margin)
            pieces.append(samples[start:end])
            pieces.append(np.zeros(round(0.11 * SAMPLE_RATE), dtype=np.float32))
    if not pieces:
        raise RuntimeError(f"The model produced no audible samples for {output.name}")
    signal = np.concatenate(pieces)
    minimum_frames = round(0.56 * SAMPLE_RATE)
    if len(signal) < minimum_frames:
        signal = np.pad(signal, (0, minimum_frames - len(signal)))
    signal *= PEAK / np.max(np.abs(signal))
    pcm = np.rint(signal * 32767).astype("<i2")
    with wave.open(str(output), "wb") as target:
        target.setparams((1, 2, SAMPLE_RATE, len(pcm), "NONE", "not compressed"))
        target.writeframes(pcm.tobytes())


MOUTH_RATE = 30


def write_mouth_envelopes(directory=AUDIO_DIRECTORY):
    """Write mouth.json: per clip, how loud each 1/30 s is, as digits 0-9.

    Godot compresses the imported clips, so the game cannot read their samples
    at run time; Camiel's jaw follows these precomputed levels instead."""
    catalog = json.loads((directory / "catalog.json").read_text(encoding="utf-8"))
    window = SAMPLE_RATE // MOUTH_RATE
    envelopes = {}
    for cue in catalog["clips"]:
        with wave.open(str(directory / f"{cue}.wav"), "rb") as source:
            samples = np.frombuffer(source.readframes(source.getnframes()), "<i2").astype(np.float32) / 32768
        frames = max(1, len(samples) // window)
        rms = np.sqrt(np.mean(samples[: frames * window].reshape(frames, window) ** 2, axis=1))
        peak = float(rms.max()) or 1.0
        # Quiet frames close the mouth; the rest scale to 1-9.
        levels = np.where(rms < peak * 0.12, 0, np.clip(np.rint(rms / peak * 9), 1, 9))
        envelopes[cue] = "".join(str(int(level)) for level in levels)
    mouth = {"rate": MOUTH_RATE, "clips": envelopes}
    (directory / "mouth.json").write_text(json.dumps(mouth, indent=2) + "\n", encoding="utf-8")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("model", type=Path, nargs="?", help="Local Piper .onnx with its .onnx.json beside it")
    parser.add_argument("--mouth-only", action="store_true", help="Only rewrite mouth.json from the existing clips")
    parser.add_argument("--output", type=Path, default=AUDIO_DIRECTORY)
    args = parser.parse_args()
    if args.mouth_only:
        write_mouth_envelopes()
        return
    if args.model is None:
        parser.error("a Piper model is required unless --mouth-only is given")
    catalog = json.loads((AUDIO_DIRECTORY / "catalog.json").read_text(encoding="utf-8"))
    voice = PiperVoice.load(args.model)
    settings = SynthesisConfig(
        length_scale=catalog["length_scale"],
        noise_scale=catalog.get("noise_scale", 0.25),
        noise_w_scale=catalog.get("noise_w_scale", 0.25),
        normalize_audio=False,
    )
    args.output.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="camiel-voice-", dir=args.output) as directory:
        staging = Path(directory)
        for cue, text in catalog["clips"].items():
            clip = staging / f"{cue}.wav"
            render_clip(voice, text, settings, clip)
        for clip in staging.iterdir():
            clip.replace(args.output / clip.name)
            print(clip.name)
    write_mouth_envelopes(args.output)


if __name__ == "__main__":
    main()
