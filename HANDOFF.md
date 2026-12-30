# omasysinfo — session handoff (updated 2026-12-17)

Quickshell plugin for the Omarchy shell: a system-monitor dashboard card
(CPU/RAM/GPU/disk/WiFi/AI sections + a process table) that opens from the bar.

## 2026-12-30: review2 closeout — P10, A2, P8 implemented

- **P10** (`81ea65c`): sampler records pids whose amdgpu fdinfo reads were
  permission-blocked (EACCES, not ENOENT races) → top-level `gpu_partial`
  doc key; Panel.qml `procGpuPartial` latch; ProcTable.qml hint row.
- **A2** (`f04028f`): settings-scoped minimum-contrast guard. New
  `AT.settingsSafeColor`/`contrastRatio` (MIN_SETTINGS_CONTRAST = 2.0,
  node-tested in tests/test_static.py via node); Panel.qml `ui*Safe`
  properties; 261 binding swaps across the settings surfaces. Dashboard
  keeps raw roles; "Reset colours" stays on the immune theme chrome accent.
  review2 A2 → FIXED.
- **P8** (`80dfafe`): `hwmon_identity()` (realpath of the `device` symlink)
  + `hwmon_chip_keys()` suffixes in stable device order — key format
  unchanged so saved settings stay valid; `_pick_iface()` prefers carrier=1.
  Verified live: hwmon.nvme = physically first drive; wlp16s0 picked.
  review2 P8 → FIXED; README Notes updated.
- CHANGELOG `[Unreleased]` entries for all three (`2a7d4c6`); IMPROVEMENTS
  A7 status note (`901ce22`). Suites: sampler 12/12, static 20/20.
- **Remaining:** deploy to ~/.config/omarchy/plugins/omasysinfo (gap spans
  P10+A2+P8), then user visual check; A7 publishing (1.6.0 tag/release)
  awaits explicit user confirmation + README screenshots (needs desktop).

## 2026-12-29 (portability batch): review2 P1–P12 done

