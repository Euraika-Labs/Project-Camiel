"""End-to-end browser test of the language world against a Web export.

Real input only: mouse/touch events through Playwright at pixel positions, in a
fresh browser profile on a unique loopback origin. Evidence (screenshots, console
log, JSON report) is written OUTSIDE the shared checkout.

The Godot canvas has no DOM, so tap positions come from a routes file
(see verify_language_web_routes.json, normalized 0..1 coordinates per orientation).
Calibrate it once against the first screenshots; unknown coordinates are not guessed
silently: the report marks every route "uncalibrated" until the file says otherwise.

Usage:
  python scripts/tools/verify_language_web.py WEB_DIR OUT_DIR [--routes FILE] [--chrome PATH]

Measurement of tap-to-reaction: an in-page requestAnimationFrame sampler downsamples
the canvas (drawImage -> 32x18) every frame. After a real mouse click the time from the
click's event.timeStamp (performance.now clock) to the first frame whose pixel difference
from the pre-click baseline exceeds the pre-click noise floor is the reaction time.
This measures visible canvas change in the browser, not display latency or a physical
tablet; if readback is blank the result is reported as "unmeasurable".
"""
from __future__ import annotations

import argparse
import json
import re
import socket
import sys
import tempfile
import threading
from functools import partial
from http.server import ThreadingHTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
from scripts.tools.serve_web import WebHandler, export_directory  # noqa: E402

VIEWPORTS = {"landscape": (1280, 720), "short_landscape": (1140, 600), "portrait": (640, 920)}
ADVENTURES = ["bal_kwijt", "honger", "dieren_verstopt", "regen", "opruimen", "slapen"]
BUDGET_MS = 300
SAMPLER = """
() => {
  const canvas = document.querySelector('canvas');
  const small = document.createElement('canvas'); small.width = 32; small.height = 18;
  const ctx = small.getContext('2d', {willReadFrequently: true});
  const state = {frames: [], clickAt: null, base: null, noise: 0, reaction: null, blank: true, on: true};
  const diff = (a, b) => { let s = 0; for (let i = 0; i < a.length; i++) s += Math.abs(a[i] - b[i]); return s / a.length; };
  let prev = null;
  window.__sampler = state;
  window.addEventListener('pointerdown', e => { state.clickAt = e.timeStamp; state.base = prev; state.reaction = null; }, true);
  const tick = t => {
    if (!state.on) return;
    try {
      ctx.drawImage(canvas, 0, 0, 32, 18);
      const px = ctx.getImageData(0, 0, 32, 18).data;
      if (px.some(v => v !== 0)) state.blank = false;
      if (prev) {
        const d = diff(px, prev);
        if (state.clickAt === null) state.noise = Math.max(state.noise * 0.98, d);
        else if (state.reaction === null && state.base && diff(px, state.base) > Math.max(2, state.noise * 3)) state.reaction = t - state.clickAt;
      }
      prev = px;
    } catch (e) { state.error = String(e); }
    requestAnimationFrame(tick);
  };
  requestAnimationFrame(tick);
}
"""


def free_port() -> int:
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        return sock.getsockname()[1]


def pck_contains(pck: Path, needles: list[str]) -> dict[str, bool]:
    data = pck.read_bytes()
    return {n: n.encode() in data or n.encode("utf-16-le") in data for n in needles}


def lesson_scene_paths() -> list[str]:
    text = (ROOT / "scripts/lesson_catalog.gd").read_text(encoding="utf-8")
    return sorted(set(re.findall(r"res://(scenes/[\w/]+\.tscn)", text)))


