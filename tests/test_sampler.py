#!/usr/bin/env python3
"""End-to-end tests for the omasysinfo sampler CLI.

Run:  python3 tests/test_sampler.py     (no dependencies)
  or: pytest tests/                      (also works)

The tests invoke bin/omasysinfo the way the shell plugin does and check the
JSON contract the QML side relies on. Assertions are deliberately loose where
hardware varies (CI has no GPU/aquaero): shape and required keys are checked,
not values. Settings tests run with a temporary HOME + XDG_STATE_HOME so they
never touch the real settings file or the state dir.

The settings-export/import CLI subcommands were removed 2026-12-20
together with the import/export UI feature; their tests went with them.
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


def test_sample_types():
    # Types the QML side relies on (values stay hardware-loose).
    r = run([], timeout=120)
    assert r.returncode == 0, r.stderr[-500:]
    doc = json.loads(r.stdout)
    num = (int, float)
    for k in ("usage_pct", "temp_c", "power_w", "freq_ghz"):
        assert k in doc["cpu"], "cpu missing " + k
        v = doc["cpu"][k]
        assert v is None or isinstance(v, num), "cpu.%s: %r" % (k, v)
    assert isinstance(doc["ram"]["total_gib"], num)
    assert isinstance(doc["uptime"], str)
    for s in doc["sensors"]:
        for k in ("key", "name", "short", "category", "kind",
                  "display", "text"):
            assert isinstance(s[k], str), "sensor %s not str: %r" % (k, s[k])
        assert s["value"] is None or isinstance(s["value"], num)
    for p in doc["procs"]:
        assert isinstance(p["pid"], int) and isinstance(p["name"], str)
    for d in doc["disks"]:
        assert isinstance(d["mount"], str) and isinstance(d["used_frac"], num)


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