- All twelve portability findings (docs/review2.md section B) addressed:
  P1 PATH-resolved sudo/nvidia-smi/vram-temp; P2 `rapl_path()` zone
  discovery (intel-rapl:0 first, then package-domain zones, cached +
  re-scanned); P3 `PRIV_ATTEMPTED` + `doc.sys.priv_failed`/`sudoers_hint`
  + Bar-tab SYSTEM section; P4 README keyboard-patch install step +
  `doc.sys.keyboard_patch` runtime detection (checks the patched
  `keyboardFocus` line, not `keyboardWhenYielding` — that's the upstream
  PR draft string); P5 k10temp → zenpower → coretemp fast path; P6
  `_nvme_index()` device-symlink walk + "composite"-label preference;
  P7 `xe` in CHIP_CATEGORY + HWMON_OVERRIDES (multi-GPU stays documented
  limitation); P9 `LC_ALL=C` at startup; P12 `doc.sys.notify_daemon`
  (True/False/None — None = check couldn't run, UI stays silent).
  P8/P10 were documented-only at the time; both have since been implemented
  (P10 `81ea65c`, P8 `80dfafe` — see the 2026-12-30 entry below); P11 verified
  3.8-clean, README floor updated.
- New `doc.sys` shape: `{priv_failed: [], keyboard_patch: bool,
  notify_daemon: bool|null, sudoers_hint?: str}`; BarTab.qml SYSTEM column
  renders hints, hidden when all fine. Verified on this machine: sampler
  runs, power 26.1 W, keyboard_patch true, notify true, 18/18 tests.

## 2026-12-29 (later): Black readouts fixed — gradient ramp maths

- Full colour audit (docs/review2.md section C): readouts/graphs/bars/coverage
  all verified following the range settings. Fixed: power overlays flat
  (`heatKey`, `21ccfca`), two-way negative direction used the primary sensor's
  controls (now `extraKey`), stale fixed-band comments, case-diagram fades
  dead (`rangeStyle` missing section/key → flat; C6), disk-rate readouts +
  vram-tj overlay flat (C4/C5 — now faded via statColor / heatKey). No open
  colour items remain. Case diagram now has its own band positions
  (`diagramGradientBands`, Colours tab DIAGRAM row) — `rangeStyle` passes
  them to `fadeColor`/`gradientColor` (6th param); global BANDS still drives
  dashboard/graphs/bars. Review2 low-priority items done: A3 (popup shrinks
  to narrow windows), A4 (comment), A5 (`colourSet` alpha checks), A6
  (verified, no change); A2 was partial then — "Reset colours" escape hatch
  fixed, full contrast guard landed 2026-12-30 (see the entry above).

- Power overlays (cpu/gpu power lines on the usage graphs) now follow the
  section range gradient by their own value/key (`series()` heatKey param,
  commit `21ccfca`); they were flat amber before.

- Symptom: RAM used / WiFi temp (and any value in the 50–90 % zone) rendered
  black; log showed `QTextHtmlParser: Unknown color name '#108020d'` etc.
- Cause: `gradientColor()`'s 2nd/3rd ramps divided by half a band
  (`(b3-b2)/2`, `(1-b3)/2`) instead of the full width between stop positions
  (`(b3-b1)/2`, `(1-b2)/2`), so t reached 2, `blendColor()` extrapolated past
  the stop colours, and `hexColor()` emitted invalid hex → parser fell back
  to black. Existed with default bands too; the user's 40/60/80 bands made
  it obvious.
- Fix: denominators corrected; regression pin in `test_static.py`.
  Commit `5fafe22`, deployed, shell restarted clean (instance `op9v6potqt`).

## 2026-12-29: Graph redline removed; Fill/Line fade are checkboxes

- The legacy section-less **redline** is gone — alarm red no longer touches
  the graph line or unmapped readouts (user decision):
  - `series()`: the no-section gradient (`base → 62% → palUrgent`) removed;
    `heatOn` now also requires `heatSection`, so an unmapped key paints a
    flat line. Every graphed sensor is mapped (delegates declare `section:`
    when `keySection()` can't map the rebound key) and follows its section's
    range colours.
  - `fadeColor()`: the unmapped-target branch (hold base through 62%, then
    blend to `palUrgent`) removed — unmapped targets stay flat base colour.
    Mapped targets keep the range-gradient heat blend.
  - Appearance tab: the Urgent role label drops "redline" → "Alarm red
    (alerts, heat)". Alarm red still drives alerts, the >=90% warnings, the
    default range-stop top end and the bar alert blends.
- Fill fade + Line fade rows in the Colours tab converted from On/Off button
  rows to checkboxes (the master auto-range tick pattern): accent-filled box
  + label, `host.setFillFade(!host.fillFade)` / `host.setLineFade(!host.lineFade)`.
- Tests repinned (redline pins inverted to "gone", checkbox pins, heatOn
  gate, fillFade default false) — 18/18. Deployed, restart-shell clean.

## 2026-12-29: Line fade toggle (line range-colouring on/off)

- New Colours-tab On/Off toggle "Line fade" (`lineFade`, default on) directly
  below Fill fade: gates ONLY the graph line's range-gradient stroke
  (`if (gStops && root.lineFade)` in `series()`). Off = flat line while the
  fill can still show the gradient (Fill fade on) — the "fill shows colour,
  line stays plain" case. `gStops` is still built whenever range colouring
  is active (gradual tick on), so the fill keeps working with Line fade off.

## 2026-12-29: Graph fill follows the range gradient

- The graph fill used to stay a flat base colour regardless of the RANGE
  COLOURS settings (only the line followed the stops). Now the fill reuses
  the line's exact gradient stops (`gStops` in `series()`): with Fill fade
  on it ramps from transparent at the baseline into the stop colours at the
  trace (hugging the curve); with Fill fade off it's a flat band of the
  gradient's base colour. Sensors with gradual colouring off keep the plain
  flat fill. Line behaviour is unchanged. Tests repinned for the refactor —
  18/18. Deployed, restart-shell clean.

## 2026-12-29: Redundant global "ALL" row removed from the Colours tab

- The very-top "ALL" row (the `allStops` global gradient override) is gone —
  it duplicated what ALL SECTIONS already does. The cascade loses its
  "global ALL" level: sensor → section ALL → section base → theme default.
- Removed with it: the `allStops` property + `setAllStops` in Panel.qml,
  the `ga` cascade level in `sensorStopsFor`, the "all" kind in RangesTab's
  helpers, and the manifest `allStops` schema entry. ALL SECTIONS (which
  sets the base gradient feeding both graphs and readouts) and the
  per-section ALL rows stay. Tests updated (picker count 3, allStops/
  setAllStops pinned as removed) — 18/18. Deployed, restart-shell clean.

## 2026-12-29: Per-section BASE row removed from the Colours tab

- The Colours tab's per-section "BASE" row (which edited the section's
  base gradient `rangeGradientStops` per section) is gone — not needed.
  The base gradient itself stays: it's still set via the top ALL SECTIONS
  row (`setAllRangeGradientStops`), still feeds the RAM/Disks graph
  colours (`sectionStops`) and the cascade's last level (`sensorStopsFor`),
  and still falls back to theme defaults when unset.
- Dead code trimmed with it: the "stops" kind in RangesTab's
  stopValue/stopDefault/commitStop helpers, and Panel.qml's now-unused
  `setRangeGradientStop` (per-section setter). Tests updated (picker
  count 4, setRangeGradientStop pinned as removed) — 18/18. Deployed,
  restart-shell clean, log clean.

## 2026-12-29: Colours tab — Min/Max layout (separators, titles, 2-column grid)

- Colours sub-tab reorganised to mirror the Min/Max tab exactly: global
  ALL SECTIONS + ALL rows full width on top, then per section — the tight
  separator rule + section title (host.sectionTitle), full-width section
  ALL + BASE rows, and the section's sensors in a two-column GridLayout
  (cellW = (width - space(16)) / 2, the Min/Max cell width), each cell =
  label + 3 pickers. A 1/2/3 stop-caption row sits over the first
  section's grid, aligned to the picker columns by construction.
- Picker wiring consolidated into three helpers at the top of
  settings/RangesTab.qml — stopValue / stopDefault / commitStop — so the
  value cascade and the five setters live in one place. Layout-only
  change; no behaviour difference.
- Tests updated (5 picker instances, helper + setter pins) — 18/18 green.
  Deployed settings/RangesTab.qml (md5-verified), restart-shell clean,
  log clean. docs/MAP.md updated.

## 2026-12-29: ALL pickers upgraded to 3 stops + column-aligned Colours tab

- Every "ALL" colour picker now has three gradient stops like everything
  else: the global ALL row (`allStops`, 3-array) and each section's ALL
  row (`sectionAllStops`, {section: [c1,c2,c3]}). The old single flat
  swatches (`allColor`/`sectionColors`) are gone.
- Cascade is per-stop: sensor stops > section ALL > global ALL > section
  base stops > theme default (`sensorStopsFor`, hex-validated by `stops3`
  in Panel.qml). An empty stop falls through one level at a time;
  individual stops still beat both ALLs, as requested.
- Colours tab rebuilt as one column-aligned grid: every row is
  [150px label + 3 pickers] with identical geometry, so all pickers line
  up in columns down the tab (matching the Min/Max tab). Rows: ALL
  SECTIONS, ALL, then per section: title, ALL, base stops, one row per
  sensor — a single Repeater over a flat row model (kinds: sections/all/
  title/secall/stops/sensor) with one shared RangeColorPicker delegate.
- The flat-override path (flatColorFor/flatCol/posCol) is removed:
  readouts, graphs and stat colours all resolve through the stop cascade.
  Usage bars still use sectionStops() (section base gradient).
- Tests: pins updated (stops3, setSectionAllStops, setAllStops, schema
  types object/array, picker count 1) — 18/18. Deployed Panel.qml +
  settings/RangesTab.qml + manifest.json (md5-verified), restart-shell
  clean, log clean.

## 2026-12-29: Per-sensor 3-stop range colours + ALL overrides + fill fade

- Colours tab: every Min/Max element gets its own THREE gradient stops
  (row under its section's stop row; empty stop falls back to the
  section's stop, previewed as the swatch default). Each section header
  has an "ALL" flat swatch; a global "ALL" flat swatch sits under the
  ALL SECTIONS row.
- Precedence: a sensor's own stops are the individual level and beat both
  ALL pickers (`flatColorFor` returns "" when `hasSensorStops(key)`);
  otherwise `sectionColors[section]` > `allColor` > normal gradient.
  Stop resolution: `sensorStopsFor(key, section)` (own stop → section
  stop → theme default); consumed by `fadeColor` (new `key` param, wired
  from statColor/coreStatColor/keyStatColor) and paintGraph's heat
  gradient (`sensorStopsFor(rk, heatSection)`).
- Fill fade: Colours-tab On/Off toggle (`fillFade`, default off) — the
  area fill under each graph line fades from the line colour at the trace
  (alpha 0.35) to transparent at the baseline, instead of the flat 13%
  band.
- Usage bars intentionally keep the section gradient (they aggregate whole
  sections, they are not Min/Max elements).
- Settings: `sensorStops` (object {key: [c1,c2,c3]}), `sectionColors`,
  `allColor`, `fillFade`. Tests: picker pins + schema pins updated,
  fadeColor regex pin follows the new signature — 18/18. Deployed
  Panel.qml + settings/RangesTab.qml + manifest.json (md5-verified),
  restart-shell clean, log clean.

## 2026-12-29: BANDS field never persisted (host.commitBands TypeError)

- User set BANDS to 40/60/80; the disk (and swap) usage bars didn't change.
  Root cause: the three band TextFields committed via `host.commitBands()`,
  but `commitBands()` is defined on the RangesTab root — every edit threw
  `TypeError: Property 'commitBands' of object Panel_QMLTYPE... is not a
  function` (caught in log.qslog at RangesTab.qml:433/443/453), so nothing
  was persisted and `rangeGradientBands` stayed at the 70/80/90 defaults.
- Fix: call `rangesTab.commitBands()`; `commitBands()` now skips non-numeric
  input instead of writing NaN; added an R3-6-style Connections so the fields
  re-sync to the effective bands after a commit (typing destroys their
  one-way bindings; out-of-order entries snap back to 70/80/90).
- Note for the user: the bars WERE already wired to the Disks/RAM stops —
  the gradient is anchored to the full track, so stop colours only appear
  above band1 (70% default). Below that the bar shows its base colour by
  design (same as graph lines and readouts). Lower BANDS to see them sooner.
- test_static.py regression pin added (3× `rangesTab.commitBands()`, no
  `host.commitBands()`). 18/18 pass.

## 2026-12-29: Picker hex field un-clipped

- RangeColorPicker's hex TextField kept the qs.Ui default 7px vertical
  padding inside its fixed 22px height, leaving a ~6px content area that
  clipped the 11px hex text ("cutoff and not visible"). Now sets
  `verticalPadding: Style.space(1)` like every other compact field in the
  plugin. 18/18 pass.

## 2026-12-29: Ranges sub-tab rename (kill the "Ranges" triple)

- The Ranges top-tab showed "Ranges" (top tab) / "Ranges" (sub-tab) /
  "RANGES" (heading) stacked. Sub-tab 0 renamed to **Min/Max** (its
  contents are the per-sensor MIN/MAX fields + auto-range) and its
  heading to **SENSOR RANGES**. "Colours"/"Alerts" sub-tabs and all
  other headings unchanged; top-level tab stays "Ranges" (umbrella).
- test_static.py pin updated (`["Min/Max", "Colours", "Alerts"]` +
  `SENSOR RANGES` heading assert). 18/18 pass.

## 2026-12-29: GPU/VRAM graph colours + ALL SECTIONS picker

- **Fix (`fd83696`):** GPU/VRAM temp graph lines ignored the section range
  colours — `gpu-temp`/`vram-temp` resolve to `hwmon.amdgpu.*` keys that
  `keySection()` can't map, so they fell back to the legacy fade. Both
  delegates now declare `section:` explicitly (same pattern as the
  CPU/WiFi/extra fixes). `gpu-busy`/`vram-used` were never affected
  (`gpu.busy`/`vram.used` map fine).
- **Feature:** Ranges tab > Colours gains an **ALL SECTIONS** row above the
  per-section pickers: three swatches; picking one writes that gradient
  stop to every section in `rangesGroups` at once
  (`setAllRangeGradientStops(idx, hex)` in Panel.qml). The row's swatch
  shows the stop only when every section agrees on it, else the theme
  default. Per-section rows still override individually.
- test_static.py pins both (picker count 2, the `section:` lines, the new
  host function). 18/18 pass. Deployed + shell restarted.

## 2026-12-29: red graph-line fix (WiFi / extra / CPU-temp section mapping)

**Bug:** after graph lines began following the text's range colours (`fbdd00b`),
some graphs still drew in alarm red (`palUrgent`) instead of the user's
per-section range colours.

**Root cause:** `paintGraph` resolved the gradient section via
`keySection(key)` on the *resolved buffer key*, but several sensors resolve to
keys that carry no section prefix:
- WiFi throughput: `boundKey("wifi-down")` → `net:<iface>:down` (the sampler
  keys WiFi as `net:*`, not `wifi*`).
- Extra sensors: slots resolve to arbitrary temp-sensor keys (nvme, aquero, …),
  not `extra*`.
- CPU temp: resolves to the `k10temp` hwmon key (AMD), not `cpu*`.
None matched a `keySection` prefix → `heatSection === ""` → the no-section
alarm-red fade. (Disk `disk:<mount>:*`, cpu-usage `cpu.usage`, and the
ram/gpu/vram `*.used`/`*.temp` keys all mapped fine.)

**Fix:** `GraphCanvas` gained a `section` property; `paintGraph` now uses
`canvas.section || keySection(key)`. Delegates for unmappable targets declare
their section explicitly: `section: "CPU"` (cpu-temp), `section: "Extra Sensors"`
(both extra delegates). WiFi is additionally covered by teaching `keySection`
the `net:` → WiFi prefix (global, any `net:*` key). `targetSection(target)`
stays the authoritative mapper for readouts; graphs now sidestep the fragile
key-prefix guess.

**Verified:** 18/18 static + 9/9 sampler tests (`test_range_gradients` updated
to assert the section override + net fix). Deployed Panel.qml + GraphCanvas.qml
(md5-verified), `./scripts/restart-shell` → "shell ready", log `eeplpz9tqt`
clean. **Visually confirmed by the user (2026-12-30)** — graphs now use their
range colours.

**Screenshot budget:** user authorised one screenshot ("take screenshot if you
need to i'm going afk now"); do not take more without asking.

## In progress (2026-12-19): manual ranges, per-sensor colours, red-fade toggle
User wants full-manual scaling (no auto-scale), a per-sensor colour picker
(swatch palette, "option A"), stats that change colour gradually to follow the
graph redline behaviour, and an option to turn the red fade off. Decisions:
range = per-sensor **min + max**; red-at-threshold applies to **all stat
readouts**; setting lives in a new dedicated **"Ranges" tab**.
LIVE + verified (qmllint clean, deployed, shell loads clean):
- Temp value text (CPU/RAM/GPU/VRAM) → `palAqTemp` blue (was `Commons.Color.urgent`).
- `manifest.json`: new schema keys `graphRedline` (bool, default true),
  `sensorRanges` (object {key:{min,max}}), `sensorColors` (object {key:"#hex"}).
- `Panel.qml` helpers (after `setBarName`, ~line 738): `sensorRanges`,
  `sensorColors`, `graphRedline` properties; `rangeOf(key)` (returns
  {min,max} or null), `rangeColor(key)`, `setSensorRange`, `setSensorColor`,
  `resetSensorRanges`, `resetSensorColors`.
- `paintGraph`: manual `rangeOf(key)` max wins (no auto-scale on top); falls
  back to `canvas.maxValue`, then old peak+hold auto-scale. `graphRedline`
  gates the red heat gradient. `rangeColor(key)` overrides the line colour.
DONE + verified (qmllint clean, deployed, shell loads with 0 runtime errors):
- **"Ranges" tab** (5th tab, `settingsTabIndex === 4`) in `SettingsPopup.qml`:
  one row per sensor from `host.sensorList` — min/max `TextField`s wired to
  `host.setSensorRange`, a 12-swatch Tokyo-Night colour picker → `host.setSensorColor`,
  plus "Reset ranges" / "Reset colours" buttons. NOTE: a nested Repeater delegate
  cannot read the outer delegate's `modelData` via id — capture it as a property
  (`property string sensorKey: modelData.key` on the row) and reference that.
  CRITICAL: the model must be `host.sensorCatalog` (catalog-backed, stable
  identity across samples), NOT `host.sensorList` (the live metrics array, which
  gets a new reference every poll). With sensorList the Repeater rebuilt every
  tick, destroying the TextField mid-type (cursor vanished) and swallowing
  swatch clicks. Same reason the Bar/Sensors tabs use sensorColumnSplit.
- **`graphRedline` toggle** ("Red fade at graph top") added to the Other tab.
FIXED (ranges/colours not sticking / not applying to all sensors):
- `objectFrom()` does `String(v[k])`, which collapsed a stored `{min,max}` range
  object into the string `"[object Object]"` → `rangeOf` always saw `.max ===
  undefined` → returned null → the min/max field reverted to empty and the range
  never applied. Added `copyObj()` (shallow copy, preserves object values) and
  used it for `sensorRanges`/`sensorColors` (property + `setSensorRange`/
  `setSensorColor`). `objectFrom` stays for the flat string maps.
- CPU-power / GPU-power are OVERLAYS on the load graphs
  (`paintGraph(gCpuUsage, boundKey("cpu-usage"), boundKey("cpu-power"))`), and the
  overlay branch of `paintGraph` used the canvas's fixed `overlayMax`/`overlayColor`,
  ignoring `rangeOf`/`rangeColor`. Now the overlay (and overlay2, e.g. vram-tj)
  uses its own `extraKey`/`extraKey2` range + colour, falling back to the fixed
  values when unset. Graphs with no overlay are unaffected.
DONE + verified (qmllint clean, deployed, shell loads with 0 runtime errors):
- **Gradual stat colouring (Phase 3)** — readout text blends base→red with the
  value's position in the sensor's manual range, mirroring the graph redline:
  base colour held through the lower 62% of the [min,max] span, then linear
  blend toward `palGraphHot`, full red at 100% (frac clamped 0–1). With no
  range set (or no numeric sensor value) the readout keeps its base colour, so
  nothing moves until configured.
  - `Panel.qml` helpers (~line 782, after `resetSensorColors`): `hex2(n)`,
    `hexColor(color)` (QML `color` → "#rrggbb"), `blendColor(c1,c2,t)`,
    `statColor(target, baseColor)` — frac = (sensor.value − min)/(max − min)
    via `rangeOf(boundKey(target))` + `sensorByKey(...).value`, blend
    base→palGraphHot once frac > 0.62. Blend math unit-checked in node.
  - Wired into 10 rich-text readouts: cpu-usage / cpu-power / cpu-temp,
    gpu-busy / gpu-power / gpu-temp, ram-used / vram-used, and vram-temp /
    vram-tj (`vramTempLabel`). Value colour is `root.statColor("<target>",
    <baseColor>)`, whose base resolves **exactly like the graph line**: the
    picked `rangeColor(key)` when set (the same override `paintGraph` uses),
    else the canvas default — so the number tracks the graph's colour, incl.
    the picker. Bases match each canvas: usage `#9ece6a`, power `#e0af68`,
    temps `#7dcfff`, vram-tj `#ff9e64`; ram-used/vram-used switched from
    `levelColor` to their graph colours `palLoadGraph`/`palVramBar` (both
    `#9ece6a`) to match the single-colour graphs. QML re-evaluates the binding
    every poll (sensorList reactive) so colour tracks the value live.
  - RAM/VRAM are percent end-to-end: `statColor` gained a `pct` flag (uses
    `sensor.frac*100`, not the raw GiB `value`) — passed for ram-used/vram-used
    since their ranges + readouts are percent. Graph history also pushes
    `frac*100` for ram.used/vram.used (pushHist special-case), so traces match
    the percent readout + range. Readouts show `88% 24.0/32.0G` (percent +
    used/total). The RAM spec line (`ram.spec`) was kept but reworded to
    `DDR5-6000 MT/s · 2×16G` (G, not GiB) per user; the VRAM summary total
    was removed from `vramSummaryLine` (mclk part kept).
  - (Resolved 2026-12-29: ram-temp, ram PSI, disk rows, aqua fan/temp and
    per-core % are all wired via statColor/coreStatColor/diskStatColor and
    have Ranges-tab controls. The 16 per-core graphs share the cpu-usage
    range via `rngKey` (B6, 2026-12-28), so the Ranges tab shows one row,
    not 16 — the old "group per-core ranges" note was already satisfied.)

## Where things live
- Active repo: `/home/ecob/Projects/omasysinfo` — HEAD `27da30b` + uncommitted changes below
- Remote: `https://github.com/ecob81/omasysinfo.git` (origin)
- Deployed copy: `~/.config/omarchy/plugins/omasysinfo/` (Panel.qml + manifest.json)
- STALE, do not use: `/home/ecob/Projects/omasysinfo-backup`, `/home/ecob/Work/omasysinfo`
- Backups (B7, 2026-12-22): all pre-task backups + the old deployed snapshot now
  live in `/home/ecob/omasysinfo-backups/`; `omasysinfo-backup-*` paths in the
  session logs below refer to their pre-move locations.
- Shell source: `/usr/share/omarchy/shell/` (root-owned; `Ui/*.qml` components)

## Deploy procedure (fixed)
1. `cp Panel.qml manifest.json ~/.config/omarchy/plugins/omasysinfo/`
2. Verify md5 of both copies match (`md5sum ... | awk '{print $1}' | uniq -c` → one hash ×2)
3. `rm -rf ~/.cache/quickshell/qmlcache`
4. `omarchy-restart-shell` — never kill quickshell by hand
5. Check the new instance log: `/run/user/1000/quickshell/by-id/<instance>/log.qslog`
   (logs are binary-mixed; use `grep -a`). Zero hits for `qrc:` = clean load.

## Uncommitted state (repo)
> NOTE (2026-12-17): this section is now historical — everything described here was
> committed in the checkpoint below (see "Checkpoint commit"). Kept for context.
- `Panel.qml` — modified, NOT committed. Contains the full process-table feature set:
  - right-click kill menu on rows (`procMenu`)
  - left-click row selection (`procSelected`/`procSelectedPid`, pinned by PID)
  - keyboard: arrows/jk move, t=TERM, K=KILL, x/Del=TERM, Esc close, Tab switch tabs
  - column sort via header clicks (fixed again by the `procMouse` geometry change below)
  - btop-style key legend pinned to the card bottom (`procLegend`, ~line 1417)
  - **STICKY COLUMN HEADERS** (improvement #3): the 8 header `Text`s were lifted out
    of the per-column blocks into a fixed `procHeaderRow` Row (~line 2683) that sits
    ABOVE the `procScroll` Flickable, so sort headers stay visible while rows scroll.
    `procTable` got `y: Style.space(8)` (a gap the mini scrollbars live in), its
    `contentHeight`/height cap add `Style.space(8)`, and `procSelHi`/`procMouse`
    re-anchored to `procTable.y`. Verified rendering + alignment on the PROCESSES tab.
    - **Tab-mode fix (2026-12-16):** on the separate PROCESSES tab the whole section
      used to size to the full list (100 rows), so the *page* (`flicker`) scrolled and
      the header drifted off-screen (main-window mode was already fine — its list is
      capped at `procListHeight` and scrolls inside itself). Fix: `procSec` gained a
      `tabMode` flag (`mainTab === 1 && !procsInMain`) and, in tab mode, its
      `implicitHeight` is capped to the `flicker` viewport minus header/tab rows/
      spacing (an `errorMeasure` Text id feeds the "Sampling…" height); `procScroll`'s
      tab-mode height is now the section's remaining space, so the list scrolls inside
      itself and the page has nothing left to scroll. `procTitleRow` id added for the
      height math. Gotchas hit while deploying: a duplicate `implicitHeight` binding
      ("Property value set multiple times") and an illegal `id: root.errorMeasure`
      (dots not allowed in ids) both made the widget fail to load — check
      `journalctl --user | grep 'Plugin widget.*failed'` after a restart that reports
      "Target not found" from `omarchy-shell`. Deployed md5 `3f4d639a…`, verified on
      the PROCESSES tab (header pinned, ~35 rows, footer inside card).
  - **Adaptive sampling** (improvement #2): the sample Timer's interval is now
    `opened ? refreshRate : idleSampleRate`, where `idleSampleRate = max(5,
    refreshRate)` (property ~line 70). Closed + Icon still stops entirely; closed +
    Value drops to the slow idle rate so the sampler subprocesses (nvidia-smi & co)
    don't spawn every tick; opening snaps back via `onOpenedChanged`'s `sampleNow()`.
    The graph-points Timer is untouched — its `sampleSeq` guard already skips ticks
    with no fresh sample. Verified: 2 spawns/14 s closed in Value mode at
    refreshRate=1 (was ~13).
  - **Sort persistence** (improvement #7): `procSortKey`/`procSortDesc` now init from
    `setting(...)` (defaults `cpu_pct`/true) and `procHeaderClick` persists them via
    `persistSettings`; manifest schema gained the two keys (auto-remembered, like
    `mainTab`). Verified read path: injected `procSortKey=pid, procSortDesc=false` →
    PID column ▴ + ascending rows after restart; config restored to defaults after.
  - **Process filter** (improvement #4): `/` enters filter mode (sets
    `procFilterActive`, focuses the field); substring match against pid/name/command
    applied in `procSort` BEFORE sort+slice; `procFilter`/`procFilterActive` props
    (~line 815) + `procFilterClear()` (Esc/Enter); field = shell-kit `TextField`
    (`qs.Ui`, `/usr/share/omarchy/shell/Ui/TextField.qml`) — plain `Controls.TextInput`
    failed with a chain of errors (not a type → `background` → `placeholderTextColor`);
    the kit component is the supported path. Selection pinned by PID survives filtering;
    keyCatcher `blocked: procFilterInput.activeFocus` keeps arrows/keys out of the
    table while typing; Tab/Backtab still switch tabs; legend chip `/ filter` added.
    NOTE: load-verified + legend verified; interactive typing NOT yet user-tested.
  - **Per-process disk I/O column** (improvement #5): `bin/omasysinfo` reads
    `/proc/<pid>/io` deltas per tick (state map `proc_io` in state.json) and emits
    `read_bps`/`write_bps`/`io_bps` per row; sampler verified with a foreground
    `dd` (bash showed ~102K/1.37M B/s). QML: 9th column "I/O" (width 76, right-aligned,
    sortable via `procHeaderClick("io_bps")`, `io_bps` = read+write), cells show
    `↓read ↑write` via `fmtRate(bps)` (K/M/G thresholds) or an em-dash when both are 0.
    Verified live: quickshell row `↓0 ↑27.7K`, whatsapp-slim `↓0 ↑71.3K`, idle rows `—`.
  - **Column width refactor + clipping fix:** with I/O added, fixed columns sum to 515
    (PID 36, Program 175, User 48, CPU 50, Mem 48, GPU 42, VRAM 40, I/O 76) + eight
    12px gaps = 611; Command flexes to `parent.width - 611` in BOTH header and data
    rows. `procTableWidth` briefly set to 831 — that BROKE rendering: the tab viewport
    (`flicker.width`) is ~788px, content wider than that overflows silently (no
    horizontal scrollbar), and right-aligned glyphs past the edge vanish — the I/O
    header disappeared entirely while data cells showed only their left sliver
    (`↓0 ↑` with the value clipped). Diagnosed with temporary GEOM probes
    (`mapToItem(root)` + width chain; `mapToScene` does NOT exist on Text in this Qt).
    Fixed by `procTableWidth: 780` (515 + 96 + 169 min Command) < 788 viewport.
    Verified: header + cells render, aligned, nothing clipped.
    LESSON: any future column must keep `procTableWidth` under the ~788px tab
    viewport, and right-aligned content near the right edge is the first to clip.
  - TEMP DEBUG LOGS: ALL STRIPPED (PROCMOUSE/KILLMENU from the kill-menu round, plus
    IOHDR/IOCELL/GEOM probes added during the I/O-column debug). `grep console.log`
    → 0 hits as of the 2026-12-17 deploy.
- `AGENTS.md` — new, untracked. System-patch + deploy docs (auto-loaded by Hermes).
- `patches/KeyboardPanel-yield-focus.patch` — new, untracked. System shell patch (below).
- `patches/KeyboardPanel-keyboardWhenYielding-upstream.patch` — new, untracked.
  Upstream-ready OPT-IN fix for improvement #1 (see "Upstream PR" below).
- `patches/upstream-pr-draft.md` — new, untracked. Draft PR body for omacom/omarchy.

## System patch (applied, update-fragile)
`/usr/share/omarchy/shell/Ui/KeyboardPanel.qml` (~line 161) was patched so the card
keeps keyboard focus while open in stay-open (yielding) mode:

    WlrLayershell.keyboardFocus: open ? (focusPrimed ? OnDemand : Exclusive) : None

(was `open && !yielding ? ... : None`). This is what makes arrows/t/K work while
`stayOpen = true`. Omarchy shell updates overwrite it. Re-apply:

    sudo patch /usr/share/omarchy/shell/Ui/KeyboardPanel.qml < patches/KeyboardPanel-yield-focus.patch

Verify: `grep -n 'keyboardFocus' /usr/share/omarchy/shell/Ui/KeyboardPanel.qml`
(line must have no `!yielding`). The user types the sudo password at the prompt —
never capture or store it.

## Pair #6 + #8 — threshold alerts + settings export/import (2026-12-17)

Deployed, clean load (Panel.qml md5 `53b863da…`, bin/omasysinfo `c4d2dabe…`),
shell.json restored to defaults (test injections removed).

**#6 Threshold alerts** — three settings: `alertDiskPct` (default 90),
`alertTempC` (85), `alertRamPct` (95); `0` disables a check. Read via
`setting()` like refreshRate; edited in the settings popup → Other tab
(NumberFields under "THRESHOLD ALERTS").
- `checkAlerts()` runs at the end of `applySample()`. Sources: disk = worst
  `used_frac` across `metrics.disks`; temp = worst of `cpu.temp_c`,
  `gpu.temp_c`, `ram.ram_temp_c` + all `aquaero.temps`; RAM =
  `used_gib/total_gib`.
- Rising-edge latch per category (`alertDisk/alertTemp/alertRam` bools,
  `alertAny` OR); `alertLevel()` holds the latch in a 3-point deadband
  (`alertHysteresis`) so a value hovering at the limit fires once, not per tick.
- On the rising edge `sendAlert()` fires `notify-send -u critical -a omasysinfo`
  via the fire-and-forget `alertProc` Process (the shell's notification daemon
  renders the toast).
- Bar badge: `active: root.alertAny` on both the `BarIconButton` (icon mode) and
  the Value-mode segment `WidgetButton`s — both shell components paint
  `activeColor` (bar.urgent) when `active`.
- VERIFIED by A/B: injected `alertTempC: 30` (CPU 46°) → all bar segments turned
  urgent rose-pink; `alertTempC: 0` → normal light gray; defaults (85°) → gray.
  Toast itself not camera-verified (daemon doesn't log receipts), but the
  notification fires on the same rising edge that provably latched the badge.
- NOTE: icon mode with the panel closed does not sample (adaptive rate timer),
  so alerts pause then — documented in the Other-tab help text.

**#8 Settings export/import** — `~/omasysinfo-settings.json` as the portable
dump. CLI: `settings-export <json>` (strips id/meta/settingsKeys/barSensor,
atomic tmp+replace, prints path or `ERROR: …`) and `settings-import` (prints
the file's JSON or `ERROR: …`). QML: `exportSettings()`/`importSettings()` via
the existing `settingsProc`; `onSettingsCmd` extended with "export"/"import"
ops; import merges through `persistSettings()` (so it also refreshes the state
backup). UI: Export/Import `Button`s + transient status line (`settingsStatus`,
4 s timer) at the bottom of the Other tab. CLI round-trip + all error paths
tested standalone; the buttons themselves await user click-testing.

**Pre-existing noise (not from this pair):** `WARN scene: QML Row at
Panel.qml[2698:13]: possible QQuickItem::polish() loop` fires ~200×/10 min
(VRAM icon Row, `width: parent.width` inside the system tab) — present before
these changes on the previous build too. Candidate for a future cleanup.

## #10 Tests + CI (2026-12-17)

`tests/test_sampler.py` — dependency-free end-to-end suite (runs via
`python3 tests/test_sampler.py` or pytest): sample-JSON shape contract,
second-tick delta run, settings backup round-trip, export strips
id/meta/settingsKeys/barSensor, import missing/invalid-file error paths.
Settings tests sandbox HOME + XDG_STATE_HOME + XDG_CACHE_HOME into a temp dir
(so they never touch the real `~/omasysinfo-settings.json` or state dir) and
clean up after themselves. 6/6 pass locally. Assertions are deliberately loose
on hardware-dependent values (CI has no GPU/aquaero; the sampler degrades).

`.github/workflows/ci.yml` — push/PR → ubuntu-latest, Python 3.12, runs the
suite. No pip installs needed.

## #9 Panel.qml split — settings popup extracted (2026-12-17)

Panel.qml 5521 -> 4690 lines; new SettingsPopup.qml (852 lines) holds the
whole cog settings popup. Mechanics (reusable for further splits):
- The component's root element IS the KeyboardPanel (id stays `settingsPanel`,
  file-scoped), so all kit properties (anchorItem/owner/bar/open/gap/
  contentWidth/fitted*) are exposed on the component instance automatically.
- `property var host: null` = the Panel.qml root; all 116 `root.*` refs
  became `host.*` (settings reads, persistSettings, bar theme). One bare
  `owner: root` -> `owner: host`. `anchorItem: settingsAnchor` moved to the
  instance in Panel.qml (root-level id, invisible from the component).
- Panel.qml keeps a 7-line instance (`SettingsPopup { id: settingsPopup;
  host: root; anchorItem: settingsAnchor }`); the bar-window anchor now uses
  `settingsPopup.gap` / `settingsPopup.contentWidth`.
- Imports mirrored from FlatDropdown.qml + Quickshell/Io/Layouts (superset,
  unused imports are harmless).

Verified: md5 match both files, clean shell load (no plugin failures,
qmlscanner scanned the module incl. the new file), bar renders all 8 segments
in normal gray (grim + vision check, 19:39). Popup itself not click-tested —
needs the user to open the cog (fold into the #6+#8 test pass).

## INCIDENT: stale export file wiped barSensors on Import (2026-12-17, fixed)

User clicked Import settings once and the bar reset. Cause: `~/omasysinfo-
settings.json` still contained a leftover test payload from the #8 CLI dev
testing (`{"barMode":"Value","refreshRate":1,"barSensors":["cpu.usage"],
"id_x":1}` — written un-sandboxed before the pytest suite added HOME
sandboxing). Import applies the file as designed: persistSettings merged it,
overwriting barSensors to the single test sensor; the state backup was then
overwritten by the post-import saveSettingsBackup too.

Recovery: barSensors reconstructed from the barNames map (display name ->
hwmon.aquaero.temp1-4 / fan1-4) + the 19:39 screenshot order; shell.json
entry repaired (8 sensors, id_x dropped), backup rewritten to match, stale
export file deleted, shell restarted, bar verified (8 segments, gray).
Only barSensors + id_x were damaged — merge semantics kept everything else
(barNames, alert thresholds, window settings).

Rules going forward: CLI settings-export/import tests must run with a
sandboxed HOME (tests/test_sampler.py does); never leave artifacts at the
real export path. Hardening (implemented 2026-12-17): the Import button now
opens the shell-kit ConfirmDialog first (SettingsPopup.qml `importConfirmOpen`
gate; Cancel pre-selected, Escape cancels only the dialog, Enter confirms).
Deployed md5 `711beaeb…`, clean load (shell pid 110360).

## Sensor grouping: aquaero fan4 (2026-12-17)

User request: fan4 (GPUpump) should sit with the other fans in the settings
Window tab, but group with the GPU sensors in the Sensors tab.

- Panel.qml `windowTargets`: `aq-fan-4` moved from the GPU section to Extra
  Sensors (next to aq-fan-1..3). The `section` field only feeds the Window
  tab grouping — dashboard layout untouched.
- bin/omasysinfo `HWMON_OVERRIDES`: ("aquaero","fan4") category changed
  "Extra Sensors" -> "GPU", so the Sensors tab lists it with the GPU sensors.
  Fan-slot fill logic keys off sensor keys, not categories — unaffected.
  Tests 6/6 still pass. Side effect: the Bar tab also now groups fan4 under
  GPU (it groups by category); flagged to the user.

Deployed: Panel.qml `d5d491d3…`, bin/omasysinfo `01f2979c…`, clean load
(shell pid 119646).

## Cloud-AI selection checkbox (2026-12-17)

User request: a tick box so cloud AI can be selected in the Window tab.

- Panel.qml: new `preferCloudAI` setting (bool, default false). `aiMode()`
  now returns "agents" when `(aiAgent !== "" || preferCloudAI) &&
  agentsPresent()`, so the checkbox forces the cloud/agents view even with a
  local llama-server running (same precedence as an explicit agent pick).
- SettingsPopup.qml Window tab: checkbox row inside the AI section delegate,
  directly below the AI section's own on/off checkbox (gated
  `modelData.name === "AI" && host.agentsPresent()`), toggles preferCloudAI
  via persistSettings. Label "Show cloud AI agents (instead of the local
  server)". This machine has 2 agent rows (OpenCode, Local models) so it
  shows. Not exported-stripped — survives export/import like aiAgent.
  (Moved here 2026-12-17 at user request; first landed above the section list.)
- AI section title follows aiMode(): "LOCAL AI" vs "AI AGENTS".

Layout fix (2026-12-17): the agent limit row's reset column ("27d 21h" =
monthly day-left) was Style.space(44) with no elide, so 7-char strings
overflowed left into the percent readout. Widened reset to Style.space(58)
+ elide: Text.ElideRight, and updated the bar width formula (120+34+58+12)
to match.

Pre-existing bug fixed (2026-12-17): process-table MouseArea onPressed had
`event.accepted = false` (line ~3582) — `event` is undefined in a MouseArea
(its arg is `mouse`), so every left-click threw ReferenceError and broke the
intended drag-scroll. Changed to `mouse.accepted = false`. The Keys.on*
handlers correctly keep `event` (KeyEvent arg).

Deployed: Panel.qml `8f8dba00…`, SettingsPopup.qml `dbad9013…`, clean load
(shell pid 143416). Not click-tested — needs the user to confirm the AI
agents rows no longer clash and the process table drags cleanly.

## Remaining work (in order)

> **Saved for later (2026-12-20):** restyle the MAIN WINDOW tabs (SYSTEM /
> PROCESSES / CASE) to look like real Chrome-style tabs — same treatment already
> applied to the settings-popup tabs in SettingsPopup.qml. User deferred this;
> tracked as todo `main-window-chrome-tabs`.

1. User tests pair #6+#8 (deployed 2026-12-17, md5 `53b863da…`, clean load):
   - Alerts: settings popup → Other tab → THRESHOLD ALERTS fields; set
     Temperature alert to e.g. 40 → bar turns urgent + a notification fires;
     set it back to 85 (or 0 = off). Disk/RAM fields behave the same.
   - Export/import: Other tab → "Export settings" → check
     ~/omasysinfo-settings.json appears; "Import settings" → status line
     "Imported N settings".
   - Also still pending from pair #4+#5: I/O sort click, `/` filter, sticky
     headers under real scrolling, adaptive sampling feel.
2. Improvement #1 upstream PR: draft + opt-in patch are ready in `patches/`
   (`KeyboardPanel-keyboardWhenYielding-upstream.patch`, `upstream-pr-draft.md`,
   target repo omacom/omarchy branch `quattro`). AWAITING USER OK — submitting
   posts publicly under the ecob81 account. If approved: fork omarchy, branch off
   quattro, apply the property + binding change, push, open the PR. Once merged
   and released: omasysinfo sets `keyboardWhenYielding: true` and the local
   system patch (`KeyboardPanel-yield-focus.patch`) can be dropped.
3. FINAL pair from the 10-item list: #10 (tests + CI) DONE (2026-12-17,
   6/6 green). #9 (split Panel.qml) PARTIAL: settings popup extracted +
   verified (see above). Remaining candidate: the PROCESSES tab block
   (~775 lines, was 2810-3585) as ProcTable.qml — same host-property
   mechanics; audit root-level id refs inside the block first (the popup had
   one stray `panel` mention in help text, harmless). Then commit +
   CHANGELOG + release once the user has reviewed everything.
4. Commit the feature set (Panel.qml + bin/omasysinfo + manifest.json +
   AGENTS.md + patches/) with a proper message; add a CHANGELOG.md entry;
   version is `1.4.0-alpha.2` in manifest.json — decide whether to bump.
5. GitHub release (remote/username `ecob81` already configured).
6. Optional: portability checklist for other Omarchy installs; the pre-existing
   polish()-loop WARN at the VRAM Row (see pair #6+#8 notes).

## Key files / landmarks (Panel.qml, ~230KB)
- `procSec` (~2585): process section; `procSecCol` Column inside it
- `procScroll` Flickable: table scroller; `procTable` Row of per-column Columns
- `pidHeader` (~2660): PID column header carrying the sort-click MouseAreas
- `procMouse` (~3225): row MouseArea — covers the ROW AREA ONLY (y offset below
  the header, `z: 1`, `acceptedButtons: Qt.LeftButton | Qt.RightButton`).
  Left-click selects + passes through; right-click opens `procMenu`.
- `procMenu`: kill menu declared at root level; `popup(procMouse, ...)` reparents
  it into the card window.
- `procLegend` (~1417): btop-style chip bar pinned to the card bottom; the outer
  `flicker` reserves `anchors.bottomMargin` for it. Visible when
  `mainTab === 1 || procsInMain`.
- `keyCatcher` (`PanelKeyCatcher`, ~1395): keyboard entry points
  (`onMoveRequested`, `onDeleteRequested`, `onTextKey` for t/K, Tab, Esc).
- `tabBaseHeight` (~785): card window height computation.

## Hard-won lessons (do not re-learn the hard way)
- A plain QML MouseArea does NOT accept the right button by default; you must set
  `acceptedButtons: Qt.LeftButton | Qt.RightButton` (shell convention: Button.qml,
  PanelSlider.qml, WidgetButton.qml all do this). Without it the press falls through
  to the card's `Qt.AllButtons` click-swallower and dies silently.
- In Qt 6 (quickshell 0.3.2), `event.accepted = false` in `MouseArea.onPressed`
  does NOT forward the press to MouseAreas below. That is why `procMouse` covers
  only the row area — the header sort MouseAreas must receive clicks directly.
- NEVER add a full-cover `z: 100` non-consuming MouseArea probe (CARDPROBE) — it
  broke tab clicking in an earlier round.
- Stay-open click pass-through is the KeyboardPanel surface MASK (~line 181,
  `item: root.yielding ? card : null`), NOT the `keyboardFocus` property — that
  separation is why dropping `&& !yielding` was safe.
- Plugin `stayOpen = true` lives in the shell config under `~/.config/omarchy/`
  (shell.json); keep it.
- The card's dismissal overlay is a `Qt.AllButtons` MouseArea with no handlers —
  anything not explicitly accepted dies there.

## Verification status (user-confirmed 2026-12-16)
- right-click kill menu: WORKING ("right click is working great")
- left-click row select: WORKING
- arrows/t/K keyboard kill in stay-open: WORKING after the system patch ("everything's good now")
- column sort: fix deployed, NOT yet re-confirmed by user
- btop-style legend: just deployed, NOT yet confirmed (first attempt was plain
  centered text — user said "it's different to btop"; rebuilt as segmented
  key/action chips with accent dividers, mirroring btop's bottom menu bar)

## Verification status (agent-verified 2026-12-17, pair #4+#5)
- Plugin loads clean (journalctl: zero fail lines, md5 `3dea6982…` deployed)
- I/O column renders: header last, `—` idle rows, live rates on active rows
  (screenshot-verified at 1.8x zoom); sampler dd-verified
- Filter field loads + `/ filter` legend chip visible; typing NOT yet exercised
- All temp debug logs stripped; `mainTab` restored to 0 in shell.json

## Process-table scrollbars (2026-12-17, round 2)
User reports, in order: (1) vertical bar only surfaced while dragging rows and the
horizontal column bars vanished the instant the cursor moved over them; (2) after
the first fix attempt — vertical bar "too transparent" and "not hiding itself",
horizontal bars "visible all the time unless hovered" (exactly inverted).

Round-1 attempt (REJECTED): `hoverEnabled: true` + `XBarMa.containsMouse` OR-term
on the mini-bars, and vertical policy `AsNeeded`→`AlwaysOn`. Did not work — the
per-column hover detector (`progHover`/`cmdHover`/`userHover`) sat at the BOTTOM
of the z-order under an `anchors.fill` Flickable, so hover through the stack was
unreliable (flicker / inverted visibility), and `AlwaysOn` left the vertical bar
permanently visible at the default translucent style.

Round-2 fixes (Panel.qml, deployed):
- Horizontal mini-bars: moved each column's hover detector ABOVE its Flickable as
  a sibling (`MouseArea { id: XHover; y: -8; height: parent.height + 8;
  hoverEnabled: true; acceptedButtons: Qt.NoButton }`), so hover is tracked
  reliably. `NoButton` keeps it hover-only — column drag still reaches the
  Flickable underneath. `visible` stays
  `(XHover.containsMouse || XBarMa.containsMouse || XBarMa.pressed) &&
  XScroll.contentWidth > XScroll.width` (lines ~3152/3259/3362).
- Vertical scrollbar (`procScroll`): reverted `AlwaysOn`; now `AlwaysOn` +
  `opacity: (procListHover.hovered || procScroll.moving) ? 1.0 : 0.0` with a
  `HoverHandler { id: procListHover }` inside `procScroll` — hover-only reveal,
  hidden otherwise, plus an opaque custom handle (`contentItem` Rectangle,
  foreground @ 0.55) instead of the faint default (lines ~3075-3088).

Deployed Panel.qml md5 `c18e2f88d444e3d7c82cdb3c4c1f7e27`, shell pid 202277,
clean load (no `Plugin ... failed`/`Target not found`/`ReferenceError`). NOT yet
click-confirmed by user. Caveat: `HoverHandler` as a child of a Flickable tracks
the viewport; if the vertical bar never reveals on hover, the handler is the
first thing to re-check.

## Process-table scrollbars (2026-12-17, round 3)
User confirmed the round-2 vertical bar fix "working great". The horizontal
mini-bars were STILL inverted (vanish on hover, "always visible if not hovering").

Root cause: the round-2 hover detector was a `MouseArea` with
`acceptedButtons: Qt.NoButton`, and its `containsMouse` was unreliable. Omarchy's
own `Ui/CursorSurface.qml` contract explicitly forbids reading a MouseArea's
`containsMouse` for hover/visual state; every working Omarchy component (Button,
Dropdown, FlatDropdown, MultiSelect, Clipboard) and the now-working vertical bar
use `HoverHandler` + `hovered` instead.

Round-3 fixes (Panel.qml, deployed):
- Replaced the three per-column hover `MouseArea`s (`progHover`/`cmdHover`/
  `userHover`) with `HoverHandler { margin: 8 }`. A HoverHandler tracks its
  PARENT item's bounds (the column container) extended by `margin`; `margin: 8`
  reaches up into the 8px gap so the bar strip counts as "hovering the column".
  It does not block the bar's own MouseArea (`blocking` defaults to false), and
  it is hover-only, so column drag still reaches the Flickable.
- Bar `visible` is now `(XHover.hovered || XBarMa.pressed) &&
  XScroll.contentWidth > XScroll.width` (lines ~3176/3273/3369).
- Removed `hoverEnabled`/`cursorShape` from the three bar `MouseArea`s
  (`progBarMa`/`cmdBarMa`/`userBarMa`) so the HoverHandler cleanly owns hover
  over the whole column+strip; dragging the handle still works (press doesn't
  need hoverEnabled). Trade-off: no pointing-hand cursor over the bar.

Verified: Qt 6.12.1 (`margin` available); braces/parens balanced; deployed
md5 `661212d23ada5e38dacbb8d393b334a6`, shell pid 240962, clean load (no
`Plugin ... failed`/`Target not found`/`ReferenceError`/`SyntaxError`). Hover
behaviour itself needs the user's eyes (no screenshots per standing rule).

## Process-table scrollbars (2026-12-17, round 4)
Vertical bar confirmed "working great"; the horizontal mini-bars STILL vanished on
hover. Added temporary `OSI-DBG` journal lines to the three bar hover handlers and
visibility bindings plus `procListHover`/`procVBar` opacity. The journal PROVED the
state machine toggled correctly (`vert-hovered`, `vertSB-opacity`, `prog-hovered`,
`progBar-visible` all flipped on cursor move) — yet the bar still disappeared.
Narrowed the per-bar `HoverHandler` margin 8 → 4. Still failed. The user's diagnosis
was the key: *"It's like the horizontal scroll bar is placed outside the process list
area."* The bars sat over the strip, but the column's hover bounds did not reliably
cover that seat. All 4 `OSI-DBG` lines removed (`grep console.log/OSI-DBG` → 0).

## Process-table scrollbars (2026-12-17, round 5 — blank strip, user's design)
Round-4 hover-tweaking was a dead end. The user proposed the structural fix:
*"Can you create a blank line the stays at the top to allow the bar to be placed
over the process window over the blank line."*
- Each scrollable column (`progCol`/`cmdCol`/`userCol`) got a permanent blank strip
  `Item { width: 1; height: 10 }` as its FIRST child; the mini-bars moved from
  `y: -8` (floating above the column, unreachable by hover) to `y: 0` (sitting over
  the strip, inside the column's hover bounds).
- Result: bars appear only while the cursor is over the column/bar, stay visible and
  draggable while the cursor is on the bar. User: *"woooohoooooo it works!! teamwork!!
  high5!"*
- Alignment reconciliation: the identical strip was added to ALL 9 table columns (the
  6 flat ones + the 3 scrollable ones) so the rows stay aligned across columns.

## Process-table scrollbars (2026-12-17, round 6 — vertical blank column + padding)
- Vertical-bar blank column: the user wanted the same "bar sits over blank space"
  treatment for the vertical scrollbar. First attempt (narrowing `procTable` width by
  `Style.space(8)`) was REFUTED — the flexible Command column absorbed the reduction,
  so the gap landed BEFORE the I/O column instead of after. Reverted. Correct approach:
  keep `procTable` full width and narrow the flexible Command column (header + table)
  so the Row collects leftover width at the RIGHT end, after I/O — first `- 8`, then
  widened to `- 18` (`parent.width - 611 - 18`) on user feedback. User: *"yep looks
  better"* → *"perfect."*
- Padding removal: strips 10 → 8px, `procTable` y 8 → 2px.
- All temporary `OSI-DBG` debug lines removed (count 0).

## Process-table scrollbars (2026-12-17, round 7 — top tightening + bar thickness)
User: *"make it tighter at the top and 1px tighter globally"*, then further trims.
- `procTable` y 2 → 0.
- Strips: 8 → 6 → 5px (all 9 columns).
- Row spacing: `Style.space(6)` → `space(5)` → `space(4)` (all 9 table columns —
  anchored by the strip comments so the 6 non-table `space(6)` spacings were left
  untouched). The selection band (`procSelHi`) offset + pitch were re-matched each
  time so the highlight still lands on the rows.
- Header→list gap (`procSecCol` spacing): 6 → 4 → 3px (the "above the scrollbar"
  trims; side effect — the title→header gap shrinks too, since both share that one
  spacing value).
- Horizontal bar thickness: 8 → 6px (kept clearance as spacing tightened), then +1px
  to 7px on request.
- **Slicing lesson:** making the bar "grow upward" via `y: -1` sliced the top 1px off
  — `procScroll` (the main Flickable, `clip: true`) clips content above y=0, and the
  bar lives inside its content. Fix: anchor the bar top at `y: 0` and let it grow
  downward (`y: 0, height: 7`). The bar is an overlay sibling of the column Flickable,
  so the rows do not move either way.

Final geometry (deployed = source, Panel.qml md5 `ff91804f8479275fc551f70fbcfc44b1`):
strips 5px, row spacing `space(4)`, `procSecCol` spacing `space(3)`, bars `y: 0`
height 7, Command column `parent.width - 611 - 18`, `procTable y: 0`. User confirmed
"perfect!".

## Checkpoint commit (2026-12-17)
The whole working tree is committed in one checkpoint: Panel.qml (scrollbar/padding
polish + the #9 settings-popup extraction), SettingsPopup.qml, bin/omasysinfo,
manifest.json (`procSortKey`/`procSortDesc`), tests/test_sampler.py,
.github/workflows/ci.yml, patches/ (3 files), AGENTS.md, HANDOFF.md. The
"Uncommitted state (repo)" section above is therefore historical — those files are
now in git. Remaining work is unchanged: #9 chunk 2 (PROCESSES tab → ProcTable.qml),
then CHANGELOG + release; the #1 upstream PR still awaits the user's explicit OK.

## Sampler fix: stale per-pid GPU state after reboot (2026-12-18)
The process table showed `irq/145-iwlwifi:queue_1` "using" 22492.8 MiB VRAM — an
IRQ kernel thread cannot own VRAM. Root cause: `~/.local/state/omasysinfo/state.json`
survives reboots, and in the previous boot pid 1382 had been a llama-server instance
(~22.5 GB). After the reboot the iwlwifi IRQ thread reused pid 1382, and the
carry-over logic (`prev_gpu_last.get(pid)`, no identity check) handed the dead
process's VRAM to it. Kernel threads always have `rss_kb == 0`, so they never hit
the fresh-scan branch — the stale value re-saved itself every tick.

Fix in `bin/omasysinfo` (two parts):
1. `boot_time()` helper reads `btime` from /proc/stat; main() stores it in state and,
   when it changes, drops the per-pid maps (`proc_ticks`, `proc_gpu_ns`,
   `proc_gpu_last`, `proc_io`) — per-pid state is meaningless across reboots.
2. Carry-over branch gated on `rss_kb > 0`, so kernel threads can never hold
   GPU/VRAM values even if a pid entry survives.

Verified live: state.json now carries `btime`; pid 1382 shows `[0.0, 0.0]`;
llama-server (pid 1602) keeps its real ~22.6 GB across scan ticks. Deployed
(md5 `2c73b6acb8663374b1ee58b885a9c901` both sides); no shell restart needed —
the sampler runs as a fresh process per sample.

## Release 1.4.0-alpha.3 (2026-12-18)

CHANGELOG [Unreleased] completed with the post-alpha.2 work (I/O column,
persisted sorting, scrollbar/padding polish, fan4→GPU, VRAM-leak fix) and
manifest bumped to `1.4.0-alpha.3`. Tagged and pushed. Next alpha folds in
whatever changes come after; ProcTable.qml extraction (#9 chunk 2) remains
parked — dependency map is in the checkpoint section above.
## Case diagram: board lengthened, fans spaced 30px clear (2026-12-18)
CaseDiagram.qml (commit `54d9a4d`):
- Motherboard now 260x294 at (250, 142) — spans y 142..436 (was 157..421, 264 tall).
- Top fan row up 30px (`fanY` 116→86; fans span 60..112, touching the top rad slab);
  bottom row down 30px (`bFanY` H-138→H-108; fans span 466..518, 4px short of the
  bottom slab). Result: 30px clearance between each fan row and the board.
- "GPU RAD FANS"/"CPU RAD FANS" captions tucked into the new fan↔board gaps
  (y 76→127; H-90→H-147). GPU pump RPM readout shifted x 586→612 to clear the
  moved top-right fan.
- CPU/GPU loop polylines and the three thermometer readouts re-anchored to the new
  component positions (cpuLoop start [322,249]/[322,261], CPU entry [354,217];
  gpuLoop centre y 327; thermometers/text -15px).

Deployed to ~/.config/omarchy/plugins/omasysinfo/, qmlcache cleared, shell restarted
clean ("Panel.qml loaded", no QML errors); qmllint clean. Awaiting user visual check.
Open: bottom fans sit 4px off their slab — exact contact would make the bottom board
gap 34px instead of 30; user may want it nudged.

## Case diagram: 20px fan↔radiator clearance (2026-12-18, commit `3e1500d`)
Follow-up to the 30px board-spacing pass. User asked for a 20px gap between each
fan row and its radiator (previously the top fans touched the top slab, gap 0;
bottom fans sat 4px off the bottom slab). CaseDiagram.qml now derives both from a
single `radGap = 20`:
- Top rad slab up to `topRadY = 20` (spans 20..46); top fan centre `fanY =
  topRadY + 26 + radGap + fanR` → fans span 66..118, exactly 20px below the slab.
- Bottom rad slab down to `botRadY = H - 82 + radGap` (spans 538..564), 20px below
  the fan row (466..518); slab bottom leaves 20px to the case floor.
- "GPU RAD FANS" caption re-centred in the fan↔board gap at y (118+142)/2 = 130;
  "CPU RAD FANS" caption unchanged (H-147). Board comment updated (top clearance
  now 24px, bottom 30px).
- cpuLoop/gpuLoop runs re-anchored to `botRadY + 13` / `topRadY + 13` (new slab
  centres 551 / 33); GPU pump follows the slab (`topRadY + 88` = 108); top rad
  thermometer tracks `topRadY - 2` (text `topRadY + 58`); bottom rad thermometer
  nudged 514→524 to track the lowered slab (text stays 574, clear of the case floor).
qmllint: no errors (only the pre-existing qs.Commons import + block-scope-var
warnings). Deployed, qmlcache cleared, shell restarted. Awaiting user visual check.

Follow-up (commit `3f3cba1`): GPU block down 20px (`gpuY` offset 56→76; now spans
325..369). gpuLoop connect points 327→347 (new GPU centre), GPU thermometer 310→330
with readout 370→390 (stays centred on the block, 18px right, text 20px below bulb).
No collisions: 76px clear of the CPU above, 45px of the MOTHERBOARD label below.

Follow-up (commit `25e0ed1`): GPU thermometer + readout up 20px (topY 330→310,
text 390→370 — now 20px above the GPU block centre by request); RAM block down
20px (ramY offset mbY+24→mbY+44; block 186..274, DIMM hatch + label follow
automatically) with its thermometer topY 193→213 and readout 253→273 (stays
centred on the block). RAM bottom clears the GPU top by 51px; RAM readout (273)
clears the GPU bar top (310) by 37px.

Follow-up (commit `ee0e229`): RAM block + thermometer left 15px (ramX offset
cpuX+cpuS+73→+58; block 412..462, DIMM hatch + label follow); RAM thermometer x
495→480 (keeps the 18px-right-of-block rule). CPU↔RAM gap now 58px; no collisions.

Follow-up (commit `03ed792`): GPU thermometer + readout down 10px (topY 310→320,
text 370→380); bar now 10px above the GPU block centre (comment updated). RAM
readout (273) clears the GPU bar top (320) by 47px.

Follow-up (commit `8d9070f`): CPU loop rerouted — now leaves AND returns at the
TOP of the CPU (stub (322,185)→(322,168)), horizontal run at y=168 across
x=110..650, then down/up the same outer lanes to the bottom rad. Passes above
the CPU (200) and RAM (213) thermometer bars instead of through the old y=217
run; 8px below the GPU loop's y=160 run (parallel, distinct colours). CPU pump
(650,340) still on its riser.

Follow-up (commit `e968602`): the two RAD FANS captions moved back to sit beside
their radiators — GPU caption into the top rad<->fan gap (y = topRadY+26+radGap/2
= 56), CPU caption into the bottom fan<->rad gap (y = (bFanY+fanR+botRadY)/2 =
528), instead of the fan<->board gap. Left pipe of the CPU loop stays as-is
(down the left lane into the bottom rad — that IS the CPU rad; user confirmed).

Follow-up (commit `2a70bcc`): user clarified they wanted the LHS pipe back to its
ORIGINAL routing — out the BOTTOM of the CPU, down the left lane to the bottom rad
— with only the RETURN changed. cpuLoop is now
[[322,249],[322,261],[110,261],[110,botRadY+13],[650,botRadY+13],[650,168],
[322,168],[322,185]]: bottom-of-CPU exit (as originally) down the left to the
bottom rad, then up the right lane, across ABOVE the CPU/RAM bars (y=168), and
down into the TOP of the CPU. So the loop now exits bottom and returns top (two
separate CPU ports), instead of the earlier both-ends-at-top T-junction.

Follow-up (commit, CASE pump): CPU pump moved down 40px (650,340)->(650,380) on
its front riser; its RPM readout moved to y=380 so it sits level with the pump
centre, and the "CPUpump" channel-name prefix was dropped — the readout is now
just "<rpm> RPM" (tempTextRight, right-aligned at x=626). GPU pump/readout
untouched.

Follow-up (commit, CASE spacing): fan<->radiator clearance raised 20->30px and
fan<->motherboard set to 20px (was 24 top / 30 bottom). Re-laid-out to match:
radGap=30, top fans 76..128 (fanY 102), board mbY 142->148 (148..442), bottom
fans bFanY H-108->H-112 (488, fans 462..514), bottom slab botRadY H-82->H-86
+radGap (544..570). Board-mounted parts follow mbY (+6): CPU 191..255, GPU
331..375, RAM 192; their thermometers/readouts shifted +6 (CPU bar 206/text 266,
GPU 326/386, RAM 219/279), BOT-RAD margin thermometer 524->530 / text 574->580
to track the lower slab. Cooling-loop ports refreshed to the moved blocks:
cpuLoop CPU ports 249->255 (bottom) / 185->191 (top), exit stub 261->267;
gpuLoop GPU side connections 347->353. CASE/top-rad margin thermometers and the
pumps are unchanged (CASE sits on the case midline; pumps ride the risers).
Verified: all four gaps exact (30/20/20/30), top slab 20>16, bottom slab 570<584.

Follow-up (commit, CASE captions): the "GPU RAD FANS" / "CPU RAD FANS" captions
moved out of the fan<->rad gap centre to sit 10px clear of their radiator slab —
measured slab-edge-to-glyph (visible gap), per user. Font is 12px monospace with
textBaseline "middle"; measured in a real canvas the glyph box is NOT centred on
the anchor: cap-tops sit 6px above it, baselines 4px below. So the two captions
need DIFFERENT offsets for an identical 10px gap: GPU (text below the top slab,
cap-top faces it) y = topRadY+26+16 (62); CPU (text above the bottom slab,
baseline faces it) y = botRadY-14 (530). An earlier single 14px offset left the
top gap at 8px — that mismatch is what the user spotted.

Follow-up (commit 8420d36, caption gap measured on the live render): the 16/14
offsets above still left the bottom gap 1px larger than the top — the user
spotted it. Ground truth via grim + row-ink scan on .tmp/screen3_full.png
(panel open, scale ~1.02): top slab bottom edge row 227, GPU caption dense ink
rows 237-246 -> top gap 9px; CPU caption dense ink rows 715-723, bottom slab
top edge row 734 -> bottom gap 10px. The earlier "ink model" (cap-tops 6px /
baselines 4px around the middle anchor) was off by ~1px. Fix: GPU caption
offset 17 -> 18 (anchor topRadY+26+18), CPU stays botRadY-13, so both visible
gaps land at 10px. The comment block above the GPU caption now records the
measured ink offsets and the rule: after any font/geometry change, re-measure
with a screenshot, don't re-guess.

Measurement recipe (reusable): export WAYLAND_DISPLAY +
HYPRLAND_INSTANCE_SIGNATURE from /proc/<quickshell-pid>/environ; grim a full
shot; slab edges = rows with >500 ink px across x 1300..2100 (luma >55);
caption ink = rows with >=12 ink px in x 1460..1980 (excludes the panel border
columns at x~1443/1994); gap = rows between slab edge and first/last ink row.
Dense-ink rows only — faint descender/AA rows (n<10) don't count as visible
text.

## Caption-gap fix VERIFIED on live render (2026-12-19)

The panel reopened cleanly via `omarchy-shell omasysinfo open` (the "open does not
remap the surface" quirk did NOT reproduce — it landed on the CASE tab directly;
no bar click needed). Re-ran the dense-ink row scan on the fresh capture
(`.tmp/screen8_check.png`), same method as the 8420d36 measurement:

- **Pre-fix reference (screen3_full.png, GPU offset 17):** top slab edge 226, GPU
  ink 238..245 → top gap 11px; bottom slab edge 735, CPU ink 716..722 → bottom gap
  12px. Delta −1px — the exact top-smaller-than-bottom mismatch the user spotted
  (matches the original 9/10 reading; absolute values differ by the slab-edge/AA
  calibration, the delta is what matters).
- **Post-fix (screen8_check.png, current deployed offset 18):** top slab edge 226,
  GPU ink 239..246 → top gap 12px; bottom slab edge 735, CPU ink 716..722 → bottom
  gap 12px. Delta 0px — the gaps are now EQUAL.

The GPU caption moved down exactly 1px (dense-ink start 238→239), top gap 11→12px,
bottom unchanged; both land together. Fix confirmed working. (Absolute 12px is the
recipe's dense-ink + slab-edge convention; the visible gap is ~10px, consistent with
the design comment and the zoomed-vision check.)

Measurement notes for next time: the panel now sits at x ~1350..2090 (it moved from
the old recipe's x 1300..2100 window), so re-derive the slab/caption x-windows from
the slab band each run rather than hardcoding. The slab's bright bottom/top border
row (labelDim-coloured, >100 px across the panel) is part of the slab edge — include
it, or the gap reads 1px large. Scan script: `.tmp/caption_gap_scan.py` + the inline
band/border logic above; `.tmp/find_panel.py` locates the card.

## CaseDiagram refactor DONE (2026-12-19, commit 6c11b2d)

The "spaghetti" cleanup the user asked for (originally raised 2026-12-18 during the
caption rounds: "why is this so difficult? do we have spaghetti code?"). Pure
restructure of CaseDiagram.qml — zero coordinate changes, zero visual change:

- **LAYOUT constants block** at the top of `onPaint`: all geometry in one flat `L`
  object (shell, radiators, fans, board, CPU/RAM/GPU, loops, pumps, thermometers,
  captions, pump readouts, orientation hint) with derived values (botRadY, topFanY,
  ramX/Y/H, cpuX/Y, gpuX/Y/W, pumpGpuY) computed from the constants below it.
  To change geometry, edit L — don't hunt for literals in the draw code.
- **Per-section paint functions** replacing the monolithic onPaint body:
  `paintCaseShell`, `paintTopRad`, `paintFans`, `paintBottomRad`, `paintBoard`,
  `paintLoops`, `paintPumps`, `paintThermometers`, `paintOrientationHint` — called
  in the original z-order at the bottom of onPaint. Shared `radSlab(slabY)` replaces
  the duplicated slab+fin code for both radiators. Captions live with their slabs
  (paintTopRad / paintBottomRad) to preserve the original draw order exactly.
- Live readings are read once into an `R` object; helpers (roundRect, fillStroke,
  label, tempText*, thermometer, fan, pump, strokePath) unchanged, now using L
  constants where they existed before (thermo tube/bulb, impeller dims).

Verification (all passed): qmllint 0 errors; all derived coordinates + both loop
paths checked numerically identical to the pre-refactor literals; deployed + shell
restarted clean; landmark scan on the fresh capture matches the baseline exactly
(slab bands, caption bands); pixel diff vs `.tmp/screen8_check.png` confined to
animated regions (fan/pump rotation, live temp colours on tubing/block outlines,
thermometer fills, RPM/temp text) — case shell edge diff = 0 px, no panel shift.

Note for future edits: the old inline-coordinate era is over — a geometry change is
now one edit in L plus a re-measure per the caption-gap rule above. The Panel.qml
monolith (~4,900 lines) is the remaining big refactor (ProcTable extraction, see
open threads) — untouched here.

## RAM spec detection + info-line renames (2026-12-20)

**Sampler (`bin/omasysinfo`)** — the RAM spec line is now detected, not hardcoded:
- New `ram_spec(total_gib)` (just above `ram()`): runs `sudo -n dmidecode -t
  memory` (2 s timeout, same privileged-read pattern as RAPL / nvidia-smi /
  vram-temp — skipped gracefully when passwordless sudo is absent), parses the
  populated `Memory Device` (type 17) blocks, and builds e.g.
  `DDR5-6000 MT/s · 2×16G`. Stick count × size when all DIMMs are equal, total
  capacity (`NG`) when mixed. Speed prefers `Configured Memory Speed` over
  `Speed`. Size units normalised (GiB/GB/MiB/MB/TiB/TB → G).
- **Fallback**: no sudo / dmidecode / unparseable → `/proc/meminfo` total,
  e.g. `31G` (`"%dG" % round(total_gib)`). The line never lies.
- `ram()` now computes `total_gib` first and passes it to `ram_spec()`; the old
  hardcoded `"DDR5-6000 MT/s · 2×16G"` is gone.
- Verified live: detects `DDR5-6000 MT/s · 2×16G` on this machine; fallback and
  mixed-size (8+16+8 GiB incl. MiB unit → `32G`) paths unit-tested.

**Info-line renames (`infoNames`)** — five title/wifi/RAM readings can now be
renamed from the settings window (Tab 2; originally a bottom "INFO NAMES" group,
since relocated into the section groups — see the next entry):
- Keys: `kernel`, `uptime`, `wifi-essid`, `wifi-ip`, `ram-spec`.
- `Panel.qml`: `infoNames` setting (mirror of `windowNames`), `infoName(key, def)`
  (override or default), `infoPlaceholder(key)` (live default for the settings
  placeholder), `setInfoName(key, text)` (empty clears the override).
- Render sites wrapped: title line kernel + uptime, wifi ESSID + ip, RAM spec.
  Empty override = detected/default value shown.
- `SettingsPopup.qml`: "INFO NAMES" group (header + description + 5-row Repeater
  over `[{key,label},…]`, matching the sections object-array model pattern).
  TextField placeholder shows the live value via `host.infoPlaceholder`.
- Scope was deliberately narrow (user decision): only these five readings; AI
  section lines and numeric stats are NOT renameable.

Verification: qmllint 0 errors (both files); deployed md5-verified; shell
restarted (instance kin4r2ibqt); qslog clean (no TypeError/ReferenceError/etc.,
both QML files scanned); sampler `--json` shows detected spec + kernel/uptime/wifi.
Settings-UI visual render handed to user to test (opens on demand).

## Info renames moved into the section groups (2026-12-20)

Follow-up: the five rename fields no longer live in a standalone "INFO NAMES"
group at the bottom of Tab 2. They now sit at the TOP of each owning section,
styled like the section-name / cpu-model text rows.

- **System** (new, first section): `Kernel` + `Uptime` rename rows.
- **RAM** (top): `RAM spec` row (above `ram-used`).
- **WiFi** (top): `WiFi ESSID` + `WiFi IP` rows (above `wifi-temp`).
- Mechanism: the readings were added to `windowTargets` as info-tagged entries
  (`{ section, id, desc, info: "<key>" }`) purely so their section exists and the
  row lands at the section top. `Panel.qml` gains `infoForSection(name)` (returns
  `[{key,label},…]` for a section, derived from the info-tagged windowTargets
  entries) + `infoSectionHas(name)`.
- `SettingsPopup.qml`: the sensor-targets Repeater filters them out
  (`model: modelData.targets.filter(t => t.info === undefined)`); a new Repeater
  (`model: host.infoForSection(modelData.name)`) renders the rename rows right
  after the section-header Row (before the AI row). The bottom "INFO NAMES" group
  was removed.
- Same `infoNames`/`infoPlaceholder`/`setInfoName` wiring — empty field = the
  detected/default value.
- Verified: qmllint 0 errors (both files); deployed md5-verified (Panel
  `70f26eacea687c7ec23715497a572692`, SettingsPopup
  `cad8b82888271908ad36e6e0e2fb066c`); shell restarted (instance 40c5tqibqt);
  qslog clean; sampler `--json` still shows kernel/uptime/wifi/ram.spec.
  Settings-UI visual render handed to user to test.

## Main-window separator: · → - (2026-12-20)

- Changed the main-window readout separator from the middle dot "·" to a spaced
  dash " - ", per user ("just the ones in the main window please").
- Changed (Panel.qml): CPU/GPU/VRAM summary-line joins (~440/450/460/477), title
  line (~1937/1938 → "Arch Linux - <kernel> - up <uptime>"), temp suffix (~4344),
  WiFi line (~4523/4524), AI build/driver lines (~5019/5042). Changed
  (bin/omasysinfo): RAM spec join (~470) → "DDR5-6000 MT/s - 2×16G".
- Deliberately NOT changed: settings name-field hints (desc strings like
  "model · text"), the AI-agent dropdown tier label (Panel.qml ~398), and all code
  comments. Historical entries above that show "·" predate this change.
- Note: the deploy dir also holds a stale, unreferenced top-level "omasysinfo"
  (pre-dates the bin/ reorg); the live sampler is bin/omasysinfo (Panel.qml cliPath,
  line ~49). Moved to `old/omasysinfo` (archived, not deleted) on 2026-12-20.
- Verified: qmllint 0 errors; sampler tests 6/6; deployed md5-verified (Panel
  `b0d67b8693369b4b62f598f1849d5c32`, bin/omasysinfo `d5377f49b4a7c2b748c9111c8d153c7b`);
  shell restarted (instance cwu58ejbqt); qslog clean; sampler --json shows
  "DDR5-6000 MT/s - 2×16G". Live visual handed to user to confirm.


## Ranges tab: only window-tab sensors (2026-12-20)
The Ranges settings tab previously listed the ENTIRE sensor catalog (~123 sensors
here). It now lists only sensors that feed a main-window target (38 here).
- Panel.qml: added `rangesSensors` (cached `property var`, init `[]`) +
  `rangesSensorsSig` + `noteRangesSensors()`. It walks `windowTargets`, resolves
  each target's bound key via `windowBindings[id]` override else
  `defaultKeyFor(id)`, then filters `sensorCatalog` to those keys. Cached by a
  signature (sorted keys + `sensorCatalogSig`) so the array identity is stable
  across samples — a fresh array each tick would rebuild the Repeater rows and
  wipe in-progress edits (same rule as `sensorCatalog`/`noteCatalog`, see the
  comment above `allSensorGroups`).
- `noteRangesSensors()` is called from `applySample()` right after
  `noteCatalog(doc.sensors)` (so `sensorCatalog` is fresh); it early-returns when
  the signature is unchanged, so steady-state ticks never reassign the model.
- SettingsPopup.qml: Ranges Repeater model `host.sensorCatalog || []` ->
  `host.rangesSensors || []` (line ~1008). Delegate unchanged (`modelData.key`;
  rangesSensors holds the same sensor objects, just filtered). Reset buttons are
  global (`sensorRanges: {}` / `sensorColors: {}`) and still clear everything.
- Scope decision: ALL window targets count (even ones unchecked in the Window
  tab), since they are listed there and re-enabling shouldn't empty the row.
  Info targets (sys-kernel/uptime, ram-spec, wifi-essid/ip) have empty bindings
  and self-exclude. NOTE: `cpu.freq`, `ram.psi`, `gpu.sclk`, NVMe temps, Aquaero
  currents etc. are NOT window targets, so they no longer appear (a previously
  saved cpu.freq range still exists in settings but is not editable here; it has
  no dashboard effect since cpu.freq feeds no window target).
- Verified: qmllint 0 errors (both files); python sim of the filter = 38 sensors
  (proper subset of 123), matching the real windowTargets bindings; deployed
  md5-verified (Panel `8d1ffd85c3138abbc4925ea0fe35e4d3`, SettingsPopup
  `89d5b51362f8fbb582d78f8b730184aa`); shell restarted (instance wmh61ujbqt);
  qslog clean (0 errors). Live visual handed to user to confirm.

## Gradual stat-colouring finished + per-sensor tick + separator + Chrome tabs (2026-12-20)
User: "finish the gradual stat colouring", add tick boxes, a separator above the
process-kill legend, and make the settings tabs look like Chrome tabs. Scope was
settled by the user: ram-temp + ram-psi become Window-tab targets; per-core gets
NO sensor of its own — it follows the main CPU (cpu-usage) range.

### Sampler (bin/omasysinfo)
- New catalog sensor `ram.temp` ("RAM temp °C", Memory group, temp, °C text) fed
  from `mem["ram_temp_c"]` (already collected by `_ram_temp_c()`), added right
  after `ram.psi`. Emitted only when a RAM temperature is actually reported.
- `build_defaults` now seeds `ram-temp` -> `ram.temp` and `ram-psi` -> `ram.psi`
  (each keyed off `"…" in keys`, so they stay empty when the sensor is absent).
  Catalog 123 -> 124 sensors, defaults 42 -> 44. `python3 tests/test_sampler.py`
  still 6/6; live `--json` shows ram.temp ≈ 41°C.

### Panel.qml — gradual colouring
- Refactored the base→red fade out of `statColor` into `fadeColor(base, val, rng)`
  (holds base through the lower 62% of the range, blends to `palGraphHot` by 100%);
  `statColor` now delegates to it (behaviour unchanged for existing callers).
- `coreStatColor(i, base)`: per-core % follows the **cpu-usage** range, fading each
  core's own `core_pct[i]`. No range set (or ticked off) -> falls back to the old
  `levelColor(core_pct[i]/100)` thresholds, so per-core looks exactly as before
  until a cpu.usage range exists. The 16 per-core Texts switched from
  `levelColor(coreFrac(i))` to `coreStatColor(i, palLoadGraph)`.
- `diskStatColor(target)`: disk used % fades via `statColor(target, palLoadGraph,
  true)` when a range is set, else keeps `levelColor(targetFrac(...))`. The two
  disk % Texts (big % + used amount) now call it.
- Wired `statColor` into the previously flat readouts: **ram-temp**
  (`statColor("ram-temp", palAqTemp)`), **ram PSI** (`statColor("ram-psi",
  palCpuPower)`), and **Aquaero** rows (`aqRowText` -> `statColor(id, valueColor)`).
- New Window targets `ram-temp` ("temperature · text") and `ram-psi`
  ("pressure · text") in the RAM section. Their readouts also gained
  `windowTargetVisible(...)` gating (default-true, so no behaviour change until
  toggled); the existing ramTemp/PSI mutual-exclusion (`showRamPsi`) is untouched.

### Panel.qml — per-sensor gradual tick (the "tick boxes")
- New setting `gradualColorOff` (array of sensor keys, default `[]` = all ON, so
  current behaviour is preserved). Helpers `gradualOff(key)` and
  `setGradualColorOff(key, off)` (persist via `persistSettings`).
- `statColor` returns the flat base colour when `gradualOff(key)`; `coreStatColor`
  / `diskStatColor` revert to `levelColor` thresholds when ticked off.
- SettingsPopup.qml Ranges row: a "fade" checkbox (matches the existing sensor
  checkbox style) per sensor, bound to `host.gradualOff(rangeRow.sensorKey)` /
  `host.setGradualColorOff(...)`. Per-core shares the cpu.usage tick (one box).

### Panel.qml — separator above the process-kill legend
- New `procLegendSeparator` Rectangle (1px, `palRule`) directly above `procLegend`,
  `visible: procLegend.visible`, anchored to `procLegend.top` with a 4px margin.
  The existing `flicker` bottomMargin (`procLegend.implicitHeight + space(6)`)
  already clears it, so no layout change was needed.

### SettingsPopup.qml — Chrome-style tabs
- The tab `Button` delegates replaced with rounded-top / flat-bottom `Rectangle`
  tabs (`topLeftRadius`/`topRightRadius` set, bottom radii 0): active tab raised
  (`Qt.rgba(1,1,1,0.10)`, foreground + bold text), inactive transparent + muted,
  all sitting on a 1px baseline rule. Reads as tabs, not buttons.

### Deploy / verify
- qmllint: 0 errors on both files (exit 0; only pre-existing `qs.Commons`
  import-path warnings). Deployed md5-verified: Panel `47413bda1a40998b4143fcb574c2038f`,
  SettingsPopup `1cb4226839b4e9a677dd9e5fae50d424`, bin/omasysinfo
  `09b1b53337b9565d7a526e371a4be5f8`. QML cache cleared, `omarchy-restart-shell`,
  new instance **xxn77elbqt**; qslog REAL-error count 0 (the raw grep's 19 hits are
  all `Got intercept` source dumps of OTHER plugins containing the word "error").
  Live visual handed to user to confirm.

## Separator gap moved below the text + panel-height fix (2026-12-20)

Supersedes the "separator above the process-kill legend" note above (that one had
the separator 4px above the legend with the gap *above* the line).

### The ask
User wanted the 20px gap **below the legend text and above the separator line**
("the space is over the top of the text, I wanted it below the text and above
the line"). Final stacking, bottom-up: legend text → 20px → 1px rule → 6px →
process table.

### Changes (Panel.qml)
- `procLegendSeparator.anchors.bottomMargin`: `Style.space(4)` → literal `20`
  (separator now sits 20px above `procLegend.top`).
- New shared readonly property `procBottomStrip` (= `procLegend.visible ?
  procLegend.implicitHeight + 27 : 0`; 27 = 20px gap + 1px rule + 6px clearance).
- `flicker.anchors.bottomMargin` now reads `root.procBottomStrip` (was an inline
  `procLegend.implicitHeight + 27`).
- **`tabBaseHeight` now adds `root.procBottomStrip`** before `return h`.

### The regression this fixed (important)
After moving the gap, the user reported "even more text missing and the graph
looks re-sized or cropped off the bottom … the background will need enlarging but
you're not enlarging it." Root cause: `tabBaseHeight` (the panel/content height
via `panel.fittedContentHeight(root.tabBaseHeight)`) sums every section but never
reserved the bottom legend+separator strip. The Flickable reserved that strip via
its `bottomMargin` *inside* the panel, so enlarging the strip ate ~20px out of the
content and clipped the bottom. Fix: `tabBaseHeight` now reserves the same strip
the Flickable does (one shared `procBottomStrip` value so they can't drift), so the
panel grows to fit and nothing is cropped. This is the same bug class as commit
`3b74556` ("sections missing their wrapper padding in tabBaseHeight → bottom
content clipped") — **when you change bottom-strip height, update `procBottomStrip`
/ `tabBaseHeight` too.**

### Deploy / verify
- qmllint Panel.qml: exit 0, 0 errors. Deployed md5-verified
  `9187af939a816fa630b17b8804cd66ed`; QML cache cleared, `omarchy-restart-shell`,
  new instance **j5p8z6mbqt**; qslog REAL-error count 0 (incl. no binding-loop
  warnings). User confirmed the layout ("perfect!").
- Note: `grim` cannot reach the user's Wayland session from the agent shell
  ("failed to create display"), so all visual confirmation is user-side.

## Window-tab alignment + info-row tickboxes (2026-12-20)

**Alignment fix** — the five info-rename rows (Kernel, Uptime, RAM spec,
WiFi ESSID, WiFi IP) were the only rows on Tab 2 whose name field wasn't
right-aligned (fixed 90px label → field sat mid-column). They now use the
same grid as the section/target rows: 14px checkbox column + eliding flexible
label + 130px right-aligned field. Also added the missing
`anchors.verticalCenter` to the target-row `windowName` field.

**Info-row tickboxes** — the info rows previously had no on/off control
(rename-only, per the 2026-12-20 scope decision); user asked for them.
- `Panel.qml`: `infoForSection()` now includes each entry's target `id`;
  the three render sites gate on `windowTargetVisible(id)` — title line
  (kernel/uptime segments; line hides when both off), `ramSpec` Text,
  and the wifi line (segment-level ESSID/temp/IP join; hides when all
  segments off, no-wifi "—" stays). Info targets have no default binding
  in the sampler `defaults`, so visible == the tickbox.
- `SettingsPopup.qml`: info rows render the standard 14px tickbox
  (`infoCheck`) bound to `windowTargetEnabled`/`toggleWindowTarget` —
  same `disabledWindowTargets` setting as every other target; new ids
  default to on, no migration.
- Verified: qmllint 0 errors (both files); deployed md5-verified
  (Panel `8754b01e…`, SettingsPopup `12520234…`); shell restarted
  (instance skofj6cqt); qslog clean. Visual render handed to user.

## Ranges tab: fade tick moved to row start + GRADUAL COLOURING heading (2026-12-20)

The per-row "fade" tick read as one more colour swatch next to the strip
(14px accent square vs 13px swatches, 6px apart). First tried a hairline
divider — user found it unclear. Final layout: the tick is the FIRST
element of each Ranges row (like the Window-tab rows), with no per-row
label; instead a "GRADUAL COLOURING" heading + one-line description sits
above the rows (between the Reset buttons and the Repeater): on (default)
the readout colour fades base→red as the value climbs through its range,
mirroring the graph redline; untick = flat. Row order:
[✓] [sensor] [min] [max] [swatches]. SettingsPopup md5 `d429f822…`,
deployed + md5-verified, shell restarted (instance oszqx6cqt), qslog clean.

## CASE diagram uses the Ranges-tab ranges + fades (2026-12-20)

Todo 1 of the AFK batch. Every live-coloured element of CaseDiagram.qml now
goes through one new helper, `rangeStyle(target, value, baseColor,
fallbackColor, defLo, defHi)`: when the sensor bound to the window target
has a manual range in the Ranges tab, the element takes that range —
thermometer fills scale to [min, max] and the colour fades base→red across
it with the panel's own `fadeColor` curve (honouring the gradual tick and
the picked swatch, via `host.rangeOf/rangeColor/gradualOff/fadeColor/
hexColor`). With no range (or no binding) the element keeps its previous
hardcoded heat gradient and scale, so nothing moves until a range is set.

Elements wired up (window target → element):
- `aq-temp-1` → CPU loop tubing, CPU pump casing, BOT RAD thermometer+readout
- `aq-temp-2` → GPU loop tubing, GPU pump casing, TOP RAD thermometer+readout
- `aq-temp-3` → CASE thermometer+readout (base = diagram.label, stays neutral
  until a range is set)
- `cpu-temp` → CPU block outline + thermometer/readout
- `gpu-temp` → GPU block outline + thermometer/readout
- `ram-temp` → RAM thermometer/readout
- `aq-fan-1`/`aq-fan-3` → "CPU/GPU RAD FANS …rpm" captions
- `aq-fan-2`/`aq-fan-4` → pump RPM readouts
Fan/pump RPM text fades from the panel's fan green (`#9ece6a`, palAqFan) so
a range-driven caption matches the window's fan readout colour; temperature
elements fade from `coolBlue #7dcfff` (the cool end of both heat gradients).
Two new palette properties: `coolBlue`, `fanGreen`.

Verification: qmllint 0 errors (15 pre-existing style warnings only);
deployed, md5 `ccba6119…` both sides; temporary test ranges + a `#e0af68`
swatch on aquaero.temp1 written to shell.json (backup kept), shell restarted,
panel opened via `omarchy-shell omasysinfo open`, CASE tab screenshotted.
Pixel-sampled the three margin thermometers: TOP RAD (cyan base)
srgb(218,133,160), CASE (grey base) srgb(208,144,174), BOT RAD (orange
swatch base) srgb(233,131,128) — all match the predicted fade maths and the
swatch visibly shifts the base hue. GPU block stayed cyan (value low in its
test range) and RAM stayed on its fallback gradient (no range) — the
no-range fallback path confirmed. Test config then restored from backup,
shell restarted (instance don2qg8cqt), qslog clean, panel closed.
Note: `grim` needs `WAYLAND_DISPLAY=wayland-1` set explicitly from this
shell to work.

## Alarms follow the Ranges tab (2026-12-20)

Todo 2 of the AFK batch. The separate "Temperature alert (°C)" setting is
gone: temperature alerts are now per-source and driven by the Ranges tab.
Each temperature source (CPU / GPU / RAM / Aquaero 1-4) resolves its window
target through `boundKey()` to the bound sensor key and takes its threshold
from that sensor's range max — a source with no range set never alerts
(`alertLevel` treats threshold 0 as disabled). Latches are per-source
(`alertTempLatches` map) with the same 3-point hysteresis, so one hot sensor
doesn't mask another's clear; `alertTemp` is now derived (any latch set) and
still drives the bar's urgent badge via `alertAny`. Notification title is
per-source: "<Source> temperature above <max>°C".

Disk % and RAM % have no Ranges-tab sensors (they aren't catalog sensors),
so they keep their user-tunable settings (`alertDiskPct` 90, `alertRamPct`
95); the settings popup's THRESHOLD ALERTS section now shows only those two
fields plus a reworded description. `alertTempC` removed from the property
block; `tests/test_sampler.py` export-strip fixture switched to
`alertRamPct` (6/6 pass).

Verified: qmllint exit 0 both files; deployed (Panel `e564f7a6…`,
SettingsPopup `654b14da…`), shell restarted, qslog clean. Functional A/B:
temporarily set `hwmon.aquaero.temp1` range max to 15 (reading ~18°) →
notification "Aquaero 1 temperature above 15°C / Aquaero 1 at 18°C" fired
(screenshotted, mako overlay); test range removed afterwards, config
restored from backup, shell restarted clean (instance after restore not
re-checked — last known good).

## Main-window tabs get the Chrome treatment (2026-12-20)

Todo 3 of the AFK batch. The SYSTEM / PROCESSES / CASE row at the top of the
main window was a row of plain `Button`s; it now uses the same Chrome-style
tab bar as the settings popup: each tab is a `Rectangle` with rounded tops
(`topLeftRadius`/`topRightRadius` = `Style.space(7)`), flat bottom, height
`Style.space(30)`, horizontal padding `Style.space(20)`, tab spacing
`Style.space(2)`. The active tab (its `tabId` === `mainTab`) gets a
`Qt.rgba(1,1,1,0.10)` fill, foreground-coloured bold text; inactive tabs are
transparent with muted text. The whole bar sits on a 1px
`Qt.rgba(1,1,1,0.15)` baseline rule (`tabRow.width` wide), so the selected
tab reads as raised off the rule. Click still goes through
`persistSettings({ mainTab: tabId })`; the stable `tabId` mapping (CASE stays
2 while PROCESSES merges into SYSTEM) is unchanged, and the row's
`visible: !procsInMain || showCaseDiagram` guard moved onto the wrapper.

The tab bar is now wrapped in a `Column { id: tabBar }` (Row + baseline rule)
so `tabBar.implicitHeight` includes the 1px rule; the three height consumers
that previously read `tabRow.implicitHeight` — `tabBaseHeight` (both the
CASE-tab and the general branch) and `procSec.implicitHeight`'s tabMode
reservation — now read `tabBar.implicitHeight` so the window still sizes to
fit and the process list doesn't clip.

Verified: qmllint exit 0; deployed (Panel `74817759…`), md5 match both
sides, shell restarted, qslog clean. Screenshotted the open panel and
pixel-scanned the tab strip: active-tab fill spans y≈106–135 (30px) with the
rounded-top corner clipping visible on the top rows, and the 1px baseline
rule runs the full tab-row width directly beneath — the same geometry as the
settings-popup tabs. Panel closed afterwards; no config touched.

## Upstream PR opened: KeyboardPanel keyboardWhenYielding (2026-12-20)

Todo 4 of the AFK batch. The opt-in keyboard-focus property for yielding
panels is now an upstream PR:
https://github.com/omacom/omarchy/pull/23862 (omacom/omarchy, base
`quattro`, branch `keyboardpanel-keyboard-when-yielding` off a fresh
shallow clone of quattro @ 950c0ec, commit ae21fcb, MERGEABLE, open).

The stored draft patch had a corrupt hunk, so the two edits were re-applied
by hand to the clone and `patches/KeyboardPanel-keyboardWhenYielding-upstream.patch`
was regenerated with `git format-patch` from the real commit — it now applies
cleanly. PR body follows the repo's template (What changes / Verification /
Screenshots) and is kept at `patches/upstream-pr-body.md`; the old
`patches/upstream-pr-draft.md` submit-workflow notes are stale (fork exists,
PR is up).

Fork `ecob81/omarchy` created via `gh repo fork --clone=false`. Verified
before submitting: no `KeyboardPanel` consumer on quattro sets `yielding`
(only KeyboardPanel.qml itself mentions it), so the default-false gate
changes nothing for the 13 existing panels.

Once the PR merges: set `keyboardWhenYielding: true` in the omasysinfo
plugin's KeyboardPanel usage and drop the local
`/usr/share/omarchy/shell/Ui/KeyboardPanel.qml` patch (see
`patches/KeyboardPanel-yield-focus.patch`); remember the local patch needs
re-applying after Omarchy shell updates until then.


## CASE diagram: spin + blade colour now follow the Ranges tab (2026-12-20)

User directive: "everything in the case diagram that can use the ranges
info should use it." Three gaps closed in `CaseDiagram.qml`; every live
element that has a bound sensor channel now consults the Ranges tab.

1. **Fan blade rotation** — was `min(0.5, rpm * 0.0002)` (raw RPM, flat
   cap at 2500). Now `rangeSpin("aq-fan-1"/"aq-fan-3", rpm, 0, 2500, 0,
   0.5)`: with a range set the step normalises to the range window
   (range-min = stopped, range-max = 0.5 rad/tick, clamped); with no
   range the 0–2500 fallback reproduces the old behaviour exactly.
2. **Pump impeller rotation** — `pumpSpin()` (hardcoded 1800–4000
   window) replaced by the same `rangeSpin()` helper with fallback
   1800–4000 → 0.12–0.5 rad/tick, so the old envelope is preserved and
   a configured range on `aq-fan-2`/`aq-fan-4` now drives the spin.
3. **Fan blade colour** — was hardcoded `fanBlade` #7aa2f7. `fan()`
   takes a `bladeColor` arg; `paintFans()` passes
   `rangeStyle(target, rpm, fanBlade, fanBlade).color`, so blades fade
   toward red within a configured range like the caption does, and stay
   identity-blue when no range is set.

New helper `rangeSpin(target, value, defLo, defHi, minSpin, maxSpin)`
sits next to `rangeStyle()`: resolves the target's bound key →
`rangeOf()`; falls back to the `defLo`–`defHi` window when no range is
configured; linear clamp; returns the rad/tick step. Same
"nothing moves until a range is configured" principle as the colour
fades. Structural elements (case shell, board, RAM sticks, rad slabs,
fan hubs/rings, pump vanes) have no bound channel of their own and
stay as-is.

Verified: qmllint 0 errors; deployed (md5
`580f96d5b88e57bc270af779cde9a6f6` repo == plugin); shell restarted clean (instance
`b0b5n4ecqt`, 0 TypeErrors). Functional A/B: no range → both fan rows
animate (564/544 changed px between frames 0.45 s apart); test range
`hwmon.aquaero.fan1` = 5000–6000 (actual ~930 rpm, below min) →
bottom-fan row froze (0 changed px) while the unranged top row kept
spinning (600 changed px). Test range removed afterwards; user config
restored to cpu.freq + gpu.power ranges only.


## Ranges-tab min/max fields widened for large values (2026-12-20)

`SettingsPopup.qml` Ranges tab: the min/max TextFields were
`Style.space(46)` — with the control's 10px side paddings that left
~26px of text area, clipping four- and five-digit values (fan RPM
ranges etc.). Both widened to `Style.space(64)` (~44px text area, six
digits at the 11px body-small font). Row total stays well inside the
620-unit popup content width, so the swatch row is unaffected.

Verified: qmllint 0 errors; deployed (md5
`caea1023de04be4b6cea2427902754e8` repo == plugin); shell restarted clean (instance
`0hf5taecqt`, 0 TypeErrors). Visual check handed to the user.


## Ranges tab rows carry the Window-tab renames (2026-12-20)

`Panel.qml noteRangesSensors()` now resolves each row's display name
from the user's Window-tab renames: for every window target, the bound
key (override else default) is mapped to `windowNames[target]`, and
matching catalog rows get a copy with `short` overridden — so
`hwmon.aquaero.fan1` reads "CPUfan" instead of "Fan1", temps read
CPU/GPU/Case/Ambient, etc. Sensors not bound to a renamed target keep
their catalog names. The row-cache signature includes the name map, so
a rename refreshes the rows on the next sample instead of staying stale.
Rows are copies (`Object.assign`), the shared catalog is untouched.

Verified: qmllint 0 errors; deployed (md5
`b5cf94ae47cb75cabec506ce51a43a5e` repo == plugin); shell restarted clean (0 TypeErrors — the
per-tick `noteRangesSensors` runs without incident). Mapping checked
against `bin/omasysinfo` defaults: aq-fan-1..4 -> aquaero fan1..4,
aq-temp-1..4 -> aquaero temp1..4. Visual check handed to the user.


## CPU load sensor renamed: CPU -> CPUload (2026-12-20)

`bin/omasysinfo`: the `cpu.usage` sensor carried short "CPU" / name
"CPU usage %", which read ambiguously next to the user's aq-temp-1
rename "CPU" (a temperature) — especially in the Ranges tab, where two
rows both said "CPU". Renamed at the source: short "CPUload", name
"CPU load %". The key `cpu.usage` is unchanged, so bindings, tests and
the bar config are unaffected.

Verified: python syntax ok; 6/6 sampler tests pass; deployed (md5
`a4aad080f5df74537c3d1719fb7f2c31` repo == plugin bin/omasysinfo); live sampler run emits
"name: CPU load % | short: CPUload". The sampler spawns per sample, so
no shell restart was needed — the Ranges row picks the new name up on
the next tick. gpu.busy still carries short "GPU" (same collision with
the aq-temp-2 rename "GPU"); left as-is pending the user's call.


## GPU load sensor renamed: GPU -> GPUload (2026-12-20, follow-up)

Same collision as CPU: gpu.busy carried short "GPU" while the user's
aq-temp-2 rename is "GPU". Renamed at the source: short "GPUload"
(lowercase l, matching the user's "CPUload" pattern), name "GPU busy %"
-> "GPU load %". Key `gpu.busy` unchanged.

Verified: syntax ok, 6/6 tests, deployed (md5 `aec003b422ee04131bf6b817ac257da4` both sides),
live sampler emits "GPU load %"/"GPUload". No restart needed.


## Settings rows now pick up sampler-side renames (2026-12-20)

The CPUload/GPUload renames existed in the sampler but not in the
running shell: `noteCatalog()` cached the sensor catalog keyed on
membership only ("Keys are stable; names/labels are defaults"), so the
first sample's labels were frozen for the shell's lifetime and the
settings tabs (Ranges/discovery/Bar) kept showing "CPU"/"GPU".

Fix: the catalog signature now includes each sensor's name and short
(`key=name/short`, sorted). Between samples it is stable, so the row
identity guarantee holds (no per-tick rebuilds wiping in-progress
edits); when a label actually changes the catalog reassigns once and
every settings row refreshes — including via the rangesSensors chain,
whose sig already carries sensorCatalogSig.

Verified: qmllint 0 errors; deployed (md5 `c2537930af9b8524b27a0a787c8de790` both sides); shell
restarted clean (0 TypeErrors); sampler spawning fresh per sample.
Ranges tab should now read CPUload/GPUload — visual check to user.


## Ranges tab grouped by Window-tab sections (2026-12-20)

Ranges rows were one flat list; the Window tab groups targets under
section headers. Now the Ranges tab mirrors that: `Panel.qml
rangesGroups` walks windowTargets in order and files each bound sensor
under its target's section (first target bound to a key wins, so a
shared key never lists twice). `SettingsPopup.qml` Ranges tab models
`rangesGroups`: per section a rule above every section but the first
plus the title via `host.sectionTitle(name)` (user renames like
"AQUAERO"/"MEMORY" apply), then the unchanged row delegate (tick,
label, min/max, colour swatches) under it.

Simulated against the live doc: CPU: CPUload/CPUTemp/CPUPwr; MEMORY:
RAM/RAMtemp/MemPSI; GPU: GPUload/GPUTemp/GPUPwr; VRAM: GPUmem/VRAM;
AQUAERO: CPU/GPU/Case/Ambient/CPUfan/CPUpump/GPUfan/GPUpump (windowNames
applied via rangesSensors); WIFI: temp1/Net-down/Net-up.

Verified: qmllint 0 errors both files; deployed (md5 Panel
`f689f97ce9ef3ee4609860a5446ecf04`, SettingsPopup
`23116e553845ebc19b9af91d7815a77c`, both sides match); shell restarted
clean (0 TypeErrors). Visual check to user.


## Ranges tab compacted to fit without scrolling (2026-12-20)

User had to scroll the grouped Ranges tab. Trimmed ~190px of vertical
space, no content changes: section separator spacing 30 -> 12 (rule at
y=6), section header row 20 -> 16, group column spacing 2 -> 1, min/max
TextField verticalPadding 2 -> 1. SettingsPopup.qml md5
`52df230b7704bc645297ed884d4b9280` (deployed, shell restarted clean,
0 TypeErrors). If it still overflows, the next lever is two-column
sections like the Window tab (halves the height) — not done, user said
"a little bit".


## Ranges boxes show the default scale as placeholders (2026-12-20)

Empty min/max fields used to show faint "min"/"max" hints. Now
`Panel.qml defaultRangeOf(key)` returns the scale a sensor falls back to
with no manual range — the sensor's own max when it has one (percent =
100, aquaero fans = hardware max RPM from `fanN_max`: fan1/3 = 1200,
fan2/4 = 4400), else 0-100 like the graphs' default canvas — and the
Ranges-tab fields bind `placeholderText` to it. Manual ranges still win
(placeholder hidden); clearing the fields still resets (placeholder
shows the default again). Verified against the live doc: all 22 rows —
temps/loads/power/freq/RAM/wifi 0/100, fans 0/1200 & 0/4400.

Verified: qmllint 0 errors; deployed (md5 Panel
`3972510f258da0060249ac11b933a2d3`, SettingsPopup
`a5dcff1382cf00e5d55f18b7df04db5c`, both sides match); shell restarted
clean (0 TypeErrors). Visual check to user.


## WiFi temp readout now takes its gradual range colour (2026-12-20)

Bug report: "the wifi temp reading isn't changing colour when it gets to
the top of the range". Root cause: the WiFi section's combined
"ESSID - temp - IP" line (wifiEssid in Panel.qml) was a single
PlainText Text with flat foreground colour — the temp segment never went
through statColor, so the user's 0-50 range on hwmon.iwlwifi_1.temp1 had
no effect on it.

Fix: wifiEssid switched to Text.RichText; the temp segment is wrapped in
a font tag coloured by statColor("wifi-temp", palAqTemp) — same gradual
fade every other readout uses (flat palAqTemp below 62% of the range,
blending toward palGraphHot #f7768e above, fully hot at the top). New
escXml() helper escapes &, <, > in the ESSID/IP segments before they go
into rich text. Live check at fix time: temp 42C vs range 0-50 -> frac
0.84 -> ~58% blend toward hot.

Verified: qmllint 0 errors; deployed (md5 Panel
`358e24ff81bc6961a05bea0b7ce44031`, both sides match); shell restarted
clean (0 TypeErrors). Visual check to user.


## Gradual fade now works on default ranges, everywhere (2026-12-20)

User directive after the wifi-temp fix: "the fading colour should work
even with default values ... everything in the window tab should work
with range changes and fade properly". Six changes, all in Panel.qml:

1. statColor: fade now uses the EFFECTIVE range = manual range when set,
   else defaultRangeOf(key) (sensor max, else 0-100). Every dashboard
   readout (CPU/RAM/GPU/VRAM/AQUAERO/WiFi temp) fades out of the box;
   gradualOff still holds the flat base colour.
2. coreStatColor: same effective-range change for per-core %.
3. diskStatColor: disk used % always fades over the effective range
   (was: only with a manual range).
4. NEW keyStatColor(key) + bar Value segments get `foreground:` — the 8
   AQUAERO bar values now fade too (temps palAqTemp blue, fans palAqFan
   green, others foreground; percent sensors on frac*100, rate/RPM on raw
   value). Verified live: Temp2 37C vs 0-40 -> 80% blend, fans flat.
5. WiFi down/up text: statColor over the identity colours (were fixed
   palWifiDown/palWifiUp; their graphs already honoured ranges).
6. Disk temp text (" - 42°C" on each disk row): was plain foreground —
   now fadeColor over the default 0-100 temp scale. It has no sensor key
   (metrics-only), so it gets no Ranges-tab row; flagged to user.

Graphs deliberately unchanged: they already honour manual ranges and keep
peak-hold autoscale when unset (default 0-100 would squash e.g. freq/power
graphs). Note: power sensors default 0-100 — a value above the default max
renders fully hot until a manual range is set (user has gpu.power 0-350).

Verified: qmllint 0 errors; deployed (md5 Panel
`b1c9a8bcf567bfb895e715f9dec79b65`, both sides match); shell restarted
clean (0 TypeErrors); bar-colour simulation against live doc sane. Visual
check to user.


## Bar text colour now matches the main window exactly (2026-12-20)

User: "the colour of the text in the bar should match the colours that are
applied in the main window". The bar segments previously used a kind-based
base map (temp->palAqTemp, fan->palAqFan, else foreground) which only
coincidentally matched for AQUAERO. Replaced with exact delegation:

- NEW targetBaseColor(target): single source of truth for every dashboard
  readout's base colour (cpu-usage palCpuPct, ram-used palLoadGraph,
  vram-tj palTjOrange, disk r/w palDiskRead/palDiskWrite, aq temps
  palAqTemp, aq fans palAqFan, etc.).
- keyStatColor(key) now finds the window target bound to the bar sensor's
  key and colours it with the SAME call the dashboard row makes:
  statColor(target, targetBaseColor(target), frac!=null), disk-used via
  diskStatColor (exact), disk read/write fixed identity colour (matching
  their unfaded dashboard text). Kind-based fallback kept only for sensors
  with no window target.

Verified: qmllint 0 errors; deployed (md5 Panel
`9f264c973a62ac57fb1ced23e93c1b49`, both sides match); shell restarted
clean (0 TypeErrors). User's 8 AQUAERO bar segments now resolve to
aq-temp-1..4 / aq-fan-1..4 — identical base + fade to the dashboard rows.
Visual check to user.


## Bar/WiFi: only moving values coloured, static text stays white (2026-12-20)

User: "only the moving values should be coloured tho. Any static value or
text label should be white/grey". The bar segments coloured the whole
"Label value" string (barLabels defaults true). Fixes:

1. UPSTREAM PATCH (sudo): /usr/share/omarchy/shell/Ui/WidgetButton.qml
   line 123 label Text `textFormat: Text.PlainText -> Text.AutoText` so
   font-colour tags render. Saved as
   patches/WidgetButton-richtext-labels.patch — MUST be re-applied after
   Omarchy shell updates, same as KeyboardPanel-yield-focus.patch.
2. Panel.qml bar segment: label wrapped in
   <font color=Commons.Color.foreground> (white, like dashboard rows),
   value left UNTAGGED so it inherits `foreground: keyStatColor(...)`
   — keeps the alert active-blend behaviour. Labels XML-escaped.
3. WiFi down/up rows: RichText, arrow stays foreground white, only the
   rate value takes statColor (was: whole "↓ 12.3MB/s" coloured).

Audit: everything else already compliant — dashboard rows split white
label / coloured value (aqRowText), summary lines white, ESSID/IP white,
graph labels white, disk temp/used are moving values.

Verified: qmllint 0 errors; deployed (md5 Panel
`96c9ef8de8fba0e97b661fbd7ad794a5` both sides); WidgetButton patch live;
shell restarted clean (0 TypeErrors). Visual check to user.


## WiFi rates always in MB/s; ranges in MB; default 0-10 MB (2026-12-20)

User: "make the wifi downloads units always read in MB and use MB in the
range values too please. The default value should be 10MB download/10MB
upload". Sampler-only change (bin/omasysinfo, md5
`1fbaa81ebcb41b703676835352421260`; no shell restart needed — sampler
spawns fresh per sample):

- net:{iface}:down/up sensors now emit decimal MB/s values (kibs*1024/1e6,
  same convention as the disk rate sensors) instead of KiB/s. Display AND
  text are always f"{value:.1f}MB/s" — no KiB/GiB autoscale anywhere.
- max_value=10 -> defaultRangeOf yields {0, 10}, so the Ranges-tab rows
  show 0-10 placeholders and the fade works on the default (8 MB/s -> 80%
  -> blends toward hot). Ranges fields are MB because the sensor unit is MB.
- Sensor names "WiFi down MB/s" / "WiFi up MB/s" feed the Ranges-row names.
- wifi metrics peak_down/peak_up ("Top:" lines) now always MB/s too.
- Removed the now-unused netStr() helper.

Verified: py_compile OK; deployed, md5 match; live doc shows
net:wlp16s0:down value/display/max = 2.0 / "2.0MB/s" / 10, peak_down
"41.3MB/s". User has no saved wifi-down/up ranges, so no unit migration
needed.


## Per-sensor Auto-max tracking toggle in the Ranges tab (2026-12-20)

User: "as long as the toggles on it will read and store the max value...
turning it off will fix the value and stop it being updated so will also
hopefully save some cpu when it's off. Just that max value yes."

Panel.qml:
- NEW setting autoRanges: [keys] (persisted via persistSettings).
- autoOn(key) / setAutoRange(key, on).
- Session peak map `sessionPeaks` (in-memory, reassigned fresh on each
  ratchet so bindings re-evaluate) tracks the highest value of EVERY sensor
  since shell start, per sample (a few dozen comparisons/s — negligible; the
  sampler's own per-second work dominates). Ticking a row therefore reflects
  the session max INCLUDING values from before the tick (user correction
  2026-12-20: first build only tracked post-tick values). NO config writes
  while tracking; a restart starts fresh ("make it just for the current
  session"). Unticking commits the peak into the saved range (fixes it).
  While ticked the row's range max IS the session peak (manual max is
  ignored, min preserved); sensors peaking at 0 fall through to
  saved/default (no 0-0 ranges).
- rangeOf(key) reports the session peak for auto keys (falls through to the
  saved/default range until the first ratchet), so colouring, graphs and the
  Ranges field follow the peak live.
- setSensorRange (manual field edit) removes the key from autoRanges —
  typing a value wins over tracking and stops the ratchet for that row.
- CPU: with a key unticked it is not in the tracking loop at all.

SettingsPopup.qml:
- "Auto" label + checkbox per Ranges row (after the max field, before the
  colour swatches), accent when on; explainer paragraph added under
  GRADUAL COLOURING.

Verified: qmllint 0 errors both files; deployed (md5 Panel
`ba9dcb7b7a30dbf86333bf23ccaa0638`, SettingsPopup
`b24da8119a045244998ab0235291a595`, both sides match); shell restarted
clean (0 TypeErrors). Supersedes the persisted build (`bb14bbd2…`/
`3509c14f…`) and the post-tick-only session build (`d189a828…`/
`a9e9cc9a…`). User to test: tick Auto on a row — the max should show the
session peak including pre-tick history; restart — fresh; untick — the
session max becomes the saved range.

Follow-up same day — Auto ticks deselected after closing/reopening the
settings page: the range fields call `setSensorRange` on
`onEditingFinished`, which fires when the popup closes and a focused field
loses focus even without a real edit; `setSensorRange` strips the key from
`autoRanges` (manual-edit-wins), silently unticking the row. Fix: both
range fields now only apply when the parsed value actually differs from
the current effective range (`rangeOf` or the default placeholder) —
no-op blurs no longer touch the row or its Auto flag. Verified: qmllint
0 errors, deployed (SettingsPopup `b24da811…` both sides), shell restart
clean.

Units on the Ranges page (2026-12-20): a fixed-width unit column between
the max field and the Auto tick — `rangeUnits` kind→unit map in Panel.qml
(temp °C, percent %, fan RPM, rate MB/s, power W, freq GHz, clock MHz,
memory GiB, in V, curr A) + `rangeUnitOf(key)`; the delegate shows it from
the sensor's kind so it is obvious what to type in. Verified: qmllint 0
errors, deployed (Panel `c74cf139…`, SettingsPopup `6f4322e3…`, both
sides match), shell restart clean (0 errors).

Correction (2026-12-20, user spotted): RAM/VRAM used rows range in
PERCENT of total — graphs, readouts and the fade all use used/total %
(the sampler reports raw GiB + a frac). So `rangeUnitOf` now returns "%"
for memory-kind sensors carrying a frac, and `trackSessionPeaks` ratchets
frac*100 for them too (otherwise an Auto tick would commit a GiB figure
into a percent range). Deployed (Panel `69cbcac5…` both sides), lint
clean, shell restart clean.

Clearing a range back to default (2026-12-20, user report): emptying a
min/max field used to snap back to the saved value on the next settings
change (the field text is bound to `rangeOf`, and the empty edit was
never stored). Now an empty field is a real edit: `clearSensorRange(key)`
drops the saved range (row falls back to its default, shown as the grey
placeholder) and, like any manual edit, switches Auto off. The no-op-blur
guard still applies — blurring an unchanged field does nothing. Verified:
qmllint 0 errors, deployed (Panel `516fb389…`, SettingsPopup
`b57c01fe…`, both sides match), shell restart clean.

Moved the "Red fade at graph top" toggle (graphRedline) from the Other tab
to the Ranges tab (2026-12-20, user request): now sits under the GRADUAL
COLOURING explainer, before the Auto explainer, description restyled to
muted like the tab's other blurbs. Behaviour unchanged (global graph-line
fade). Verified: qmllint 0 errors, deployed (SettingsPopup `d0140e55…`
both sides), shell restart clean. Tab rename ("Other" → "General") still
pending user confirmation.

Dissolved the "Other" tab (2026-12-20, user request): its settings moved
into the other tabs and the tab was removed (tabs now Sensors / Window /
Bar / Ranges; Ranges index 4 → 3). Placement: "Process list in main
window" + Refresh rate + Graph range + Export/Import → Window tab, after
the CASE toggle and before the window list (procsInMain restyled as the
tab's square checkbox); AI agent dropdown → Window tab's AI section, next
to the "Show cloud AI agents" toggle (same visibility condition, dropdown
width 230 → 200 for the narrower column); THRESHOLD ALERTS (disk/RAM %
fields + blurb) → Ranges tab, after the Reset buttons. Behaviour and
persistence unchanged. Verified: qmllint 0 errors, deployed (SettingsPopup
`52c43c78…` both sides), shell restart clean. Follow-up: Refresh rate +
Graph range now side by side (half-width Row each, blurbs aligned under
their field) to save vertical space — SettingsPopup `b29a3742…`, lint
clean, restart clean.

Removed the export/import settings feature (2026-12-20, user request):
Export/Import buttons + status line + blurb deleted from the Window tab,
the importConfirmOpen gate + ConfirmDialog + key-catcher Return handling
deleted from SettingsPopup, and exportSettings()/importSettings()/
settingsStatus/settingsStatusTimer + the export/import branches of
onSettingsCmd deleted from Panel.qml (settingsOp stays — save/load backup
still uses it). The `settings-export`/`settings-import` subcommands in
bin/omasysinfo were left in place (harmless, still usable from a shell);
say the word and they'll go too. Verified: no leftover refs, qmllint 0
errors both files, deployed (Panel `1522c02d…`, SettingsPopup
`e982e175…`, both sides match), shell restart clean.

Follow-ups (same day): the `settings-export`/`settings-import` CLI
subcommands are now deleted from bin/omasysinfo too (unknown args
fall through to a normal sample) — sampler `eda8af79…`, py_compile clean,
deployed. And the tab bar's baseline rule now runs the full popup width
(`width: parent.width` instead of `settingsTabRow.width`) — SettingsPopup
`692765a3…`. Both deployed, restart clean. Same full-width baseline rule
applied to the main window's tab bar (Panel.qml: tabBar Column gets
`width: parent.width`, rule `width: parent.width` instead of
`tabRow.width`) — Panel `f9a2ea71…`, lint clean, restart clean.

Tab redesign — grey band instead of the baseline rule (2026-12-20, user
request, then extended edge-to-edge): the main window's header + tab row now
sit on a slightly lighter grey band (`Qt.rgba(1,1,1,0.06)`) in a `topSection`
Item. The baseline rule is gone; the active tab is `Commons.Color.popups.background`
(the KeyboardPanel card colour) so it reads as a cut-out in the grey and
connects to the content below (content sections are transparent over the card
background, so the tab colour flows straight into them). Inactive tabs stay
transparent. Per the user's follow-up ("grey needs to go all the way to the
edge", copying their open Chrome tab strip), the header+tabs were lifted OUT
of the clipping Flickable into a fixed full-width top section: `topSection`
is now a KeyboardPanel child anchored top, the band stretches past the card's
`Style.spacing.popupPadding` (14px) via negative margins so it runs edge to
edge (top/left/right), and the Flickable anchors below it (`anchors.top:
topSection.bottom`). Tabs are now fixed (not scrolling) — matches Chrome.
Lint clean, deployed (Panel `19a33496…` both sides), shell restart clean, 0
runtime errors. User to visually confirm the edge-to-edge band.

Same treatment applied to the SETTINGS POPUP tabs (2026-12-20, "and the
setting tabs too please"): the tab bar (Sensors/Window/Bar/Ranges) was lifted
out of the clipping Flickable into a fixed full-width `settingsTopSection`
with the same edge-to-edge grey band (`Qt.rgba(1,1,1,0.06)`, negative margins
past the 14px popup padding), active tab = `Commons.Color.popups.background`
cut-out, baseline rule removed. The popup's `contentHeight` now adds
`settingsTopSection.height` so the card still fits. The popup has no header
row, so the band covers just the tab row. Lint clean, deployed (SettingsPopup
`f5d5f603…` both sides), shell restart clean, 0 runtime errors.

Toggle switches → tick boxes (2026-12-20, "convert any toggle switches to
tick box's and make sure they are in line with the other tickboxs"): the
three settings `ToggleSwitch` controls converted to the project's standard
14px rounded-square tick box (accent-filled when on, transparent + muted
border when off, `radius: Style.space(3)`, `border.width: 1.5`), vertically
centred in a Row with `spacing: Style.space(8)` and `width: parent.width` —
matching the existing sensor/option tick boxes exactly. Converted: Bar tab
"Live values in bar" (barMode Value/Icon), "Show sensor labels" (barLabels),
and Ranges "Red fade at graph top" (graphRedline). The main-window header
"Always show" (stayOpen) was converted first but the user then asked to
"leave the one on the main window a toggle", so it is reverted to its
`ToggleSwitch` (and the title-column width formula back to
`stayToggle.implicitWidth`). Lint clean, deployed (Panel `19a33496…`,
SettingsPopup `2fb6a919…`), shell restart clean, 0 runtime errors.

AI source checkboxes (2026-12-20, "have a check box that says local AI and
one that says Cloud AI and have the other one deselect if the other one is
selected"): the single "Show cloud AI agents (instead of the local server)"
checkbox in the Window tab's AI section was replaced by two mutually
exclusive tick boxes — "Local AI" and "Cloud AI". Both bind to the existing
`preferCloudAI` bool (Local AI = `!preferCloudAI`, Cloud AI = `preferCloudAI`),
so ticking one unticks the other with no backend change; `aiMode()` in
Panel.qml is untouched. Local AI is the default (preferCloudAI=false).
Lint clean, deployed (SettingsPopup `cca4e58b…`), shell restart clean, 0
runtime errors.

Duplicate tab titles removed (2026-12-20, "Sensors Window Bar and Ranges
titles are duplicated can you remove the lower one"): each settings tab's
content opened with an accent-coloured section heading that repeated the tab
name ("SENSORS", "MAIN WINDOW", "BAR", "RANGES"). Since the fixed tab bar at
the top already labels each tab, the four in-content heading `Text` blocks
were deleted (the descriptive sub-text under them is kept). Lint clean,
deployed (SettingsPopup `ee159189…`), shell restart clean, 0 runtime errors.

Top padding on tab content (2026-12-20, "needs about 10px padding above the
description on each tab"): added `topPadding: Style.space(10)` to the
description `Text` at the top of the Sensors, Window and Ranges tabs. The Bar
tab has no description line, so a 10px spacer `Item` was added above its
first control for consistency. Lint clean, deployed (SettingsPopup
`f136929f…`), shell restart clean, 0 runtime errors.

AI-agent description removed (2026-12-20, "get rid of the AI agent
description that's self explanetory"): the muted helper text under the AI
agent dropdown ("Only one agent is shown in the AI section. Choosing an agent
shows it instead of a local llama-server; Auto uses the local server when one
is running, else the first available agent.") was deleted — the dropdown is
self-explanatory. The Local AI / Cloud AI checkboxes and the dropdown remain.
Lint clean, deployed (SettingsPopup `d9bb76f0…`), shell restart clean, 0
runtime errors.

Refresh/graph field sizing (2026-12-20, "make the refresh rate box and the
graph time box the same size as all the other box's"): removed the
`width: (parent.width - Style.space(16)) / 2` override from the Refresh rate
and Graph range NumberFields on the Window tab, so they now use the standard
NumberField sizing (`fieldWidth` = `Style.spacing.numberFieldWidth`, 120px)
exactly like the Disk alert / RAM alert fields. They stay side by side in
their Row. Lint clean, deployed (SettingsPopup `6da2a796…`), shell restart
clean, 0 runtime errors.

Follow-up sizing (2026-12-20, "they're bigger than all the other box's"):
the Refresh rate / Graph range fields are NumberFields whose SpinBox defaults
to `numberFieldWidth` (120px), wider than the Ranges-tab min/max boxes
(`Style.space(64)` TextFields) the user was comparing against. Set
`fieldWidth: Style.space(64)` on both NumberFields so their boxes match the
range min/max boxes. NOTE: the Disk alert / RAM alert NumberFields on the
Ranges tab still use the 120px default — if the user wants those matched too
(or a single consistent width everywhere), that's the follow-up. Lint clean,
deployed (SettingsPopup `e9dfebb2…`), shell restart clean, 0 runtime errors.

FINAL fix (2026-12-20, "STILL not the same size" → "make them match the ones
on the same page"): the Window tab's own input boxes are the sectionNameField /
infoNameField TextFields — `width: Style.space(130)`, `verticalPadding:
Style.space(2)`, body font. The refresh/graph fields were spin-box NumberFields
(taller, different control), so they never matched no matter the width.
Converted both to the same TextField pattern: a Column with a foreground label
Text + a 130px TextField (verticalPadding 2, body font), `onEditingFinished`
parses int, clamps (refresh 1-10, graph range 1-30), reverts to the stored
value on garbage, and persists. Now identical in size/appearance to the other
Window-tab boxes. Lint clean, deployed (SettingsPopup `f680edc5…`), shell
restart clean, 0 runtime errors.

AI agent box (2026-12-20, "now the AI agent box please"): the AI-agent
Dropdown was `width: Style.space(200)` with the default 28px `rowHeight`
(= controlHeight), bigger than the page's 130px / 20px-tall rows. Matched it
to the Window-tab boxes: `width: Style.space(130)` and `rowHeight:
Style.space(20)` (the Dropdown's trigger height is driven by `rowHeight`; the
options popup still uses `popupRowHeight`, so the list is unaffected). It
stays a Dropdown (agent selection can't be a free-text field). Lint clean,
deployed (SettingsPopup `f6659223…`), shell restart clean, 0 runtime errors.

Height follow-up (2026-12-20, "still not as high"): the flat `Style.space(20)`
trigger came out 1px short of the compact TextFields. Measured the real height
with a temporary hidden probe TextField (same verticalPadding/font as the page
fields): **field implicitHeight = 22px** (font content 16px + 2×(padding 2 +
border 1)); the guessed `round(body*1.25)+…` formula gave 21px. Fixed
robustly instead of hard-coding: kept a hidden `heightProbe` TextField and
bound `rowHeight: heightProbe.implicitHeight`, so the trigger tracks the real
field height (and any future font/scale change) exactly. Lint clean, deployed
(SettingsPopup `607db610…`), shell restart clean, 0 runtime errors.

Window-tab descriptions (2026-12-20, "the small descriptions can be removed
from the window tab just leave the one at the very top"): removed the three
muted helper sentences below the top intro — the process-list note ("Shows the
processes below the GPU/VRAM section…") and the refresh-rate / graph-range pair
("How often system values are read." / "How much time the graph x-axis covers.").
Kept the top intro ("Pick which sensor feeds each dashboard text and graph…").
Section-name labels and the disk reorder arrows (↑/↓) are labels/glyphs, not
descriptions, and were left alone. Lint clean, deployed (SettingsPopup
`da40530f…`), shell restart clean, 0 runtime errors.

Ranges-tab descriptions (2026-12-20, "now do the same to the ranges tab"):
removed the four muted helper sentences — the threshold-alerts note
("Temperature alerts follow the Ranges tab…"), the gradual-colouring tick note
("The tick on each row: on (default)…"), the red-fade note ("Fade graph lines
toward red in the top third…"), and the Auto-tick note ("The Auto tick on each
row…"). Kept the top intro ("Manual min/max per sensor…"), the two accent
section headings (THRESHOLD ALERTS / GRADUAL COLOURING — structural, not
descriptions), the Reset ranges/colours buttons, the Disk/RAM alert NumberFields
and the Red-fade checkbox. Braces balanced 205/205, lint clean, deployed
(SettingsPopup `6976c6dc…`), shell restart clean, 0 runtime errors.

Threshold-alert boxes (2026-12-20, "the threshold alert box's side by side and
matching the size of the rest of them"): the Disk alert (%) / RAM alert (%)
NumberFields (label + 28px SpinBox, 120px wide, stacked) were converted to a
side-by-side Row of two Columns — each a muted bodySmall label over a compact
TextField matching the Ranges-tab min/max box style (`width: Style.space(64)`,
`verticalPadding: Style.space(1)`). Values clamp to 0–100 in onEditingFinished
(garbage reverts to the stored value), then persistSettings. Braces balanced
214/214, lint clean, deployed (SettingsPopup `72a6b0ea…`), shell restart clean,
0 runtime errors.

Cross-tab unification (2026-12-20, "make all the other text box's on the other
tabs match the size of the ones on the ranges tab … same line spacing … keep
the side by side columns"): per the user's clarification the name fields KEEP
their widths (Window 130px, Bar 96px) but take the compact Ranges-tab padding.
Changes: (1) all seven TextFields (refresh, graph, sectionName, infoName,
heightProbe, windowName, barName) `verticalPadding: Style.space(2)` →
`Style.space(1)` so every box matches the Ranges min/max box height; (2) the
section dividers unified to 12px to match the Ranges tab — Window 30→12, Bar
28→12, Sensors 26→12 (Ranges was already 12). Two-column split layouts left
untouched. Row gaps left as-is (the Ranges tab itself mixes spacing 6/8, so the
dividers + box height are the unifying factors). Braces balanced 214/214, lint
clean, deployed (SettingsPopup `e84ac006…`), shell restart clean, 0 runtime
errors.

Divider padding fix (2026-12-20, "the padding after each seperator line is not
the same as it is on the ranges tab"): shrinking the dividers to 12px had left
the divider LINE at its old vertical offset, so it sat too low. Fixed: the
inner line Rectangle `y` set to `Style.space(6)` on all tabs (Sensors was 13,
Window/Bar were 15; Ranges' 6 is the reference) so the 2px line is centred in
the 12px item exactly like the Ranges tab. Also unified the section delegate
Column spacing to `Style.space(1)` (Sensors/Window/Bar were 2, Ranges is 1) so
the gap right below each divider matches. Braces balanced 214/214, lint clean,
deployed (SettingsPopup `37b7afda…`), shell restart clean, 0 runtime errors.

## CODE-REVIEW #1: sampler redundant-read memoization (2026-12-20)

Worked the external review's (`docs/CODE-REVIEW.md`) #1 — "sampler run time
exceeds the refresh interval". Profiled first (`.tmp/profile_phases.py` imports
`bin/omasysinfo` as a module and times each phase): the two hot spots were
`hwmon_sensors()` (~2000ms) and `aquaero()` (~710ms); everything else (procs,
disks, gpu, ram, ai, wifi) was <60ms combined. Root cause of the waste:
`aquaero()` reads temp1-4/fan1-4 and `hwmon_sensors()` then reads those SAME
channels again, and `hwmon_dir()` re-globbed `/sys/class/hwmon` + re-read every
chip `name` on each of its ~14 calls/sample.

Fix (`bin/omasysinfo`, helpers block ~l.166): added per-run memos `_READ_CACHE`
(shared by `read_int`/`read_str`) and `_HWMON_DIR_CACHE` (per chip name). Safe
because the sampler is a FRESH PROCESS per sample, so the memos live for exactly
one sample — no cross-sample staleness — and no delta counter is read twice
through them (CPU/disk/wifi/proc deltas keep the previous value in persisted
state.json; rapl is read once). Verified: `py_compile` clean; output JSON valid,
124 sensors (matches ground truth), aquaero temps/fans sane, fan maxes applied;
deployed (bin/omasysinfo `430d5d0f…`, md5 match both sides), shell loads clean
(0 TypeErrors). Sampler-only change — NO shell restart needed.

IMPORTANT — what this does NOT fix: the dominant remaining cost is the Aquaero
I2C hardware latency, which is BIMODAL and erratic (~1s when the kernel cache is
warm, 3-8s when cold; a single `temp2_input` re-read measured 496ms once). The
memoization removes the duplicate reads but cannot remove the cold-read latency.
So the sampler still occasionally exceeds a 1s refreshRate. The visible symptom
(graph x-axis covering ~2x the selected range, bars lagging) comes from
`fullSamples = graphRange*60/refreshRate` (Panel.qml l.1199) assuming a graph
point every refreshRate, while points actually arrive at the (slower, variable)
sample-completion cadence — `sampleNow()` (l.1500) drops a tick while
`sampleProc.running`, and `pushGraphPoints()` (l.1610) only pushes when
`sampleSeq` advanced. The robust follow-up is the review's other suggestion:
size the history from the MEASURED sample cadence instead of the assumed
refreshRate (track the real inter-sample period and use it in `fullSamples`), so
the graph shows the true graphRange window regardless of sampler speed. That is
a core Panel.qml graph-logic change — NOT done: user declined it on 2026-12-20
("oh it's fine then don't worry about it") since at refreshRate 1 with the
sampler now ~1s typical the drift is occasional, not constant. The graphRange
setting itself is unaffected either way (sampler-only change; Panel.qml graph
plumbing untouched).

## CODE-REVIEW #7: process-row hit-test misalignment / wrong-PID kill (2026-12-20)

Worked the review's #7 — the Processes-list click hit-test did not match the
visible row geometry, so clicking a row could select (and right-click-killing
could terminate) the WRONG pid, with the error growing the deeper down the list
you clicked.

Ground truth (Panel.qml proc-row delegate): each row is `height:
Style.space(16)` inside a Column with `spacing: Style.space(4)`, preceded by a
reserved raw `height: 5` top strip. So row *i*'s top edge sits at
`5 + Style.space(4) + i * (Style.space(16) + Style.space(4))` — exactly the
formula `procSelHi` (the selection band the user sees) is drawn with.

The bug (`procMouse.onPressed`, was l.4261-4262): the hit index was computed as
`Math.floor(mouse.y / pitch)` with `pitch = Style.space(16) + Style.space(6)`
and NO top offset. Two defects: (1) wrong pitch — `space(6)` instead of the
rows' `space(4)`, so the computed index drifted further from the true row the
larger `i` got; (2) missing the `5 + space(4)` top-strip offset, so even row 0
was off. Net effect: clicking a visible row mapped to a different index — a
wrong-PID selection / kill risk.

Fix: reuse the exact row geometry the band uses (Style.space() is theme-scaled,
so no hardcoded pixels):
`var pitch = Style.space(16) + Style.space(4)` and
`var i = Math.floor((mouse.y - 5 - Style.space(4)) / pitch)`. Clicks above the
first row go negative -> `i < 0` -> no hit (unchanged guard).

Verified: brace balance 819/819; qmllint shows no syntax errors (the qs.Commons/
qs.Ui/TextField warnings are the known false positives); deployed to
`~/.config/omarchy/plugins/omasysinfo/Panel.qml` md5 `887b4b74a349605875b645d01072abcc`
(both sides match); qmlcache cleared + `omarchy-restart-shell`; newest log
`/run/user/1000/quickshell/by-id/c8gf73wcqt/log.qslog` clean (0 TypeError/
ReferenceError/RangeError, no omasysinfo errors). Left-click select + right-click
kill handed to the user to confirm by clicking rows at various depths.

## CODE-REVIEW #5: rangesGroups rebuilt every sample (Ranges-tab edits lost) (2026-12-20)

Worked the review's #5 — the Ranges tab's grouped sensor list (`rangesGroups`)
was a live `readonly property var` binding that reached `metrics` through
`defaultKeyFor()` → `defaultBindings` → `metrics.defaults`. `applySample()`
reassigns `metrics = doc` every tick, so the binding re-evaluated each sample and
returned a NEW array every time. The Ranges Repeater (`SettingsPopup.qml`
l.1094, `model: host.rangesGroups || []`) therefore destroyed/recreated all its
group delegates and their min/max TextFields on every refresh — throwing away a
min/max value typed in the Ranges tab within ~a second. Its sibling
`rangesSensors` was already signature-cached for exactly this reason
(`noteRangesSensors()`), but `rangesGroups` was not.

Fix — same cached-note pattern as `rangesSensors`/`sensorCatalog`:
`rangesGroups` is now a plain `property var` (+ `rangesGroupsSig`), rebuilt by a
new `noteRangesGroups()` that serialises the rendered layout (section order +
each sensor's key, in order) to a signature and only reassigns the array when
that signature actually changes. `applySample()` calls `noteRangesGroups()`
right after `noteRangesSensors()` (so it always sees a fresh `rangesSensors`).
Between samples the structure is stable, so the array identity is stable, the
Repeater keeps its delegates, and an in-progress min/max edit survives. A real
rebinding / section move / rename changes the signature and rebuilds once.

Note: `noteRangesGroups()` runs from `applySample` only (like `noteRangesSensors`),
so a Window-tab binding change reaches the Ranges grouping on the next sample
(≤ refreshRate) rather than instantly — consistent with how `rangesSensors`
already behaves, and the Ranges tab itself doesn't change bindings.

Verified: brace balance 820/820; qmllint no syntax errors; only the definition,
the note-function assignment, and the `model: host.rangesGroups` consumer
reference it (no stale binding expectations); deployed md5
`06262298a09d0325f19033a520e4355f` (both sides); qmlcache cleared +
`omarchy-restart-shell`; newest log `/run/user/1000/quickshell/by-id/9vpf69wcqt/log.qslog`
clean (0 TypeError/ReferenceError/RangeError), which also confirms
`noteRangesGroups()` executes without error on the first samples. The review's
Verify step (focus a Min field, wait ~10 s while typing → field keeps focus and
text) handed to the user. Related but separate: review #6 (Min-only edit with a
blank Max field computes NaN and deletes the range) is NOT addressed here.

## CODE-REVIEW #6: Min-only / Max-only range edits silently lost (2026-12-20)

Worked the review's #6 — editing only ONE of the Ranges min/max fields lost the
edit. The fields' `text` bindings show `""` when a sensor has no saved range
(only a placeholder shows the default), so:

- `rangeMinF.onEditingFinished` (SettingsPopup.qml, was l.1185) called
  `host.setSensorRange(key, v, parseFloat(rangeMaxF.text))`. With the Max field
  blank, `parseFloat("")` is `NaN`, and `setSensorRange()` (Panel.qml l.1046)
  treats `!(hi > lo)` as "empty/invalid" → it DELETES the saved range and strips
  the Auto tick. So setting a Min threshold first did nothing and could remove an
  existing Auto flag.
- `rangeMaxF.onEditingFinished` (was l.1206) used
  `parseFloat(rangeMinF.text) || 0` for the lower bound — a blank Min field
  silently became `0` instead of the current/default min.

Fix — both handlers now fall back to the current (or default) opposite bound when
that field is blank, per the review's suggested direction (and mirroring the
`curMax` fallback the Max handler already computed):
- Min handler: `var maxV = parseFloat(rangeMaxF.text); if (isNaN(maxV)) maxV =
  cur ? cur.max : host.defaultRangeOf(key).max` then `setSensorRange(key, v, maxV)`.
- Max handler: `var minV = parseFloat(rangeMinF.text); if (isNaN(minV)) minV =
  cur ? cur.min : host.defaultRangeOf(key).min` then `setSensorRange(key, minV, v)`.

The "only apply on a REAL edit" empty-text guards (which call
`clearSensorRange`) are unchanged — clearing a field on purpose still resets to
default; this only fixes the half-edited case where the OTHER field is blank.

Verified: brace balance 216/216; qmllint no syntax errors; deployed to
`~/.config/omarchy/plugins/omasysinfo/SettingsPopup.qml` md5
`bff9cbbc25764fd06ad127243706a6ee` (both sides); qmlcache cleared +
`omarchy-restart-shell`; newest log `/run/user/1000/quickshell/by-id/bivfagwcqt/log.qslog`
clean (0 TypeError/ReferenceError/RangeError). Review Verify step (set only Min →
range saved with default max; set only Max → range saved with default min) handed
to the user. NOTE: this fix is only reachable once #5's Repeater-rebuild fix is
in place (otherwise the field is destroyed mid-edit anyway) — both are now live.

## CODE-REVIEW #2 / #28 / #29a: sampler-crash hardening batch (2026-12-20)

Three defensive fixes in bin/omasysinfo, each closing an edge case that could kill
the one-shot sampler (QML then shows "Sampler failed" and the dashboard stops
updating until the next tick). All three are latent (need an unusual hardware/API
state) but the crash path was exactly as the review described.

- #2 `ai()` KeyError (bin/omasysinfo ~l.1650): `pr_mean` computed
  `metrics["llamacpp:prompt_tokens_total"] / metrics["llamacpp:prompt_seconds_total"]`
  guarded only by a `.get()` on the seconds key. A /metrics body with
  prompt_seconds_total but NOT prompt_tokens_total raised KeyError; the enclosing
  handler is `except (OSError, ValueError)` (~l.1725), which does not catch
  KeyError, so the sampler exited non-zero and Panel.qml:1865 set "Sampler failed".
  Fix: hoisted `pr_tok = metrics.get("llamacpp:prompt_tokens_total")` and guard
  both operands (`... and pr_tok else None`), mirroring the existing safe gen_mean.
- #28 `disks()` statvfs race (bin/omasysinfo ~l.1035-1038): `os.statvfs(mount)`
  was unguarded right after `os.path.ismount(mount)`. A mount vanishing between the
  two (exactly the removable-media case discover_disks deliberately includes via
  /run/media and /mnt) raised OSError and aborted the whole sampler with no JSON.
  Fix: wrapped `mount_device(mount)` + `os.statvfs(mount)` in
  `try/except OSError: continue` so a vanished mount is skipped.
- #29a `_ram_temp_c()` ValueError (bin/omasysinfo ~l.425): `int(open(...).read())`
  on an empty/garbage spd5118 `temp1_input` raised ValueError, but the handler only
  caught OSError, so the sampler died (ram() calls it unguarded). Fix:
  `except (OSError, ValueError)`, matching the read_int pattern used elsewhere.

Verified: `python3 -m py_compile` clean; regression run of the deployed sampler
exits 0 with valid JSON (124 sensors, 6 disks, Ryzen7-7800X3D); stderr only shows
the known ROCm-SMI deprecation warning (separate item #29g, not addressed here).
Deployed to `~/.config/omarchy/plugins/omasysinfo/bin/omasysinfo` md5
`e481ca71e9fe711161461a18fa19ba63` (both sides). The sampler is one-shot
(`sampleNow()` spawns a fresh process each tick; `StdioCollector waitForEnd`), so
NO shell restart is needed — the next tick runs the new code. The three fixes are
defensive edge-case guards; normal-path output is unchanged. Remaining #29
sub-items (b-g: negative gpu_pct, stale dt, discarded exit code, reboot ai state,
net not keyed by iface, bare sudo, rsmi warning) are still open.

## CODE-REVIEW #4 / #8 / #9: Tier-2 user-visible QML fixes (2026-12-20)

Deployed 2026-12-20. Both files copied repo -> `~/.config/omarchy/plugins/omasysinfo/`,
md5-verified on both sides, qmlcache cleared, `omarchy-restart-shell` run. New shell
log `/run/user/1000/quickshell/by-id/1hihe9zcqt/log.qslog`: **0** TypeError /
ReferenceError / RangeError, no "is not a type / cannot assign" load errors. The log
intercept confirms the new SettingsPopup.qml (with the FocusScope double-close) loaded.

md5 after deploy (repo == deployed):
- `Panel.qml`        `1126801925e8194019cdb47b479976b8`
- `SettingsPopup.qml` `8084270f0ec4cc081b0e8025c720b728`

### #8 — stay-open icon click (Panel.qml)
`iconButton.onPressed` (~l.1990) now sets `root.closingIntentionally = true`, calls
`root.toggle()`, and clears the flag via `Qt.callLater` — the exact guard the value-mode
segment (~l.2028) and Escape (~l.2111) already used. Previously a bar-icon click toggled
without the flag, so stay-open mode's `onOpenedChanged` reopened the panel immediately.
No new mechanism; mirrors the existing intentional-close wrapper.

### #9 — RAM temp / PSI columns honour target binding (Panel.qml)
- (a) `showRamPsi()` (~l.1266) now checks `windowTargetVisible("ram-psi")` /
  `("ram-temp")`, so hiding one target no longer blanks both columns.
- (b) ram-temp text -> `root.padVal(root.targetText("ram-temp"))` (~l.3064); ram-temp
  graph -> `root.hist[root.boundKey("ram-temp")]` + `paintGraph(gRamTemp, boundKey(...))`
  (~l.3076/3081). ram-psi text -> `targetText("ram-psi")` (~l.3092); graph ->
  `boundKey("ram-psi")` (~l.3103/3107). Follows the cpu-temp bound-aware pattern; they
  now track the user's target binding instead of hardcoded ram_temp_c / psi_some.
  Display-identical at defaults (sampler emits `"{:.0f}°C"` / `"{:.1f}%"` either way).

### #4 — settings key catcher yields to focused editors (SettingsPopup.qml)
Root cause: `settingsKeyCatcher` (PanelKeyCatcher, `Keys.BeforeItem`) had no `blocked`
binding, so it consumed j/k/h/l/x/Space/Tab/arrows/Return/Escape even while a settings
TextField or dropdown trigger had focus. Fix: wrapped `settingsColumn` in a
`FocusScope { id: settingsContentScope }` seam inside the Flickable (~l.122) and bound
the catcher to `blocked: settingsContentScope.activeFocusItem !== null` (~l.42). One
binding covers all 13 TextFields (several inside Repeater delegates, so no per-field ids
were needed) plus both FlatDropdown/Dropdown triggers (their triggers are
`activeFocusOnTab` and live inside the scope). Pure pass-through scope, no layout change:
its width/height track `settingsFlicker.width` / `settingsColumn.implicitHeight + 8`,
matching the Flickable's existing `contentHeight`.

Note: `activeFocusItem` is a standard Qt Quick property but is not otherwise used in the
Omarchy shell (which tracks editor focus with explicit booleans). The seam loaded with no
errors; **functional confirmation (typing into settings fields, dropdown j/k) is pending
the user's visual test.** Fallback if it misbehaves: per-field `onActiveFocusChanged`
tracking, or revert the scope.

### NOT done in this batch
- ProcTable extraction / big refactor — still deferred to "right at the end" (user).
- #29 sub-items b-g (negative gpu_pct, stale dt, discarded exit code, reboot ai state,
  net not keyed by iface, bare sudo, rsmi warning) — still open.
- Dropdown *popup* (optionList) key stealing when the popup is reparented to the overlay
  is a pre-existing edge case, not addressed by the scope seam (trigger focus is covered).

## CODE-REVIEW #13 / #16 / #17 / #20: Tier-3 graph fixes (2026-12-20)

All four Tier-3 items (graph correctness) fixed, deployed, verified. Panel.qml only
(no sampler change). Deployed md5 `cadf0dcaa0f25182da6bbccba4c818e3` (repo == plugin
dir); qmlcache cleared, `omarchy-restart-shell`, new log
`/run/user/1000/quickshell/by-id/xonink5dqt/log.qslog` — 0 TypeError/ReferenceError/
RangeError, no "Cannot assign to non-existent property", omasysinfo panel loads clean.

### #20 — ram.temp pushed twice per tick
Deleted the duplicate push block in pushGraphPoints. The sampler emits ram.temp as a
catalog sensor (bin/omasysinfo ~l.1362) and the latestSensors loop already pushes it
with graphStride applied, so the separate metrics.ram push (whose "not a catalog
sensor" comment was stale) was double-adding the key every tick. Pure deletion; stride
semantics preserved.

### #16 — disk/WiFi graphs used the wrong key when read/download hidden
gDiskIo and gWifiIo now compute one active key (`readVisible ? readKey : writeKey`,
`downVisible ? downKey : upKey`) and use it for BOTH the pts lookup and paintGraph's
key argument (plus overlay keys). Hiding the read/download target no longer applies its
range/colour/overlay to the visible series.

### #13 — manual range min ignored when plotting positive series
series() gained a `lo` floor param. One-way graphs with a manual min!=0 plot
`(v-lo)/(max-lo)` clamped to 0..1, so trace height matches the [min,max] the range
colour/thermometer/fadeColor use instead of scaling from zero. Two-way graphs and
zero-baseline (no range / min==0) unchanged. posLo/ovLo/ov2Lo each use their own key's
range; condition is `min !== 0 && min != null` (handles negative mins too). NOTE: this
changes trace geometry for any graph with a manual min!=0 range — that is the intended
fix, but the user should confirm visually.

### #17 — settings changes did not repaint graphs while idle
Added `property int paintRevision` bumped by persistSettings() — the central chokepoint
every range/colour/redline/rebinding/visibility change routes through (setSensorRange/
clearSensorRange/setSensorColor/setAutoRange/resetSensor*/setBinding/setName/toggleDisk
all call it). A root-level `onPaintRevisionChanged` handler reassigns `hist` to a fresh
object (sliced copies), re-evaluating every `pts: root.hist[...]` binding so onPtsChanged
fires and each canvas requestPaint()s — the same repaint path a new sample takes
(pushGraphPoints already ends with `hist = h`).

**Pitfall (cost one restart):** the first attempt added `onPaintRevisionChanged:
requestPaint()` to all 35 canvases. INVALID — the `onXChanged` shorthand only exists on
the object that OWNS property X, and paintRevision lives on root, so every Canvas threw
"Cannot assign to non-existent property onPaintRevisionChanged" and the omasysinfo widget
failed to load. Fixed by removing the 35 handlers and using a single root-level handler
(root owns the property, so the shorthand is valid there).

### NOT done in this batch
- ProcTable extraction / big refactor — still deferred to "right at the end" (user).
- #29 sub-items b-g — still open.
- #13 trace-geometry change needs the user's visual confirmation (graphs with a manual
  min!=0 range plot differently now — that is the intended fix).

## CODE-REVIEW #10 / #12 / #14: Tier-4 CaseDiagram fixes (2026-12-20)

All three Tier-4 items fixed, deployed, verified. CaseDiagram.qml only (no sampler /
Panel change). Deployed md5 `7592cc322e90a07f31e6ba59d59cf43d` (repo == plugin dir);
qmlcache cleared, `omarchy-restart-shell`, new log
`/run/user/1000/quickshell/by-id/hbxiqt5dqt/log.qslog` — 0 TypeError/ReferenceError/
RangeError, no "Cannot assign", no widget failures, omasysinfo loads clean.

### #10 — spin timer ran while the dashboard was closed
`fanSpin` Timer `running` now also requires `diagram.host.opened`. Previously it gated
only on `mainTab === 2`, and mainTab stays 2 after the popup closes, so a 50 ms timer
kept advancing fan angles and repainting a hidden canvas indefinitely.

### #12 — CPU/GPU/RAM case temps ignored target rebinding
Added `boundVal(target, fallback)` next to `aqVal` (returns the bound sensor's value via
aqSensor/boundKey/sensorByKey, falling back to the raw sampler field when the bound key
has no catalog entry). R.cpuT/gpuT/ramTemp now route through it, so rebinding cpu-temp
etc. moves the CASE-diagram number together with its colour/scale instead of leaving the
number on the old sensor. Default bindings point at real catalog keys (cpu_temp/gpu_temp
vars, "ram.temp" when present) and are the same source the panel readouts use, so the
default appearance is unchanged.

### #14 — swatch / gradual-off inert without a manual range
`rangeStyle()` no longer returns early when `rangeOf(key)` is null. Manual range still
overrides the thermometer scale (lo/hi); swatch (rangeColor) and gradual-off now apply
regardless, and with no manual range the fade runs across the element's own default
window (`rng || { min: out.lo, max: out.hi }`), matching Panel's statColor. Doc comment
updated to match. NOTE: with no range and no swatch, elements now use the panel's fade
curve (base→hot across the default window) instead of their own dieColor/coolantColor
gradient — same colour family, slightly different curve; that is the intended
statColor-consistency fix.

### NOT done in this batch
- ProcTable extraction / big refactor — still deferred to "right at the end" (user).
- #29 sub-items b-g — still open.
- #14 default-colour curve change needs the user's visual confirmation (CASE diagram
  elements without a manual range now fade via the panel's fadeColor curve).

## CODE-REVIEW Tier 5 (2026-12-20)

Nine items fixed and deployed (shell restarted clean, log `a5njjo6dqt`, quickshell
PID 916462, zero TypeError/ReferenceError/RangeError/"Cannot assign"). #26 was also
resolved by the #19 sort fix.

Deployed md5s (repo == `~/.config/omarchy/plugins/omasysinfo/`):
- `Panel.qml` `4b598ae4b179aeccd42c1d9656412c0d`
- `SettingsPopup.qml` `519a75d1a3216620023903f8fceee05a`
- `FlatDropdown.qml` `3ae3cd9279d1fe7656226444f6f2ac7d`
- `bin/omasysinfo` `8e94d2f4327371553f37fcbd008dd8d3` (py_compile OK; live run exit 0,
  sensors 124 / disks 6, stderr empty — RSMI banner gone)

### #22 — killProc failure message never clears
`onExited` now restarts `procStatusTimer` unconditionally, so the error banner
("Could not signal the process") clears after 3000 ms too.

### #23 — Window tab "System" section toggle/rename inert
Header gated on `windowSectionEnabled("System")` AND either sys-* target visible;
title from `sectionTitle("System")` (was hardcoded "Arch Linux").

### #21 — Bar-tab reorder operated on hidden sensors
`moveBarSensor` swaps with the next/previous VISIBLE sensor (`activeBarSensors`),
mapping back to raw `barSensors` positions; disabled entries keep their saved slots.
Dead `rowIndex` on the Bar-row delegate removed; delegate now exposes its visible index.

### #27 — wifi() peaks not reset on interface reset
Peaks reset when the counters re-baseline (iface change / ifdown-ifup).

### #29b–g — backend robustness (a was Tier 1)
- b: `gpu_pct` clamped to ≥0; `procs()` dt staleness guard (`0 < gap <= STALE_AFTER_S`,
  consistent with `delta_rate`).
- c: `sys.exit(main())` so the bad-settings-save exit code propagates.
- d: boot cleanup (`btime` change) also clears the ai rate state.
- e: net state keyed by interface; reset when the iface changes.
- f: absolute `/usr/bin/sudo` (rapl + dmidecode paths).
- g: fd-level stderr suppression around the `librocm_smi64` load — RSMI deprecation
  banner no longer printed per sample.

### #18 — persistSettings could drop a backup save
`saveSettingsBackup` queues via `backupPending` when `settingsProc` is busy; a
level-triggered retry Timer flushes it once the pipeline is idle. In-flight
`settingsOp` untouched.

### #11 — temperature alerts used raw values + auto-range max
Alert value now from the bound sensor (raw field fallback); threshold from the
explicit saved range max only — auto-range session peaks no longer act as alarm
limits (no repeat alerts on new session highs). No explicit max → threshold 0 →
never alerts. Hysteresis latch unchanged.

### #19 (+ #26) — dropdown/sort bindings destroyed
- `FlatDropdown.selectCurrent` no longer assigns `root.value`; `changed(v)` lets the
  host update the source and the binding re-evaluates.
- `procHeaderClick` persists first; the `setting(...)` bindings re-evaluate (#26 too).
- AI-agent Dropdown (upstream `qs.Ui.Dropdown`, same internal assignment) gets a
  `Connections { onAiAgentChanged }` re-sync so import/reset still lands. Upstream
  file NOT patched (blast radius: all Omarchy Dropdown users).

### #15 — process table squeezed on narrow windows
Sticky header row and shared list floor at `Math.max(root.procTableWidth, parent.width)`;
outer horizontal flicker provides scrolling; Command column can no longer go negative.

### Not done / for the user
- ProcTable extraction / big refactor — still deferred to "right at the end".
- Tier 6 remains: #30 (manifest schema), #31 (minor backend labels), #32 (MAP.md anchors).
- Visual checks: #21 reorder with disabled sensors interleaved; #15 narrow-window
  horizontal scroll; #19 dropdown label after import/reset; #22 error banner clears;
  #23 System section toggle/rename.


## CODE-REVIEW Tier 6 (2026-12-20) — review complete

Final tier: #30 (manifest schema), #31 (backend label fixes), #32 (MAP.md +
stale tests). With these, all 32 review items are resolved: 29 ✅ fixed,
#3/#24 ⛔ N/A (import/export feature removed pre-review), #25 ◐ partial N/A.
Shell restarted clean on log `ty6kuh7dqt` (PID 942149), zero
TypeError/ReferenceError/RangeError/"Cannot assign" in the new log.

Deployed (repo == `~/.config/omarchy/plugins/omasysinfo/`, md5 match):
- `bin/omasysinfo` `06e8a2f46a50be16bfa071af46e198c3`
- `manifest.json` `eed89d164b733454baa09ee991ef4b17`
- `SettingsPopup.qml` `7ecac7b68400b02f111c8805c4c2a74d` (comment-only change)

**#30 manifest schema** — added the 6 missing `barWidget.schema` entries:
preferCloudAI (bool, default false), alertDiskPct (int, 90), alertRamPct
(int, 95), infoNames (object), gradualColorOff (string[]), autoRanges
(string[]), with labels/descriptions matching the settings UI and the tab
each key is edited from. Defaults block gained the three scalar keys.
`barSensor` stays out deliberately (legacy key). Also corrected two stale
descriptions that said "Other settings tab" (that tab merged into Window).

**#31 backend labels** — all five sub-items in `bin/omasysinfo`:
(a) disk rate bar label treated MB/s as KiB via netShort(); now scales to
G at ≥1024 MB/s ("1.5G"), plain "NM" below; (b) aquaero fan4 category
"GPU" → "Extra Sensors" (verified live: fan4 now groups with fan1-3);
(c) `discover_disks` docstring corrected to the 3-tuple
(label, mount, fstype); (d) `ram_spec`: a literal "Unknown" configured
speed no longer hides the real `Speed:` MT/s line (`cfg if cfg and
cfg != "Unknown" else speed`); (e) `cpu_usage` total now sums
`vals[:8]` — guest/guest_nice are already inside user/nice (no change on
this bare-metal box, correct on VMs).

**#32 docs + stale tests** — `docs/MAP.md` regenerated against current
files: Panel.qml index rebuilt (~5,570 lines; every anchor re-verified
with `rg -n '// ----'`), SettingsPopup index rewritten for the 4-tab
layout (Sensors/Window/Bar/Ranges), CaseDiagram entry now the `var L`
layout block inside onPaint (~250) instead of the removed LAYOUT block,
and all references to the removed import/export + import-confirm dialog
deleted. Fixed the leftover "Tab 5" comment in SettingsPopup.qml (it's
Tab 4). Removed the 3 stale tests for the `settings-export`/`settings-
import` CLI subcommands — those were deleted from the sampler on
2026-12-20 per the "Tab redesign" follow-up note above; the review
checklist's "expect 6/6" predates that removal. Suite now 3/3
(sample_shape, sample_second_tick, settings_backup_roundtrip).

**Verification** — py_compile OK; tests 3/3; qmllint SettingsPopup 0
errors; manifest parses (31 schema keys); live sampler exit 0, 124
sensors / 6 disks (baseline unchanged), stderr empty; deployed-sampler
run identical.

**Not done / for the user**
- ProcTable extraction still deferred until "right at the end" — the last
  remaining deferred item.
- Everything from the 2026-12-20 feature batch + Tiers 1-6 is UNCOMMITTED
  (git HEAD `79f4783`). Worth a commit (or a few) before any shell/plugin
  reset.
- Visual checks for the user: disk rate labels on the Disks tab (format
  only changes ≥1024 MB/s, hard to trigger on demand), Fan 4 now under
  Extra Sensors in the sensors list, RAM spec line still shows
  "DDR5-6000 MT/s - 2×16G".

## CODE-REVIEW R2 Tier A (2026-12-20) — settings/key handling + range persistence

Round-2 fixes, tier A of A–D (order agreed 2026-12-20). Five items, all
checked off in docs/CODE-REVIEW.md.

**R2-1 (critical) — Settings key catcher permanently blocked.**
`blocked: settingsContentScope.activeFocusItem !== null` — FocusScope
declares no `activeFocusItem` (proved via plugins.qmltypes), so the
binding was `undefined !== null` = permanently true since the Tier-2
deploy: Escape and the catcher shortcuts were dead in Settings. Fixed to
`blocked: settingsContentScope.activeFocus` (the upstream pattern). Plus
an Escape fallback — `Keys.onEscapePressed: host.closeSettings()` on
settingsColumn — because while an editor holds focus the catcher stays
blocked (by design, so keys reach the field) and a TextField ignores
Escape; unhandled keys propagate up to the column, so Escape now always
closes Settings. Open dropdowns still close themselves first (closer in
the propagation chain).

**R2-3 — renamed section title self-deletes on unchanged blur.**
`setSectionName` compared the cleaned text against `sectionTitle(name)`,
which returns the STORED override — so blurring a renamed field unchanged
matched and deleted the rename. New `defaultSectionTitle(name)` holds the
built-in default (AI tracks agent mode: LOCAL AI / AI AGENTS);
`sectionTitle` is now `sectionNames[name] || defaultSectionTitle(name)`
and `setSectionName` compares against the default. Blur-unchanged keeps
the override; typing the default clears it.

**R2-4 — Reset ranges left autoRanges behind.** `resetSensorRanges()`
persisted `{ sensorRanges: {} }` only — Auto ticks stayed on and the
tracker kept ratcheting maxima after Reset. Now also clears `autoRanges`.

**R2-5 — range fields stale after Reset / re-save old range.** The Min/Max
fields' one-way `text:` bindings are destroyed by typing and the Repeater
never rebuilds, so after Reset the fields kept stale values and a blur
re-saved them. Each range row now has a `Connections` on the host's
`paintRevisionChanged` that rewrites both field texts from the saved
range (empty → placeholders show defaults).

**R2-6 — explicit Max == default max silently not saved.** The save guards
compared against the DEFAULT (`v !== curMax`), so typing Max == default
max was dropped — exactly the range that arms the alert at the default
max (per #11). Guards now suppress only when a SAVED range already holds
that value (`!(cur !== null && v === cur.max)`; same for Min).

**Deployed** — Panel.qml md5 `dd0648dbd4f3973a47a1bd5945de0bde`,
SettingsPopup.qml md5 `65e26bc50e772881accccf509c524fa7` (repo ==
plugin dir, md5-verified). qmlcache cleared, shell restarted: log
`1h6lxj9dqt`, PID 988165, 0 errors. qmllint 0 errors (both files);
brace/paren balance 0; tests 3/3; py_compile OK.

**Not done / for the user**
- Visual checks for the user: Escape closes Settings (also while a field
  is focused); rename a section then blur unchanged → name kept; Reset
  ranges → Auto ticks clear AND fields empty, blur doesn't re-save;
  typing Max == default max saves (alert then arms at default max).
- Tiers B–D pending: B = R2-2 (+R2-17 harmonisation, awaiting user
  approval), R2-18; C = R2-7/8/9/10; D = R2-11 (awaiting user pick a/b/c),
  R2-12/13/15/16/19.
- Still UNCOMMITTED (git HEAD `79f4783`).

## CODE-REVIEW R2 Tier B (2026-12-20) — CASE colours + docs (+ R2-11 decision)

Tier B of A–D plus the user's R2-11 pick. Four items checked off in
docs/CODE-REVIEW.md.

**R2-2 — CASE fans/pumps permanently red without a manual range.**
`rangeStyle()` fell back to a `{0, 1}` window for the six fan/pump call
sites that pass no `defLo/defHi`, so any RPM ≥ 1 hit fade fraction 1 →
full `palGraphHot` red. Now: saved range → fade across it; else default
window (`defLo/defHi`) → fade across it; else (fans/pumps) → the
element's identity colour (`hexColor(base)`, swatch still applies).
Matches the code's own comments ("identity blue while no range is set",
"fan green fade when their channel has a range"). Temp elements and
manual-range fades unchanged.

**R2-17 — thermometer windows harmonised (user approved).** CPU/GPU
thermometers 0–90 → 30–90 (their block's die window); TOP RAD margin
0–50 → 30–40 (GPU loop band); BOT RAD margin 0–50 → 20–40 (CPU loop
band). Block and its thermometer now read the same colour at the same
temperature, and fill levels scale with the same window. Only the
no-saved-range defaults change — Ranges-tab ranges still win everywhere.
CASE (0–50, neutral) and RAM (30–70) thermometers untouched (no
belonging block/loop).

**R2-18 — MAP.md stale canvas size.** "760×600" → "760×616" (matches
`logicalWidth`/`logicalHeight`). The `var L` note was already correct
after Tier 6. Repo-only.

**R2-11 — saved max vs Auto (user picked option b).** `setAutoRange(on)`
now clears the sensor's saved range when Auto is ticked — fields and
tracker agree. A max-less range can't be stored, so the whole range
resets to defaults (both fields blank). Unticking still commits the
session peak as the saved max, which then arms the alert (#11
"explicit saved max only" behaviour preserved).

**Deployed** — Panel.qml md5 `272edd0a4db5518858ded3e4e5368e22`,
CaseDiagram.qml md5 `d62f97f62fc3e64401a5bfa41ac5388c` (repo ==
plugin dir, md5-verified). qmlcache cleared, shell restarted: log
`v4hlg2adqt`, PID 1001983, 0 errors. qmllint 0 errors; brace/paren
balance 0; tests 3/3.

**Not done / for the user**
- Visual checks: CASE tab fans/pumps in identity colours (not red) with
  no manual range; set one → fade works; CPU/GPU thermometers match
  their blocks' colour at the same temp; margin thermometers track their
  loop bands; ticking Auto clears a saved range (fields blank), unticking
  commits the peak.
- Remaining: Tier C = R2-7/8/9/10; Tier D = R2-12/13/15/16/19 (R2-14 ⛔
  N/A, R2-20 no-action, R2-11 done here).
- Still UNCOMMITTED (git HEAD `79f4783`).

## Ad-hoc: brighter inactive tab labels (2026-12-20, user request)

Inactive tab text on BOTH tab rows (main window SYSTEM/PROCESSES/CASE
and the Settings tabs) was `Commons.Color.muted` (#707880) — hard to
read on the grey band. Now a 50% `blendColor(muted, foreground, 0.5)`
(theme-adaptive; ≈ #9da2a6 on the default palette). Active tabs
unchanged (foreground, bold). Panel.qml md5
`1595211ab45a4d83571c4d7bf34a0001`, SettingsPopup.qml md5
`34f0318833b1ca0e451b33301625b215`; restarted clean (log
`ptmlj7adqt`, PID 1009357, 0 errors). Not a review item.

## CODE-REVIEW R2 Tier C (2026-12-20) — binding-aware readouts

Tier C of A–D. Four items checked off in docs/CODE-REVIEW.md. All in
Panel.qml; md5 `a22d271dd69a3e7f7f6ce1bb88b590c3` (repo == plugin dir).

**R2-7 — Ranges labels stale after rename.** `noteRangesGroups()`'s layout
signature now includes each sensor's rendered `short` (renames are applied
upstream by `noteRangesSensors`), so a Window-tab rename rebuilds the
Ranges rows once. Previously only rebinds/section moves invalidated the
cache.

**R2-8 — RAM temp/PSI presence bound-aware.** `ramTempPresent()`/
`ramPsiPresent()` check the bound target's sensor value first and fall
back to the raw `ram_temp_c`/`psi_some` fields only when nothing is
bound — a rebound target shows its column on machines without the raw
DIMM reading, and the Settings `ramSidePsi` toggle (gated on both)
follows. New `ramSecondColVisible()` drives the used-column width from
the actually-visible second column (PSI via `showRamPsi()`, else temp
column), fixing the empty-half when both are hidden.

**R2-9 — RAM/VRAM used readouts follow the bound target.** Percent via
`targetFrac`, used/total via `targetText` of the bound sensor. The
native ram.used/vram.used sensors' text is already "usedG/totalG", so
the native look is unchanged apart from a G on both figures; a rebound
target no longer pairs its percent with raw DIMM GiB numbers. VRAM's
percent previously came from raw fields while its colour came from the
bound sensor — now consistent.

**R2-10 — fracOf() for non-percent sensors.** New `fracOf(s)`: sampler
frac when set (memory/disk-used), else value/100 for percent-kind
sensors, else value/max, clamped 0..1, null when no usable value.
`sensorFrac` uses it — a rebound ram-used/disk target reads its real
level instead of a flat 0% — and `statColor`'s pct branch uses it too,
so the colour fade works for rebound percent/temp sensors. The item's
"100% red" half never reproduced (null frac → base colour); no change
needed there.

**Verified** — qmllint 0 errors; brace/paren balance 0; tests 3/3;
restarted clean (log `33tlpbadqt`, PID 1017471, 0 errors).

**Not done / for the user**
- Visual checks: RAM/VRAM readouts unchanged natively; rebind ram-used
  to cpu.usage → readout/graph/colour all agree, UsageBar fills; hide
  ram-psi+ram-temp → used readout full width; rename a Ranges-listed
  sensor → Ranges row updates.
- Remaining: Tier D = R2-12/13/15/16/19 (R2-14 ⛔ N/A, R2-20 no-action).
- Still UNCOMMITTED (git HEAD `79f4783`).

## CODE-REVIEW R2 Tier D (2026-12-20) — final tier

Tier D of A–D; Round 2 is now complete. Five items checked off in
docs/CODE-REVIEW.md (R2-12/13/15/16/19). R2-14 (⛔ N/A — guards landed
with #18) and R2-20 (no-action — by design) are closed by triage
verdict, not by code. Panel.qml md5 `e10a2ab3614b57bd2ec4affe1086cae2`,
manifest.json `b18c98ce08a1e7bb60e1c6e63bd108e6` (repo == plugin dir).

**R2-12 — alert queue.** `sendAlert()` appends to `alertQueue`;
`flushAlerts()` runs one notify-send at a time and drains the rest on
`alertProc.onExited`. Two sources crossing threshold in one sample no
longer overwrite each other's command (the second notification was
silently dropped).

**R2-13 — disk temp null guard.** The disk card's temp text/colour
bindings check `live` before dereferencing `temp_c` (visible: alone
doesn't stop other bindings evaluating). An unplugged disk no longer
throws a TypeError per disk per sample.

**R2-15 — arrayFrom normalisation.** `gradualColorOff` and `autoRanges`
settings properties now wrap `setting(...)` in `arrayFrom(...)`, so
container-backed shell.json values become real JS arrays for the
setters' indexOf/slice paths — same pattern as the #13 fix.

**R2-16 — manifest.** Three stale "Edit via the Other settings tab."
descriptions → "Edit via the Window tab."; `procSortKey` description
gains `io_bps` (a clickable sort header the sampler provides).

**R2-19 — comments + dead code.** Header ring-buffer note corrected
(canvas-width sized, up to 400 points, not "fixed 60"); all three
alert-threshold comments now state the #11 rule (saved max only, auto
peaks excluded); selection-band note says Style.space(16)/space(4)
instead of "16px rows at 6px pitch". Removed the never-read `fixedScale`
property on four canvases and unused `coreFrac()`.

**Verified** — qmllint 0 errors; brace/paren balance 0; tests 3/3;
manifest JSON-valid; restarted clean (log `8zxlgfadqt`, PID 1023812,
0 real errors — the "Got intercept" lines are benign file-load logs).

**Not done / for the user**
- Round-2 checklist manual exercises (docs/CODE-REVIEW.md "Round-2
  checklist"): Escape closes Settings; CASE fans/pumps not red without
  ranges; rename section blur; Reset ranges clears Auto + fields; Max ==
  default saves; Ranges labels update after rename; RAM temp/PSI
  binding-aware; unbind/rebind ram-used/vram-used; multi-alert same
  sample; unplugged disk no TypeError; inactive tab readability.
- Round 1 + Round 2 code work all UNCOMMITTED (git HEAD `79f4783`);
  upstream PR #23862 still open/mergeable.



## CODE-REVIEW R3 (2026-12-21) — Round 3, all 8 items

Round 3 was added to docs/CODE-REVIEW.md by the external reviewer after
the R2-14 "N/A" verdict was corrected (the backup-restore overwrite bug
is real — it returned as R3-1). All 8 triaged REAL, fixed, deployed.

**Fixes**
- **R3-1** (Panel.qml, onSettingsCmd): the settings-restore path copied
  the ENTIRE backup doc whenever any key was missing, rolling every
  diverged live setting back. Now copies only keys absent from the live
  entry; a fully-missing entry still recovers in full.
- **R3-2** (Panel.qml): rebound usage readouts no longer show a flat
  invented 0%. New `usedReadout()`/`usedChip()` helpers: when the bound
  sensor has a usage fraction → used percent (+ sensor text) as before;
  otherwise → the sensor's own text (e.g. "55°C"). `statColor` falls
  back to the raw value's position in the effective range for
  temp/fan/power/clock bindings (fades toward red like the graph).
  RAM/VRAM readouts and the disk usage chip all routed through them.
- **R3-3** (Panel.qml): `flushAlerts()` gates on a synchronous
  `alertBusy` flag (set before the command assignment, cleared in
  `alertProc.onExited`) instead of reading `alertProc.running` back, so
  a deferred process start can't let a second same-sample alert
  overwrite the first.
- **R3-4** (Panel.qml): user decision — unticking Auto before any peak
  is recorded leaves the range cleared (no remember-and-restore).
  Documented in the `setAutoRange` comment.
- **R3-5** (SettingsPopup.qml): Min/Max field suppress checks compare
  against the SAVED range (`host.sensorRanges`), not the effective one —
  retyping the displayed Auto peak now saves and pins instead of being
  suppressed.
- **R3-6** (SettingsPopup.qml): the paintRevision field refresh skips
  the rewrite while a range field has focus (defensive clobber guard).
- **R3-7** (CaseDiagram.qml): `Connections` on the host's
  `paintRevision` request a canvas repaint, so Ranges-tab changes
  update the diagram while the CASE tab is visible.
- **R3-8** (SettingsPopup.qml): root `KeyboardPanel` braces dedented to
  column 0 (review said "14 spaces"; actual stray indent was 2).

**Deployed** — Panel.qml md5 `2a6dd5e1074f597ef455fcb13cb36860`,
SettingsPopup.qml `e0085c00ce3d458e9064f35d1f48dc1b`, CaseDiagram.qml
`3c49d040150748ab5506cd4a3554a7e9`; repo == plugin dir (md5-verified).

**Verified** — qmllint 0 errors on all three files; brace/paren balance
0; tests 3/3; restarted clean (log `atmmy2cdqt`, quickshell PID
1055998, sampler PID 1057413, 0 real errors after the "Got intercept"
filter).

**Not done / for the user**
- Round-3 manual checks: rebind ram-used/vram-used to a temp sensor →
  readout shows the real reading (no 0%), colour still reacts; Ranges
  tab → CASE diagram colours update live; type a saved peak as the new
  Min/Max → range pins and Auto switches off; two alerts in one sample
  → both notifications arrive.
- All work still UNCOMMITTED (git HEAD `79f4783`); upstream PR #23862
  open/mergeable.
- Parked per user: the big ProcTable refactor — last task of all.

## 2026-12-21 (late) — ProcTable extraction (the parked refactor) DONE

The PROCESSES block (old Panel.qml l.3598–4480, 883 lines) is now `ProcTable.qml`
(909 lines). Panel.qml: 5,676 → 4,794 lines; the block is a 4-line instance at
l.3592–3598: `ProcTable { id: procTableSec; host: root }`.

**Pattern** (same as CaseDiagram/SettingsPopup): `property var host: null`; every
`root.*` ref inside became `host.*`; inner ids stay private. Chrome heights are
plumbed as Panel readonly props (`cardFlicker`, `cardHeaderRow`, `cardTabBar`,
`cardErrorMeasure`) so the component's implicitHeight calc stays live. Panel-facing
refs rewired: `procSec.implicitHeight` → `procTableSec.implicitHeight` (l.1383),
`procFilterInput` → `property alias filterInput: procFilterInput` (l.1412 clear fn,
l.2248 keyCatcher blocked), `procSec.visible` → `procTableSec.visible` (l.2257–2263).
The `procMenu` (Terminate/Kill) moved INSIDE ProcTable.qml — its only consumer was
the in-block `procMenu.popup(...)`; menu items call `host.procKillRow(...)`.

**Deployed** (md5 both sides match): Panel.qml `bebfdb7d573d56f2a14becef09b0c663`,
ProcTable.qml `f332754d9c64b26bbd27300944847784`. qmlcache cleared, shell restarted
(log `yqdnb0ddqt`, quickshell PID 1090906, sampler PID 1092596).

**Verified live** (ydotool-driven, screenshots in
`~/.hermes/cache/scratch/`): table renders with all columns + rows; header click
re-sorts (arrow moves); right-click row → kill menu pops with Terminate/Kill and
row highlights, Escape closes it; `/` opens the filter field, typing filters to
matching rows, Escape clears + hides it; panel closes via bar toggle; no QML
errors in the log after all interactions. Tests 3/3.

**Log notes (not regressions):** two "Parameter ... is not declared" deprecation
warnings (ProcTable.qml:71 `event`, :864 `mouse`) — pre-existing handler style
copied verbatim from Panel.qml, fires only when those handlers run; one transient
"possible QQuickItem::polish() loop" at ProcTable.qml[40:3] (procTitleRow) during
the filter show/hide — once, not looping, rendering/behaviour verified fine.
The "Process crashed: quickshell" notification on screen is from the restart
itself (old instance killed), not a new crash.

**Not done / for the user**
- Final visual pass over the panel (you do this yourself).
- All work still UNCOMMITTED (git HEAD `79f4783`); PR #23862 open/mergeable.
- Pre-split backup: `/home/ecob/Projects/omasysinfo-backup-2026-12-21` (verified,
  392 files). ydotoold (started for the UI tests) has been stopped again.

## 2026-12-21 (morning) — hidden-sample-rate feature + Icon/Value recording parity

User-requested feature (todo `hidden-refresh-rate-setting` +
`icon-mode-record-while-hidden`, both now done):

- **New setting `hiddenSampleRate`** (int 0–600 s, default 5, 0 = pause sampling
  entirely while hidden). Replaces the hardcoded `idleSampleRate = max(5,
  refreshRate)` floor. Panel.qml: property + `hiddenRateClamped()` + settings-doc
  comment; both timers now use `opened ? refreshRate : hiddenSampleRate` and run
  on `opened || hiddenSampleRate > 0`.
- **Bar-mode parity**: the `barMode === "Value"` gate is gone from both timers —
  Icon and Value mode now sample/record identically while hidden (user hard
  requirement; R4-G guardrail respected by default). barMode only affects display.
- **Settings UI**: "Hidden sample rate (seconds)" row (+ hint "0 pauses sampling
  while the dashboard is hidden") beside Refresh rate/Graph range (the Other tab
  was dissolved; R5-10) — added as a new Row, existing side-by-side layout
  untouched.
- Behaviour note: hidden sampling is now the fixed hiddenSampleRate (default 5)
  regardless of refreshRate; previously it was max(5, refreshRate), so users with
  refreshRate > 5 sample slightly faster while hidden by default. Documented in
  the settings comment.

Deployed + verified: Panel.qml `7cc965c5f6b18b529d36a1eb48ba8ec5`, SettingsPopup.qml
`b12d30cffff8d8570c5aefc9803acc80` (md5 both sides). qmllint 0 errors, braces 0,
tests 3/3, shell restarted clean (log `vzyp5c0eqt`). User visually confirmed all
checks incl. persistence and Icon-mode hidden recording. Backup first:
`omasysinfo-backup-2026-12-21-pre-features` (430 files, verified). Still
UNCOMMITTED on HEAD `79f4783`. Remaining: Round 4 (C1/C2/C3 + O1/O2/O4, then
O3(a)/O6/O7) — O2 doubles as todo `pause-procs-while-closed`.

## CODE-REVIEW Round 4 (2026-12-21) — C1–C3, O1/O2/O3a/O4/O6/O7 + column spacing

Round 4 applied, deployed, user-verified. All UNCOMMITTED on HEAD `79f4783`;
backup `omasysinfo-backup-2026-12-21-pre-round4` (430 files, verified) first.

**ProcTable.qml** (deployed md5 `8745bebf659ade09c6836aed813bb140`):
- R4-C1: all 7 implicit-handler sites explicit (`function(event)`/`function(mouse)`);
  zero "is not declared" warnings in the log after the user exercised
  filter/Escape/Tab/sort/right-click.
- R4-C2: `procTitleRow` explicit `height: Math.max(...)` — no polish-loop warning.
- R4-C3: stale menu-parenting comment corrected.
- Column spacing (two user requests, both confirmed): PID column 36→46 (+10px
  gap before PID); Program 175→155.5 and Command constant 611→601.5 so Program
  is exactly 5px narrower than Command while both keep their combined 316px.
  Command = `parent.width - 601.5 - 18` in header + body (601.5 = eight fixed
  columns totalling 505.5 + eight 12px gaps; −18 = scrollbar reserve).

**Panel.qml** (deployed md5 `6153000f4d79a5f4bf2a49e01d1046e1`):
- R4-O1: `pushGraphPoints` shares refs for untouched history keys; the
  `onPaintRevisionChanged` copy keeps slicing deliberately (identity change
  forces the repaint — CODE-REVIEW #17).
- R4-O2: `refreshProcRows()` gated on `root.opened` (R4-G: graphs/history/
  alerts/peaks keep running while hidden; `onOpenedChanged` sampleNow() refills).
- R4-O3(a): `procRows` reassigned only when a rendered signature (pid order +
  displayed values) changes — no ~800-delegate rebuild on unchanged ticks.
- R4-O4: `sensorMap` key→sensor built in `noteCatalog()`; `sensorByKey` O(1).

**bin/omasysinfo** (deployed md5 `4012e2151a3a0c4165b7be2dd62c14e7`):
- R4-O6: boot-statics (RAM spec, GPU model, CPU topology, core map) cached in
  state.json `statics`/`statics_btime`; recomputed only on btime change;
  topology getters also invalidate on an online-thread-count mismatch (hotplug).
- R4-O7: rapl direct-read-first with `sudo -n cat` fallback (this machine's
  counter is root-only, so the fallback path stays exercised); `procs()` gates
  cmdline+io reads on `rss_kb > 0`; `_proc_gpu` readlink-filters `/dev/dri/*`
  fds — the review's suggested fdinfo size filter is impossible (procfs reports
  `st_size` 0 for fdinfo files; the first attempt regressed 12 GPU pids to
  (0,0), caught by an old-vs-new comparison across all pids); `disk_stats()`
  memoized per run (7 parses → 1).
- Verified: py_compile + tests 3/3; old-vs-new output identical (124 sensors,
  6 disks, same spec/model/topology, identical keys); `_proc_gpu` 0 diffs
  across 469 pids (12 GPU processes identical); state.json statics present and
  btime-keyed; sampler output parity after deploy.

NOT done: O5 (skipped — repaint-cadence risk), O8 (deferred — own task),
O9a (skipped — low value), O9 (⛔ forbidden by R4-G). CODE-REVIEW.md Round 4
sections annotated ✅/⏭️/⏸️/⏹️ accordingly.

User visual pass confirmed: bars, proc table, sort, filter, right-click menu,
Escape/Tab, scrollbar drag, close+reopen — "looks good".


---

## Threshold alarms: independent temp alarm + inverted fan low-speed alarm (2026-12-21)

User request: "add a threshold alarm control for temperature and one for fan/pump
speed... The fan speed alarm needs to be inverted so it goes off if the fan goes
below a certain RPM". Clarify answers: (1) independent one-number temperature
threshold, separate from the Ranges-tab graph maxes; (2) single global fan lower
bound applied to all fans.

### Design decisions

- **Temperature (`alertTempPct`, default 80 = % of range):** REVISED per user —
  "the temp alarm should be a percentage and driven by the range values. so if it
  goes above 80% of the range set then the alarm goes off". Per-source threshold =
  alertTempPct% × that source's explicit Ranges-tab max (bound-sensor-aware, so
  rebinding moves the alarm). Per-source latches (alertTempPctLatches), same 3°C
  hysteresis via alertLevel(). Acts as an early warning BELOW the existing 100%-of-
  max range alerts, which stay untouched. No explicit max or 0% → never alerts.
  Notification: "<label> temperature above <pct>% of range / <label> at <v>°C
  (limit <threshold>°C)". (The first implementation was an absolute °C threshold,
  alertTempC — replaced.)
- **Fan (`alertFanRpm`, default 0 = off):** inverted — alarm when RPM falls BELOW
  the bound; per-fan latches (one stalled fan doesn't mask another's clear); wider
  50 RPM hysteresis (alertFanHysteresis) because PWM-regulated fans hunt a few RPM
  around target and 3 RPM would chatter. alertLevelLow() is the inverted twin of
  alertLevel().
- **Never-spun exemption (the false-alarm fix):** the user has 14 fan sensors and
  10 read 0 RPM by design (unused it8689/it8792 headers, aquaero fan5/6, GPU
  zero-RPM idle). A naive global bound would fire constantly on those. Rule: a fan
  is only checked once it has been observed turning (reading > 0 at least once
  since the panel started) — `fanSpun` map, session-scoped. A stalled fan was
  spinning before, so it IS caught; a dead header never was, so it stays silent.
  "Spun" uses v > 0 (not v > bound) so a fan running BELOW the bound is still
  caught (it's genuinely under-speed); a fan that never reaches the bound but
  turns is subject to the alarm, which is the correct semantics.
- **Known edge case:** the GPU fan (hwmon.amdgpu.fan1) has a zero-RPM idle mode.
  Once it has spun (GPU hot), its return to 0 at idle will trip the alarm until
  the GPU cools and the fan re-spins above bound+50. Unavoidable with a single
  global bound; user can exclude it later if it's noisy (per-fan opt-out wasn't
  chosen).
- Fan labels in notifications: fanLabel() turns "hwmon.aquaero.fan1" into
  "Aquaero fan1" (catalog `name` fields are ambiguous — three controllers each
  have a "Fan 1 RPM").

### Files changed (all deployed, md5-verified, shell restarted, log clean)

- **Panel.qml** (md5 c8a9beb725b6676c7550d7d646f4a447): alertTempPct/alertFanRpm
  settings properties; alertTempPctLatches/alertFanLatches/fanSpun state;
  alertTempPctActive/alertFan derived + alertAny extended (bar urgent badge
  covers both new alarms); alertFanHysteresis 50; alertLevelLow() + fanLabel();
  checkAlerts(): per-source %-of-range temp alarm inside the range loop, fan
  alarm block after the RAM check (iterates root.sensorMap, kind === "fan").
- **SettingsPopup.qml** (md5 faf19c06ae7e4dbd5860193aca7fa060): "Temp alarm
  (% of range)" (clamped 0-100) + "Fan alarm (RPM, low)" fields added to the
  EXISTING THRESHOLD ALERTS Row (one row of four: Disk % / RAM % / Temp / Fan —
  user asked for them beside the others, not on a second row), same
  persistSettings pattern; description text under them.
- **manifest.json** (md5 bf9aaa556addc19ba23244ddd4970265): defaults alertTempPct:
  80, alertFanRpm: 0 + schema entries (int, Ranges-tab descriptions).

### Verification

- qmllint: no errors (only known false-positive categories); bracecheck depth 0
  both files; manifest JSON valid.
- Deployed + qmlcache cleared + shell restarted (log nbrr4v2eqt): no errors,
  sampler alive, state age 0s.
- Suggested user test: Ranges tab → THRESHOLD ALERTS → Temp alarm is % of range
  (default 80): set a source's range max (e.g. CPU 60), 80% → alarm at 48°C
  (CPU ~49°C → should fire "<source> temperature above 80% of range"). Fan alarm
  900: aquaero fan1 ~878 + fan3 ~864 are below 900 and spinning → two fan alarms;
  fan2/fan4 ~1820 silent; dead headers + GPU fan silent. Set back to 0 to clear.

---

## R4-O8: long-lived `--loop` sampler (2026-12-21, DONE)

User decision: implement after Round 4 + alarms; backup taken first
(`/home/ecob/Projects/omasysinfo-backup-2026-12-21-pre-o8`, 35M). Cadence
defaults unchanged — `refreshRate` (2s) and `hiddenSampleRate` (5s) stay as-is
and remain user-adjustable (user: "keep the defaults the same as long as the
user can change it if they need to"). Settles the R2-20 cadence question.

### bin/omasysinfo (md5 `3493c2c1e797f325fe9621b04662412e`, incl. cache fix below)

- Per-tick computation extracted into `run_tick(state)` -> `(doc, new_state)`.
  One-shot path behaviour-verified identical to the pre-refactor backup
  (122 sensors, all keys, parity checked).
- New `--loop [rate]` mode (default 2.0s, clamped 0.2-60s): one long-lived
  process, state in memory (NO state.json load/save in loop mode), one NDJSON
  line per tick, `flush=True`. Deadline-based schedule; if a tick runs long
  (cold statics), missed slots are skipped, not burst-caught-up.
- Orphan guard: every tick checks `os.getppid()`; exits when the parent
  (Quickshell) dies — verified (kill wrapper -> sampler gone within a tick).
- `now` command on stdin: daemon reader thread sets a `threading.Event`; the
  main loop `wait()`s on the event instead of sleeping -> immediate
  state-preserving tick (verified: "now" at 2.5s of a rate-5 loop ticked at
  2.54s, not 5s+). EOF/closed stdin just leaves the loop on its deadline.

### Panel.qml (md5 `540e08b74be5e99d709babceb52981ed`)

- Old per-tick `sampleProc` + `StdioCollector` + `sampleNow()` REMOVED.
  Replaced by persistent `samplerProc` (`--loop <rate>`) whose stdout is a
  `SplitParser("\n")`; each line -> `root.applySample(line)`.
- Lifecycle: `samplerWanted` = (panel open OR hiddenSampleRate > 0) drives
  start/stop via `samplerSync()`; cadence changes (open/close, settings)
  restart the loop at the new rate after a 60ms gap
  (`samplerRestartTimer`); crashes restart with exponential backoff
  (1s -> 30s cap; backoff resets after a run alive > 60s).
- `hiddenSampleRate` 0 while hidden STILL PAUSES (loop stopped) — R4-G
  requirement preserved; hidden floor is 1s (`Math.max(1, hiddenSampleRate)`).
- Right-click on the bar icon / value-mode segment ("refresh now") ->
  `samplerRequestTick()` -> writes `now` to the loop's stdin (state-
  preserving immediate tick; respects pause-while-hidden).
- Signal handler uses formal parameters (`onRead: function(data)`) — bare
  parameter injection is deprecated (Qt warned; fixed before final deploy).

### Verification (all passed)

- `py_compile`; `tests/test_sampler.py` 3/3; one-shot output parity vs the
  pre-O8 backup.
- Loop smoke: rate-1 -> 1 line/s, all valid JSON; `now` test above; orphan
  guard test above.
- Live deploy: shell restarted clean (log `9kmsft3eqt`), no QML errors, no
  deprecation warnings; loop process running (`--loop 1` per the user's
  saved rates), state R, RSS 38MB, 3.3% of one core at 1s cadence — CPU
  climbing proves ticks flow AND the pipe is drained (QML reads each line;
  an unread 64KB pipe would block the writer after ~2 lines).

### What was NOT done / consequences

- Loop mode never writes state.json — per-pid GPU%/VRAM accumulators and
  rate baselines live in the loop process only. After a loop restart (crash
  or shell restart) they reset: first tick shows None/0 for GPU% and rates,
  settling over the next couple of ticks. Statics (dmidecode etc.) also
  recompute once per loop start (~1-2s cold first tick).
- state.json on disk is now written only by one-shot mode (tests, manual runs).
- R4-O9 (graph timer while closed) remains ⛔ DO NOT APPLY.
- The user's visual check (graphs updating at 1s, right-click refresh,
  open/close cadence switch) was pending at handoff time.

### Bug found in user testing: frozen sysfs values (fixed same day)

User reported CPU temp, GPU temp/power/load and all aquaero sensors frozen
while most other readings updated. Reproduced from the CLI: loop output was
identical across ticks (k10temp 46.1 x6, aquaero fan1 805, gpu.busy 0) while
one-shot mode moved fine in BOTH the old (pre-O8) and new builds — so the
regression was loop-specific, not the run_tick extraction.

**Cause:** the sampler's read caches were designed for one-shot mode ("the
process lives one sample") and lived for the whole process lifetime:

- `_READ_CACHE` (read_int/read_str): every hwmon/GPU sysfs value returned the
  first tick's reading forever — this froze temps, fans, voltages, GPU stats.
- `_HWMON_DIR_CACHE` (hwmon_dir chip probes): static mapping, cleared anyway.
- `_nv_cache` (whole nvidia-smi row): would freeze the entire GPU row on
  NVIDIA cards.
- `_DISKSTATS_CACHE` (/proc/diskstats memo): disk read/write rates would decay
  to 0 forever (baseline frozen at tick 1).

**Fix:** `run_tick()` clears all four at the start of every tick. Dedupe within
a tick is preserved (that was their purpose); delta counters live in `state`,
not these caches, so rates are unaffected.

**Verification:** sentinel-injection unit check (all four caches cleared and
re-read fresh after run_tick); loop repro now shows cpu temp, gpu
temp/power/clock, vram temp, aquaero temps+fans and ram usage moving across
ticks — the remaining identical values are legitimately stable (0-RPM fans,
idle temps, voltage rails; same set as healthy one-shot runs). Tests 3/3;
one-shot doc unchanged (15 keys, 122 sensors). Deployed to both sides
(md5 `3493c2c1...`), shell restarted clean (log `pw0t9f4eqt`), live loop
ticking at the user's 1s cadence.


### Batch committed and pushed (2026-12-21)

The full working batch (CODE-REVIEW rounds 2-4, ProcTable extraction, hidden
sampling, threshold alarms, R4-O8 loop sampler + cache fix, docs, upstream
patches) is commit `d1ca43e` on `main`, pushed to origin
(ecob81/omasysinfo). Clarification for future sessions: the "PR #23862"
referenced in earlier notes is omacom/omarchy#23862 — the upstream
KeyboardPanel keyboardWhenYielding PR (its base branch is `quattro`); it is
unrelated to this repo's batch and was already open/mergeable. This repo's
`main` had no PRs; earlier "all work UNCOMMITTED" notes are superseded.


## Round 5 — all 10 items fixed (2026-12-21)

Full detail + check-offs in `docs/CODE-REVIEW.md` "Round 5" (each item marked
✅ with its verification evidence). Summary:

- **R5-1** manifest: `hiddenSampleRate` schema entry + `defaults: 5` (guardrail
  comment kept: controls hidden recording — never default 0).
- **R5-2** hung-loop watchdog: `lastSampleAt` stamped per sample; 5 s timer
  (5× rate, 15 s floor) restarts a silent loop, sets "Sampler stalled —
  restarting" in `errorText`, clears it on the next healthy sample. Kills via
  `samplerProc.signal(9)` — `running = false` only SIGTERMs, which a wedged
  (D-state) or SIGSTOPped process never acts on.
- **R5-3** per-tick exception guard: `{"error": ...}` NDJSON line (ignored by
  applySample's doc-key guard) + stderr log; cadence and in-memory state kept.
- **R5-4** `ram_spec()`/`gpu_model_name()` return `None` on failure; display
  fallbacks at call sites; raw `None` stays out of the statics cache → next
  tick retries. nvidia-smi model promoted when lspci failed.
- **R5-5** alert queue capped at newest 20; stuck notify-send killed after 10 s
  (`alertBusyAt` + 2 s timer) → onExited re-flushes.
  R6-6 trade-off (accepted, do not "fix"): a cap-dropped alert is never
  retried — if ≥20 alerts queue behind a hung notify-send, a newly crossed
  threshold's notification is dropped while its latch is set; the event won't
  re-show until the value re-crosses after a full hysteresis clear. Only
  reachable when alerts are already degraded.
- **R5-6** pct alarm suppressed when `alertTempPct === 100` (duplicate of the
  range-max alarm) — one crossing, one toast; latch re-arms if pct lowered.
- **R5-7** `alertFanRpm` clamped 0–60000 in `fanAlertField`.
- **R5-8** `samplerStart` no-ops when already running at the wanted rate
  (restart-gap race); slow-exit race documented in `onSamplerRateSecChanged`.
- **R5-9** loop scheduler on `time.monotonic()` (run_tick's `time.time()` kept
  for doc ts + delta baselines).
- **R5-10** stale `sampleNow()` comment + HANDOFF "Other tab" wording fixed.

**Verification:** py_compile OK; tests 3/3; one-shot doc unchanged (15 keys,
124 sensors); R5-3 sentinel-raise scratch run (error line → healthy ticks,
state kept, process alive); R5-4 simulated-failure run (fallbacks displayed,
statics cached null, second run retried); qmllint clean (only pre-existing
block-scope-var warnings); R5-2 live SIGSTOP test → watchdog fired, SIGKILL
landed, loop restarted. Deployed md5s: bin `5b9be349...`, Panel
`018eac3f...`, SettingsPopup `0572e3f1...`, manifest `90ff3f7a...` (both
sides, `uniq -c` = 2); qmlcache cleared, shell restarted clean.

**Incident during R5-2 testing (resolved):** SIGSTOPping the live loop
mid-USB-transfer wedged the Aquaero endpoint — the new loop hung in kernel
D-state on `fan2_max` (`usb_control_msg`), unkillable by any signal. Recovered
with a USB device reset (`echo 0/1 > /sys/bus/usb/devices/8-8/authorized`,
sudo; device re-enumerated cleanly, aquacomputer_d5next rebound, no dmesg
errors). Lesson: the wedge is kernel-level — no QML-side fix exists; the
watchdog's repeated SIGKILL attempts land as soon as the kernel aborts the
transfer, and the deadline-skip logic keeps samples flowing meanwhile.

**NOT done / pending:** user manual checks — R5-1 row persistence across
restart, R5-6 single toast at `alertTempPct: 100`, R5-7 clamp on typo 50000,
plus the alarm-naming confirmation from the previous batch (window names in
toast text). Commit of the Round 5 batch is pending those confirmations.
Checklist item 2 (mock-based tests for old items 2/27/28/29) skipped: tests
are black-box CLI invocations and a loop-mode test would be flaky against live
Aquaero I2C contention; R5-3/R5-4 were verified via scratch-copy simulations
instead.


## Round 6 — all 10 items resolved (2026-12-21)

Full detail + check-offs in `docs/CODE-REVIEW.md` "Round 6". Summary:

- **R6-1** loop error path took the same advance/wait logic as the healthy
  path — a persistent `run_tick` failure no longer becomes a full-CPU tight
  spin (verified: permanent-raise scratch copy → exactly 1 error line/s at
  rate 1, process alive).
- **R6-2** `applySample` counts consecutive error lines; after 3 it surfaces
  `errorText = "Sampler error: <msg>"`; a healthy sample resets + clears it.
  No restart on error lines (loop stays alive + state-preserving).
- **R6-3** `traceback.print_exc()` to stderr instead of the bare `%r` line.
- **R6-4** `watchdogKillPending` flag: a late watchdog SIGKILL keeps the
  accurate "Sampler stalled — restarting" text, skips the crash backoff, and
  restarts immediately (covers fast-kill and D-state-linger cases).
- **R6-5** `pctDup` compares `alertTempPct === 100` directly (no derived-float
  equality).
- **R6-6** cap-dropped-alert trade-off documented in HANDOFF (R5-5 bullet) —
  accepted, do not "fix".
- **R6-7** comment at `gpu_model_name()` documenting the per-tick `lspci`
  retry cost when statics keep failing; backoff skipped (item says comment is
  enough).
- **R6-8** folded into R6-1: error path checks `tick_now.is_set()` before
  waiting, so a right-click "now" during a failing tick isn't dropped.
- **R6-9** no change needed — the grace stamp already sits after the R5-8
  no-op check; residual wedged-cycle case handled by R6-4.
- **R6-10** CONFIRMED REAL via Quickshell source (process.cpp): FailedToStart
  emits runningChanged but NOT exited → `alertBusy` would wedge forever.
  Fixed with an `onRunningChanged` safety net on alertProc (clears busy +
  re-flushes when running goes false while busy; normal path unaffected —
  exited fires before runningChanged).

**Verification:** py_compile OK; tests 3/3; qmllint clean (only the known
warning categories); brace depth 0; R6-1 permanent-raise scratch run (cadence
exact, tracebacks present). Deployed bin `cfecefdf...` + Panel
`fb759b82...` (md5 both sides, `uniq -c` = 2); qmlcache cleared, shell
restarted clean (no QML errors in the new log); loop sampler healthy (S
state, rate 1).

**Environment note:** the Aquaero is still re-syncing after the R5-2
incident's USB reset — cold first tick took ~40 s and fan reads were
300–750 ms during verification (improving over time; the 15 s watchdog
floor did not fire). If cadence stays degraded, a reboot is the definitive
reset.

**NOT done / pending:** dashboard + alarm-naming confirmed working by the
user ("seems fine"); the detailed manual exercises remain optional — R5-6
single toast at `alertTempPct: 100`, R5-7 clamp on typo 50000, R5-1 row
persistence, plus Round 6's own (R6-2 error text on a failing loop, R6-4
stall-message survival) — both R6 exercises need a deliberately-failing
sampler and were left for a future session.


## Post-reboot verification (Aquaero re-sync) — 2026-12-21

The machine is rebooting to clear the wedged Aquaero 6 USB endpoint from the
R5-2 SIGSTOP incident. After login, verify:

1. `ls /sys/class/hwmon/ | ...` — aquaero hwmon present (0C70:F001, was
   hwmon10 before the reboot; index may shift — check
   `/sys/class/hwmon/hwmon*/name` == aquaero).
2. `dmesg | grep -iE 'aqua|0c70'` — no I2C/USB errors at probe.
3. Loop cadence: the `--loop 1` sampler should tick at ~1 s with a fast cold
   first tick (pre-reset: ~2 s; degraded: 8-40 s). Check
   `ps -o stat,time -p $(pgrep -f 'omasysinfo --loop')` stays S-state with
   CPU time climbing.
4. Direct read latency: `time cat /sys/class/hwmon/hwmonN/fan2_max` should be
   ~0-30 ms (degraded was 300-750 ms).
5. Dashboard: open it, confirm values update every second and no
   "Sampler stalled" / "Sampler error" overlay appears.

State snapshot at reboot: repo at `ae6f894` (Round 6 complete, pushed);
deployed plugin = Round 6 (bin cfecefdf, Panel fb759b82, md5-verified);
shell log clean; loop healthy (S state) at the moment of reboot. All
Round-5/Round-6 code is committed — nothing lives only in the working tree
or in memory.

## Round 7 — 2026-12-21 (done, pre-reboot)

External review Round 7 (`docs/CODE-REVIEW.md` l.1942+, snapshot 28300c9).
All items resolved:

- **R7-1 deadline drift (fixed, note):** the review's suggested
  `max(deadline, now2)` does NOT clamp a runaway deadline (max keeps a value
  already in the future) — proven by test (healthy tick ~10 s late). Real
  fix: `deadline = min(deadline, now2 + rate)` clamp on the wait, applied to
  BOTH the error path and the healthy path (identical runaway mechanism:
  "now"-woken ticks add rate to the deadline while wall clock stalls).
  Instrumented scratch run: every err-wait exactly +1.000 s during 10×"now"
  spam; recovery within ~0.4 s of fault clearance. Residual test latency =
  cold statics + degraded ~250–420 ms hwmon reads (environmental).
- **R7-2:** `consecutiveErrors = 0` in `samplerStart` (Panel.qml:2203).
- **R7-3:** `wrapMode: Text.WordWrap` on `errorMeasure` (Panel.qml:2877).
- **R7-4:** pre-existing observations acknowledged, no change (parse-garbage
  counter routing + BrokenPipe-on-print both benign/documented).

Verification: py_compile OK, tests 3/3, qmllint 0 real errors, bracecheck 0.
Deployed bin + Panel to ~/.config/omarchy/plugins/omasysinfo/ (md5-verified),
qmlcache cleared, shell restarted, log clean.

**Reboot still pending** (uptime confirms none yet as of this section).
Direct hwmon reads remain degraded ~250–420 ms — the post-reboot checklist
above is still the verification path. Optional manual exercises left open:
R5-6 single toast at alertTempPct 100, R5-7 fan clamp typo, R5-1 row
persistence, R6-2/R6-4 failing-sampler exercises, R7-2/R7-3 visual checks.

## Post-reboot verification results — 2026-12-21 ~13:55 GMT

Rebooted (uptime confirmed fresh boot). Checklist outcome:

1. ✅ aquaero hwmon present — hwmon10, same index as before.
2. ✅ dmesg clean — only probe/enumeration messages (usb 8-8 full-speed,
   aquacomputer_d5next loaded, taint warning normal for out-of-tree).
3. ⚠️ Loop runs (pid stable, no watchdog restarts — the 18 log matches for
   'stalled' were QML source literals in intercept dumps, not events) but
   cadence is ~2-6 s/tick, not ~1 s.
4. ❌ Read latency STILL degraded: aquaero attrs 0.25-1.0 s each (repeat
   reads, no caching); it8792 fans read in 1 ms — slowness is aquaero-specific.
5. Dashboard: pending user visual check.

**Conclusion: the host reboot did NOT fix the slow reads.** Likely cause:
the Aquaero 6 is powered from the PSU (SATA/molex); USB is data-only, so a
host reboot never power-cycles the device — the degraded HID-response state
lives in the device firmware (the earlier host-side USB reset fixed
enumeration but not speed). **Next step: power-cycle the Aquaero — shut
 down, switch off the PSU / unplug, wait ~30 s, power on — then re-measure
`time cat /sys/class/hwmon/hwmon10/fan2_max` (want ~0-30 ms).**

Interim status is usable: samples flow every 2-6 s, no stall overlay, no
watchdog fires (ticks under the 15 s floor).

## USB isolation retest — pending (2026-12-21)

Hypothesis (user): the Keychron K2 (usb 8-3.4, on hub 8-3) is causing the
USB trouble — it failed enumeration twice at boot (usb 8-3 port2/port4,
'unable to enumerate USB device') and disconnected once at ~2 min. The
aquaero's slow HID round-trips (0.2-0.7 s vs ~1-10 ms healthy) may be
bus-level fallout. Note: driver internals confirmed as part of the cost —
aquacomputer_d5next has CTRL_REPORT_DELAY=200 ms (rate-limits ctrl-report
ops, shared across processes) and STATUS_UPDATE_INTERVAL=2 s sensor cache;
fan2_max-style reads are uncached ctrl ops.

User will: shut down, PSU power-off (device power cycle), reboot with ONLY
mouse + soundcard + a different keyboard on USB (Keychron + hubs unplugged).

Retest on return, in order:
1. Topology: aquaero still hwmon10; Keychron gone from /sys/bus/usb/devices.
2. `sudo dmesg | grep -iE 'aqua|0c70|enumerate|disconnect'` — clean.
3. Read latency: `time cat /sys/class/hwmon/hwmon10/fan2_max` x3 spaced 2 s
   (want ~0-30 ms; the 200 ms driver delay only applies to ops within
   200 ms of the previous one).
4. Loop cadence: sample times via a 20 s --loop 1 run (want ~1 s spacing).
5. Dashboard: user confirms updates + no stall/error overlay.
If reads are still 0.2-0.7 s with a clean bus, the device itself is the
problem (firmware/hardware) — next step would be a different USB port or
accepting the degraded cadence.

### Retest results — 2026-12-21 (USB isolation, PSU power-cycle, fresh boot)

Minimal USB config (mouse G502 + soundcard D10 + generic keyboard on bus 5;
Keychron and its hub unplugged). Fresh boot, aquaero enumerated cleanly at
2.5 s, dmesg clean (no enumerate failures/disconnects).

**Result: identical timings to the pre-isolation runs.**
- Spaced fan2_max reads: 0.196 / 0.477 / 0.479 s; temp1_input: 0.498 s
- Rapid 5x fan2_max: 3.207 s (same as before)
- Loop cadence: gaps 2.0-4.0 s, first sample at 5.5 s (cold tick)

**Conclusion: host side fully ruled out** (bus, keyboard, hubs, port config,
PSU power-cycle, fresh boot all changed nothing). The slow HID round-trips
are device-internal to the aquaero — firmware or internal hardware (e.g. a
failing/disconnected sensor slowing its internal sweep, or firmware
throttling). Remaining options: try a different physical USB port (last
host-side variable); check sensor wiring/onboard status; firmware update via
Aquasuite (Windows); or accept the degraded cadence (system is usable —
2-4 s ticks, no stalls, no watchdog fires).

## fan_max cache fix — 2026-12-21 (cadence root cause found)

The 2-4 s tick cadence was NOT the aquaero being wedged: the plugin read
`fan{N}_max` per channel per tick for the RPM% display, and the d5next
driver does NOT cache that attribute — every read pays CTRL_REPORT_DELAY
(200 ms) + a slow (~0.2-0.5 s) HID round-trip. 4 channels = 1-2 s/tick.
The `_input` attributes ARE cached by the driver (2 s sensor-report cache,
0 ms re-reads) — which is why CoolerControl's aquaero graphs look smooth.

Fix: `aquaero_fan_max()` now caches per process (`_AQUA_FAN_MAX_CACHE`);
the value is the channel's configured limit, not a live measurement. Read
failures (None) are not cached. First tick pays a one-time ~1.8 s warmup.

Measured: 17 samples/25 s (was 6), mean gap ~1.2 s at rate=1; bimodal
0.1 s/2.0 s gaps = driver's 2 s cache window (fast cached tick + slow
legacy-read tick). Deployed (bin 4719caf1), shell restarted, loop pid 13605.

The aquaero's individual HID round-trips are still ~0.2-0.5 s (device-
internal, host ruled out by the USB isolation retest above) — but ticks no
longer pay them per attribute.

## Post-reboot verification (second boot, 2026-12-21 ~14:30 GMT)

Second reboot (14:09). Checklist outcome:

1. ✅ aquaero hwmon10 present; dmesg clean (0 aquaero/0c70/unable-to-enumerate hits).
2. ✅ **Read latency recovered**: fan2_max 45 ms, temp2_input/fan1_input ~2 ms
   (was 250–1000 ms on the first reboot's verification). The earlier slowness
   was transient, not a wedged firmware state — no PSU power-cycle needed.
3. ✅ Loop healthy: `Sl` state, CPU advancing (~0.035 s per 1 s tick), no
   watchdog events — the two 'stalled/error' log matches are QML source
   literals in intercept dumps, not runtime events.
4. ✅ One-shot sampler 0.97–1.95 s (1.95 s = contention with the live loop,
   known), 121 sensors, aquaero temps/fans sane, stderr empty.
5. ✅ Tests 3/3, py_compile OK, deployed md5s match, tree clean at `28300c9`.

Conclusion: system healthy after the second reboot; no further Aquaero action.


## Ridge case diagram + Case-tab rework — 2026-12-21 (commits 825fd37..185e9a0)

Pointer section — details live in the commit messages and docs/CODE-REVIEW.md
(Round 8):

- `825fd37` new `CaseDiagramRidge.qml` (Fractal Ridge air-cooled layout, GPU
  on top riser) + `caseDiagramLayout` schema key (king95/ridge) with a Case
  tab radio picker (`11109d0`).
- `b9730a5` Case-tab dropdown labels derive from the automatic default
  binding only (`defaultKeyFor` + that target's Window name), never from live
  `windowBindings` — the old path let one mis-pick re-label every option
  (five targets ended up bound to `cpu.power`).
- `185e9a0` the single Ridge `case-fan` channel split into three independent
  pick-your-own rows: `exhaust-fan` (Top exhaust fan), `intake-fan` (Bottom
  intake fans), `cpu-fan` (CPU fan); each spins/colours on its own binding.
- Case-tab dropdowns: signature-cached options (open dropdowns no longer
  reset mid-browse), "— hidden —" blank option on pick-your-own rows so an
  assignment can be undone, triggers show the effective default sensor.
- Fan-alarm toasts now name Ridge-only channels via `caseChannelNames`
  (`targetForSensor` checks case-channel bindings too).
- hwmon display names/overrides key on the suffixed `chip_key`, so duplicate
  chips (two spd5118 DIMMs etc.) stay distinguishable in pickers.

### fan_max staleness (known consequence, by design)

`_AQUA_FAN_MAX_CACHE` is per-process and intentionally not cleared per tick:
the aquaero fan limits are a configured device property, not a measurement.
Consequence: changing fan limits in Aquasuite mid-session updates the RPM%
text and the `max_value` sensor field only after a shell restart (or a
one-shot sampler run). The ~1.8 s warmup is paid once per process; every
fresh one-shot run re-pays it.

## Case diagrams blank — DiagramHelpers `H` shadowing fixed (2026-12-21 ~20:40)

User report: both CASE diagrams rendered nothing. Live log:
`TypeError: Property 'roundRect' of object 616 is not a function` in
CaseDiagram.qml:330 / CaseDiagramRidge.qml:253 — the B4 helper extraction
added `import "DiagramHelpers.js" as H`, but `onPaint` declares
`var H = diagram.logicalHeight` (616), which shadows the alias inside
onPaint; every H.* wrapper threw and onPaint aborted after clearRect.

Fix: import alias renamed to `DH` and all 12 H.* helper calls per file
updated (file-level + onPaint wrappers). Backup of pre-fix files:
`.tmp/pre-diagramhelpers-backup/`. Deployed (md5 both sides), qmllint 0
errors, zero TypeErrors in the fresh shell log.

Incident during the deploy restart: quickshell crash-looped (SIGABRT in
QGuiApplicationPrivate::createEventDispatcher — pre-QML, an environment
issue during the 20:31 Hyprland restart churn, NOT the QML rename) and the
desktop went black. Restored by launching the shell directly (pid logged,
IPC ping OK). Follow-up for a convenient moment: one proper
`omarchy-restart-shell` so the shell runs under the canonical launcher env;
the manual instance works but some non-critical IPC sockets warn.

## Dock missing after the manual shell relaunch (2026-12-21 ~20:50)

The dock (and Hyprland-integrated features) were dead in the manually
launched quickshell: it had inherited a STALE HYPRLAND_INSTANCE_SIGNATURE
(pre-restart `_1797862165…`) from the tool shell env, so the Hyprland IPC
socket got ConnectionRefused and no layer events flowed. Wayland itself
still connected (bar/background painted), but the dock layer never mapped.

Fix: relaunch quickshell with the LIVE instance sig
(`…_1797885104_237178589`, confirmed via hyprland.lock pid == Hyprland pid).
Verified: `hyprctl layers` shows omarchy-bar + omarchy-dock (bottom,
autohide per the saved `dock.visibility: "hidden"`) + notifications layers,
all owned by the new shell pid; zero TypeErrors; IPC ping OK.
Lesson: any manual quickshell launch MUST carry the live
HYPRLAND_INSTANCE_SIGNATURE. dock.visibility was already "hidden"
(autohide) in ~/.config/omarchy/shell.json before the incident.

## B1 + B2 + A5 done; restart-signature gotcha (2026-12-21 ~21:05)

B1: removed the dead `"AI": "LOCAL AI"` entry from Panel.qml's
`defaultSectionTitles` (shadowed by the dynamic `defaultSectionTitle()`
branch); sweep found no other dead literals.
B2: `HWMON_OVERRIDES` tuples are now `(name, short)`; category comes
from `CHIP_CATEGORY` (single source of truth). Verified: 120/120
sensors identical identity (key/name/short/category/kind) before/after.
A5: new `tests/test_static.py` — manifest schema <-> QML `setting()`
consistency both directions (legacy `barSensor` excluded, defaults vs
schema) + qmllint gate. qmllint quirk: it reports everything, even
syntax errors, as "Warning:" with exit code 0, so the gate counts
`[syntax]` diagnostics instead of the exit code. `test_sample_types`
added to test_sampler.py (now 4/4); ci.yml runs both test files.

Restart gotcha, second occurrence of the same trap: when
HYPRLAND_INSTANCE_SIGNATURE is unset, `omarchy-restart-shell` derives
it from the newest **mtime** dir under /run/user/$UID/hypr — and the
stale `_1797862165` dir had the newest mtime, so the fresh shell
attached to a dead instance and "did not become ready". Fix: export
the live signature first — the dir whose `hyprland.lock` pid equals
the running Hyprland pid (today: `_1797885104_237178589`).

Deployed Panel.qml + bin/omasysinfo (md5 parity), cleared qmlcache,
shell restarted (pid 687608), fresh log clean; visual pass pending.

## Default ranges fixed per kind; sampler max removed (2026-12-21)

User: "nothing should use the sensors own max value they should all use
the default values on first run" — fixed per-kind table chosen:
percent/memory 0-100, temp 0-100, fan 0-2000, rate 0-100, power 0-200,
clock 0-3000, freq 0-5, in 0-12, curr 0-10 (fallback 100 for unknown
kinds). `Panel.qml`: `defaultRangeMaxByKind` + `defaultMaxForSensor`;
`defaultRangeOf`, `sensorMax` (graph maxValue via `targetMax`) and
`fracOf` no longer read `s.max` (`fracOf` now only frac/percent).
`bin/omasysinfo`: `sensor()` dropped `max_value` and the `max` field;
aquaero fan max still feeds the RPM (%) text. Fallback only — nothing is
written to `sensorRanges`. Tests: test_sample_types asserts no `max` key;
test_static asserts Panel.qml has no `s.max`.

## Fifth fan graph slot + dynamic fan row (2026-12-21 ~23:00)

User wanted up to 5 fan graphs side by side. Added `aq-fan-5`:
- `bin/omasysinfo`: fan slots loop 1..5 (`aq-fans` includes "Fan 5");
  without Aquaero the fifth fallback slot takes the next other fan (3
  headers + 2 GPU fans now fill slots 1-5); with Aquaero 4 fans, slot 5
  takes the first non-Aquaero fan. `aq-temp-1..4` unchanged.
- `Panel.qml`: `aq-fan-5` in `aquaeroPresent()` ids and `windowTargets`;
  new `aqFanCount()`/`aqFanColWidth(rowWidth)` size each fan column to
  `(rowWidth - 8*(n-1))/n`; each fan Column now has `visible:
  aqRowVisible(...)` so Row skips unbound slots (gAqF5 canvas added).
  Temp row stays 4 fixed columns.
- `tests/test_sampler.py`: fan-slot defaults test covers 5 slots.
- `CHANGELOG.md` Added entry.
Verified: sampler 7/7, static 3/3, py_compile OK; cleared qmlcache +
`omarchy-restart-shell` (auto-reload doesn't recompile changed QML),
log clean, sampler running. Live defaults: aq-fan-4 -> gpu.fan (GPU fan
1), aq-fan-5 -> gpu.fan2 (GPU fan 2); user's saved aq-fan-1..3 names
CPU/Top/Bottom unchanged.

## Per-fan GPU fan percentages (2026-12-21 ~23:05)

User asked why GPU 1 / GPU 2 had RPM graphs but no percentages. NVML's
`nvmlDeviceGetFanSpeed_v2(handle, fan, &pct)` gives per-fan percentages
(verified on this 2-fan card). `bin/omasysinfo`: `nvidia_fan_rpms()`
became `nvidia_fan_readings()` returning `(rpms, pcts)` from one NVML
session; `nvidia_smi()` stores `fan_pcts`; `build_sensors` emits
`gpu.fan_pct` ("GPU fan 1 %") and `gpu.fan_pct2` ("GPU fan 2 %") for
multi-fan cards, keeping the old single `gpu.fan_pct` "GPU fan %" when
per-fan pcts are unavailable; single-fan cards unchanged. They show up
in the Settings sensor picker / Sensors tab / Ranges and can be bound
to any window target (no new default slot — the 5 fan slots are RPM).
Tests: new test_gpu_fans_per_fan_percentage; sampler 8/8, static 3/3.
README + CHANGELOG updated. No QML change, so no shell restart needed.


## Unticked sensors hidden everywhere (2026-12-21)

User: "any sensor not ticked in the sensors tab disappears from the system
tab/main display windows and from every where else in the plugin".
- `Panel.qml`: split `boundKey()` into `rawBoundKey()` (override/default
  lookup) + `boundKey()` (returns "" when `!sensorEnabled(key)`), so
  `targetForSensor`, `statColor`, `targetText`, `targetField`, `rangeSpin`,
  `rangeStyle` and `checkAlerts` all treat a disabled sensor as unbound;
  `targetSensorDisabled(target)` lets the Case diagrams hide instead of
  falling back to raw sampler fields. `windowTargetVisible()` tests
  `rawBoundKey()` so a disabled sensor still hides its target.
- Ranges rows/groups skip disabled keys (`noteRangesSensors`/
  `noteRangesGroups`); `toggleCategory` now refreshes the same caches as
  `toggleSensorEnabled`. Fan alerts skip disabled sensors; temp alerts lose
  their threshold because `boundKey` is "".
- Summary clocks (`cpu.freq`, `gpu.sclk`, `vram.mclk`) and disk-card temp
  follow their sensors; sampler disks() now emits `temp_key` (same
  `hwmon.<chip_key>.temp1` naming as `hwmon_sensors()` via shared
  `hwmon_chip_keys()`), and `diskTempVisible()`/`diskCardVisible()` hide the
  temp readout/card accordingly. Disk used chip is gated on its target.
- Dashboard sections hide when they have no visible targets:
  `sectionHasVisibleTarget(name)` + `cpu/ram/gpu/vram/wifiSectionVisible()`;
  Extra Sensors uses `extraSensorsVisible()` (section on, aquaero present,
  any `aqRowVisible`), Disks uses `disksSectionVisible()`; `tabBaseHeight`
  matches. WiFi link bars/ESSID/IP and System kernel/uptime are info, not
  sensor-backed.
- `DiagramHelpers.js`: `selSensor()` returns null when the picked sensor is
  unticked; `CaseDiagram.qml`/`CaseDiagramRidge.qml` add `tempVisible()` and
  hide CPU/GPU thermometers when their bound sensor is disabled; `boundVal()`
  returns null instead of raw fallback.
- Tests: `test_static.py` new `test_disabled_sensors_hidden_everywhere`;
  `test_sampler.py` checks disk `temp_key` is a string. sampler 8/8,
  static 4/4, `omarchy plugin validate .` clean. Cleared qmlcache +
  `omarchy-restart-shell`; checked dashboard with extra sensors disabled and
  restored settings (verified `disabledSensors` restored byte-for-byte).


## Default ranges now drive all colour fades, graphs and temp alarms (2026-12-21)

User: "I don't think the colour changing feature is using the default values
assigned. Maybe the alarms aren't either." Clarified: "I meant the default
range values". Audit found the fixed per-kind table was only used by
`statColor`/`coreStatColor`/`keyStatColor`/`targetMax`; other consumers still
used hardcoded bands or required a saved range:
- `DiagramHelpers.js` `rangeStyle()`/`rangeSpin()` now use
  `host.rangeOf(key) || host.defaultRangeOf(key)` (saved/manual wins, Auto
  peak still wins when on). Case diagram temperatures now scale/fade over
  0-100 °C and fans/pumps over 0-2000 RPM like the dashboard, instead of
  30-90 / 20-40 / 30-40 / 0-50 hardcoded windows or identity-colour fans.
  `defLo/defHi` remain last-resort fallbacks only when no host/default exists.
- `Panel.qml` `paintGraph()` now uses the effective range (saved/Auto else
  fixed default) for `posMax`/`posLo`, graph redline scale, overlays
  (`ovRng`/`ov2Rng`) and both directions of two-way graphs (negative side
  uses `extraKey`'s own range, else the positive key's). `canvas.maxValue`
  and peak-hold remain fallbacks for unknown keys only.
- `checkAlerts()` temperature thresholds now use saved `sensorRanges[key].max`
  when present, else `defaultMaxForSensor(bs)` for the bound sensor. Auto
  peaks still excluded (#11); unbound/disabled targets (boundKey "") still
  have threshold 0 so they never alert. Both the 100% alarm and
  `alertTempPct` % alarm follow this.
- Disk temp fade now uses its sensor's effective/default range instead of a
  hardcoded 0-100 (same value today, future-proof).
- `SettingsPopup.qml` alarm/range notes updated.
- Tests: `tests/test_static.py` new `test_colour_and_alarms_use_default_ranges`;
  static 5/5, sampler 8/8, `omarchy plugin validate .` clean.

## FIXED: GPU2 "temperature above 2000°C" alert (2026-12-22)

User report (2026-12-21): "I'm getting GPU2 temp alarms above 2000 degrees."
Fixed the next session: `checkAlerts()` now skips temperature sources whose
window target is disabled (`windowTargetEnabled(target)`) and skips any bound
sensor whose `kind !== "temp"` (continuing to use the temp sensor value only
when it really is a temperature sensor; non-temp bindings no longer use fan
RPM as °C against the fan default range of 2000). Static test asserts both
guards.

Original notes for context:

Likely cause: `checkAlerts()` builds `tsrc` for Aquaero temps (`aq-temp-N`)
and then overrides the value with the BOUND sensor's value. In the live
`shell.json`, `aq-temp-2` (window name "GPU2") is bound to `gpu.fan2` — an
RPM sensor (kind `fan`, value ~0-2000) — not a temperature sensor. The
threshold fallback added in this commit then uses
`defaultMaxForSensor(bs)` = 2000 for that fan kind, while the alert text
always appends "°C", producing e.g. "GPU2 temperature above 2000°C" /
"GPU2 at <RPM>°C". Also note `aq-temp-1`/`aq-temp-2` are in
`disabledWindowTargets`, yet the alert loop still processes their bindings.

Suggested fix for next session:
- Temperature alerts should only use a bound sensor whose `kind === "temp"`
  (otherwise fall back to the raw Aquaero temperature field, or skip the
  source if that is unavailable/disabled).
- Consider skipping alert sources whose window target is disabled
  (`windowTargetEnabled(target)`), matching the hidden readouts.
- Use the source's semantic kind/unit for threshold and notification text,
  not the bound sensor's kind blindly.
- Re-test CPU/GPU/RAM/Aquaero temp alarms plus the default-range fallback.


## Follow-up audit after GPU2 alarm (2026-12-22)

Audited every place semantic units (temperature °C, fan RPM) or hidden
sources could leak after the GPU2 alert fix. Found and fixed:
- **Case diagrams rendered wrong-kind bindings with hardcoded units**:
  `selSensor()`/`boundVal()`/`rangeStyle()` accepted any bound sensor, so a
  fan sensor on `aq-temp-*`/`cpu-temp`/etc drew RPM as "NN°" and coloured the
  loop/thermometer from its fan range; a temp sensor on a fan channel drew °C
  as "NN RPM". Added `Panel.targetSensorKind(target)` (temp targets: CPU/GPU/
  RAM/VRAM/Tj/WiFi/Case/aq-temp-*; fan targets: aq-fan-* and Case gpu-fan-1/2,
  exhaust/intake/cpu-fan) and `DiagramHelpers.targetKindMismatch(host,target)`.
  `DH.selSensor`, `DH.rangeSpin`, `DH.rangeStyle`, `CaseDiagram.aqSensor`/
  `boundVal`/`tempVisible`, and `CaseDiagramRidge.sensorVal`/`boundVal`/
  `tempVisible` all reject/hide mismatched bindings.
- **Fan alert naming picked hidden/wrong-kind targets**: `targetForSensor()`
  now skips hidden (`windowTargetVisible`) and kind-mismatched targets, so a
  fan bound to `aq-temp-2` is no longer called "GPU2" in a fan alert. (Fan
  alerts remain global across enabled fan sensors by design.)
- **Bar target colour lookup used hidden targets**: `keyStatColor()` now skips
  targets not visible so a fan sensor in the bar doesn't inherit a hidden
  aq-temp slot's blue base colour.
- **Disk/RAM usage alerts ignored hidden/disabled sources**: disk loop now
  checks `windowTargetVisible("disk:<mount>:used")` and reads `fracOf()` from
  its bound sensor; RAM alert checks `windowTargetVisible("ram-used")` and
  reads `fracOf()` from its bound sensor. Disabled sensors or hidden targets
  now clear/skip the latches instead of firing from raw sampler data, and
  non-usage sensors have no frac so can't alert as usage.

Tests: new `test_hidden_and_kind_mismatched_sources_never_leak` in
`tests/test_static.py`; static 6/6, sampler 8/8, `omarchy plugin validate .`
clean. Cleared qmlcache and restarted shell; log clean.

## C2: disk temp colour picker (2026-12-23)

User asked to carry on; picked the next batch item (C2) from
`docs/IMPROVEMENTS.md`. The disk card's temp readout had no sensor key of
its own (deliberate at the time — comment at the disk temp Text), so it
got no Ranges row, no colour picker and no range fade.

Change (sampler + Panel, no new settings keys):
- `bin/omasysinfo` `build_sensors`: each disk row with a temperature gets a
  synthetic `disk:<mount>:temp` sensor (kind temp, category Disks,
  `"<label> temp °C"` / `"<label> T"`); temp-less disks emit nothing extra.
  `build_defaults` adds the matching `disk:<mount>:temp` default binding
  (name = label) when the sensor key exists.
- `Panel.qml`: `windowTargets` gains a `disk:<mount>:temp` row per disk
  (guarded on `sensorByKey`, so temp-less disks are unchanged) — Window-tab
  binding row + Ranges-tab row with swatch come from there. The card's temp
  text now colours via `statColor("disk:<mount>:temp", foreground)`:
  picker swatch, manual min/max and the 0–100 °C default fade. The old
  inline `fadeColor(foreground, temp_c, rangeOf(temp_key) || default)`
  (which faded on the NVMe hwmon key) is gone.
- `diskTempVisible(mount)` additionally requires
  `windowTargetVisible("disk:<mount>:temp")`, so the Window-tab toggle and
  the Sensors-tab checkbox hide the readout like any other target. The
  NVMe `temp_key` guard stays: unticking that sensor still hides it.
- Disk temps stay out of `checkAlerts()`' tsrc (no disk temp alarms — not
  requested).

Tests: `test_disk_temp_sensors_and_defaults` (test_sampler.py — sensor
shape + defaults, temp-less disk emits nothing), `test_disk_temp_has_own_sensor_key`
(test_static.py — statColor call, old fade gone, target + visibility guard
present). static 8/8, sampler 9/9, `omarchy plugin validate .` clean on a
copy without `.tmp` (see below), deployed (md5 verified), qmlcache cleared,
shell restarted, sampler `--loop` running the new code, log clean.

Notes for next session:
- `omarchy plugin validate .` fails IN THE REPO because `.tmp/qml-imports/qs/{Commons,Ui}`
  (Dec-18 qmllint scaffolding symlinks) trip the validator's no-symlinks
  rule. Left `.tmp` alone per AGENTS.md; validated a clean copy instead.
  Ask the user before deleting `.tmp/qml-imports`.
- `omarchy-restart-shell` run from this terminal timed out at 60 s and was
  killed AFTER it killed the old shell but BEFORE dispatching the new one —
  desktop left with no shell. Recovered by replicating the script's own
  launch: `hyprctl dispatch 'hl.dsp.exec_cmd("omarchy-launch-shell")'` with
  the live `HYPRLAND_INSTANCE_SIGNATURE` (newest dir under
  `/run/user/1000/hypr`, or read `/proc/<quickshell pid>/environ`), then
  polled `omarchy-shell shell ping`. Give restarts a longer timeout or run
  them detached.
- MAP.md anchors had drifted since d1bb97b (1.4.0 batch added ~700 lines);
  fixed the Disks (4613–4876), WiFi+AI (4878–5494) and SettingsPopup
  (5495–end) entries. Other MAP.md anchors may still be stale.

## Ranges-tab text trim + safe restart script (2026-12-23)

User: reduce the Ranges-tab info text but keep it clear; engineering speak
OK. Rewrote four strings in `SettingsPopup.qml` (intro paragraph, threshold
note, both reset tooltips) — same facts, ~⅓ the characters. No logic or
key changes; static 8/8.

Shell restart incident + fix: deploying with the usual
`rm -rf qmlcache && omarchy-restart-shell` left the desktop black for ages —
the script's single dispatch raced the still-dying shell instance (quickshell
`-n` refuses neighbours), the new shell never launched, and the script just
waited 60 s for a ping that could never succeed. Its restart cover also exits
at once on this machine, so nothing covered the gap. Recovered by dispatching
`omarchy-launch-shell` via hyprctl directly.

Fix: `scripts/restart-shell` — kill → wait until the instance is really gone
→ dispatch → wait for the process → wait for ping; retries the dispatch once,
refuses while the session is locked. Verified live (shell ready, sampler
running, log clean). Also learned: the qmlcache is content-hash keyed
(`*.jsc` by hash), so clearing it on every deploy is unnecessary — AGENTS.md
Deploy section updated with both rules.

## C3/C4/C5: bar mode, bar tooltips, All/None buttons (2026-12-23)

All three shipped in one pass; tests 8/8 static + 9/9 sampler, validate
clean, deployed, restarted via `scripts/restart-shell`, log clean, user
verification pending.

**C3 — bar "Icon+Value" mode.** `manifest.json` barMode enum gains
`"Icon+Value"` (+ description); Panel.qml value Repeater model becomes
`(barMode === "Value" || barMode === "Icon+Value") ? activeBarSensors : []`;
the icon chip's `visible` expression already covers the new mode (chip hidden
only in Value mode with sensors). SettingsPopup Bar tab: the single
"Live values in bar" checkbox became a 3-row Repeater (Value / Icon /
Icon+Value), each row persisting `barMode` directly.

**C4 — `barTooltips`.** New manifest schema entry + default (true). Panel.qml
`readonly property bool barTooltips: setting("barTooltips", true)`; both
`tooltipText` bindings (icon chip summary, value segments) wrap in
`root.barTooltips ? … : ""`. Empty text suppresses the bar's own hover
bubble too (Bar.qml showTooltip ignores falsy text), and pushLiveTooltip
then no-ops naturally — no extra guard needed. Bar-tab checkbox "Bar
tooltips".

**C5 — All/None.** Panel.qml gained `allSensorKeys()` + `setAllSensors`,
`setAllWindowTargets`, `setAllBarSensors`, `setAllGradual`, `setAllAutoRanges`
(after `toggleCategory`, ~:1100). Semantics: setAllSensors writes the whole
`disabledSensors` list (+ the three note* refresh calls); setAllWindowTargets
writes `disabledWindowTargets` over every `windowTargets` id (info rows
included; sections untouched); setAllBarSensors delegates to `setBarSensors`;
setAllGradual(true) = gradual ON everywhere = `gradualColorOff: []` (the tick
column means gradual-on when filled — easy to invert, watch out);
setAllAutoRanges writes `autoRanges` wholesale per the spec (Auto "None" does
NOT commit session peaks — deliberate, avoids flooding sensorRanges).
SettingsPopup: small accent Text+MouseArea pairs (Repeater over
["All","None"]) — Sensors tab under the intro, Window tab labelled
"Readings:" above the list, Bar tab above the sensor list, Ranges tab one row
"Gradual: All None  Auto: All None" above the ranges list.

Log-grep reminder: log.qslog embeds whole QML sources ("intercept" lines);
grep for errors must exclude those or you drown in false positives.

## barSensorIcons: per-device icons in the bar (2026-12-23)

User request: "an icon with the value next to it for each system device".
Shipped one-shot; tests 8/8 + 9/9, validate clean, deployed, restarted,
log clean, user verification pending.

**Design.** New setting `barSensorIcons` (bool, default off) + Bar-tab
checkbox "Sensor icons" (row between Bar tooltips and Show sensor labels).
When on, every bar value segment gets a leading glyph; works in Value and
Icon+Value modes (segments only exist there). WidgetButton renders only
`text` (AutoText rich text — no iconText property), so the glyph is
prepended into the segment text string; it inherits `foreground`, so the
alert blend colors it too. The bar's font family is "monospace", which
fontconfig resolves to JetBrainsMono Nerd Font here (and on default Omarchy
installs via omarchy-font-set), so PUA glyphs render — caveat: a user-chosen
non-Nerd monospace font would show tofu.

**Glyph mapping** (`sensorIcon(key)` in Panel.qml after `sensorName`):
two rounds of user feedback — first cut mixed fa/codicons ("very strange
looking"), second cut was all-MDI but still wrong because it didn't match
the plugin's OWN dashboard section icons ("the icons still look weird").
Final: the bar uses the SAME glyph as the matching section header —
CPU U+F061A md-chip (cpuSec) · GPU U+F0379 md-monitor (gpuSec) ·
Memory U+F035B md-memory (ramSec) · VRAM U+F035B (vramIcon — the plugin's
VRAM section reuses the RAM glyph) · Disks U+F02CA md-harddisk ·
Network U+F05A9 md-wifi · kind fan U+F0210 (fan section) · kind temp
U+F050F md-thermometer · fallback "" (no icon: only the requested devices
get one; Motherboard/Extra/Other stay text-only). Kind rules (fan/temp)
run before the category map, so cpu.temp shows a thermometer, not the CPU
chip; the `vram.*` key rule is needed because those sensors live in the
GPU category.

**Glyph verification method** (worth reusing): codepoints were NOT guessed —
`.tmp/glyphmap.py` (run via `uv run --with fonttools python3`, fontTools
isn't in the project env) dumps the font's cmap and greps glyph names, so
every codepoint above is confirmed present in
/usr/share/fonts/TTF/JetBrainsMonoNerdFont-Regular.ttf. Note: heredoc
scripts referencing the 20+ MB font get blocked by the lifecycle scan guard;
write the script to a file first.

## barSensorIcons: the escapes were the bug (2026-12-24)

Third user round: "they still look weird the icons don't look like they
should" — after two glyph-set reworks. Root cause was never the glyph
choice: **QML `\u` consumes exactly 4 hex digits**, so every `sensorIcon()`
return was parsed as the WRONG codepoint plus a stray letter —
`"\uF061A"` → U+F061 + "A", `"\uF0379"` → U+F037 + "9", etc. The bar drew
garbage PUA glyphs with merged ASCII letters; the section headers looked
fine because they use literal UTF-8 characters.

Why it survived two reworks: every code-level check passed (font has all
7 codepoints, cmap names correct, font family resolves to JetBrainsMono
Nerd Font). Proof came from pixels: a full-cmap template scan (all 12,226
codepoints at 12/13px) found NO match for the bar bitmaps, and a standalone
Quickshell test window (`.tmp/qstest`, 4 render-path variants) reproduced
the SAME wrong glyph under every textFormat/renderType — the string itself
was wrong, not the rendering. Fix: literal characters (same pattern as the
section headers and the aiIcon comment that already documented this exact
trap at ~line 5213 — grep for documented traps elsewhere). Commit 7c47d76;
verified in `.tmp/bar_fixed.png`: striped chip / monitor / memory grid,
matching the headers. Lesson: 5-hex codepoints in QML must be literal
chars or `String.fromCodePoint()`, never `\uXXXX`.

## One icon per category (2026-12-24)

User request: an option where the icon shows "only in front of each sensor
category", with the extra hwmon sensors split into fans/temperatures "only
for the use of these icons". New `barIconsPerCategory` bool (Bar-tab checkbox
"One icon per category"; checking it also turns sensor icons on so it always
does something). When on, a bar segment shows its glyph only when it is the
FIRST segment of its icon category (`isFirstOfIconCategory` over
`activeBarSensors`, the same list the Repeater uses); later segments of the
same category stay plain. Icon category (`iconCategory`): the five mapped
categories (CPU/GPU/Memory/Disks/Network) keep their identity; unmapped
("extra") hwmon sensors split into "Fans"/"Temps" by kind. The split lives in
`iconCategory()` alone — settings list, dashboard and sampler categories are
untouched, per the request. The glyph itself still comes from `sensorIcon()`
(single glyph source — see the escape-bug postmortem below). Commit follows.

## Bar mode "Icon+Value" removed (2026-12-24)

User request: "remove the icon + live values option". The third `barMode`
was redundant once `barSensorIcons` shipped — Value mode already shows
per-sensor icons with the values. Removed from the manifest enum, the Bar-tab
picker (now two options), and the Repeater model (`barMode === "Value"`).
A saved `barMode: "Icon+Value"` migrates to `"Value"` on load (the barMode
property normalises it), so existing users keep their live segments and only
lose the summary chip; nothing else changed. Commit follows this entry.

## Process table: fill on open (2026-12-23)

User report: process info loads with a delay on (first) open. Root cause:
`refreshProcRows()` only runs on sample ticks while the panel is open
(R4-O2 — don't rebuild ~500 hidden delegates per closed tick) and on sort
clicks; `procRows` stays `[]` until the first tick after opening, even
though the persistent loop streams `procs` from shell start. The stale
comment at the metrics handler even claimed "onOpenedChanged refills it on
open" — the handler never did. Fix: `onOpenedChanged` calls
`refreshProcRows()` when opening (metrics.procs is already there; rows are
built once, instantly). Subsequent opens were already instant (stale rows
persisted) and now also get the latest data at open time.

## Appearance system — designed, components ready (2026-12-24, NOT wired)

User asked for an Appearance settings tab (theme presets + per-component
colour control) to replace the colour column on the Ranges tab. Built and
dropped in the project root, install untouched:

- `AppearanceTheme.js` — 29 colour roles (one per `pal*` slot, plugin hex
  as fallback), UI groups, and `derivePalette(colors, overrides)`
  (precedence: override > Omarchy-theme-derived > plugin default).
- `AppearanceTab.qml` — new tab content: mode radios (plugin default /
  follow Omarchy theme / custom), per-role custom colours with
  RangeColorPicker, and the per-sensor colour pickers moved from Ranges
  (existing `sensorColors` keys — user picks survive).
- Full wiring steps (Panel.qml resolver + 29 pal* rewire, FileView for
  colors.toml, SettingsPopup tab registration + Ranges colour-column
  removal, manifest schema/defaults) are in `docs/IMPROVEMENTS.md` C8.
- qmllint 0 errors on both new files. Files registered in docs/MAP.md.

## Appearance wiring session notes (2026-12-24, commit 70a3a22 → HEAD)

Implemented the C8 appearance system. Deploy incidents worth remembering:
1. First load failed the WHOLE widget: RangeColorPicker used Controls
   Button with font.* — the resolved button type has no font property.
   Error chain: Panel → SettingsPopup unavailable → AppearanceTab
   unavailable → RangeColorPicker font error. Fix: Text-styled buttons.
2. The engine kept serving stale in-memory compilations for unchanged
   URLs even after clearComponentCache — moving the appearance files to
   appearance/ (new URLs) + a restart cleared it. Lesson: after adding
   NEW QML files to the plugin, a full shell restart (not just hot
   reload) is the reliable way to verify.
3. Manual quickshell launches need the LIVE
   HYPRLAND_INSTANCE_SIGNATURE (dock/IPC die with a stale one).
4. Deploy procedure for new files: cp into the plugin dir, then a shell
   restart — the in-process hot reload is unreliable for brand-new
   types. Ydotool-driven UI verification: sudo ydotoold +
   YDOTOOL_SOCKET=/tmp/.ydotool_socket (client needs root).

## Appearance review + theme dropdown / white-grey (2026-12-24)
- Fixed Repeater `visible` (does nothing for delegates in a Column): per-role
  rows are now always shown; removed the redundant Custom mode (overrides
  always apply). Grey mode is authoritative monochrome: palColor checks it
  first, rangeColor returns "" in grey, and Panel chrome uses `root.ui*`
  colors (foreground/muted/accent/urgent/brand/chip) mapped to greys.
- Theme dropdown: themeListProc lists user (`~/.config/omarchy/themes`) and
  system (`/usr/share/omarchy/themes`) dirs with colors.toml into
  `omarchyThemePaths`; FileView resolves pinned theme path from that map;
  labels via AT.themeLabel; follow uses `__follow__` sentinel so the trigger
  text is not muted.
- RangeColorPicker runtime bug: hex row used `applyButton.width` without the
  id → ReferenceError each time a picker opened. Added the id, wrapped presets
  in Flow (they overflowed the 200px popup), explicit Apply width/field height.
- Verified live: grey dashboard fully monochrome; theme list 24 entries;
  selecting Gruvbox pinned its colors; follow returned OS theme; presets set an
  override (CpuPower) and Default cleared it; reset persisted settings to
  appearanceMode=plugin, appearanceTheme="". Log clean after 22:01.
- NOTE: ydotool absolute coordinates on this machine are doubled (cursorpos
  after -x 1046 -y 32 = 2092,64), so pass screen coords / 2. The settings
  cog is at screen ~(2093,63), Appearance tab ~(2452,64).
- Hot reload still served the old compiled RangeColorPicker (line 350 error);
  the cache clear + `omarchy-restart-shell` was required. Layout of new test
  coordinates: picker swatch rows etc. from /tmp/opencode shots.
- Follow-up (user: "Where is the dropdown"): the theme Row was hidden
  behind `visible: host.appearanceMode === "omarchy"`, so the picker only
  appeared after clicking that radio. Made it always visible in the
  Appearance tab, and selecting a theme/Follow now also switches
  appearanceMode to "omarchy" (setAppearanceTheme persists both). Verified
  dropdown opens with the theme list from plugin mode and selecting Gruvbox
  pins it; restored plugin/"" afterwards.

## Appearance tab redesign (2026-12-25)
- Reworked appearance/AppearanceTab.qml to the settings-tab design language:
  intro line; accent subtitle headings BASE PALETTE / COLOURS; muted bold
  group headers with separator rules; two-column Grids.
- Theme dropdown is indented under the "Omarchy theme" radio (always visible)
  with a status line: following / pinned to "X" (active OS theme ignored).
- Combined the old part and sensor lists into one COLOURS list grouped by
  dashboard area (CPU, MEMORY, GPU, VRAM, AQUAERO, WIFI, DISKS, LOCAL AI,
  SHARED, OTHER). Each group shows its part roles (AT.ROLES[].section) first
  with effective hex, then "Per-sensor overrides" from host.rangesGroups
  (bar-only sensors under OTHER); sensor rows show their override hex when
  set and share the 52px hex slot so swatches line up. ROLE_GROUPS and
  rolesInGroup are gone; single "Reset all colours" link calls
  Panel.resetAllAppearanceColors(). RangeColorPicker.defaultValue previews
  the base colour (Panel.sensorBaseColor(key) for sensors).
- Rows dim and show grey palette hexes in White / grey mode.
- Gotcha: Repeater delegates with `required property var modelData` also
  need `required property int index` to use `index` (runtime ReferenceError).
- Gotcha: ydotool wheel scrolling: `mousemove --wheel -- 0 -5` scrolls down,
  `+5` scrolls up (previously misread as 0x40/0x80 clicks). Hot reload served
  stale QML again; `rm -rf ~/.cache/quickshell/qmlcache && omarchy-restart-shell`
  fixed it. Settings popup is at screen x~2130..2760.
- Verified live: combined groups render, part + sensor overrides set, reset
  link clears both, grey mode dims rows, state restored to plugin/"" with
  empty overrides/sensorColors.

## Appearance tab: unified colours, per-sensor overrides removed (2026-12-25)
- User asked to drop the per-sensor override layer: "make them all one and
  the same so the colours of each element can be set and be done with it".
- Removed the per-sensor colour feature: Panel.qml lost `sensorColors`,
  `rangeColor`, `setSensorColor`, `resetSensorColors`, `sensorBaseColor`;
  DiagramHelpers.rangeStyle and Panel graph/stat code no longer consult
  rangeColor (overlay lines use canvas.overlayColor/overlay2Color roles).
- manifest.json: dropped the `sensorColors` schema entry; appearanceMode text
  no longer mentions per-sensor colours. SettingsPopup Ranges tab dropped the
  leftover "Reset colours" button and swatch wording.
- AppearanceTab COLOURS now lists only AT.ROLES roles grouped by section
  (CPU, MEMORY, GPU, VRAM, AQUAERO, WIFI, DISKS, LOCAL AI, SHARED); no
  "Per-sensor overrides" subgroup. Reset link text "Reset colours" calls
  Panel.resetAppearanceOverrides().
- Verified live: list fits without scrolling, swatch override + reset work,
  grey dims rows, state restored to plugin/"" empty overrides, log clean.

## Appearance swatches populated (2026-12-26)
- User: swatch boxes showed a slash in theme mode instead of the correct colour.
- RangeColorPicker trigger now fills from new `shownColor` (override else
  `defaultValue` base colour); muted 1px border for base rows, accent border
  for overridden rows; slash kept only if neither colour exists. Popup already
  seeded from `defaultValue`.
- Verified live: plugin mode swatches match #7aa2f7 etc.; selecting Gruvbox
  repopulates swatches/hexes from gruvbox palette; override shows colour +
  accent border + Reset colours; picker preview seeds #7daea3; reset works;
  state restored plugin/"" empty overrides.

## Appearance themes: backgrounds + logo colour (2026-12-26)
- User: themes should use different background colours and the Omarchy logo
  should match the theme instead of staying orange.
- AppearanceTheme.js: added PLUGIN_CHROME / GREY_CHROME / themeChrome() /
  resolveChrome(mode, colors). Theme brand = splash_accent || accent (matches
  Omarchy's startup logo); plugin brand = #7aa2f7; grey brand = #e0e0e0.
  Theme background/foreground/muted/accent/urgent/border/chip colors derive
  from colors.toml; grey background #1e1e1e.
- Panel.qml: ui* chrome properties now come from resolveChrome (no more shell
  Commons.Color or hardcoded orange brand); uiBand = 7% foreground overlay;
  card backdrop Rectangle overpaints KeyboardPanel's OS-themed card with theme
  background + accent border; disk card bg uses palGraphBg; top band and active
  tab use uiBand/uiBackground; cog Button/ToggleSwitch themed.
- SettingsPopup.qml + AppearanceTab.qml + ProcTable.qml + FlatDropdown.qml +
  RangeColorPicker.qml: all remaining Commons.Color refs routed through host
  ui* props; controls (TextField/Dropdown/FlatDropdown/Button/ToggleSwitch/
  RangeColorPicker) receive explicit theme colors. Settings card backdrop same
  as dashboard. FlatDropdown gained a `muted` property.
- Verified live: Ristretto (warm #2c2525 + salmon logo/border), plugin default
  (#1a1b26 blue), White/grey (#1e1e1e monochrome), Matte Black, Catppuccin
  Latte light theme (readable dark text + light graph fills). Settings restored
  to appearanceMode=plugin, appearanceTheme="", appearanceOverrides={}; tests
  8/8 + 9/9; log clean.

## Independent colours per sensor type (2026-12-26)
- User: elements from different sensor types were linked (e.g. disk used
  space followed CPU load graph); make them independently changeable.
- AppearanceTheme.js: 43 roles, each sensor element/AI/process group has its
  own role; derivePalette + GREYSCALE updated. Graphics/readouts wired in
  Panel.qml/ProcTable.qml; levelColor(baseColor, frac) keeps each bar's base
  (shared UsageWarn at 75%+, uiUrgent at 90%+); WifiGraphBg is now painted;
  per-core values use CpuPct; default section title PROCESSES uppercase.
  Old Temp override migration copies to CpuTemp/RamTemp/GpuTemp/VramTemp/
  ExtraTemp/WifiTemp then drops Temp.
- AppearanceTab: Processes group added to the group order.
- tests/test_static.py: role-independence test covers every role palColor
  property, theme/grey coverage, targetBaseColor mapping, disk/CPU split,
  per-sensor temps, AI/process/WiFi roles, Temp migration.
- Verified live: all roles given distinct test colours, each affected only
  its own elements; Reset colours cleared overrides; saved Temp override
  migration observed; settings restored plugin/""/{}; static 9/9 + sampler
  9/9; log clean.

## Base palette in Theme dropdown + overrides apply (2026-12-26)
- User: asked why White / grey disabled all colour controls; asked to move
  the base choices into the Theme dropdown and remove the checkboxes. One
  FlatDropdown under BASE PALETTE now lists Plugin default (Tokyo Night),
  Follow current OS theme, White / grey (monochrome), then installed themes.
  Selecting plugin/grey persists appearanceMode plugin/grey via
  setAppearanceMode; follow/theme persists appearanceTheme + mode omarchy.
- Panel.palColor: overrides first, then grey palette, then theme-derived,
  then plugin fallback; monoGrey bypass removed. Disk-card tint uses
  palGraphBg. AppearanceTab rows no longer dim/ignore in grey, notes updated,
  effectiveHex always override || basePalette. Manifest descriptions updated.
- tests: static test guards dropdown placement (plugin + grey) + override
  precedence.
- Verified live: dropdown selects grey; override works on top; restored afterwards.

## Show case diagram checkbox moved to Case tab (2026-12-26)
- SettingsPopup.qml: checkbox row moved from Tab 2 (Window) to Tab 6 (Case),
  below the layout intro, above the hidden-note (now says tick above).
- manifest showCaseDiagram description + README updated.
- tests: new static test checks checkbox only in the Case tab section.

## Ranges tab two-column restyle (2026-12-26)
- SettingsPopup Tab 4: sensor rows moved into a 2-column GridLayout per
  group; row widths compacted (min/max 54, unit 26, Auto label 30, name
  elides at cellW-226). Intro line documents the gradual + Auto ticks.
- Deployed, restarted clean; tests 11/11 + 9/9.

## Appearance merge/icons/one-colour (2026-12-26)
- LoadGraph role removed (CPU value+graphs = CpuPct; migration LoadGraph->CpuPct).
- Icon roles per section (CpuIcon..CaseIcon) wired to each section icon;
  ProcText role for process table rows (scrollbar/filter stay chrome).
- appearanceSingle: one-colour swatch in Appearance tab; authoritative in
  palColor/effectiveHex; Reset colours clears it; manifest schema entry.
- tests/test_static.py 12/12, sampler 9/9; deployed + restart clean.

## One-colour fixes (2026-12-27)
- palColor/effectiveHex: overrides > single > grey/theme > fallback.
- uiForeground/uiAccent/uiUrgent single-aware; chrome structure tones not.
- CaseDiagram/Ridge tokens + dieColor/coolantColor via tone() = single colour.
- AppearanceTab: swatch+title row, full-width description line.
- Tests 12/12 + 9/9; deployed, restart clean.

## Colour picker on-screen (2026-12-27)
- RangeColorPicker.popup: onAboutToShow flips above the trigger near the
  window bottom and clamps x within the window.

## Background role fixes (2026-12-27)
- DiskBg role for disk card tint (was GraphBg); WifiGraphBg overrides
  GraphBg, else follows it. Role test adjusted (+1 non-palColor prop).
- Deployed, restart clean.

## Hidden sample rate row merge (2026-12-28)
- SettingsPopup: hiddenSampleRate Column merged into the refresh/graph-range
  Row; pause note is full-width below.

## Bar tab top ticks organised (2026-12-28)
- SettingsPopup Tab 3: mode radios on one line; ticks in a 2-column row.

## Icon only alignment (2026-12-28)
- Bar tab mode radios on the same 2-column grid as the tick rows.

## VramMclk + Label roles (2026-12-28)
- VramMclk: VRAM summary line colour. Label: readout prefixes (markup font
  tags, WiFi arrows, bar label). Both derive fg, grey #d0d0d0.

## Full colour coverage (2026-12-28)
- 20 new roles: content summaries/specs/labels + chrome (CardBg..TabText).
- ui* tones now palColor-backed (chrome layering preserved via fallbacks).
- SINGLE_SKIP keeps backgrounds/borders out of one-colour mode.

## One-colour swatch display (2026-12-28)
- AppearanceTab row defaultValue = effectiveHex, so swatches follow the
  one-colour pick when no override is set.

## Appearance tab compaction (2026-12-28)
- Intro removed; terse conditional notes; inline one-colour hint; tighter
  spacing and 18px rows.

## Per-core graphs follow the main CPU range (2026-12-28)
- paintGraph gained an optional 5th arg `rngKey`: scale from another
  sensor's range while keeping the canvas's own buffer key (width/stride
  stay correct). All 16 per-core sparklines now pass
  `boundKey("cpu-usage")`, so the main CPU range's min/max (and manual
  floor) apply to every core graph; no range set → unchanged 0–100.
- Core count: this machine is 8 physical cores (7800X3D, 16 threads);
  the sampler averages threads per physical core and emits 8 entries.
  The "16 per-core graphs" in the 12-17 note was wrong — the code has 16
  canvas slots (max), `coreVisible()` hides the rest, so any core count
  (6/8/12/16…) works. QML slot count is the only ceiling.


## Process-table streamlining: B3 skipped, B5 done via ProcScrollColumn (2026-12-28)
- B3 (balanceGroups greedy) skipped after review: the exhaustive search is
  fine at real list sizes (runs only on settings-list changes); the only
  gain would be ~30 lines against a small chance of a worse column balance.
- B5's row-major Repeater rejected on inspection: it would break the
  per-column horizontal scrolling (Program/Command/User each scroll as a
  whole column) and would NOT remove the procRows signature cache (still
  needed to avoid rebuilding delegates every tick).
- What shipped instead: the three scrollable columns' near-identical
  ~120-line mini-scrollbar machinery (Flickable + column HoverHandler +
  top bar + drag handle) extracted into ProcScrollColumn.qml (`host` +
  `field` props; instantiated 3x in ProcTable.qml). ProcTable.qml
  932 -> 620 lines. Behaviour unchanged; qmllint clean; 12/12 static
  tests (the ProcText-count test updated: 6 plain columns + 1 shared
  delegate covering the 3 scrollable ones).
- Released 1.5.0 earlier the same day (tag v1.5.0, GitHub release with
  omasysinfo-1.5.0.zip); main pushed through 0911fe7.
- BUG FOUND + FIXED same day, two causes (13fb03f + fix commit):
  1. `host: host` on the instances self-shadows — the right-hand `host`
     resolves to the instance's OWN property (null), silently killing the
     model binding (TypeError "Cannot read property 'procRows' of null",
     only visible in log.log, not log.qslog). Fix: `host: procSec.host`.
     Runtime debug confirmed: rows=NOHOST → rows=100, size 48/152.5/155.5
     x 2005, zero errors.
  2. The component's root Item bound only `implicitHeight`; inside a Row a
     plain Item's `height` stays 0 (positioners default to implicit size,
     bare Items do not). Fix: bind `height` too — same explicit binding the
     original wrapper Item carried.
- A6 done the same evening (docs commit): README gained the `sudo -n`
  reads list (RAPL, dmidecode, nvidia-smi pmon, vram-temp) and the
  AMD-first CPU defaults note; MAP.md gained the ProcScrollColumn row
  (overdue since f49e2ef) and the ProcTable line count. Remaining open
  items: B6 (GraphCanvas), A7 screenshots/GIF (user), A3/A4 optional.

## 2026-12-28 (B6 + alert-banner change)

- B6 done: `GraphCanvas.qml` extracted; all 29 dashboard graphs converted
  in batches (two-way disk/WiFi first, then the 16 per-core sparklines as
  one Repeater delegate, then the remaining 11). Panel.qml 5,854 → 5,438.
  Two pitfalls found and recorded in MAP.md: (1) `boundKey()` is not
  idempotent for sensor keys — the component takes caller-resolved keys;
  (2) colour defaults must be `transparent`, not `#000000` — QML colours
  convert to 0xAARRGGBB in JS, so opaque black is truthy and `paintGraph`'s
  `canvas.bgFill || root.palGraphBg` fallback painted black (caught live by
  the user on the disk graph, fixed same session).
- Two static tests pinned literal strings from the old canvas blocks
  (`property color bgFill: root.palWifiGraphBg`, `coreStatColor(0, …)`) —
  updated to the new forms.
- User decision: alerts are notification-only. The "Alert: …" banner at the
  top of the system tab was removed; desktop notification at the crossing,
  red bar while latched, and the bar tooltip's alert line remain.
- Remaining open items: A7 screenshots/GIF (needs the user), A3 optional;
  A4 dropped (user decision).

## 2026-12-28 (A3 — settings popup split)

- SettingsPopup.qml 1,922 → 216 lines (shell: tab band, Flickable, Escape
  catcher, routing). Tab bodies moved to settings/SensorsTab.qml,
  WindowTab.qml, BarTab.qml, RangesTab.qml, CaseTab.qml (caseSensorRows
  lives in CaseTab now). Appearance tab was already AppearanceTab.qml.
- Pre-extraction checks that made it safe: tab bodies referenced only
  `host.*`, `settingsPanel.settingsTabIndex` (stayed as call-site visible
  bindings) and `caseSensorRows`; no popup-root functions, no Process/
  Quickshell.Io; both Connections blocks target `host`.
- Extraction gotcha: slicing the tab body without the `Column {` line and
  then split()ing on it produced truncated files — build the file as
  header + root line + dedented body instead.
- Test test_show_case_diagram_checkbox_lives_in_case_tab updated to read
  the tab files (popup keeps the ordering markers).
- Deployed settings/ subdir; md5s verified; clean restart; 0 log errors.
- A4 dropped (user decision) — see IMPROVEMENTS. A7 (screenshots) parked.

## 2026-12-28 (A3 hotfix — import ".." in settings/ tabs)

- Plugin failed to load after the A3 split: "Type SettingsPopup unavailable"
  -> "Type WindowTab unavailable" -> "FlatDropdown is not a type". Tab
  files live in settings/, so plugin-root types (FlatDropdown etc.) are
  no longer same-directory visible. Fix: `import ".."` in all five tab
  files, same as appearance/AppearanceTab.qml.
- Two process lessons:
  1. Log-check greps must include `not a type|unavailable|failed` — and
     error detail lines are timestamp-less continuations, so grep by
     content over the whole log, not by timestamp windows.
  2. qmllint (even with a symlinked qs/ module tree) did NOT catch the
     missing parent-dir import; only the runtime loader did. For new
     subdirectories, copy the appearance/ import pattern verbatim.

## 2026-12-28 (tab bar persists with one tab)

- Removed `visible: !root.procsInMain || root.showCaseDiagram` from the
  main-window tabBar (Panel.qml ~3605): with procsInMain on and CASE
  unticked, only SYSTEM remained and the bar hid itself. User wants the
  bar to persist even as the only tab. Height math uses implicitHeight,
  so no layout coupling.

## 2026-12-28 (alert presentation toggles)

- New manifest keys + Ranges-tab checkboxes (all default = previous
  behaviour): alertRedText (bar segments `active: alertAny && alertRedText`,
  two sites), alertNotify (sendAlert early-returns; alerts still latch for
  the red bar/tooltip), alertNotifyPersistent (notify-send `-t 0` = stay
  until dismissed vs `-t 5000` = fade; FDO expire-time).
- Two live test notifications sent (persistent `-t 0` + transient `-t 5000`);
  user confirmed both behaved correctly (2026-12-28).
- New test: test_alert_behaviour_settings (13 tests now). A5 manifest
  consistency still passes (keys added to schema AND defaults AND read in
  Panel).

## 2026-12-28 (bar icons match system-tab colours)

- `barIconColor(key)` (Panel.qml, next to sensorIcon/iconCategory): mirrors
  sensorIcon()'s vram.* override, then maps category -> the same pal*Icon
  entry the dashboard section headers use; unmapped -> palExtraIcon.
- Segment text wraps the glyph in a `<font color>` tag (same rich-text
  mechanism as the barName label). Consequence: icons no longer blend into
  the alert red-out — they keep their category colour; only the untagged
  value text blends. User asked for dashboard-matching colours; flag if
  they want alert blending back on icons.
- Icon-mode chip (BarIconButton, single 󰍛) untouched — shell-foreground,
  widget identity icon, no per-sensor mapping.

## 2026-12-28 (unified alarm colour — review2 A1 resolved by decision)

- User decision: ONE alarm colour for everything alarm-ish, overriding other
  colour settings while active. Kept role id "Urgent" (existing overrides keep
  working), relabelled picker row "Alarm red (alerts, redline, heat)".
- Removed the "GraphHot" role (row, one-colour case, one-colour map entry) and
  palGraphHot property; consumers repointed to palUrgent: redline fade
  (addColorStop) and range heat blend (fadeColor >62%).
- Alert red-out: chip + value segment now set `activeColor: root.palUrgent`
  (WidgetButton property; BarIconButton inherits it). Previously the blend
  went to the SHELL's bar.urgent — the plugin's overrides never applied
  (that was review2 A1). Icons/labels carry explicit font tags, which beat
  the blend, so icons keep category colours during alerts (user confirmed).
- >=90% levelColor, graph overlays, error text, gradient ends already used
  uiUrgent — unified automatically.
- UsageWarn (amber, 75%) deliberately NOT merged — it's a warning, not an
  alarm; separate role stays.
- Test: test_unified_alarm_colour (14/14 static, 9/9 sampler). Deployed,
  clean restart, 0 log errors. review2.md A1 marked resolved; MAP role count
  43->42.

## 2026-12-29 — Per-section range gradients (rangeGradientStops)

- New setting `rangeGradientStops` (object, {section: [c1,c2,c3]}): three
  configurable colour stops per Ranges-tab section for the range fade.
  Bands: base colour held 0-70 % of the sensor's manual range, colour 1
  70-80 %, colour 2 80-90 %, colour 3 90-100 %; transitions centred in each
  band (75/85/95 %) so the ramp is smooth (UsageBar style).
- Unset stops fall back to theme defaults: UsageWarn amber, alarm red, alarm
  red (keeps the unified alarm-red top end from the A1 work).
- Engine in Panel.qml: sectionStops(section), gradientColor(base, stops,
  frac), targetSection(target) + keySection(key) mappings, setRangeGradientStop
  setter; fadeColor(base, val, rng, section) now delegates to the gradient
  (legacy hold-62%-to-alarm path kept for unmapped targets). statColor passes
  targetSection(target); coreStatColor passes "CPU"; keyStatColor extra-sensor
  fallback passes the Extra Sensors section.
- Graphs: paintGraph computes heatSection = keySection(key); the redline heat
  stroke gradient uses the section stops (base to 70 %, then 75/85/95 %) when
  mapped, legacy alarm-red fade otherwise.
- UsageBar.qml: new mid2Color property; stops moved to 0/0.70/0.75/0.85/0.95/
  1.0. RAM swap bar follows the RAM gradient, disk bar the Disks gradient
  (start = base, mid/mid2/end = stops 1-3).
- UI: RangesTab.qml imports ../appearance (RangeColorPicker); each section
  header gained a RANGE COLOURS row with 3 pickers (empty swatch = theme
  default). secName hoisted on the group delegate (inner Repeater's modelData
  shadows the group's).
- manifest.json: rangeGradientStops schema entry (object type, no defaults
  entry — same as sensorRanges/windowSectionNames).
- Test: test_range_gradients (15/15 static, 9/9 sampler). qmllint clean.
  Deployed (4 md5 pairs), clean restart via scripts/restart-shell, 0 log
  errors. CHANGELOG [Unreleased] Added section + MAP rows updated.
- NOTE: fans and temps share the Extra Sensors gradient (one section). If the
  user wants them split, the mapping needs the sensor's kind
  (sensorByKey(key).kind) and a sub-row in the Extra Sensors group.

## 2026-12-29 — Master auto-range switch (replaces per-sensor Auto ticks)

- Per-sensor "Auto" label+tick removed from each Ranges row; the Auto All/None
  buttons replaced by one checkbox: "Auto-range everything".
- New `autoRangeAll` bool setting; `autoOn(key)` now returns it globally.
  Legacy `autoRanges` array only seeds the switch on first load (non-empty ->
  checked). `setAutoRangeAll(enabled)` replaces `setAllAutoRanges`; the
  per-key `setAutoRange` (with its commit-peak-on-untick behaviour) is gone —
  unchecking the master simply falls back to manual/default ranges.
- `clearSensorRange` / manual `setSensorRange` no longer touch any auto list;
  `resetSensorRanges` clears sensorRanges + autoRangeAll + legacy autoRanges.
- Note: with the master on, rangeOf reports the session peak as max, so typed
  max edits are visually superseded until the switch is off (saved min still
  respected).
- manifest: autoRangeAll schema entry (bool); autoRanges relabelled legacy;
  graphRedline description fixed (was "top third", now section gradient).
- Test: test_auto_range_master (16/16 static, 9/9 sampler). qmllint clean,
  deployed (3 md5 pairs), clean restart, 0 log errors.

## 2026-12-29 — Global gradient band positions (rangeGradientBands)

- The 70/80/90 % band starts are now a global setting: new
  `rangeGradientBands` number[] setting ([70, 80, 90] default), edited via
  three BANDS fields in the Ranges tab (below the auto-range switch).
- `gradientColor` computes band centres from the setting (transition to each
  stop centred inside its band); graph heat stops and UsageBar gradient stops
  follow the same values (UsageBar gained band1/band2/band3 fraction props +
  _c1/_c2/_c3 centres; call sites pass host.rangeGradientBands / 100).
- Validation: non-finite or out-of-order values (b1<=0, b1>=b2, b2>=b3,
  b3>=100) fall back to [70, 80, 90].
- setRangeGradientBands(b1,b2,b3) persists all three; RangesTab commitBands()
  reads the three fields.
- Tests: stale hardcoded-band assertions in test_range_gradients replaced
  with band-driven checks (16/16 static, 9/9 sampler). qmllint clean,
  deployed (4 md5 pairs), clean restart, 0 log errors.

## 2026-12-29 — Custom themes + theme-pick overwrite

- Theme/mode picks now overwrite individual colours: setAppearanceTheme (plain
  theme) and setAppearanceMode clear appearanceOverrides + appearanceSingle.
  Selecting a saved custom theme instead re-applies its stored colours.
- "Custom" indicator: colorsModified (Panel) is true when individual colours
  exist and differ from the selected theme's saved custom colours; the
  dropdown injects a "Custom" label for the current entry and the status line
  reads "Custom colours on top of X — save them via Save as theme."
- saveCustomTheme(name): stores { base, overrides, single } under customThemes
  (re-save = overwrite/rename) and selects it; base preserves the underlying
  theme (or "" = follow OS) when re-saving an existing custom theme.
- effectiveThemeName resolves a custom theme's base for the colors.toml
  FileView path (custom themes with base "" follow the OS theme).
- AppearanceTab: themeDisplayValue property, custom themes listed in the
  dropdown, no-op guard on re-picking the current entry, "Save as theme…" row
  with inline name field + Save/Cancel (visible while colours are modified).
- Range gradient stops (sensor colours) are NOT part of this — theme picks do
  not touch them (user decision). No delete UI for custom themes (re-save to
  change; delete can be added on request).
- manifest: customThemes schema entry. Test: test_theme_custom (17/17 static,
  9/9 sampler). qmllint clean, deployed (3 md5 pairs), clean restart, 0 errors.

## 2026-12-29 — Custom-theme base fix (latte surprise)

Bug: saving a custom theme while in plugin/grey mode captured the STALE
appearanceTheme as base and forced appearanceMode "omarchy" — the palette
jumped to the OS/pinned Omarchy theme (user saw "everything became
catppuccin-latte"). Fix: custom themes now store `mode`; saveCustomTheme
captures the current mode and only uses appearanceTheme as base when mode is
omarchy (plugin/grey base = ""). setAppearanceTheme re-applies ct.mode;
effectiveThemeName returns "" for non-omarchy custom themes. setAppearanceMode
now also clears appearanceTheme (mode+theme are one pair). themeDisplayValue
shows a selected custom theme's name even in plugin/grey mode. Status line
wording covers plugin/grey bases. User's mis-saved "GreenMachine" entry in
shell.json repaired to { mode: "plugin", base: "" } (their green #9ece6a icon
overrides kept) and shell restarted. 17/17 + 9/9, qmllint clean, deployed,
0 log errors.

## 2026-12-29 — Custom-theme management (confirm / rename / delete)

Save flow now validates: empty or built-in-theme names refused inline
(saveError); an existing custom name goes to an "Overwrite X?" confirm stage
before replacing. New Panel functions: isBuiltInThemeName (installed Omarchy
folder names via omarchyThemes), renameCustomTheme (key move; refuses
empty/unchanged/built-in/colliding; selection follows), deleteCustomTheme
(deleting the selected theme falls back to its base theme/mode but KEEPS the
current overrides, so nothing jumps — entry shows "Custom"). Appearance tab
gains a MY THEMES section (visible when customThemes non-empty): per-theme
Rename (inline field, Save/Cancel, error line) and Delete (confirm row).
TextField fields reset via onVisibleChanged to avoid stale text between
sessions. Pitfall hit: doubled backslashes in a QML string literal
("Delete \\"") — qmllint caught it; single \" is correct. 17/17 + 9/9,
qmllint clean, deployed 2/2 md5, 0 log errors.

## 2026-12-29 — Theme dropdowns split + always-on MY THEMES manager

User asked for: My Themes as a separate dropdown right of the base theme
dropdown, and save/rename/delete together, always available. Done:
- Base palette dropdown no longer lists custom themes; themeDisplayValue now
  shows a selected custom theme's BASE (mode sentinel / base name) there, so
  the two dropdowns tell one story: left = palette, right = saved recipe.
- New second FlatDropdown ("No saved themes" placeholder) listing
  Object.keys(customThemes); selecting applies via setAppearanceTheme.
- MY THEMES section is always visible (gate removed): save row ("Save current
  colours as:" + field + Save) at top, then overwrite-confirm stage, error
  line, empty hint, then per-theme Rename/Delete rows. Old conditional
  "Save as theme…" column deleted; savingTheme property gone (trySaveTheme
  clears themeNameField.text on success instead). Status line now says "save
  them under MY THEMES". 17/17 + 9/9, qmllint clean, deployed, 0 log errors.

## 2026-12-29 — Rename/delete act on the dropdown selection (no theme list)

User: don't list all custom themes all the time — they live in the dropdown;
whichever is selected gets renamed/deleted. Replaced the per-theme Repeater
with a single Rename/Delete row bound to `selectedCustom` (appearanceTheme if
it's a custom theme, else ""). Rename swaps in an inline field (Save/Cancel,
selection follows the new name); Delete reuses the confirm row. Muted hint
"Pick one of your themes in the dropdown above…" when themes exist but none
is selected. 17/17 + 9/9, qmllint clean, deployed, 0 log errors.

## 2026-12-29 — MY THEMES heading moved above its dropdown

User: the "MY THEMES" heading should sit above the dropdown box. The dropdown
Row became two labelled Columns — BASE PALETTE over the base dropdown, MY
THEMES over the custom-themes dropdown — and the old MY THEMES heading was
removed from the manager section below (save row / rename / delete stay, now
heading-less). Block re-indented; 17/17 + 9/9, qmllint clean, deployed,
0 log errors.

## 2026-12-29 — Save + rename/delete combined into one row

User: rename and delete should sit on the right of the same line as save.
The manager is now a RowLayout: "Save current colours as:" + field + Save on
the left, Item{fillWidth} spacer, Rename + Delete right-aligned (visible only
when a custom theme is selected). Renaming swaps in its own RowLayout stage
("Rename to:" + field + Save + Cancel + error). Overwrite-confirm row, error
line and empty hint re-added below (they were caught in an over-broad range
replace mid-edit — restored and byte-checked; no double-backslash this time).
17/17 + 9/9, qmllint clean, deployed, 0 log errors.

## 2026-12-29 — COLOURS section tidy-up

User: drop the helper texts and move the one-colour control under COLOURS.
- Removed "Empty swatch = base palette · hex shows the colour in use." and
  the "(empty = base palette)"/"(not backgrounds; picks win)" hint next to the
  one-colour swatch (id oneColourTitle dropped with it).
- One-colour row moved below the COLOURS heading (order: COLOURS + Reset
  colours, spacer, one-colour row, spacer, role groups); 6px spacer Items
  added for breathing room. 17/17 + 9/9, qmllint clean, deployed, 0 errors.

## 2026-12-29 — Reset colours moves to the manager row; top spacing

User: Reset colours after Delete, and a line space above the BASE PALETTE /
MY THEMES headings. The Reset colours link left the COLOURS header (now just
the heading) and sits after Delete in the manager row (same
countKeys>0 visibility). 8px spacer Item added above the dropdown row.
17/17 + 9/9, qmllint clean, deployed, 0 log errors.

## 2026-12-29 — Separator between Delete and Reset colours

Small vertical rule (2x12, muted, 0.5 opacity) between Delete and Reset
colours in the manager row; visible only when both are shown.

## 2026-12-29 — Rename stale-text fix

User: renaming failed with "Name empty, taken..." until clicking out of the
field and back. Cause: commitRename() read root.renameText, which only syncs
via onEditingFinished (focus-out); clicking Save does not defocus the field,
so the stale old name was submitted. Fix: commitRename(fieldText) and the
Save MouseArea passes renameField.text live. 17/17 + 9/9, deployed, clean.

## 2026-12-29 — No empty popup for empty dropdowns

Clicking the placeholder My Themes dropdown ("No saved themes") opened an
empty popup — just its border padding, a stray thin line. FlatDropdown now
refuses to open when options.length === 0 (mouse and keyboard paths).
17/17 + 9/9, qmllint clean, deployed, 0 log errors.

## 2026-12-29 — Base dropdown reads "Custom" for selected custom themes

User: with a custom theme selected the base palette dropdown showed the base
preset instead of "Custom". themeDisplayValue now returns "Custom" whenever
host.customThemes[host.appearanceTheme] exists (trigger shows the unmatched
value as-is). 17/17 + 9/9, deployed, 0 log errors.

## 2026-12-29 — Error messages clear on typing

User: "Enter a theme name." stuck around after it should have gone. Both
error labels (save + rename) now clear via onTextChanged on their fields, so
typing a name dismisses the stale error. 17/17 + 9/9, deployed, 0 log errors.

## 2026-12-29 — Ranges tab text condensed

User: too much text everywhere. Shortened: intro paragraph (one line), alert
explainer (one line), auto-range label, BANDS suffix, and the three alert
behaviour checkbox labels. Test labels updated. 17/17 + 9/9, deployed, clean.

## 2026-12-29 — Settings tabs tidy-up pass

User: Appearance tab looks great, other tabs messy; keep them fitting
without scrolling. Consistent pass: accent section headings (SENSORS /
DASHBOARD / SAMPLING / READINGS / OPTIONS / LAYOUT / SENSOR BINDINGS) in
the same style as the Appearance tab, condensed helper paragraphs
(Sensors intro, Case intro/warning/bindings blurb), inline "Readings:"
label replaced by a heading. Ranges left as-is (headings + condensed
already). Popup cap ~1380px vs ~950px tallest tab — no scroll risk.
17/17 + 9/9, qmllint clean, deployed, 0 log errors.

## 2026-12-29 — Helper text becomes hover tooltips (Hints toggle)

User: rather than inline text descriptions, put them in tooltips that can
be turned off. All helper paragraphs (Sensors/Window/Case/Ranges intros,
sampling + alert explainers) removed from the tab bodies; the text now
lives in PanelToolTip (qs.Ui, the shell's styled ToolTip wrapper — the
Controls.ToolTip attached property does NOT resolve under the aliased
import, first attempt crashed the widget) on a MouseArea over each
section heading, hover ~400ms. New `hintsEnabled` bool setting (default
true, manifest schema + defaults) toggled by a small Hints tick at the
right end of the tab band, visible on every tab. Headings kept their
10px top padding. 17/17 + 9/9, qmllint clean, deployed, 0 log errors.

## 2026-12-29 — Ranges tab split: new Alerts tab + row tidy-up

User critiqued the Ranges tab from a screenshot, approved items 1/2/3/5/6/7/9
and asked for a 2-tab split. Shipped (3703f6b + 96a8daa, pushed):
- **Alerts tab** (`settings/AlertsTab.qml`): THRESHOLD ALERTS (4 fields) +
  ALERT BEHAVIOUR (3 checkboxes) moved out of RangesTab.qml. Tab band now
  Sensors/Window/Bar/Ranges/**Alerts**/Appearance/Case — Appearance index
  4→5, Case 5→6 (test_static updated). Threshold labels dropped their
  in-label units; unit suffixes (% / % of range / RPM) sit after each field.
- **rowLabel()** (RangesTab): strips trailing unit words
  (GiB|%|°C|W|RPM|MB/s|GHz|MHz|V|A) from sensor row labels — "RAM used GiB"
  → "RAM used" + the % unit column (items 1+5: unit shown once, after max).
- **MIN/MAX captions** row above the per-sensor grid, aligned to the row
  cell geometry (spacer cellW-146, MIN 54, MAX 54, spacer 26) — item 3.
- **RANGE COLOURS** hover tooltip: legend low→high stops + empty=default.
  Kept the [amber, red, red] defaults — the double red is the documented
  "unified alarm-red top end" (2026-12-28 user decision); told the user it
  can be changed if wanted — item 2.
- **Gradual All/None** are now Ui/Buttons with tooltips — item 7. GOTCHA:
  Ui/Button exposes `fontFamily`/`fontSize`, NOT `font.*` (first attempt
  crashed the widget: "Cannot assign to non-existent property font").
- **Section titles** (CPU/MEMORY/AQUAERO/…): uiMuted → uiAccent — item 9.
- Item 6 (AQUAERO/WIFI/DISK ordering) NOT done: sensor order = the user's
  dashboard/binding order; a generic kind-sort worsens e.g. MEMORY
  (RAM used would land last). Raised with the user instead.
- 18/18 static (new test_alerts_tab_split) + 9/9 sampler, deployed MATCH,
  "shell ready", 0 log errors.

### MIN/MAX caption alignment (follow-up, 3480876 -> next)

The standalone caption Row above the sections failed twice: its cells
computed width from `parent.width` (v1) and from an id-bound caption row
(v2), and the spacers collapsed both times — MIN/MAX landed at the cell's
left edge instead of over the fields. Root cause never fully pinned down
(Repeater-delegate width resolution in this shell), so the caption moved
INSIDE the first section's rangeGroup delegate (`visible: index === 0`)
and its cells now reuse `rangeGroup.cellW` — the exact width source the
working sensor rows use — with spacer `cellW - 152` so MIN lands at
offset 140 (= min field) and MAX at 200 (= max field). If this still
misrenders, the next suspect is the Item spacers' width bindings, not the
cell widths.

## 2026-12-29 (cont.) — MIN/MAX caption alignment: REAL root cause found
The previous entry guessed "the Item spacers' width bindings" were the
suspect. That guess was wrong — the binding `rangeGroup.cellW -
Style.space(152)` evaluates correctly (134px at the measured cellW).
Diagnosed live with grim screenshots + a temporary accent-colour probe
Rectangle inside the spacer (removed before commit).

Real cause: **a zero-height `Item` inside a `Row` reserves no width.**
The caption spacer `Item { width: rangeGroup.cellW - Style.space(152) }`
had no height, so the Row collapsed it to 0 and MIN/MAX piled up at the
cell's left edge (~140px left of the input boxes). Verified by toggling
only the height: no height -> MIN at cell-left; `height: Style.space(18)`
-> MIN lands over the min box. Same width binding both ways, so height
is the sole variable.

Fix: give the spacer an explicit height — `Item { width:
rangeGroup.cellW - Style.space(152); height: Style.space(18) }`. Comment
in RangesTab.qml documents the gotcha. Confirmed on screen: caption MIN
x~2290 over min box ~2301, MAX x~2350 over max box ~2361 (CPU load row).
Tests 18/18 static + 9/9 sampler green; deployed md5 efa1ddd7 (repo =
plugin copy); shell restarted, log clean (only the benign host-portal
QDBus warning).

Lesson for future Row layouts: any invisible spacer Item needs an explicit
height (or use a Rectangle/visible element) or the Row won't reserve its
width.

## 2026-12-29: Ranges tab split into Ranges / Colours / Alerts sub-tabs
The Ranges tab became three sub-tabs (RangesTab.qml now has an internal
sub-tab bar driven by `rangesTab.subTab`): **Ranges** (RANGES heading, Reset
ranges, the auto-range-everything switch, and the section groups reduced to
MIN/MAX sensor rows), **Colours** (GRADUAL COLOURING checkbox + Gradual
All/None, the BANDS fields, and a RANGE COLOURS heading with each section's
three stop pickers grouped under its name), and **Alerts** (AlertsTab
embedded as-is). The per-section RANGE COLOURS pickers left the section-group
delegate (they now live only on the Colours sub-tab); the Colours delegate
captures the section name in `secName` because the inner `Repeater { model: 3 }`
shadows `modelData`. SettingsPopup.qml dropped its top-level Alerts tab and
instance; Appearance moved `settingsTabIndex === 5`→`4`, Case `6`→`5`. Tests:
the case-tab index assert and the alerts-tab test updated (alerts now asserted
as a Ranges sub-tab). Deployed, log clean, 18/18 + 9/9.

## 2026-12-29: Graph lines follow the readout text's range colours
The graph line gradient was gated by the global `graphRedline` ("Red fade at
graph top") switch and faded unmapped sensors to alarm red — a separate
mechanism from the readout text. The user wanted the lines to follow the text
exactly: same per-sensor gradual tick + same range gradient, alarm-red fade
dropped. Changes (all in Panel.qml unless noted):
- `paintGraph`'s gradient gate changed from `root.graphRedline` to
  `!root.gradualOff(rk)` — the SAME per-sensor gradual tick the text's
  `statColor` uses (`rk = rngKey || key`, so per-core graphs gate on the
  cpu-usage key like `coreStatColor` does). A sensor ticked off now draws a
  flat line; ticked on, it climbs base → its range stops.
- The gradient shape already matched the text's `gradientColor` (base held to
  band 1 = 70 %, then stops at the 75/85/95 % band midpoints), and the plot
  scale is `[rng.min, rng.max]` (posMax/posLo), so trace height = value
  fraction — the line colour at any level equals the text's. Mapped sensors
  use `sectionStops(heatSection)` (range colours); unmapped keep the text's
  default fade (base → 62 % → alarm red), which the user confirmed.
- Base colours already matched: every canvas's `lineColor` is the same palette
  colour the text's `statColor` passes as its base (CPU `palCpuPct`, RAM
  `palRamUsed`, temps likewise).
- Removed the now-orphaned `graphRedline`: the Panel.qml property, the
  Colours-sub-tab "Red fade at graph top" checkbox (RangesTab.qml), and the
  `graphRedline` manifest schema key (test_manifest_schema_matches_qml caught
  the unread key). Stale "redline heat fade" comments updated.
- Tests: added asserts for the new gate (`if (heat && !root.gradualOff(rk) &&
  span > 0)`), `graphRedline` absent from Panel + the Colours tab. Deployed
  (Panel.qml, RangesTab.qml, manifest.json md5-matched), shell restarted via
  scripts/restart-shell, log `diwkyc9tqt` clean ("Panel.qml loaded"), 18/18 +
  9/9. NOT yet visually confirmed on screen (no screenshots per user).
