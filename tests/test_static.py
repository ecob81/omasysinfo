#!/usr/bin/env python3
"""Static consistency checks for the plugin's manifest and QML.

Run:  python3 tests/test_static.py     (no dependencies)
  or: pytest tests/

- Every setting("key") read in the plugin QML must exist in manifest.json's
  barWidget.schema, and every schema key must be read somewhere. The only
  exception is the legacy "barSensor" (single-sensor fallback, read in
  Panel.qml's barSensors migration path but never a schema entry).
- Every barWidget.defaults entry must be a declared schema key.
- qmllint must report no syntax-level errors on any plugin QML file.
  Other qmllint warnings (unqualified types, missing properties, var
  hoisting) are advisory: standalone qmllint cannot resolve QuickShell's
  runtime types, so only [syntax] — the class that breaks the widget at
  load — is gated. Skipped entirely when qmllint is not installed.
"""
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SKIP_DIRS = {".git", ".tmp", "old"}
legacy_reads = {"barSensor"}  # read in QML, intentionally not in the schema

# Deployed plugin QML: everything in the repo tree except scratch/legacy dirs.
QML_FILES = sorted(p for p in ROOT.rglob("*.qml")
                   if not SKIP_DIRS & set(p.relative_to(ROOT).parts))


def test_manifest_schema_matches_qml():
    manifest = json.loads((ROOT / "manifest.json").read_text())
    bar = manifest["barWidget"]
    schema = {s["key"] for s in bar["schema"]}
    reads = set()
    for path in QML_FILES:
        reads.update(re.findall(r'setting\(\s*"([A-Za-z0-9_]+)"',
                                path.read_text()))
    missing = sorted(reads - schema - legacy_reads)
    unused = sorted(schema - reads)
    assert not missing, \
        "settings read in QML but absent from manifest schema: %s" % missing
    assert not unused, \
        "manifest schema keys never read in QML: %s" % unused
    extra_defaults = sorted(set(bar["defaults"]) - schema)
    assert not extra_defaults, \
        "barWidget.defaults keys not in schema: %s" % extra_defaults


def find_qmllint():
    for cand in (shutil.which("qmllint"), "/usr/lib/qt6/bin/qmllint"):
        if cand and Path(cand).exists():
            return cand
    return None


def test_qmllint_no_syntax_errors():
    qmllint = find_qmllint()
    if qmllint is None:
        print("  (skipped: qmllint not installed)")
        return
    assert QML_FILES, "no QML files found"
    r = subprocess.run([qmllint] + [str(p) for p in QML_FILES],
                       capture_output=True, text=True, timeout=300)
    syntax = [ln for ln in (r.stdout + r.stderr).splitlines()
              if "[syntax]" in ln]
    assert not syntax, \
        "qmllint syntax errors:\n" + "\n".join(syntax[:20])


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
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()