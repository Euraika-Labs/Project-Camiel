"""Build an isolated copy of the project for the language world tests.

Nothing here ever starts Godot inside the shared checkout. The copy gets a unique
``custom_user_dir_name`` (every platform variant), so progress written by probes
and browser exports can never reach real player progress.

Usage:
  python scripts/tools/verify_language_isolation.py prepare DEST_PARENT
  python scripts/tools/verify_language_isolation.py run COPY_DIR --godot GODOT_EXE [--only GLOB]
"""
from __future__ import annotations

import argparse
import fnmatch
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
USER_DIR_KEY = "config/custom_user_dir_name"
KEY_RE = re.compile(r"^(config/custom_user_dir_name(?:\.[a-z_]+)?)=\"([^\"]*)\"\s*$")
# Never copied: VCS data, caches, old builds, executables, blender sources, tool state.
EXCLUDED_DIRS = {".git", ".godot", "builds", "__pycache__", ".import", "ziva_agent", ".claude", "node_modules"}
EXCLUDED_SUFFIXES = {".exe", ".blend", ".blend1", ".pyc", ".dll", ".apk", ".aab", ".dmg"}
ERROR_PATTERNS = ("SCRIPT ERROR", "Parse Error", "ERROR:", "FAIL ")


class IsolationError(RuntimeError):
    pass


def new_unique_name() -> str:
    return "camiel-language-test-" + uuid.uuid4().hex[:12]


def _ignore(directory: str, names: list[str]) -> set[str]:
    skipped = set()
    for name in names:
        full = Path(directory) / name
        if full.is_dir() and name in EXCLUDED_DIRS:
            skipped.add(name)
        elif full.is_file() and (Path(name).suffix.lower() in EXCLUDED_SUFFIXES):
            skipped.add(name)
    return skipped


def rewrite_user_dir(project_text: str, unique: str) -> tuple[str, dict[str, str]]:
    """Replace every platform variant of custom_user_dir_name; return new text + mapping."""
    out, mapping = [], {}
    for line in project_text.splitlines(keepends=True):
        stripped = line.rstrip("\r\n")
        match = KEY_RE.match(stripped)
        if match:
            key, old = match.groups()
            prefix = old.rsplit("/", 1)[0] + "/" if "/" in old else ""
            new = prefix + unique
            mapping[key] = new
            line = f'{key}="{new}"' + line[len(stripped):]
        out.append(line)
    return "".join(out), mapping


def validate_copy(project_file: Path, unique: str, original: dict[str, str] | None = None) -> dict[str, str]:
    """Re-read the copy and prove every variant is unique before Godot starts."""
    found = {}
    for line in project_file.read_text(encoding="utf-8").splitlines():
        match = KEY_RE.match(line)
        if match:
            found[match.group(1)] = match.group(2)
    if USER_DIR_KEY not in found:
        raise IsolationError("copy has no base custom_user_dir_name")
    if not any("." in key for key in found) and original and len(original) > 1:
        raise IsolationError("platform variants missing in copy")
    for key, value in found.items():
        if not value.endswith(unique):
            raise IsolationError(f"{key} is not isolated: {value}")
        if original and value == original.get(key):
            raise IsolationError(f"{key} unchanged")
    if original and set(found) != set(original):
        raise IsolationError("variant keys differ between source and copy")
    return found


def read_user_dir_values(project_file: Path) -> dict[str, str]:
    values = {}
    for line in project_file.read_text(encoding="utf-8").splitlines():
        match = KEY_RE.match(line)
        if match:
            values[match.group(1)] = match.group(2)
    return values


def expected_user_data_dir(values: dict[str, str], platform: str | None = None, env: dict | None = None) -> Path:
    """Where Godot 4 puts a custom user dir on this platform."""
    platform = platform or sys.platform
    env = env if env is not None else os.environ
    if platform.startswith("win"):
        value = values.get(USER_DIR_KEY + ".windows", values[USER_DIR_KEY])
        return Path(env["APPDATA"]) / value
    if platform == "darwin":
        value = values.get(USER_DIR_KEY + ".macos", values[USER_DIR_KEY])
        return Path(env.get("HOME", "~")).expanduser() / "Library" / "Application Support" / value
    value = values[USER_DIR_KEY]
    data_home = env.get("XDG_DATA_HOME") or str(Path(env.get("HOME", "~")).expanduser() / ".local" / "share")
    return Path(data_home) / value


