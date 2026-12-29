# omasysinfo — project map & AI guide

Read this and `AGENTS.md` before exploring. Use `scripts/outline.sh <file>` + `rg -n`
to locate a section, then read only the needed line range. Do not read whole large
files. Line numbers below are approximate anchors as of 2026-12-21 — verify with
`rg -n '// ----' Panel.qml` or `scripts/outline.sh`.

## Files

| Path | Responsibility |
|---|---|
| `Panel.qml` | Root bar widget + dashboard popup (~5,440 lines). Shell layout, tab routing, sensor readouts, settings state, sampler calls, `paintGraph()`. All dashboard graphs are `GraphCanvas` instances. Do not read whole; use the section index below. |
| `GraphCanvas.qml` | Shared graph canvas (B6, 2026-12-28): series bindings (`pts`/`negPts`/`overlayPts`/`overlay2Pts` from `host.hist` + resolved keys), repaint wiring, `paintGraph()` call. Instantiate with `host: root` + resolved buffer keys (`root.boundKey(...)` or literals like `"cpu.core" + index`) — `boundKey()` is not idempotent, so the component never applies it. Override the series bindings per instance when needed (visibility gating, active-key picking). Colour defaults are `transparent` on purpose: `paintGraph`'s `||` fallbacks need them falsy, and opaque black is truthy in QML JS (0xAARRGGBB). |
| `ProcTable.qml` | PROCESSES section, extracted 2026-12-21 (~620 lines): process table, filter field, sort headers, right-click kill menu. Host-property pattern: `property var host: null`, instantiated as `ProcTable { id: procTableSec; host: root }` in Panel.qml; inner ids (`procSec`, `procTable`, `procMenu`…) stay private, panel-facing refs go through `procTableSec.*` (e.g. `filterInput` alias) or `host.*`. The three scrollable columns are `ProcScrollColumn` instances. |
| `ProcScrollColumn.qml` | Shared scrollable process-table column (Program/Command/User), extracted 2026-12-28 (B5): horizontal Flickable + hover mini-scrollbar + rows Repeater, parameterised by `host` + `field`. Instantiate with `host: procSec.host` — a bare `host: host` self-shadows the instance's own property (null) and silently kills the model binding. Inside a Row, bind `height` explicitly (a plain Item stays 0-height otherwise). |
| `SettingsPopup.qml` | Modal settings panel shell (~216 lines): grey tab band, Flickable, Escape catcher, tab routing. Tab bodies live in `settings/` (see below). |
| `settings/SensorsTab.qml` | Tab 1: raw sensor discovery (enable/disable + values, All/None). |
| `settings/WindowTab.qml` | Tab 2: dashboard bindings/names + display & AI settings (memory-pressure toggle, case-diagram tab, process list in main window, refresh rate, graph range, Local/Cloud AI, AI agent). |
| `settings/BarTab.qml` | Tab 3: bar sensors and names. |
| `settings/RangesTab.qml` | Tab 4: three sub-tabs — **Min/Max** (per-sensor min/max range grid + master auto-range switch + reset), **Colours** (gradual All/None, fill-fade + line-fade checkboxes, global BANDS field + case-diagram DIAGRAM band field, then RANGE COLOURS in the same Min/Max layout: full-width ALL SECTIONS row on top, then per section — separator + section title, a full-width section ALL row, and the section's sensors in a two-column grid (label + 3 pickers per cell); the per-section BASE row and the redundant global ALL row were removed 2026-12-29 (the base gradient is set via ALL SECTIONS and still feeds the graphs + cascade fallback); per-stop cascade sensor > section ALL > section stops > theme default, empty stop falls through; every picker is three bindings into the shared `stopValue`/`stopDefault`/`commitStop` helpers), **Alerts** (embeds `AlertsTab.qml`: disk/RAM/temp/fan thresholds + behaviour checkboxes). |
| `settings/CaseTab.qml` | Tab 6: case diagram layout choice + `caseSensorRows` assignment rows. (Tab 5, Appearance, is `appearance/AppearanceTab.qml`.) |
| `CaseDiagram.qml` | CASE-tab schematic. Canvas drawing in 760×616 logical space; layout constants block `var L = {…}` inside `onPaint` (~line 250), helper functions, then one pure `paint*` function per section (cases, radiators, board, loops, pumps, thermometers). Geometry was verified pixel-identical after its refactor — change `LAYOUT`/the relevant paint function only, and re-verify geometry after edits. Live-colour elements fade via `DiagramHelpers.rangeStyle()` using the dedicated `diagramGradientBands` (Colours tab, DIAGRAM row), not the global `rangeGradientBands`. |
| `FlatDropdown.qml` | Borderless sensor-selector dropdown used by settings rows. |
| `appearance/AppearanceTab.qml` | Tab 5: base-palette/theme dropdown (plugin default, follow OS, white-grey, Omarchy themes + saved custom themes), one-colour swatch, per-role colour overrides with "Save as theme…" (custom themes) and "Reset colours". Theme/mode picks overwrite individual colours; individual colours show the entry as "Custom". |
| `UsageBar.qml` | Usage bar with full-track gradient clipped to fill; stop positions follow the configurable band positions (`rangeGradientBands`). |
| `bin/omasysinfo` | Python 3 stdlib-only sampler; reads `/sys`, `/proc`, hwmon and optional helpers, prints one JSON document. RAM spec line is detected via `sudo -n dmidecode -t memory` (`ram_spec()`), falling back to the `/proc/meminfo` total. Writes rate state under `$XDG_STATE_HOME/omasysinfo/state.json`. Missing sensor = `null`. |
| `manifest.json` | Plugin manifest + settings schema. Adding a setting needs a schema/default entry here and a matching `setting("key", ...)` read in `Panel.qml`. |
| `tests/test_sampler.py` | End-to-end sampler CLI tests. Run `python3 tests/test_sampler.py` or `pytest tests/`. |
| `patches/KeyboardPanel-yield-focus.patch` | System patch for `/usr/share/omarchy/shell/Ui/KeyboardPanel.qml`; re-apply after Omarchy shell updates (details in `AGENTS.md`). |
| `contrib/vram-temp/` | Optional NVIDIA GDDR6/GDDR6X VRAM-temperature helper + installer. Docs: `docs/nvidia-gddr6x-vram-temperature.md`. |
| `docs/nvidia-gddr6x-vram-temperature.md` | Setup/security/troubleshooting for that helper; only relevant when touching `vram-temp`/VRAM memory temperature. |
| `docs/CODE-REVIEW.md` | 2026-12-20 read-only code review findings, ordered S1 (critical) → S4 (docs); use as the fix worklist. |
| `docs/review2.md` | 2026-12-28 polish + portability findings (alert-colour design, RAPL/absolute-path/CPU-temp portability, patch detection); worklist with per-item instructions. |
| `docs/IMPROVEMENTS.md` | Improvement & streamlining plan (product ideas + same-behaviour code reductions), with per-task instructions and status. |
| `RangeColorPicker.qml` | Full-spectrum colour picker for the Ranges tab (hue slider + SV square + presets + Default + hex field); ready, wiring instructions in `docs/IMPROVEMENTS.md` C7. |
| `AppearanceTheme.js` | Appearance-system data: 42 colour roles (one per `pal*` slot; `Urgent` is the single "Alarm red" — alerts, heat blend; the graph redline was removed 2026-12-29), UI groups/sections, chrome palettes, and the Omarchy-theme → palette derivation; used by `AppearanceTab.qml` and `Panel.qml`. |
| `AppearanceTab.qml` | Settings "Appearance" tab content: base-palette modes, theme dropdown, grouped per-role colour pickers with resolved swatches/hex. |
| `scripts/outline.sh` | Lists headings, QML sections/properties/functions, Python defs/classes and Markdown headings with line numbers. |
| `README.md` / `CHANGELOG.md` | User-facing overview / release notes. |
| `HANDOFF.md` | Long historical session log; do not read whole. Read the top ~60 lines and `rg -n '^## ' HANDOFF.md` for current state. |
| `.tmp/` | Scratch/test output; never source of truth. |

## Panel.qml section index

Find exact lines with `rg -n '// ----' Panel.qml` or `scripts/outline.sh Panel.qml`.

- **1–428** — paths, settings accessors, discovered sensors.
- **429–877** — main-window bindings (sensor models, labels, section enable/disable, targets), info-line renames (`infoNames`/`infoName`/`infoPlaceholder`/`setInfoName` ~634–657, `infoForSection`/`infoSectionHas` ~661–672); `windowTargets` also carries info-tagged entries (`info: "<key>"`) for the System/RAM/WiFi rename rows.
- **878–1281** — bar sensor selection (`moveBarSensor` etc.), per-sensor manual ranges & colours, gradual stat colouring.
- **1282–1642** — data helpers, process list logic (sort/filter/selection/key handling, `procKillRow` ~1399, `procFilterClear` ~1410 via `procTableSec.filterInput`).
- **1643–1826** — threshold alerts, formatting.
- **1827–2123** — shared graph paint (`series()` builds the range gradient into `gStops`; the fill reuses the same stops 2026-12-29 — Fill-fade on = fades from transparent baseline into the stop colours, off = flat band of the base colour; the Line-fade toggle gates only the stroke, 2026-12-29), sampling Timer, settings backup.
- **2124–2222** — bar widgets, settings anchor.
- **2223–2544** — popup panel root, key catcher (refs `procTableSec.*` ~2248–2266), legend, header row, stay toggle, main tabs, error/waiting state.
- **2545–3311** — CPU + RAM side by side (`cpuSec`, `ramSec`; per-core graphs `gCore0..15`; RAM graphs/UsageBar).
- **3312–3591** — GPU + VRAM side by side (`gpuSec`, `vramSec`).
- **3592–3599** — PROCESSES: `ProcTable { id: procTableSec; host: root }` — the table itself lives in `ProcTable.qml` (extracted 2026-12-21).
- **3600–3650** — CASE tab, hosts `CaseDiagram { host: root }`; gated by `root.showCaseDiagram`.
- **3651–3900** — Extra Sensors (extra sensor chips, fans, motherboard temps).
- **4613–4876** — Disks cards (the temp readout is fed by the synthetic
  `disk:<mount>:temp` target/sensor — C2).
- **4878–5494** — WiFi + AI side by side (local llama-server or omarchy.agents usage records).
- **5495–end** — `SettingsPopup` mount.

## SettingsPopup.qml section index

The popup shell is small (~216 lines): `settingsTabs` model (~l.28), tab
band + Repeater (~l.60), `settingsFlicker`/`settingsContentScope` (~l.130),
then six tab instances wired by `visible: settingsPanel.settingsTabIndex === N`
(0 Sensors, 1 Window, 2 Bar, 3 Ranges, 4 Appearance, 5 Case). Tab bodies are
separate files under `settings/` (A3, 2026-12-28), each taking `host` =
Panel.qml root; `CaseTab.qml` also owns `caseSensorRows`.

## Working rules

1. Read `AGENTS.md` + this file first. Use `scripts/outline.sh` and `rg -n` before touching a file.
2. Read only the relevant range (roughly ≤200–300 lines per read). Never dump whole `Panel.qml`, `CaseDiagram.qml`, `SettingsPopup.qml`, `HANDOFF.md`, or large logs.
3. Prefer surgical edits within one section. If a section grows large or self-contained, split it into a separate QML component under `components/` (or root) as its own focused task; wire it in, verify with `qmllint`, update this map + `AGENTS.md`, and deploy.
4. After changing `Panel.qml`/`CaseDiagram.qml`/other QML or `manifest.json`, deploy *all changed files* to `~/.config/omarchy/plugins/omasysinfo/`, verify md5s, clear QML cache, `omarchy-restart-shell`, and check the new quickshell log for errors (see `AGENTS.md`).
5. After adding/removing/renaming a file or moving a major section anchor, update this file (`docs/MAP.md`) in the same change. Keep `HANDOFF.md` top section current with a short note; don't paste large logs there.
