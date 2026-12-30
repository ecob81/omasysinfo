#!/usr/bin/env python3
"""End-to-end tests for the omasysinfo sampler CLI.

Run:  python3 tests/test_sampler.py     (no dependencies)
  or: pytest tests/                      (also works)

The tests invoke bin/omasysinfo the way the shell plugin does and check the
JSON contract the QML side relies on. Assertions are deliberately loose where
hardware varies (CI has no GPU/extra sensors): shape and required keys are checked,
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
    for key in ("cpu", "ram", "gpu", "disks", "sensors",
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
        assert "max" not in s, "sensor %s exposes sampler max" % s["key"]
    for p in doc["procs"]:
        assert isinstance(p["pid"], int) and isinstance(p["name"], str)
    for d in doc["disks"]:
        assert isinstance(d["mount"], str) and isinstance(d["used_frac"], num)
        # Disk temp carries the hwmon sensor key the QML checks against the
        # Sensors-tab checkboxes (empty string when the disk has no temp).
        assert isinstance(d.get("temp_key", ""), str)


def test_sample_second_tick():
    # Delta-based fields (per-proc CPU%) need two samples; just prove the
    # second run also produces a valid document.
    run([], timeout=120)
    r = run([], timeout=120)
    assert r.returncode == 0, r.stderr[-500:]
    doc = json.loads(r.stdout)
    assert "procs" in doc and len(doc["procs"]) > 0


def _sampler_module():
    """The sampler as an importable module (it has no .py extension)."""
    import importlib.machinery
    import importlib.util
    loader = importlib.machinery.SourceFileLoader("omasysinfo_sampler", CLI)
    spec = importlib.util.spec_from_loader(loader.name, loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


def _gpu_fan_sensors(mod, gpu_row):
    """The gpu.fan* sensors for a fake NVIDIA row, whatever the test machine."""
    mod.hwmon_dir = lambda name: None
    out = mod.build_sensors(None, None, None, {}, gpu_row, {}, [], None, None)
    return [s for s in out if s["key"].startswith("gpu.fan")]


def test_gpu_fans_one_sensor_per_fan():
    # A dual-fan card: NVML reports both fans. gpu.fan stays the first fan
    # (saved ranges and bindings keep their key); the second gets gpu.fan2.
    mod = _sampler_module()
    fans = _gpu_fan_sensors(mod, {"busy_pct": 5, "fan_pct": 40,
                                  "fan_rpms": [1234, 1180]})
    assert [s["key"] for s in fans] == ["gpu.fan", "gpu.fan2", "gpu.fan_pct"]
    assert [s["value"] for s in fans[:2]] == [1234, 1180]
    assert [s["name"] for s in fans[:2]] == ["GPU fan 1 RPM", "GPU fan 2 RPM"]


def test_gpu_fans_single_fan_unchanged():
    mod = _sampler_module()
    fans = _gpu_fan_sensors(mod, {"fan_pct": 40, "fan_rpms": [900]})
    assert [(s["key"], s["name"], s["value"]) for s in fans] == [
        ("gpu.fan", "GPU fan RPM", 900), ("gpu.fan_pct", "GPU fan %", 40)]
    # No RPM API (older driver): the percentage is still the gpu.fan sensor.
    fans = _gpu_fan_sensors(mod, {"fan_pct": 40, "fan_rpms": None})
    assert [(s["key"], s["name"], s["value"]) for s in fans] == [
        ("gpu.fan", "GPU fan %", 40)]


def test_gpu_fans_per_fan_percentage():
    mod = _sampler_module()
    # NVML's per-fan speed (v2) gives one percentage per fan, numbered like
    # the RPM sensors. gpu.fan_pct keeps the first fan's key.
    fans = _gpu_fan_sensors(mod, {"fan_pct": 40, "fan_rpms": [1234, 1180],
                                  "fan_pcts": [38, 35]})
    assert [(s["key"], s["name"], s["value"]) for s in fans] == [
        ("gpu.fan", "GPU fan 1 RPM", 1234),
        ("gpu.fan2", "GPU fan 2 RPM", 1180),
        ("gpu.fan_pct", "GPU fan 1 %", 38),
        ("gpu.fan_pct2", "GPU fan 2 %", 35)]
    # No per-fan percentages: nvidia-smi's single figure stays as before.
    fans = _gpu_fan_sensors(mod, {"fan_pct": 40, "fan_rpms": [1234, 1180],
                                  "fan_pcts": None})
    assert [s["key"] for s in fans] == ["gpu.fan", "gpu.fan2", "gpu.fan_pct"]
    assert fans[2]["name"] == "GPU fan %"
    # A single-fan card keeps the unnumbered labels.
    fans = _gpu_fan_sensors(mod, {"fan_pct": 40, "fan_rpms": [900],
                                  "fan_pcts": [40]})
    assert [(s["key"], s["name"], s["value"]) for s in fans] == [
        ("gpu.fan", "GPU fan RPM", 900), ("gpu.fan_pct", "GPU fan %", 40)]


def test_gpu_fans_fan_slot_defaults():
    # The Extra Sensors fan slots take the machine's fans in channel order —
    # board headers first, GPU fans last — with neutral "Fan N" names.
    mod = _sampler_module()

    def sensors(fan_keys):
        names = {"gpu.fan": "GPU fan 1 RPM", "gpu.fan2": "GPU fan 2 RPM"}
        return [{"key": k, "kind": "fan",
                 "category": "GPU" if k.startswith("gpu.") else "Extra Sensors",
                 "name": names.get(k, k)} for k in fan_keys]

    board = ["hwmon.x.fan1", "hwmon.x.fan2", "hwmon.x.fan3", "gpu.fan", "gpu.fan2"]
    d = mod.build_defaults(sensors(board), [], None, {})
    assert [d[f"extra-sensor-{i + 6}"]["key"] for i in range(1, 6)] == [
        "hwmon.x.fan1", "hwmon.x.fan2", "hwmon.x.fan3", "gpu.fan", "gpu.fan2"]
    assert d["extra-sensor-10"]["name"] == "Sensor 10"
    assert d["extra-sensor-11"]["name"] == "Sensor 11"
    # A fifth board header also gets a slot; a missing sixth is left empty.
    board = ["hwmon.x.fan1", "hwmon.x.fan2", "hwmon.x.fan3", "hwmon.x.fan4",
             "hwmon.x.fan5", "gpu.fan", "gpu.fan2"]
    d = mod.build_defaults(sensors(board), [], None, {})
    assert [d[f"extra-sensor-{i + 6}"]["key"] for i in range(1, 6)] == [
        "hwmon.x.fan1", "hwmon.x.fan2", "hwmon.x.fan3", "hwmon.x.fan4",
        "hwmon.x.fan5"]
    # Two headers: the GPU's two fans fill the remaining slots.
    board = ["hwmon.x.fan1", "hwmon.x.fan2", "gpu.fan", "gpu.fan2"]
    d = mod.build_defaults(sensors(board), [], None, {})
    assert [(d[f"extra-sensor-{i + 6}"]["key"],
             d[f"extra-sensor-{i + 6}"]["name"]) for i in (3, 4)] == [
        ("gpu.fan", "Sensor 9"), ("gpu.fan2", "Sensor 10")]
    assert d["extra-sensor-11"]["key"] == ""


def test_disk_temp_sensors_and_defaults():
    # C2: every disk with a temperature gets a synthetic disk:<mount>:temp
    # catalog sensor (kind temp) and a matching default binding, so the card's
    # temp readout has a Ranges row, colour picker and range fade. Disks
    # without a temp get neither.
    mod = _sampler_module()

    def row(label, mount, temp):
        return {"label": label, "mount": mount, "dev": "/dev/null",
                "fstype": "btrfs", "used": "1G", "size": "2G",
                "used_frac": 0.5, "read_mbs": None, "write_mbs": None,
                "temp_c": temp, "temp_key": ""}

    rows = [row("System", "/", 42), row("Data", "/mnt/data", None)]
    out = mod.build_sensors(None, None, None, {}, {}, {}, rows, None, None)
    keys = [s["key"] for s in out if s["key"].startswith("disk:")]
    assert "disk:/:temp" in keys
    assert "disk:/mnt/data:temp" not in keys
    t = [s for s in out if s["key"] == "disk:/:temp"][0]
    assert t["kind"] == "temp" and t["category"] == "Disks"
    assert t["value"] == 42 and t["display"] == "42°" and t["text"] == "42°C"
    assert t["name"] == "System temp °C" and t["short"] == "System T"
    d = mod.build_defaults(out, rows, None, {})
    assert d["disk:/:temp"] == {"key": "disk:/:temp", "name": "System"}
    assert "disk:/mnt/data:temp" not in d


def test_gpu_partial_flag():
    # P10: _proc_gpu records pids whose fd/fdinfo reads were blocked by
    # permissions (hidepid / other users' processes) in PROC_GPU_PARTIAL,
    # and the doc exposes it as gpu_partial. Process-exit races (ENOENT)
    # must NOT set the flag — they are normal, not a permissions problem.
    mod = _sampler_module()
    mod.PROC_GPU_PARTIAL.clear()
    real_scandir = os.scandir

    def fake_scandir(path):
        if path == "/proc/424242/fd":
            raise PermissionError(13, "Permission denied")
        return real_scandir(path)

    os.scandir = fake_scandir  # type: ignore[assignment]
    try:
        assert mod._proc_gpu(424242) == (0, 0)
        assert mod.PROC_GPU_PARTIAL == [424242]
        # A vanished process raises FileNotFoundError (an OSError, not a
        # PermissionError) and must stay unrecorded.
        mod.PROC_GPU_PARTIAL.clear()
        assert mod._proc_gpu(999999999) == (0, 0)
        assert mod.PROC_GPU_PARTIAL == []
    finally:
        os.scandir = real_scandir
        mod.PROC_GPU_PARTIAL.clear()
    # Doc contract: the key is always present and a plain bool.
    r = run([], timeout=120)
    assert r.returncode == 0, r.stderr[-500:]
    doc = json.loads(r.stdout)
    assert isinstance(doc.get("gpu_partial"), bool)


def test_hwmon_chip_keys_stable_identity():
    # P8: duplicate chip names get #2/#3 suffixes in stable device order
    # (hwmon_identity), not hwmon-number order — kernel enumeration can
    # reorder hwmon* across boots, and saved settings key on the suffixed
    # chip_key, so hwmon order would silently re-bind a pick to a different
    # physical chip after a reboot.
    mod = _sampler_module()

    class FakeGlob:
        def glob(self, pattern):
            # Names that do not exist on the test machine, so
            # os.path.realpath() inside hwmon_chip_keys() is identity.
            return ["/sys/class/hwmon/hwmon91", "/sys/class/hwmon/hwmon90"]

    real_glob, real_read, real_ident = mod.glob, mod.read_str, mod.hwmon_identity
    mod.glob = FakeGlob()  # type: ignore[assignment]
    mod.read_str = lambda p: "nvme" if p.endswith("/name") else None  # type: ignore[assignment]
    # hwmon91's device sorts AFTER hwmon90's, so hwmon90 keeps the
    # unsuffixed key even though hwmon91 enumerates first.
    mod.hwmon_identity = lambda d: "/dev/nvme" + d[-1]  # type: ignore[assignment]
    try:
        keys = mod.hwmon_chip_keys()
    finally:
        mod.glob = real_glob  # type: ignore[assignment]
        mod.read_str = real_read  # type: ignore[assignment]
        mod.hwmon_identity = real_ident  # type: ignore[assignment]
    assert keys["/sys/class/hwmon/hwmon90"] == "nvme"
    assert keys["/sys/class/hwmon/hwmon91"] == "nvme#2"


def test_pick_iface_carrier_first():
    # P8: prefer the interface with carrier over pure list order; an
    # unreadable carrier file (virtual interface) just loses the preference.
    mod = _sampler_module()
    carriers = {"wlan0": "0", "wlan1": "1", "eth0": None}
    real_read = mod.read_str
    mod.read_str = lambda p: carriers.get(p.split("/")[-2])  # type: ignore[assignment]
    try:
        assert mod._pick_iface(["wlan0", "wlan1"]) == "wlan1"
        assert mod._pick_iface(["wlan1", "wlan0"]) == "wlan1"
        assert mod._pick_iface(["wlan0"]) == "wlan0"
        # No carrier anywhere: fall back to the first interface (eth0's
        # carrier file is unreadable here, wlan0's is 0 — neither wins).
        assert mod._pick_iface(["eth0", "wlan0"]) == "eth0"
        assert mod._pick_iface([]) == ""
    finally:
        mod.read_str = real_read  # type: ignore[assignment]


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