def prepare(dest_parent: Path, source: Path = ROOT, unique: str | None = None) -> dict:
    unique = unique or new_unique_name()
    dest_parent = Path(dest_parent).resolve()
    copy = dest_parent / unique
    if source.resolve() in copy.resolve().parents:
        raise IsolationError("destination must be outside the shared checkout")
    if copy.exists():
        raise IsolationError(f"destination already exists: {copy}")
    dest_parent.mkdir(parents=True, exist_ok=True)
    shutil.copytree(source, copy, ignore=_ignore)
    project = copy / "project.godot"
    original = read_user_dir_values(source / "project.godot")
    text, mapping = rewrite_user_dir(project.read_text(encoding="utf-8"), unique)
    if not mapping:
        raise IsolationError("project.godot has no custom_user_dir_name to isolate")
    project.write_text(text, encoding="utf-8", newline="")
    values = validate_copy(project, unique, original)
    user_dir = expected_user_data_dir(values)
    if user_dir.exists():
        raise IsolationError(f"unique user dir already exists: {user_dir}")
    for leftover in (".godot", "builds"):
        if (copy / leftover).exists():
            raise IsolationError(f"cache leaked into copy: {leftover}")
    return {"copy": str(copy), "unique": unique, "user_dir": str(user_dir), "values": values}


def snapshot_dir(path: Path) -> str:
    """Stable fingerprint of a directory tree (names, sizes, mtimes); '' if absent."""
    if not path.exists():
        return "absent"
    digest = hashlib.sha256()
    for item in sorted(path.rglob("*")):
        if item.is_file():
            stat = item.stat()
            digest.update(f"{item.relative_to(path)}|{stat.st_size}|{stat.st_mtime_ns}".encode())
    return digest.hexdigest()


def real_user_dir(source: Path = ROOT) -> Path:
    return expected_user_data_dir(read_user_dir_values(source / "project.godot"))


def run_godot(godot: str, copy: Path, user_dir: Path, args: list[str], timeout: int, log: Path) -> int:
    env = dict(os.environ, CAMIEL_EXPECT_USER_DIR=str(user_dir))
    with log.open("wb") as handle:
        try:
            proc = subprocess.run([godot, "--headless", "--fixed-fps", "60", "--path", str(copy), *args],
                                  env=env, stdout=handle, stderr=subprocess.STDOUT, timeout=timeout)
        except subprocess.TimeoutExpired:
            return 124
    text = log.read_text(encoding="utf-8", errors="replace")
    if proc.returncode == 0 and any(p in text for p in ERROR_PATTERNS):
        return 1
    return proc.returncode


def run(copy: Path, godot: str, log_dir: Path, only: str = "probe_language_*.gd", include_existing: bool = True) -> dict:
    copy = Path(copy).resolve()
    project = copy / "project.godot"
    values = read_user_dir_values(project)
    unique = values[USER_DIR_KEY].rsplit("/", 1)[-1]
    validate_copy(project, unique)
    user_dir = expected_user_data_dir(values)
    real = real_user_dir()
    if user_dir == real:
        raise IsolationError("copy points at the real user directory")
    before = snapshot_dir(real)
    log_dir.mkdir(parents=True, exist_ok=True)
    results = {}
    results["import"] = run_godot(godot, copy, user_dir, ["--import"], 900, log_dir / "import.log")
    if results["import"] != 0:
        return {"results": results, "real_unchanged": snapshot_dir(real) == before}
    # First probe: stop everything on a directory mismatch.
    results["probe_language_user_dir.gd"] = run_godot(godot, copy, user_dir, ["--script", "res://scripts/tools/probe_language_user_dir.gd"], 120, log_dir / "user_dir.log")
    if results["probe_language_user_dir.gd"] != 0:
        return {"results": results, "real_unchanged": snapshot_dir(real) == before, "aborted": "user dir mismatch"}
    probes = sorted(p.name for p in (copy / "scripts/tools").glob("probe_*.gd"))
    for name in probes:
        if name == "probe_language_user_dir.gd":
            continue
        if not include_existing and not fnmatch.fnmatch(name, only):
            continue
        results[name] = run_godot(godot, copy, user_dir, ["--script", f"res://scripts/tools/{name}"], 300, log_dir / f"{name}.log")
    return {"results": results, "real_unchanged": snapshot_dir(real) == before,
            "all_passed": all(code == 0 for code in results.values())}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    p = sub.add_parser("prepare")
    p.add_argument("dest_parent", type=Path)
    r = sub.add_parser("run")
    r.add_argument("copy", type=Path)
    r.add_argument("--godot", required=True)
    r.add_argument("--logs", type=Path, default=None)
    r.add_argument("--only", default="probe_language_*.gd")
    r.add_argument("--language-only", action="store_true")
    args = parser.parse_args()
    if args.command == "prepare":
        print(json.dumps(prepare(args.dest_parent), indent=2))
        return 0
    logs = args.logs or args.copy.parent / (args.copy.name + "-logs")
    report = run(args.copy, args.godot, logs, args.only, include_existing=not args.language_only)
    print(json.dumps(report, indent=2))
    return 0 if report.get("all_passed") and report.get("real_unchanged") else 1


if __name__ == "__main__":
    sys.exit(main())