def main() -> int:
    from playwright.sync_api import sync_playwright

    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("web_dir", type=export_directory)
    ap.add_argument("out_dir", type=Path)
    ap.add_argument("--routes", type=Path, default=Path(__file__).with_name("verify_language_web_routes.json"))
    ap.add_argument("--chrome", default=None)
    args = ap.parse_args()
    out = args.out_dir.resolve()
    if ROOT in out.parents or out == ROOT:
        raise SystemExit("OUT_DIR must be outside the shared checkout")
    out.mkdir(parents=True, exist_ok=True)
    routes = json.loads(args.routes.read_text(encoding="utf-8"))
    report: dict = {"routes": {}, "console_errors": [], "calibrated": routes.get("calibrated", False)}

    cues = [c for c in json.loads((ROOT / "assets/audio/speech_nl/catalog.json").read_text(encoding="utf-8"))["clips"] if c.startswith("tw_")]
    pck = args.web_dir / "index.pck"
    report["audio_in_pck"] = {"tw_cues": len(cues), "missing": [c for c, ok in pck_contains(pck, [f"speech_nl/{c}.wav" for c in cues]).items() if not ok]}
    lessons = lesson_scene_paths()
    report["lesson_scenes_in_pck"] = {"count": len(lessons), "missing": [c for c, ok in pck_contains(pck, lessons).items() if not ok]}

    server = ThreadingHTTPServer(("127.0.0.1", free_port()), partial(WebHandler, directory=str(args.web_dir)))
    threading.Thread(target=server.serve_forever, daemon=True).start()
    origin = f"http://127.0.0.1:{server.server_port}/index.html"
    report["origin"] = origin
    with tempfile.TemporaryDirectory(prefix="camiel-web-profile-") as profile, sync_playwright() as pw:
        kw = {"executable_path": args.chrome} if args.chrome else {}
        ctx = pw.chromium.launch_persistent_context(profile, headless=True, viewport={"width": 1280, "height": 720},
                                                    args=["--autoplay-policy=no-user-gesture-required", "--use-gl=swiftshader", "--ignore-gpu-blocklist"], **kw)
        page = ctx.new_page()
        page.on("console", lambda m: report["console_errors"].append(m.text) if m.type == "error" else None)
        page.on("pageerror", lambda e: report["console_errors"].append(str(e)))
        for orient, (w, h) in VIEWPORTS.items():
            page.set_viewport_size({"width": w, "height": h})
            page.goto(origin)
            page.wait_for_function("() => document.querySelector('canvas') !== null", timeout=120000)
            page.wait_for_timeout(int(routes.get("boot_ms", 8000)))
            page.evaluate(SAMPLER)
            page.screenshot(path=str(out / f"{orient}_menu.png"))
            for adv in ADVENTURES:
                steps = routes.get("orientations", {}).get(orient, {}).get(adv)
                entry = {"orientation": orient, "executed": False, "taps": 0, "reactions_ms": []}
                report["routes"][f"{orient}/{adv}"] = entry
                if not steps:
                    entry["note"] = "uncalibrated: no tap sequence in routes file"
                    continue
                page.goto(origin)
                page.wait_for_timeout(int(routes.get("boot_ms", 8000)))
                page.evaluate(SAMPLER)
                for i, step in enumerate(steps):
                    if "tap" in step:
                        x, y = step["tap"]
                        page.mouse.click(x * w, y * h)
                        entry["taps"] += 1
                        page.wait_for_timeout(int(step.get("wait_ms", 600)))
                        s = page.evaluate("() => window.__sampler && {r: window.__sampler.reaction, blank: window.__sampler.blank}")
                        if s and s["r"] is not None:
                            entry["reactions_ms"].append(round(s["r"], 1))
                        elif s and s["blank"]:
                            entry["note"] = "unmeasurable: canvas readback blank"
                    elif "reload" in step:
                        page.reload()
                        page.wait_for_timeout(int(routes.get("boot_ms", 8000)))
                        page.evaluate(SAMPLER)
                    elif "wait_ms" in step:
                        page.wait_for_timeout(int(step["wait_ms"]))
                    if step.get("screenshot"):
                        page.screenshot(path=str(out / f"{orient}_{adv}_{i}_{step['screenshot']}.png"))
                entry["executed"] = True
                entry["within_budget"] = bool(entry["reactions_ms"]) and max(entry["reactions_ms"]) <= BUDGET_MS
        storage = page.evaluate("() => Object.keys(localStorage)")
        report["local_storage_keys"] = storage
        report["language_key_present"] = "camiel.language.v1" in storage
        ctx.close()
    server.shutdown()
    report["executed_routes"] = sum(1 for r in report["routes"].values() if r["executed"])
    report["passed"] = (report["calibrated"] and report["executed_routes"] == len(ADVENTURES) * len(VIEWPORTS)
                        and not report["audio_in_pck"]["missing"] and not report["lesson_scenes_in_pck"]["missing"]
                        and all(r.get("within_budget") for r in report["routes"].values())
                        and not report["console_errors"])
    (out / "report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps({k: v for k, v in report.items() if k != "routes"}, indent=2))
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
