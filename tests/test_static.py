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
# R10-7: plugin JS gets the same qmllint gate (limited checks — no QML type
# resolution — but enough to catch syntax errors in the shared diagram code).
JS_FILES = sorted(p for p in ROOT.rglob("*.js")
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


def test_alert_behaviour_settings():
    """Red-text / notification toggles: in manifest, gated in Panel, toggled in Ranges tab."""
    manifest = json.loads((ROOT / "manifest.json").read_text())
    schema = {s["key"]: s for s in manifest["barWidget"]["schema"]}
    for key in ("alertRedText", "alertNotify", "alertNotifyPersistent"):
        assert key in schema, key
        assert schema[key]["type"] == "bool", key
        assert key in manifest["barWidget"]["defaults"], key
    panel = (ROOT / "Panel.qml").read_text()
    assert 'setting("alertRedText", true)' in panel
    assert 'setting("alertNotify", true)' in panel
    assert 'setting("alertNotifyPersistent", true)' in panel
    assert "if (!root.alertNotify) return" in panel
    assert panel.count("active: root.alertAny && root.alertRedText") == 2
    assert '"-t", root.alertNotifyPersistent ? "0" : "5000"' in panel
    alerts = (ROOT / "settings" / "AlertsTab.qml").read_text()
    for label in ("Red bar text during alerts",
                  "Desktop notifications",
                  "Notifications stay until dismissed"):
        assert label in alerts, label


def test_ranges_use_fixed_defaults_not_sampler_max():
    # Range defaults come from the fixed per-kind table; nothing reads the
    # sampler's old per-sensor max field.
    panel = (ROOT / "Panel.qml").read_text()
    assert "defaultRangeMaxByKind" in panel
    assert not re.search(r"\bs\.max\b", panel), \
        "Panel.qml still reads the sampler max"


def test_unified_alarm_colour():
    # One alarm colour drives everything alarm-ish (user decision
    # 2026-12-28): the GraphHot role is gone; the default range stops end
    # in palUrgent and both bar alert blends set activeColor to it so the
    # alarm colour overrides the gradual value colour and the shell's
    # bar.urgent default. Icons keep category colours (explicit font tags
    # beat the blend). The 2026-12-29 redline removal took the hardcoded
    # alarm red out of the graph line and the unmapped readout fade —
    # mapped sensors follow their (configurable) range colours instead.
    panel = (ROOT / "Panel.qml").read_text()
    theme = (ROOT / "appearance" / "AppearanceTheme.js").read_text()
    assert "palGraphHot" not in panel, \
        "palGraphHot still referenced — alarm colour is not unified"
    assert "GraphHot" not in theme, "GraphHot role still in the theme"
    assert "root.palUsageWarn, root.palUrgent, root.palUrgent" in panel, \
        "default range stops still end in the alarm colour"
    assert "pos: 0.62" not in panel, \
        "the graph redline hold is gone"
    assert "{ pos: 1, color: root.palUrgent }" not in panel, \
        "the graph redline top stop is gone"
    assert panel.count("activeColor: root.palUrgent") == 2, \
        "chip and value segment must both blend alerts to the alarm colour"
    assert 'label: "Alarm red (alerts, heat)"' in theme, \
        "Urgent row is not labelled as the alarm colour (redline removed)"
    # The alert red-out gating stays behind the user's toggle.
    assert panel.count("active: root.alertAny && root.alertRedText") == 2


def test_disabled_sensors_hidden_everywhere():
    # Unticked Sensors-tab sensors must disappear from every surface, not
    # just the main-window rows: boundKey() filters them centrally, Ranges
    # rows skip them, the Case diagrams hide their readouts, alerts ignore
    # them, and non-target summary/disk fields follow their sensor.
    panel = (ROOT / "Panel.qml").read_text()
    m = re.search(r"function boundKey\(target\) \{.*?\n  \}", panel, re.S)
    assert m and "sensorEnabled" in m.group(0), \
        "boundKey() does not honour sensorEnabled"
    assert "function rawBoundKey(target)" in panel
    assert "function targetSensorDisabled(target)" in panel
    assert panel.count("!root.sensorEnabled(k)") >= 2, \
        "Ranges rows/groups do not skip disabled sensors"
    assert "if (!root.sensorEnabled(fk)) continue" in panel, \
        "fan alerts do not skip disabled sensors"
    assert 'sensorEnabled("cpu.freq")' in panel
    assert 'sensorEnabled("gpu.sclk")' in panel
    assert 'sensorEnabled("vram.mclk")' in panel
    assert "diskTempVisible" in panel and "temp_key" in panel
    # Dashboard section headers disappear when all their targets are hidden.
    for helper in ("sectionHasVisibleTarget", "cpuSectionVisible",
                   "ramSectionVisible", "gpuSectionVisible",
                   "vramSectionVisible", "wifiSectionVisible",
                   "extraSensorsVisible", "disksSectionVisible"):
        assert helper in panel, helper + " missing"
    assert panel.count("root.windowSectionEnabled(\"CPU\")") == 2, \
        "CPU section still renders with all targets hidden"
    for helper in ("cpuSectionVisible", "ramSectionVisible",
                   "gpuSectionVisible", "vramSectionVisible",
                   "wifiSectionVisible"):
        assert "root.mainTab === 0 && root." + helper + "()" in panel, \
            helper + " not used for section visibility"
    assert "root.cpuSectionVisible() || root.ramSectionVisible()" in panel
    assert "root.gpuSectionVisible() || root.vramSectionVisible()" in panel
    helpers = (ROOT / "DiagramHelpers.js").read_text()
    sel = re.search(r"function selSensor\(host, target\) \{.*?\n\}", helpers, re.S)
    assert sel and "sensorEnabled" in sel.group(0), \
        "Case diagram pick-your-own channels ignore disabled sensors"
    for name in ("CaseDiagram.qml", "CaseDiagramRidge.qml"):
        qml = (ROOT / name).read_text()
        assert "targetSensorDisabled" in qml, \
            name + " falls back to raw readings for disabled sensors"
        assert "tempVisible" in qml, \
            name + " still draws disabled CPU/GPU thermometers"


def test_colour_and_alarms_use_default_ranges():
    # Colour fading (dashboard, bar, graphs, Case diagrams) and temperature
    # alerts fall back to the fixed per-kind default ranges when no manual
    # range is saved, not to hardcoded per-element windows or "never alert".
    panel = (ROOT / "Panel.qml").read_text()
    assert "root.rangeOf(key) || root.defaultRangeOf(key)" in panel, \
        "paintGraph does not fall back to default ranges"
    assert "root.rangeOf(extraKey) || root.defaultRangeOf(extraKey)" in panel, \
        "graph overlay/negative series does not fall back to default ranges"
    assert "root.rangeOf(extraKey2) || root.defaultRangeOf(extraKey2)" in panel, \
        "graph second overlay does not fall back to default ranges"
    alerts = re.search(r"function checkAlerts\(\) \{.*?\n  \}", panel, re.S)
    assert alerts and "root.defaultMaxForSensor(bs)" in alerts.group(0), \
        "temperature alerts ignore default ranges"
    body = alerts.group(0)
    assert "if (!root.windowTargetEnabled(target)) continue" in body, \
        "hidden temperature targets still alert"
    assert 'if (bs && bs.kind !== "temp") continue' in body, \
        "non-temperature sensors bound to temp targets still alert as °C"
    assert "saved max only" not in panel and "no explicit max never alerts" not in panel
    helpers = (ROOT / "DiagramHelpers.js").read_text()
    for fn in ("rangeSpin", "rangeStyle"):
        m = re.search(r"function " + fn + r"\(.*?\n\}", helpers, re.S)
        assert m and "defaultRangeOf" in m.group(0), \
            "Case diagram " + fn + " ignores default ranges"
    # Regression (2026-12-29): the diagram's colour fades were dead — fadeColor
    # was called without section/key and returned the flat base colour.
    assert "host.fadeColor(base, value, rng, section, key, dbands)" in helpers
    assert "host.fadeColor(base, value, { min: defLo, max: defHi }, section, key, dbands)" in helpers
    # The diagram fades use their own band positions (diagramGradientBands).
    assert "function gradientColor(base, stops, frac, bands)" in panel
    assert "function setDiagramGradientBands(b1, b2, b3)" in panel
    assert 'setting("diagramGradientBands", [])' in panel
    rtab = (ROOT / "settings" / "RangesTab.qml").read_text()
    assert "function commitDiagramBands()" in rtab
    assert "dbandF1" in rtab and "host.diagramGradientBands[0]" in rtab


def test_hidden_and_kind_mismatched_sources_never_leak():
    # Same class of bug as the GPU2 alarm: semantic channels (temperature °C,
    # fan RPM) must only accept sensors of that kind, and hidden/disabled
    # sensors/targets must not feed diagrams, colours, alert names or the
    # disk/RAM alarms.
    panel = (ROOT / "Panel.qml").read_text()
    kind = re.search(r"function targetSensorKind\(target\) \{.*?\n  \}", panel, re.S)
    assert kind, "targetSensorKind() missing"
    body = kind.group(0)
    for role in ("cpu-temp", "extra-sensor-", "gpu-fan-1", "exhaust-fan"):
        assert role in body, "targetSensorKind misses " + role
    assert 'return "temp"' in body and 'return "fan"' in body

    alerts = re.search(r"function checkAlerts\(\) \{.*?\n  \}", panel, re.S)
    assert alerts
    abody = alerts.group(0)
    # Disk and RAM usage alarms follow their visible/enabled bound sensors.
    assert 'var dtarget = "disk:" + disks[i].mount + ":used"' in abody
    assert "if (!root.windowTargetVisible(dtarget)) continue" in abody
    assert "var f = root.fracOf(ds)" in abody
    assert 'if (root.windowTargetVisible("ram-used"))' in abody
    assert "var rf = root.fracOf(rs)" in abody
    # Fan alert naming skips hidden or wrong-kind targets.
    tfs = re.search(r"function targetForSensor\(key\) \{.*?\n  \}", panel, re.S)
    assert tfs and "if (!root.windowTargetVisible(tid)) continue" in tfs.group(0)
    assert "if (s && want && s.kind !== want) continue" in tfs.group(0)
    # Bar target colour lookup ignores hidden dashboard targets.
    ks = re.search(r"function keyStatColor\(key\) \{.*?\n  \}", panel, re.S)
    assert ks and "if (!root.windowTargetVisible(targets[i].id)) continue" in ks.group(0)

    helpers = (ROOT / "DiagramHelpers.js").read_text()
    assert "function targetKindMismatch(host, target)" in helpers
    sel = re.search(r"function selSensor\(host, target\) \{.*?\n\}", helpers, re.S)
    assert sel and "targetKindMismatch(host, target)" in sel.group(0), \
        "Case selSensor accepts wrong-kind sensors"
    for fn in ("rangeSpin", "rangeStyle"):
        m = re.search(r"function " + fn + r"\(.*?\n\}", helpers, re.S)
        assert m and "targetKindMismatch(host, target)" in m.group(0), \
            "Case " + fn + " uses a wrong-kind sensor's range/colour"

    for name in ("CaseDiagram.qml", "CaseDiagramRidge.qml"):
        qml = (ROOT / name).read_text()
        assert qml.count("targetKindMismatch") >= 3, \
            name + " still renders wrong-kind sensors as °C/RPM"


def test_disk_temp_has_own_sensor_key():
    # C2: the disk card's temp readout is fed by the synthetic
    # disk:<mount>:temp sensor (sampler catalog + Window target), so it gets
    # the Ranges row, colour picker and range fade instead of the inline
    # fadeColor against the NVMe hwmon key.
    panel = (ROOT / "Panel.qml").read_text()
    assert 'root.statColor("disk:" + modelData.mount + ":temp"' in panel, \
        "disk temp text does not use the synthetic sensor's statColor"
    assert "root.defaultRangeOf(live.temp_key)" not in panel, \
        "disk temp text still fades on the NVMe hwmon key"
    assert 'base + ":temp"' in panel, \
        "windowTargets does not offer a disk temp target"
    assert 'return root.windowTargetVisible("disk:" + mount + ":temp")' in panel, \
        "diskTempVisible ignores the temp target's Window-tab toggle"


def test_appearance_roles_independent_per_sensor():
    # Each dashboard element gets its own role; no role may be shared across
    # different sensor types (e.g. disk used space must not follow CPU load).
    theme = (ROOT / "appearance/AppearanceTheme.js").read_text()
    roles_block = re.search(r"var ROLES = \[(.*?)\n\]", theme, re.S).group(1)
    role_ids = re.findall(r'\{\s*id:\s*"([A-Za-z0-9]+)"', roles_block)
    assert role_ids, "ROLES not found"
    assert len(role_ids) == len(set(role_ids)), "duplicate role ids"

    panel = (ROOT / "Panel.qml").read_text()
    props = re.findall(r'readonly property color (pal\w+):\s*root\.palColor\("(\w+)"', panel)
    # WifiGraphBg intentionally layers on GraphBg instead of calling
    # palColor, so an unset pick follows the shared Graph background.
    assert set(r for _, r in props) | {"WifiGraphBg"} == set(role_ids), \
        "role/pal property mismatch"
    assert len(props) + 1 == len(role_ids), "one pal property per role"
    assert "root.appearanceOverrides.WifiGraphBg" in panel and "root.palGraphBg" in panel

    all_qml = panel + (ROOT / "ProcTable.qml").read_text()
    for prop, rid in props:
        assert re.search(r'case "' + rid + r'":', theme), rid + " missing theme derivation"
        assert re.search(r'\b' + rid + r':\s*"#', theme), rid + " missing grey value"
        assert len(re.findall(r'\b' + prop + r'\b', all_qml)) >= 2, prop + " declared but unused"

    # targetBaseColor maps every sensor target to its own role.
    base = re.search(r"function targetBaseColor\(target\) \{.*?\n  \}", panel, re.S).group(0)
    for target, prop in (
        ("cpu-usage", "palCpuPct"), ("cpu-temp", "palCpuTemp"),
        ("cpu-power", "palCpuPower"), ("ram-used", "palRamUsed"),
        ("ram-temp", "palRamTemp"), ("ram-psi", "palRamPsi"),
        ("gpu-busy", "palGpuPct"), ("gpu-temp", "palGpuTemp"),
        ("gpu-power", "palGpuPower"), ("vram-used", "palVramBar"),
        ("vram-temp", "palVramTemp"), ("vram-tj", "palTjOrange"),
        ("wifi-temp", "palWifiTemp"), ("wifi-down", "palWifiDown"),
        ("wifi-up", "palWifiUp"),
    ):
        assert re.search(r'case "' + re.escape(target) + r'":\s*return root\.' + prop, base), \
            "targetBaseColor %s is not %s" % (target, prop)
    assert "if (/^disk:.*:used$/.test(target)) return root.palDiskBar" in base
    assert "if (/^disk:.*:temp$/.test(target)) return root.palDiskTemp" in base
    assert "if (/^disk:.*:read$/.test(target)) return root.palDiskRead" in base
    assert "if (/^disk:.*:write$/.test(target)) return root.palDiskWrite" in base

    # Disk used readout/bar follows DiskBar, never the CPU load graph role.
    disk_fn = re.search(r"function diskStatColor\(target\) \{.*?\n  \}", panel, re.S).group(0)
    assert "palDiskBar" in disk_fn and "palLoadGraph" not in disk_fn
    assert "startColor: root.palDiskBar" in panel
    # Per-core sparklines are one Repeater delegate since B6 — index-based.
    assert "root.coreStatColor(index, root.palCpuPct)" in panel

    # Temperature readouts use their own per-sensor role.
    for target, prop in (
        ("cpu-temp", "palCpuTemp"), ("ram-temp", "palRamTemp"),
        ("gpu-temp", "palGpuTemp"), ("vram-temp", "palVramTemp"),
        ("wifi-temp", "palWifiTemp"),
    ):
        assert 'root.statColor("%s", root.%s)' % (target, prop) in panel, target
    assert "palTemp" not in re.findall(r'readonly property color (pal\w+)', panel)
    assert "root.palExtraTemp" in panel and "root.palDiskTemp" in panel

    # Usage-zone colour keeps each bar's own base; shared warning/urgent only
    # apply at the threshold.
    assert "function levelColor(baseColor, frac)" in panel
    for call in ("root.levelColor(root.palRamUsed,",
                 "root.levelColor(root.palSwapUsed,",
                 "root.levelColor(root.palDiskBar,",
                 "root.levelColor(root.palAiBar,"):
        assert call in panel, call
    assert "root.levelColor(modelData.percent)" not in panel

    # AI and process-table elements use their own roles, WiFi graph its own bg.
    assert "color: root.palAiVram" in panel
    # bgFill is a GraphCanvas instance override since the B6 extraction.
    assert "bgFill: root.palWifiGraphBg" in panel
    proc = (ROOT / "ProcTable.qml").read_text()
    assert "host.palProcTitle" in proc and "host.palProcHeader" in proc
    assert "host.palExtraTitle" not in proc and "host.palTemp" not in proc

    # Old shared Temp override migrates onto every temperature role.
    migr = re.search(r"function migrateAppearanceOverrides\(\) \{.*?\n  \}", panel, re.S).group(0)
    for rid in ("CpuTemp", "RamTemp", "GpuTemp", "VramTemp", "ExtraTemp", "WifiTemp"):
        assert rid in migr, rid + " missing from Temp override migration"

def test_white_grey_in_theme_dropdown_with_overrides():
    # White / grey is a base palette in the Theme dropdown, and per-role
    # overrides apply on top of it like every other base palette.
    panel = (ROOT / "Panel.qml").read_text()
    pal = re.search(r"function palColor\(role, fallback\) \{.*?\n  \}", panel, re.S).group(0)
    assert pal.index("appearanceOverrides[role]") < pal.index('appearanceMode === "grey"'), \
        "white/grey bypasses colour overrides"
    assert "monoGrey" not in panel, "removed monochrome bypass still referenced"
    tab = (ROOT / "appearance/AppearanceTab.qml").read_text()
    assert 'id: "grey"' not in tab, "White / grey is still a separate palette radio"
    assert 'id: "plugin"' not in tab, "Plugin default is still a separate palette radio"
    assert 'pluginValue' in tab and 'label: "Plugin default (Tokyo Night)"' in tab
    assert 'greyValue' in tab and 'label: "White / grey (monochrome)"' in tab
    assert 'host.setAppearanceMode("plugin")' in tab
    assert 'host.setAppearanceMode("grey")' in tab
    assert "paletteActive" not in tab, "palette radio selection code remains"
    # A2 escape hatch (review2): "Reset colours" must stay visible even when
    # the user's own Accent override hides it — it uses the theme chrome
    # accent, which appearanceOverrides cannot touch.
    assert "Qt.color(host.uiChrome.accent)" in tab
    # A3 (review2): the colour popup shrinks to fit narrow windows instead
    # of clipping; contents follow the popup width.
    picker = (ROOT / "appearance/RangeColorPicker.qml").read_text()
    assert "popup.width = Math.min(fullW, Math.max(winW, 60))" in picker
    assert "width: popup.width - 2 * popup.padding" in picker
    assert "host.appearanceOverrides[id]" in tab and "root.basePalette[id]" in tab
    assert 'opacity: host.appearanceMode === "grey"' not in tab
    assert "Ignored while White / grey" not in tab
    theme = (ROOT / "appearance/AppearanceTheme.js").read_text()
    assert "Per-role overrides still apply on top." in theme
    manifest = json.loads((ROOT / "manifest.json").read_text())
    schema = {s["key"]: s for s in manifest["barWidget"]["schema"]}
    assert "overrides are ignored" not in schema["appearanceMode"]["description"].lower()
    assert "including White / grey" in schema["appearanceOverrides"]["description"]
def test_show_case_diagram_checkbox_lives_in_case_tab():
    popup = (ROOT / "SettingsPopup.qml").read_text()
    window_start = popup.index("settingsTabIndex === 1")
    bar_start = popup.index("settingsTabIndex === 2")
    case_start = popup.index("settingsTabIndex === 5")
    assert window_start < bar_start < case_start
    # Tab bodies live in per-tab files since A3 (settings/); the checkbox
    # must be on the Case tab, not the Window tab.
    window_tab = (ROOT / "settings/WindowTab.qml").read_text()
    case_tab = (ROOT / "settings/CaseTab.qml").read_text()
    assert "showCaseDiagram" not in window_tab, "checkbox still in Window tab"
    assert 'text: "Show case diagram tab (CASE)"' in case_tab
    assert "CASE tab hidden — tick" in case_tab
    assert "in the Window tab" not in case_tab
    manifest = json.loads((ROOT / "manifest.json").read_text())
    schema = {s["key"]: s for s in manifest["barWidget"]["schema"]}
    assert "Case settings tab" in schema["showCaseDiagram"]["description"]
def test_alerts_tab_lives_in_ranges_subtabs():
    # Alerts moved into the Ranges tab as a third sub-tab (2026-12-29):
    # the top-level Alerts tab is gone; RangesTab offers Min/Max /
    # Colours / Alerts sub-tabs and embeds AlertsTab. Colouring controls
    # (gradual checkbox, BANDS, per-section RANGE COLOURS) live on the
    # Colours sub-tab.
    popup = (ROOT / "SettingsPopup.qml").read_text()
    assert '{ id: "alerts", label: "Alerts" }' not in popup
    assert "AlertsTab {" not in popup
    ranges = (ROOT / "settings" / "RangesTab.qml").read_text()
    assert '["Min/Max", "Colours", "Alerts"]' in ranges
    assert 'text: "SENSOR RANGES"' in ranges
    assert "AlertsTab {" in ranges
    # The alerts content lives in AlertsTab.qml, not duplicated inline.
    assert "THRESHOLD ALERTS" not in ranges
    alerts = (ROOT / "settings" / "AlertsTab.qml").read_text()
    assert "THRESHOLD ALERTS" in alerts
    assert "ALERT BEHAVIOUR" in alerts
    # Units sit after the fields, not inside the labels
    for label in ("Disk alert", "RAM alert", "Temp alarm", "Fan alarm"):
        assert f'text: "{label}"' in alerts, label
    assert "Fan alarm (RPM" not in alerts
def test_appearance_single_colour_and_icons():
    # One-colour mode: a single swatch paints every element; per-element
    # icons and the process list text have their own roles; CPU value and
    # graph share one role (LoadGraph is gone).
    panel = (ROOT / "Panel.qml").read_text()
    tab = (ROOT / "appearance/AppearanceTab.qml").read_text()
    theme = (ROOT / "appearance/AppearanceTheme.js").read_text()
    assert "LoadGraph" not in theme and "palLoadGraph" not in panel
    assert 'label: "CPU load value & graphs"' in theme
    assert 'lineColor: root.palCpuPct' in panel
    for icon in ("CpuIcon", "RamIcon", "GpuIcon", "VramIcon", "ExtraIcon",
                 "WifiIcon", "DiskIcon", "AiIcon", "ProcIcon", "CaseIcon"):
        assert 'id: "%s"' % icon in theme
        assert re.search(r'root\.pal%s\b' % icon, panel) or             re.search(r'host\.pal%s\b' % icon, (ROOT / "ProcTable.qml").read_text()), icon
    proc = (ROOT / "ProcTable.qml").read_text()
    # Six plain columns paint rows directly; the three scrollable columns
    # (Program/Command/User) share one delegate in ProcScrollColumn.
    assert proc.count("host.palProcText") == 6, "plain process columns not on ProcText"
    scroll_col = (ROOT / "ProcScrollColumn.qml").read_text()
    assert scroll_col.count("host.palProcText") == 1, "scrollable column rows not on ProcText"
    assert 'palColor("ProcText"' in panel
    # One colour sits between overrides and the base palettes, in both the
    # panel and the tab's hex display.
    assert 'if (root.appearanceSingle !== "" && !AT.SINGLE_SKIP[role])' in panel
    # Structural roles keep their base colour under the one-colour swatch.
    for skip in ("CardBg", "Border", "ChipFill", "GraphBg", "DiskBg", "WifiGraphBg"):
        assert skip in re.search(r'var SINGLE_SKIP = [{].*?\n[}]', theme, re.S).group(0)
    assert panel.index("appearanceOverrides[role]") < panel.index('appearanceSingle !== ""')
    assert "appearanceSingle" in tab and "setAppearanceSingle" in tab
    assert "host.appearanceOverrides[id]\n      || (single ? host.appearanceSingle" in tab
    manifest = json.loads((ROOT / "manifest.json").read_text())
    schema = {s["key"]: s for s in manifest["barWidget"]["schema"]}
    assert schema["appearanceSingle"]["type"] == "string"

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
    lint_files = QML_FILES + JS_FILES
    r = subprocess.run([qmllint] + [str(p) for p in lint_files],
                       capture_output=True, text=True, timeout=300)
    syntax = [ln for ln in (r.stdout + r.stderr).splitlines()
              if "[syntax]" in ln]
    assert not syntax, \
        "qmllint syntax errors:\n" + "\n".join(syntax[:20])


def test_generic_extra_sensor_slots():
    # The Extra Sensors section is one generic pool: up to six slots per row
    # (row 1 = extra-sensor-1..6, row 2 = extra-sensor-7..12), any sensor kind
    # bindable to any slot. The old kind-coded slots migrate onto it without
    # losing bindings: extra-temp-N -> extra-sensor-N, extra-fan-N ->
    # extra-sensor-(N+6) — the same visual positions as before.
    panel = (ROOT / "Panel.qml").read_text()
    assert "function genericSlotId(id)" in panel
    assert 'return "extra-sensor-" + m[1]' in panel
    assert "parseInt(m[1], 10) + 6" in panel
    for i in range(1, 13):
        assert '"extra-sensor-%d"' % i in panel, "slot %d not listed" % i
    # The dashboard renders the slots as two Repeater rows of six.
    assert panel.count("model: 6") >= 2
    # The Montech diagram keeps its fixed positions on the generic ids.
    case = (ROOT / "CaseDiagram.qml").read_text()
    assert "extra-temp-" not in case and "extra-fan-" not in case
    for slot in ("extra-sensor-1", "extra-sensor-7", "extra-sensor-10"):
        assert slot in case, "diagram lost " + slot


def test_range_gradients():
    # Per-section range gradient: 4 bands (base 0-70 %, then three
    # configurable stops across 70-80 / 80-90 / 90-100 %), selectors in the
    # Ranges tab, and readouts + graphs + usage bars all follow it.
    panel = (ROOT / "Panel.qml").read_text()
    assert "function sectionStops(section)" in panel
    assert "function gradientColor(base, stops, frac, bands)" in panel
    assert "function targetSection(target)" in panel
    assert "function keySection(key)" in panel
    assert "function setRangeGradientStop(section, idx, hex)" not in panel  # per-section base row removed 2026-12-29
    assert 'readonly property var rangeGradientStops: stopsFrom(setting("rangeGradientStops", {}))' in panel
    assert "function stopsFrom(v)" in panel
    # band-driven interpolation: positions come from rangeGradientBands
    grad = re.search(r"function gradientColor\(base, stops, frac, bands\) \{.*?\n  \}", panel, re.S).group(0)
    assert "root.rangeGradientBands" in grad
    # theme defaults: amber then alarm red twice
    stops_fn = re.search(r"function sectionStops\(section\) \{.*?\n  \}", panel, re.S).group(0)
    assert "root.palUsageWarn, root.palUrgent, root.palUrgent" in stops_fn
    # fadeColor takes a section + sensor key and delegates to the gradient
    # with the sensor's own stops (per-stop fallthrough to the section's)
    fade = re.search(r"function fadeColor\(base, val, rng, section, key, bands\) \{.*?\n  \}", panel, re.S).group(0)
    assert "root.gradientColor(base, root.sensorStopsFor(key, section), frac, bands)" in fade
    assert "root.targetSection(target)" in panel  # statColor wiring
    assert 'root.fadeColor(baseColor, cp[i], rng, "CPU", key)' in panel  # per-core
    # graphs: heat fade uses the sensor's own stops (falling back to the
    # section's) when mapped. Delegates whose
    # resolved key keySection can't map (WiFi net:<iface>, extra-sensor temp
    # slots, k10temp CPU temp) declare `section`; paintGraph prefers it.
    assert "var heatSection = canvas.section || root.keySection(key)" in panel
    assert "root.sensorStopsFor(hk, heatSection)" in panel
    # Regression (2026-12-29): the power overlays (cpu/gpu power) colour by
    # their own key + the canvas section's gradient, not a flat overlayColor.
    assert "series(ov, ovMax, root.colourSet(canvas.overlayColor) ? canvas.overlayColor : root.uiUrgent, true, posBase, true, true, ovLo, extraKey)" in panel
    # A5 regression (review2): GraphCanvas colour sentinels are tested with an
    # explicit alpha check (colourSet), never truthiness — opaque black must
    # not fall back, transparent must.
    assert "function colourSet(c)" in panel
    assert "root.colourSet(canvas.bgFill) ? canvas.bgFill : root.palGraphBg" in panel
    assert "root.colourSet(canvas.negLineColor) ? canvas.negLineColor : lineCol" in panel
    assert "root.colourSet(canvas.overlay2Color) ? canvas.overlay2Color : root.uiUrgent" in panel
    # Two-way graphs: the negative direction colours by its own sensor key.
    assert "series(negPts, negMax, negCol, false, negBase, false, true, undefined, extraKey)" in panel
    # C5 regression (2026-12-29): the vram-tj overlay follows the gradient too.
    assert "series(ov2, ov2Max, root.colourSet(canvas.overlay2Color) ? canvas.overlay2Color : root.uiUrgent, true, posBase, true, true, ov2Lo, extraKey2)" in panel
    # C4 regression (2026-12-29): disk rate readouts + bar values fade through
    # statColor like every other sensor (were flat palDiskRead/palDiskWrite).
    assert "color: root.statColor(readTarget, root.palDiskRead)" in panel
    assert "color: root.statColor(writeTarget, root.palDiskWrite)" in panel
    assert "return root.statColor(t, root.targetBaseColor(t))" in panel
    assert 'key.indexOf("net") === 0) return "WiFi"' in panel  # WiFi net: keys
    gc = (ROOT / "GraphCanvas.qml").read_text()
    assert 'property string section: ""' in gc
    assert 'section: "Extra Sensors"' in panel  # extra-sensor delegates
    assert 'section: "CPU"' in panel  # cpu-temp delegate (k10temp key)
    # gpu-temp/vram-temp resolve to hwmon.amdgpu.* keys that keySection()
    # can't map, so their delegates declare the section explicitly.
    assert 'key: root.boundKey("gpu-temp")\n                    section: "GPU"' in panel
    assert 'key: root.boundKey("vram-temp")\n                    section: "VRAM"' in panel
    # Graph lines follow the readout text: gated by the per-sensor gradual
    # tick (gradualOff), not a separate global "red fade" switch. Mapped
    # sensors only (heatSection gate) — the legacy section-less redline was
    # removed 2026-12-29; unmapped keys paint a flat line. The fill reuses
    # the same stops (gStops) so it shifts through the range colours.
    assert "var heatOn = heat && heatSection && !root.gradualOff(hk) && span > 0" in panel
    assert "var gStops = null" in panel  # fill + line share one stop list
    assert "graphRedline" not in panel  # old alarm-red gate removed
    # usage bars follow the section gradients
    bar = (ROOT / "UsageBar.qml").read_text()
    assert "mid2Color" in bar
    assert "position: root.band1;" in bar
    assert "position: root._c1;" in bar
    assert 'midColor: root.sectionStops("RAM")[0]' in panel
    assert 'endColor: root.sectionStops("Disks")[2]' in panel
    # Ranges tab Colours: Min/Max-style layout — the global ALL SECTIONS
    # row, then per section: separator, title, ALL override, and the
    # sensors in a two-column grid (the per-section BASE row and the
    # redundant global ALL row were removed 2026-12-29; the base gradient
    # is set via ALL SECTIONS). Every picker is three bindings into the
    # shared stopValue/stopDefault/commitStop helpers, so the value
    # cascade and the setters live in one place.
    tab = (ROOT / "settings/RangesTab.qml").read_text()
    assert 'import "../appearance"' in tab
    assert "function stopValue(kind, section, key, index)" in tab
    assert "function stopDefault(kind, section, key, index)" in tab
    assert "function commitStop(kind, section, key, index, hex)" in tab
    assert '"secall"' in tab
    assert tab.count("RangeColorPicker {") == 3
    assert "setRangeGradientStop" not in tab
    assert "setAllStops" not in tab
    assert '"ALL SECTIONS"' in tab
    assert "host.setAllRangeGradientStops(index, hex)" in tab
    assert "function setAllRangeGradientStops(idx, hex)" in panel
    # Gradient overrides (2026-12-29): per-stop cascade sensor > section ALL
    # > section stops > theme default; plus the fill-fade toggle.
    assert "function stops3(v)" in panel
    assert "function sensorStopsFor(key, section)" in panel
    assert "host.setSensorStop(key, index, hex)" in tab
    assert "host.setSectionAllStops(section, index, hex)" in tab
    assert "setAllStops" not in panel
    # Fill fade checkbox (2026-12-29): ticks like the rest of the tab, not
    # On/Off button rows. The ramp is gated on fillFade; off keeps the flat
    # band, and it ramps into the range gradient (gStops) so the fill
    # shifts through the stop colours with the value.
    assert "function setFillFade(on)" in panel
    assert 'readonly property bool fillFade: setting("fillFade", false) === true' in panel
    assert "if (root.fillFade && gStops) {" in panel
    assert 'text: "Fill fade"' in tab
    assert "host.setFillFade(!host.fillFade)" in tab
    # Line fade toggle (2026-12-29): gates the LINE's range gradient only —
    # off keeps the line flat while the fill can still show the gradient.
    assert "function setLineFade(on)" in panel
    assert 'readonly property bool lineFade: setting("lineFade", true) === true' in panel
    assert 'text: "Line fade"' in tab
    assert "host.setLineFade(!host.lineFade)" in tab
    assert "if (gStops && root.lineFade) {" in panel
    assert 'text: "RANGE COLOURS"' in tab
    # The old global "Red fade at graph top" checkbox is gone (graph now
    # follows the per-sensor gradual tick).
    assert "Red fade at graph top" not in tab
    # manifest schema entry
    manifest = json.loads((ROOT / "manifest.json").read_text())
    schema = {s["key"]: s for s in manifest["barWidget"]["schema"]}
    assert schema["rangeGradientStops"]["type"] == "object"
    assert schema["sensorStops"]["type"] == "object"
    assert schema["sectionAllStops"]["type"] == "object"
    assert "allStops" not in schema
    assert schema["fillFade"]["type"] == "bool"
    assert schema["lineFade"]["type"] == "bool"
    assert schema["lineFade"]["defaultValue"] is True
    # global configurable band positions
    assert "readonly property var rangeGradientBands:" in panel
    assert "function setRangeGradientBands(b1, b2, b3)" in panel
    grad = re.search(r"function gradientColor\(base, stops, frac, bands\) \{.*?\n  \}", panel, re.S).group(0)
    assert "root.rangeGradientBands" in grad
    # Regression (2026-12-29): ramp denominators are the full width between
    # stop positions; half-band denominators let t reach 2, extrapolating
    # past the stop colours into invalid hex — the black readouts.
    assert "(b3 - b1) / 2" in grad and "(1 - b2) / 2" in grad
    assert "(b3 - b2) / 2" not in grad and "(1 - b3) / 2" not in grad
    assert "root.rangeGradientBands[0] / 100" in panel         # graph heat
    assert "band1: root.rangeGradientBands[0] / 100" in panel  # usage bars
    assert "property real band1: 0.70" in bar
    assert "position: root.band1;" in bar
    assert "function commitBands()" in tab
    # Regression (2026-12-29): the fields committed via host.commitBands() —
    # a TypeError (the function lives on the tab root), so edits never
    # persisted and the usage bars stayed on the default bands.
    assert tab.count("rangesTab.commitBands()") == 3
    assert "host.commitBands()" not in tab
    assert 'text: "BANDS:"' in tab
    assert schema["rangeGradientBands"]["type"] == "number[]"
def test_auto_range_master():
    # Per-sensor Auto ticks replaced by one master switch (autoRangeAll).
    panel = (ROOT / "Panel.qml").read_text()
    assert "readonly property bool autoRangeAll:" in panel
    assert "function setAutoRangeAll(enabled)" in panel
    assert "function setAutoRange(key, on)" not in panel
    assert "setAllAutoRanges" not in panel
    assert "function autoOn(key) {\n    return root.autoRangeAll" in panel
    tab = (ROOT / "settings/RangesTab.qml").read_text()
    assert 'host.setAutoRangeAll(!host.autoRangeAll)' in tab
    assert "Auto-range everything" in tab
    assert 'text: "Auto"' not in tab          # per-row tick gone
    assert "host.setAutoRange(" not in tab   # per-sensor toggle gone
    manifest = json.loads((ROOT / "manifest.json").read_text())
    schema = {s["key"]: s for s in manifest["barWidget"]["schema"]}
    assert schema["autoRangeAll"]["type"] == "bool"
def test_theme_custom():
    # Theme picks overwrite individual colours; custom themes save/re-apply.
    panel = (ROOT / "Panel.qml").read_text()
    assert "readonly property var customThemes:" in panel
    assert "function saveCustomTheme(name)" in panel
    assert "readonly property bool colorsModified:" in panel
    assert "readonly property string effectiveThemeName:" in panel
    sat = re.search(r"function setAppearanceTheme\(t\) \{.*?\n  \}", panel, re.S).group(0)
    assert 'appearanceOverrides: {}, appearanceSingle: ""' in sat   # plain pick overwrites
    assert "ct.overrides" in sat                                     # custom re-applies
    sam = re.search(r"function setAppearanceMode\(m\) \{.*?\n  \}", panel, re.S).group(0)
    assert 'appearanceOverrides: {}, appearanceSingle: ""' in sam
    assert "root.effectiveThemeName" in panel                        # FileView base resolution
    # custom themes capture the base mode (plugin/grey bases are "", not a
    # stale appearanceTheme) and re-apply their own mode on select
    assert 'mode === "omarchy" ? root.appearanceTheme : ""' in panel
    assert 'appearanceMode: String(ct.mode || "omarchy")' in panel
    assert 'String(ct.mode || "omarchy") === "omarchy"' in panel     # effectiveThemeName
    # overwrite confirmation, built-in refusal, rename + delete
    tab = (ROOT / "appearance/AppearanceTab.qml").read_text()
    assert "function isBuiltInThemeName(name)" in panel
    assert "function renameCustomTheme(oldName, newName)" in panel
    assert "function deleteCustomTheme(name)" in panel
    assert 'if (n === "" || root.isBuiltInThemeName(n)) return' in panel  # save guard
    assert "root.trySaveTheme(themeNameField.text)" in tab
    assert '"Overwrite \\"' in tab                                    # overwrite confirm
    assert "host.deleteCustomTheme(root.confirmDelete)" in tab
    assert "host.renameCustomTheme(root.renamingTheme, fieldText)" in tab
    assert "root.commitRename(renameField.text)" in tab
    assert '"MY THEMES"' in tab
    # rename/delete act on the dropdown selection, no per-theme list
    assert "root.selectedCustom" in tab
    assert "model: Object.keys(host.customThemes)" not in tab
    tab = (ROOT / "appearance/AppearanceTab.qml").read_text()
    # two dropdowns: base palette + My Themes; save row always visible in MY THEMES
    assert 'placeholderText: "No saved themes"' in tab
    assert '"Save current colours as:"' in tab
    assert '"MY THEMES"' in tab
    assert "label: \"Custom\"" in tab
    assert "host.saveCustomTheme(" in tab
    manifest = json.loads((ROOT / "manifest.json").read_text())
    schema = {s["key"]: s for s in manifest["barWidget"]["schema"]}
    assert schema["customThemes"]["type"] == "object"
def test_settings_contrast_guard():
    # review2 A2: the settings surfaces must stay operable when a role pick
    # lands almost on the card background. The guard is settings-scoped: the
    # dashboard honours picks as-is, the settings popup/tabs bind the *Safe
    # variants backed by AT.settingsSafeColor (WCAG contrast >= 2:1 against
    # the background, falling back to the un-overridden chrome value, then
    # black/white). Raw overrides stay stored, so swatches show the pick.
    theme = (ROOT / "appearance" / "AppearanceTheme.js").read_text()
    assert "function settingsSafeColor(effective, chromeBase, background)" in theme
    assert "MIN_SETTINGS_CONTRAST = 2.0" in theme
    assert "function contrastRatio(a, b)" in theme
    panel = (ROOT / "Panel.qml").read_text()
    for prop in ("uiForegroundSafe", "uiMutedSafe", "uiAccentSafe", "uiBorderSafe"):
        assert "readonly property color %s: AT.settingsSafeColor(" % prop in panel, prop
    # The dashboard still renders the raw roles (guard is settings-only).
    for prop in ("uiForeground", "uiMuted", "uiAccent", "uiBorder"):
        assert "readonly property color %s:" % prop in panel, prop
    # Settings surfaces bind only the safe variants of the text roles;
    # uiBackground/uiBand stay raw (background is the reference, band is
    # decorative), and the dashboard files keep the raw roles.
    settings_files = [ROOT / "SettingsPopup.qml",
                      ROOT / "appearance" / "AppearanceTab.qml"]
    settings_files += sorted((ROOT / "settings").glob("*.qml"))
    for path in settings_files:
        text = path.read_text()
        stale = re.findall(r"host\.ui(Accent|Muted|Foreground|Border)\b(?!Safe)", text)
        assert not stale, "%s still binds a raw chrome role" % path.name
    # The Appearance tab's escape hatch stays on the immune chrome accent.
    tab = (ROOT / "appearance" / "AppearanceTab.qml").read_text()
    assert "Qt.color(host.uiChrome.accent)" in tab


def test_settings_safe_color_math():
    # The WCAG math behind the guard, executed with node (skipped when node
    # is not installed, like the qmllint gate). AppearanceTheme.js is pure
    # JS — no QML imports — so node can eval it directly.
    node = shutil.which("node")
    if node is None:
        print("  (skipped: node not installed)")
        return
    src = (ROOT / "appearance" / "AppearanceTheme.js").read_text()
    script = src + """
;(function () {
  function near(a, b) { return Math.abs(a - b) < 0.02 }
  if (!near(contrastRatio("#000000", "#ffffff"), 21)) throw new Error("black/white != 21:1")
  if (!near(contrastRatio("#123456", "#123456"), 1)) throw new Error("same colour != 1:1")
  // readable pick passes through untouched
  if (settingsSafeColor("#a9b1d6", "#414868", "#1a1b26") !== "#a9b1d6")
    throw new Error("readable pick was replaced")
  // pick almost on the background falls back to the chrome value
  if (settingsSafeColor("#1a1c27", "#a9b1d6", "#1a1b26") !== "#a9b1d6")
    throw new Error("low-contrast pick did not fall back to chrome")
  // chrome value also unreadable (both near-black on a near-black
  // background): black/white by background luminance
  if (settingsSafeColor("#808080", "#808080", "#808080") !== "#000000")
    throw new Error("light background did not get black fallback")
  if (settingsSafeColor("#1a1a1a", "#1c1c1c", "#101010") !== "#ffffff")
    throw new Error("dark background did not get white fallback")
  // QML colour objects ({r,g,b} 0..1) are accepted too
  if (settingsSafeColor({ r: 10 / 255, g: 11 / 255, b: 26 / 255 }, "#a9b1d6",
                        "#1a1b26") !== "#a9b1d6")
    throw new Error("colour-object input not handled")
})();
"""
    r = subprocess.run([node, "-e", script], capture_output=True, text=True,
                       timeout=60)
    assert r.returncode == 0, "settingsSafeColor math failed: " + (r.stderr or r.stdout)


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