#!/usr/bin/env python3
"""End-to-end tests for the omasysinfo sampler CLI.

Run:  python3 tests/test_sampler.py     (no dependencies)
  or: pytest tests/                      (also works)

The tests invoke bin/omasysinfo the way the shell plugin does and check the
JSON contract the QML side relies on. Assertions are deliberately loose where
hardware varies (CI has no GPU/aquaero): shape and required keys are checked,
not values. Settings tests run with a temporary HOME + XDG_STATE_HOME so they
never touch the real ~/omasysinfo-settings.json or the state dir.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

CLI = str(Path(__file__).resolve().parent.parent / "bin" / "omasysinfo")
_TMP_DIRS = []


def run(args, timeout=120, env=None):
    return subprocess.run([CLI] + args, capture_output=True, text=True,
                          timeout=timeout, env=env)


def sandbox():
    """Env with HOME/state/cache redirected into a throwaway temp dir."""
    tmp = tempfile.mkdtemp(prefix="omasysinfo-test-")
    _TMP_DIRS.append(tmp)
    env = dict(os.environ)
    env["HOME"] = tmp
    env["XDG_STATE_HOME"] = os.path.join(tmp, ".local", "state")
    env["XDG_CACHE_HOME"] = os.path.join(tmp, ".cache")
    return env, tmp


def test_sample_shape():
    r = run([], timeout=120)
    assert r.returncode == 0, r.stderr[-500:]
    doc = json.loads(r.stdout)
    for key in ("cpu", "ram", "gpu", "disks", "sensors", "aquaero",
                "procs", "uptime"):
        assert key in doc, "missing key: " + key
    cpu = doc["cpu"]
    assert "usage_pct" in cpu and "temp_c" in cpu
    assert doc["ram"]["total_gib"] > 0
    assert isinstance(doc["disks"], list)
    for d in doc["disks"]:
        assert "mount" in d and "used_frac" in d, "disk row missing fields: %r" % d
    assert isinstance(doc["procs"], list) and len(doc["procs"]) > 0
    for p in doc["procs"]:
        assert "pid" in p and "name" in p


def test_sample_second_tick():
    # Delta-based fields (per-proc CPU%) need two samples; just prove the
    # second run also produces a valid document.
    run([], timeout=120)
    r = run([], timeout=120)
    assert r.returncode == 0, r.stderr[-500:]
    doc = json.loads(r.stdout)
    assert "procs" in doc and len(doc["procs"]) > 0


def test_settings_backup_roundtrip():
    env, _ = sandbox()
    payload = json.dumps({"barMode": "Value", "refreshRate": 1})
    r = run(["settings-save", payload], env=env)
    assert r.returncode == 0, r.stderr[-500:]
    r = run(["settings-load"], env=env)
    assert r.returncode == 0, r.stderr[-500:]
    assert json.loads(r.stdout) == json.loads(payload)


def test_settings_export_strips_internal_keys():
    env, tmp = sandbox()
    payload = json.dumps({
        "id": "omasysinfo",
        "meta": {"x": 1},
        "settingsKeys": ["a"],
        "barSensor": "cpu.usage",
        "barMode": "Value",
        "alertTempC": 85,
    })
    r = run(["settings-export", payload], env=env)
    assert r.returncode == 0, r.stderr[-500:]
    path = r.stdout.strip()
    assert path == os.path.join(tmp, "omasysinfo-settings.json"), path
    doc = json.loads(Path(path).read_text())
    assert doc == {"barMode": "Value", "alertTempC": 85}, doc
    r = run(["settings-import"], env=env)
    assert r.returncode == 0, r.stderr[-500:]
    assert json.loads(r.stdout) == doc


def test_settings_import_missing_file():
    env, _ = sandbox()
    r = run(["settings-import"], env=env)
    assert r.returncode == 0
    assert r.stdout.startswith("ERROR:"), r.stdout


def test_settings_import_invalid_file():
    env, tmp = sandbox()
    export = os.path.join(tmp, "omasysinfo-settings.json")
    Path(export).write_text("not json {")
    r = run(["settings-import"], env=env)
    assert r.returncode == 0
    assert "not valid JSON" in r.stdout, r.stdout


def main():
    tests = [(n, f) for n, f in sorted(globals().items())
             if n.startswith("test_") and callable(f)]
    failed = 0
    for name, fn in tests:
        try:
            fn()
            print("PASS %s" % name)
        except Exception as e:
            failed += 1
            print("FAIL %s: %s" % (name, e))
    print("\n%d/%d passed" % (len(tests) - failed, len(tests)))
    for d in _TMP_DIRS:
        shutil.rmtree(d, ignore_errors=True)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()