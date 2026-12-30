# omasysinfo — improvement & streamlining plan (2026-12-21)

**How to work this file.** These are improvement tasks, not bug fixes — bug
work lives in `docs/CODE-REVIEW.md` (do that first if anything there is
still open). Rules for this file:

- One task per session-sized chunk; small items can be batched.
- Nothing here adds or changes features. If an item turns out to need a
  behaviour change, stop and ask the user.
- Standard procedure per task: backup → change → `python3 -m py_compile
  bin/omasysinfo` (if touched) → `qmllint` 0 errors on touched QML →
  `python3 tests/test_sampler.py` 3/3 → deploy to
  `~/.config/omarchy/plugins/omasysinfo/` → md5 verify → clear
  `~/.cache/quickshell/qmlcache` → `omarchy-restart-shell` → check the
  newest `/run/user/1000/quickshell/by-id/*/log.qslog` (grep -a) → visual
  check → commit.
- Status marks: ✅ done (keep the evidence pointer), ⬜ open, 🔶 open but
  needs a user decision first.

---

## A. Product / architecture improvements

### A1. ✅ Commit + release — done (official 1.4.0 cut 2026-12-23)
The batch is committed and pushed (`d1ca43e`, rounds as `64c8dfa`,
`ae6f894`, `f4938f1`, naming as `185e9a0`/`f4938f1`; version
1.4.0-alpha.4).
**Done 2026-12-23:** CHANGELOG `[Unreleased]` moved into `[1.4.0] -
2026-12-23` (with the C6 live-tooltip and C1 picker-fix entries),
manifest bumped to 1.4.0, tagged `v1.4.0`, GitHub release created with
the tagged zip attached.

### A2. ✅ Theme adaptivity — done via the appearance system (shipped 2026-12-24, extended 2026-12-28)
**Problem:** the `pal*` palette (`palLoadGraph`, `palAqTemp`,
`palGraphHot`, …) is hardcoded Tokyo-Night hex (`#9ece6a`, `#e0af68`,
`#f7768e`, `#7dcfff`, …). On any other Omarchy theme the plugin clashes.
**Do:** map each `pal*` to a `Commons.Color` token (success/accent/urgent/
foreground + the existing `blendColor` fades) or add a small per-theme
override table. Keep the Ranges-tab colour swatches working (they override
per sensor, so they must keep precedence over the theme default).
**Verify:** switch Omarchy themes → dashboard stays legible and consistent;
Tokyo-Night looks unchanged.
**Done:** solved by the C7/C8 appearance system instead of token mapping —
`appearance/AppearanceTheme.js` (`derivePalette`, `resolveChrome`) maps any
theme's `colors.toml` onto 40+ colour roles, and every `pal*` property in
Panel.qml now resolves through `root.palColor(role, fallback)` (76 call
sites). Theme dropdown: Plugin default / Follow OS theme / White-grey /
installed themes; per-role overrides + one-colour mode on top. Chrome
(card backgrounds, borders, chips, logo, settings controls) themes too.
Verified live across Ristretto, Catppuccin Latte, Matte Black, grey and
plugin default (HANDOFF 2026-12-26/28 entries); tests 12/12 static.

### ~~A3. Continue QML modularisation~~ — done (2026-12-28, user request)
SettingsPopup.qml (1,922 lines) split into a ~216-line shell plus
`settings/{SensorsTab,WindowTab,BarTab,RangesTab,CaseTab}.qml` using the
`property var host` pattern; `caseSensorRows` moved into CaseTab.qml.
Appearance was already `appearance/AppearanceTab.qml`. Verified: qmllint
clean, 12/12 tests (the case-tab checkbox test now reads the tab files),
clean restart, 0 log errors. Panel.qml (~5,440) remains the only large
file; further splits only if churn demands.

### ~~A4. Sampler additions~~ — dropped (user decision, 2026-12-28)
Was: `amd-smi` fallback for the GPU market name; battery/laptop sensors via
`/sys/class/power_supply`. Removed from the plan — revisit only if a
concrete need arises.

### A5. ✅ Tests & CI
Existing: `tests/test_sampler.py` (3/3, black-box CLI). Added:
- Manifest schema-consistency check: every `setting("key")` read in QML
  exists in `manifest.json` `barWidget.schema`, and vice versa (only
  legacy `barSensor` excluded).
- Sampler JSON contract test: required keys/types of the output doc.
- `qmllint` as a 0-error CI gate on all plugin QML files.
Deliberately rejected (do not re-open): mock-based tests for the old
crash-hardening items and any loop-mode test (flaky vs live Aquaero I2C) —
see HANDOFF Round 5.
**Done 2026-12-21:** `tests/test_static.py` (schema consistency both
directions + qmllint gate; qmllint reports everything — even syntax
errors — as warnings with exit 0, so the gate counts `[syntax]` lines),
`test_sample_types` in test_sampler.py (4/4), ci.yml runs both files.
**Extended 2026-12-22:** the qmllint gate also covers `DiagramHelpers.js`
(R10-7 — `JS_FILES` list in `test_static.py`).

### A6. ✅ README portability section (2026-12-28)
Added: Requirements bullet listing the four `sudo -n` reads (RAPL power
counter, `dmidecode -t memory`, `nvidia-smi pmon`, `vram-temp` helper) and
their dash-degradation; Notes bullet for the AMD-first CPU defaults
(`k10temp` → `coretemp`, `zenpower` recognised) and the RAPL power path.
Already covered beforehand: `iomem=relaxed`/vram-temp (Requirements),
amdgpu↔nvidia-smi fallback and graceful degradation (Notes).

### A7. ⬜ Publishing
GitHub release + tagged zip (A1); screenshots/GIF of the dashboard in the
README; consider an Omarchy marketplace listing.

**Status (2026-12-30):** 30 commits ahead of origin/main, all review2 items
closed (P1–P12, A2, A3, A5, A6 fixed; A4 dropped; P10/A2/P8 landed as
`81ea65c`/`f04028f`/`80dfafe` + CHANGELOG `2a7d4c6`). Next release would be
1.6.0 (manifest + CHANGELOG `[Unreleased]` → `[1.6.0]`, tag `v1.6.0`,
GitHub release with tagged zip). Screenshots/GIF still need the user's
desktop. Pushing to origin and cutting a public release await explicit
confirmation.

### A8. ✅ UX polish — Icon-mode tooltip summary (the rest dropped)
User decision 2026-12-22: dropped "reset all settings" button, WiFi/disk-rate
alert thresholds, and process-list pause-on-hover. Kept and done: hovering the
bar icon in Icon mode now summarises the active bar sensors — one "name: value"
line per sensor via `sensorName`/`sensorText`, matching the Value-mode segment
tooltips (the bar renders tooltips as plain text, so renames show literally).
**Done 2026-12-22:** process-section logo — the PROCESSES title now carries
the same section-icon treatment as the other sections (󰊮 tasks glyph,
before the title). The shared ProcTable title row covers both the main
window and the dedicated tab.

---

## B. Streamlining — less code, identical behaviour

Ordered smallest/safest first. B1–B4 are quick; B5–B8 are each their own
session with a backup and a visual pass.

### B1. ✅ Remove dead settings entries
`defaultSectionTitles["AI"]` (Panel.qml) is shadowed by the dynamic
`defaultSectionTitle("AI")` branch — delete the entry. Sweep for other
dead literals after the naming rework.
**Verify:** all section titles render exactly as before (open the
dashboard; check AI in both agent and local modes).
**Done 2026-12-21:** entry removed, sweep found no other dead literals;
visual pass pending.

### B2. ✅ Python: single source of truth for hwmon categories
`HWMON_OVERRIDES` triples repeat the category that `CHIP_CATEGORY` already
gives. Make the override tuple (name, short) and take category from
`CHIP_CATEGORY.get(chip_key-base-chip, …)`. Careful: overrides key on
`(chip_key, base)` since R8-4's suffix fix — keep that keying.
**Verify:** live sampler output identical (diff sensors before/after —
keys, names, short, category all unchanged; 121 sensors today).
**Done 2026-12-21:** tuples now `(name, short)`, category from
`CHIP_CATEGORY`; 120/120 sensors identical identity before/after.

### B3. ❌ Replace `balanceGroups`' exhaustive bitmask search with greedy — skipped (2026-12-28)
`Panel.qml` enumerates 2^n subsets (≤65,536 × n) to balance two settings
columns; the `n > 16` path is a greedy bin-pack producing nearly
identical splits. Delete the bitmask path, keep greedy for all n.
**Needs user OK:** column balance may differ by one group.
**Verify:** visually check the Sensors/Window/Bar tabs' two-column layout.
**Skipped 2026-12-28:** reviewed with the user — the exhaustive search is
fine at real list sizes (runs only on settings-list changes), so the only
gain is ~30 lines and one code path, against a small chance of a worse
column balance. Not worth it; left as-is.

### B4. ✅ Extract the duplicated diagram helper layer (R8-9 carry-over)
**Done 2026-12-22:** the shared helpers live in `DiagramHelpers.js`
(extracted Round 9, consumed by both diagrams); Round 10 verified no `DH`
shadowing, added the file to the qmllint gate + trailing newline (R10-7),
and the kind-mismatch path now flows through the shared helpers with
kind-pinned king95 slots (R10-1).
- ~90 lines duplicated verbatim between CaseDiagram.qml and
  CaseDiagramRidge.qml (`sensorVal`/`boundVal`/`selSensor`/`selVal`/
  `dieColor`/`rangeStyle`/`rangeSpin` + palette). Extract into one shared
  file both consume. Own task; touches every CASE colour/rate path — backup
  + pixel-diff the CASE tab (both layouts) after.
**Verify:** CASE tab renders pixel-identical in king95 and ridge before/
after; Ranges-tab range/colour changes still update both live.

### B5. ✅ One Repeater for the process table — done differently (2026-12-28)
Eight `Repeater { model: host.procRows }` column blocks → one Repeater
with an 8-column row layout; removes the shared-signature cache
workaround (~200 lines). Own task; most bug-prone area.
**Verify:** sort/filter/select/right-click-kill/keyboard all behave; the
R4-O3 signature cache can be deleted once delegates are stable.
**Done 2026-12-28, different shape:** the row-major Repeater was rejected
on inspection — it would break the per-column horizontal scrolling
(Program/Command/User each scroll as a whole column) and would not remove
the procRows signature cache either (still needed to avoid rebuilding
delegates every tick). Instead the three scrollable columns' near-identical
~120-line mini-scrollbar machinery (Flickable + hover detector + top bar +
drag handle) was extracted into `ProcScrollColumn.qml` (`host` + `field`
props, instantiated 3×). ProcTable.qml 932 → 620 lines, behaviour
unchanged, qmllint clean, 12/12 static tests.

### B6. ✅ Extract a shared `GraphCanvas` component
**Done 2026-12-28** (actual census: 29 canvases, not ~60). `GraphCanvas.qml`
(51 lines) owns the per-canvas boilerplate: series-point bindings derived
from `host` + resolved buffer keys (`key`/`negKey`/`overlayKey`/`overlay2Key`/
`rngKey`), change→`requestPaint()` wiring, and the `paintGraph()` call.
`paintGraph()` stays on the Panel root. Keys are resolved by the caller —
`boundKey()` is not idempotent for sensor keys. Callers keep geometry,
`lineColor`, and may override the series bindings when a canvas needs extra
logic (disk/WiFi pick their active key and gate `negPts` on visibility;
CPU/GPU/VRAM graphs gate their overlays). Colour defaults are `transparent`
so `paintGraph`'s falsy fallbacks still apply — opaque black would be
truthy (QML colours convert to 0xAARRGGBB in JS) and paint a black fill.
Converted in batches with a visual check after each: two-way disk/WiFi,
the 16 per-core sparklines (now one Repeater delegate), then the remaining
11. Panel.qml ~5,850 → 5,438 lines; 12/12 static tests pass.

### B7. ✅ Repo tidy-up
**Done 2026-12-22:** all backups consolidated into `/home/ecob/omasysinfo-backups/`
(the four `omasysinfo-backup-2026-12-21*` dirs, the pre-helpers tar.gz, and the
`old/` snapshot moved out of the deployed plugin dir as
`deployed-old-snapshot-20261222/`). Nothing deleted; the repo and deploy paths
no longer carry backup copies. Session-log references to the old backup paths
in HANDOFF.md refer to their pre-move locations.
`old/` inside the deployed plugin dir; stale backups in the project tree
(`omasysinfo-backup-*` dirs). Move backups out of the repo/deploy paths
(git history is the archive). Never delete without the user's OK.

---

## C. User-requested items (2026-12-22)

### C1. ✅ WiFi colour picker only changes the text — graph line ignores it (bug, FIXED 2026-12-23)
**Shipped:** commit `18f7f3c` — `paintGraph()` now resolves the negative
series colour from `rangeColor(extraKey)` before falling back to the
canvas's fixed `negLineColor`, so the upload/write line follows its
swatch like everything else. Applies to any future two-way graph.
**Report:** picking a swatch changes the temperature/rate TEXT but nothing
else.
**Root cause (verified in code):** `paintGraph()` (Panel.qml ~l.2464) draws
the negative series of two-way graphs as
`canvas.negLineColor || lineCol` — and both two-way canvases hardcode
their negative colour, bypassing the picker:
- `gWifiIo` (l.4978): `property color negLineColor: root.palWifiUp` →
  the UPLOAD line never takes the wifi-up swatch.
- `gDiskIo` (l.4830): `property color negLineColor: root.palDiskWrite` →
  the WRITE line never takes the disk-write swatch either (same bug).
The positive series (download/read) and both text readouts go through
`statColor`/`rangeColor(key)` and honour the picker — which is exactly the
reported symptom.
**Fix (one line, covers both graphs and any future two-way graph):** in
`paintGraph`, compute the negative colour from the extra key's picker
override first — the extraKey argument already IS the negative key
(`paintGraph(gWifiIo, activeKey, boundKey("wifi-up"))`,
`paintGraph(gDiskIo, activeKey, boundKey(writeTarget))`):
```qml
var negCol = (extraKey && extraKey !== key) ? root.rangeColor(extraKey) : null
if (twoWay) series(negPts, negMax, negCol || canvas.negLineColor || lineCol,
                   false, negBase, false, true)
```
(When read/download is hidden, activeKey == extraKey, `negPts` is empty, and
the positive series already uses `lineCol` — no conflict.)
**Verify:** pick a colour for WiFi up → upload line changes immediately;
same for a disk Write swatch; pick for WiFi down / disk Read still works;
restart persists.

### C2. ✅ Disk temperature colour picker missing (feature)
**Done 2026-12-23:** each disk with a temperature now gets a synthetic
`disk:<mount>:temp` catalog sensor (kind temp, category Disks) in
`build_sensors`, a matching default binding in `build_defaults`, and a
`disk:<mount>:temp` entry in `windowTargets` (guarded on the sensor
existing, so temp-less disks are unchanged). The card's temp text uses
`statColor("disk:<mount>:temp", foreground)` — picker swatch, min/max range
and the 0–100 °C default fade all work; `diskTempVisible` additionally
honours the target's Window-tab toggle. Tests: `test_disk_temp_sensors_and_defaults`
(test_sampler.py), `test_disk_temp_has_own_sensor_key` (test_static.py);
static 8/8, sampler 9/9, plugin validate clean, deployed + shell restarted.
**Cause (deliberate today):** the disk card's temp text has no sensor key
of its own, so it gets no Ranges-tab row and no picker ("No sensor key of
its own" comment at the disk temp Text in Panel.qml).
**Do:** give each disk temp a synthetic catalog sensor in the sampler — in
`build_sensors`, for each disk row add
`sensor("disk:<mount>:temp", "<label> temp °C", "<label>temp", "Disks",
"temp", temp_c, …)` (temp_c already exists in the row). Then:
- `build_defaults` adds a `disk:<mount>:temp` default (visibility-only,
  name = label).
- Panel's disk temp text switches from the inline
  `fadeColor(foreground, temp_c, {0,100})` to
  `statColor("disk:<mount>:temp", …)` — giving it the picker, the fade,
  and a Ranges row with min/max.
- The Ranges tab picks it up automatically once the sensor feeds a window
  target (or add the disk temp targets to `windowTargets` like the
  `:used/:read/:write` ones).
**Verify:** disk temp rows appear in Ranges with swatches; a picked colour
changes the card's temp text; min/max affects the fade.

### C3. ❌ Bar "icon + sensors" display mode (added 2026-12-23, removed 2026-12-24)
Removed as redundant: Value mode + `barSensorIcons` already shows per-sensor icons with the values. A saved `barMode` of "Icon+Value" migrates to "Value" on load.
**Do:** extend `barMode` from `"Value" | "Icon"` with a third option
`"Icon+Value"`:
- `manifest.json`: add the option to the enum + description; default
  unchanged.
- `Panel.qml`: the icon `BarIconButton` currently hides in Value mode
  (`visible: root.barMode !== "Value" || root.activeBarSensors.length === 0`)
  and segments hide in Icon mode — make the new mode show the icon chip
  AND the value segments (icon first, then segments). Width/spacing as for
  Value mode.
- SettingsPopup Bar tab: add the third radio option.
**Verify:** select the mode → bar shows the chip + all selected sensor
values; bar width grows; toggle/tooltip/right-click refresh still work in
all three modes.

### C4. ✅ Bar tooltip on/off setting (shipped 2026-12-23)
**Do:** new setting `barTooltips` (bool, default true) in
`manifest.json` + a checkbox in the Bar tab.
- `Panel.qml`: add `readonly property bool barTooltips:
setting("barTooltips", true)`; the bar buttons' `tooltipText` bindings
(icon + value segments) become
`root.barTooltips ? <current text> : ""`.
**Verify:** off → hovering bar items shows no tooltip; on → as today;
persists across restart.

### C7. ✅ Full-spectrum colour picker (SHIPPED 2026-12-24, wired into the new Appearance tab; file now at `appearance/RangeColorPicker.qml`)
**Delivered 2026-12-24 (upgraded from the palette-only draft after user
feedback):** `RangeColorPicker.qml` in the project root (qmllint 0 errors).
**Any colour on the spectrum**, not just presets:
- **Trigger:** 16×16 swatch in the row showing the current override (or a
  slashed muted swatch when unset).
- **Popup:** live preview + hex readout, a **saturation/value square**
  (Canvas two-gradient render at the current hue, white→hue horizontally,
  transparent→black vertically) with a draggable ring cursor, a **full
  rainbow hue slider**, the 12-colour palette as quick presets, a "Default"
  clear swatch, and an exact **hex field + Apply button**.
- **Commit model:** picking commits on mouse **release** (and Return /
  Apply / preset click), never per mouse-move — dragging previews live but
  never spams persistSettings. Emits `changed(hex)` with `""` = back to
  default; it never assigns its own `value`, so the caller's binding
  survives (the R8-19 lesson). HSV↔hex math is pure JS inside the component.
**Wire it in (SettingsPopup.qml, the Ranges row that currently ends with
the 12-swatch `Row { Repeater … }`):** replace that whole Row with
```qml
RangeColorPicker {
  anchors.verticalCenter: parent.verticalCenter
  value: host.rangeColor(rangeRow.sensorKey) || ""
  onChanged: function(hex) { host.setSensorColor(rangeRow.sensorKey, hex) }
}
```
No host changes needed — `setSensorColor(key, "")` already deletes the
override. Bonus: the row frees ~170px of horizontal space currently used
by the swatch strip. Popups instantiate lazily, so ~20 rows on the tab cost
nothing until opened.
**Verify:** drag in the SV square → preview follows; release → colour
applies to readout/graph (paintRevision repaint); drag the hue slider →
spectrum shifts; pick Default → override removed; type `#a1b2c3` + Apply →
exact colour; a preset click applies and closes; Escape closes; the
trigger shows the current colour on every row after scrolling; two rows
bound to the same sensor key stay in sync (both read `rangeColor`).

### C5. ✅ Select-all / deselect-all buttons in the settings tabs (shipped 2026-12-23)
**Do:** add an "All / None" pair at the top of the affected tabs:
- Sensors tab: per-category toggles already exist (`categoryAllEnabled` /
  `toggleCategory`, Panel.qml ~798–810) — add row-level All/None that
  calls `toggleCategory` for every category (or a dedicated
  `setAllSensors(enabled)` that writes the whole `disabledSensors` list).
- Window tab: All/None over `windowTargets` (writes
  `disabledWindowTargets`; sections stay as-is or get their own pair).
- Bar tab: All/None over `enabledSensors` (writes `barSensors`).
- Ranges tab: All/None for the gradual tick and Auto tick columns
  (writes `gradualColorOff` / `autoRanges` wholesale — reuse the same
  array-write pattern as `resetSensorRanges`).
Keep them as small text buttons on the tab header row; confirm dialogs
not needed (R9-2's immediate refresh calls apply — call
`noteCaseSensorOptions()`/`noteRanges*` where touched).
**Verify:** each tab's All/None acts instantly on its rows; sampler-side
state unaffected; no settings keys beyond the existing ones.

### C8. ✅ Appearance tab: theme presets + per-component colours (SHIPPED 2026-12-24, commit 70a3a22; files now under `appearance/` — see the status note at the end of this section)
**Delivered 2026-12-24 (ready to wire, plugin install untouched):**
- `AppearanceTheme.js` — the appearance system's data: 29 colour roles
  (every `pal*` slot in Panel.qml, with its current hex as the fallback and
  a human label), UI grouping, and `derivePalette(colors, overrides)` which
  maps an Omarchy theme's `colors.toml` named colours onto all roles
  (precedence: user override > theme-derived > plugin default).
- `AppearanceTab.qml` — the new settings-tab content: mode radios
  ("Plugin default (Tokyo Night)" / "Follow Omarchy theme" / "Custom base
  palette"), the per-role custom-colour rows using `RangeColorPicker`, and
  the **per-sensor colour pickers moved here from the Ranges tab**
  (reuses the existing `sensorColors`/`setSensorColor`/
  `resetSensorColors` — existing user picks survive untouched).
- `RangeColorPicker.qml` (C7) is the per-role/per-sensor picker used by the
  tab.
- The installed plugin is untouched; everything below is wiring.

**Design in one paragraph:** a colour role is one `pal*` slot. The visible
colour of every role resolves as: user override (`appearance.overrides`
object) → base palette → role fallback constant. The base palette is either
the plugin's hardcoded Tokyo-Night values ("plugin" mode) or derived from
the active Omarchy theme's `colors.toml` ("omarchy" mode — follows whatever
theme Omarchy switches to, no per-theme work needed) or a fully custom set
("custom" mode). Per-sensor overrides (`sensorColors`) sit on top for
specific sensors, exactly as today.

**Wiring — Panel.qml (5 changes):**
1. New setting accessors near the other `setting()` reads:
```qml
readonly property string appearanceMode: setting("appearanceMode", "plugin")
readonly property var appearanceOverrides: copyObj(setting("appearanceOverrides", {}))
// Parsed theme colors.toml, refreshed by the FileView below (null until read).
property var omarchyThemeColors: null
function setAppearanceMode(m) { root.persistSettings({ appearanceMode: m }) }
function setAppearanceColor(role, hex) {
  var m = copyObj(root.appearanceOverrides)
  if (hex) m[role] = hex; else delete m[role]
  root.persistSettings({ appearanceOverrides: m })
}
```
2. A `FileView` (next to the other file views) watching the theme colours:
```qml
FileView {
  path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
        + "/omarchy/current/theme/colors.toml"
  watchChanges: true
  printErrors: false
  onLoaded: {
    var colors = ({})
    var lines = String(text() || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^\s*([A-Za-z0-9_-]+)\s*=\s*"?(#[0-9A-Fa-f]{3,8})"?\s*(?:#.*)?$/)
      if (m) colors[m[1]] = m[2]
    }
    root.omarchyThemeColors = colors
  }
  onLoadFailed: root.omarchyThemeColors = null
}
```
3. The resolver + rewire all 29 `pal*` properties (block ~l.1878):
```qml
function palColor(role, fallback) {
  var o = root.appearanceOverrides[role]
  if (o) return Qt.color(o)
  if (root.appearanceMode === "omarchy" && root.omarchyThemeColors) {
    var p = AT.derivePalette(root.omarchyThemeColors, {})
    if (p[role]) return Qt.color(p[role])
  }
  return Qt.color(fallback)
}
```
with `import "AppearanceTheme.js" as AT` at the top, then each property
becomes e.g.
`readonly property color palCpuTitle: root.palColor("CpuTitle", "#7aa2f7")`
(one line per role; the fallback hex is the current value, copied
verbatim). Everything downstream (graphs, fades, diagrams via `DH`) keeps
working because the properties keep their names.
4. Mount the tab under the SettingsPopup instance: nothing in Panel — the
   tab lives in SettingsPopup (step 5).
5. `graphRedline` interacts with `palGraphHot` — no change needed; the
   banner/`alertSummary` colours likewise.

**Wiring — SettingsPopup.qml (4 changes):**
1. `settingsTabs` (l.~16): insert `{ id: "appearance", label: "Appearance" }`
   between "ranges" and "case".
2. New tab block after the Ranges tab column (copy its Column scaffolding):
```qml
Column {
  width: parent.width
  spacing: Style.space(6)
  visible: settingsPanel.settingsTabIndex === <appearance index>
  AppearanceTab { width: parent.width; host: settingsPanel.host }
}
```
3. **Ranges tab loses colours:** in the Ranges row, delete the colour
   swatch/`RangeColorPicker` column (the trailing swatch Row or the C7
   picker) and the "GRADUAL COLOURING" tick column *moves* to the
   Appearance tab only if the user wants per-sensor gradual ticks there —
   default: keep the gradual tick on the Ranges row (it is per-sensor and
   pairs with min/max); the Appearance tab's per-sensor section only
   carries colours. Ranges keeps: tick, label, min/max, unit, Auto.
4. Because `settingsTabIndex` values shift, grep all
   `settingsTabIndex === N` comparisons and renumber (case moves from 4 to
   5). The `mainTab`-style persisted index (`settingsTabIndex` is
   transient, so no migration needed).

**Wiring — manifest.json (2 changes):**
1. Schema entries: `appearanceMode` (enum `plugin|omarchy|custom`, default
   `plugin`) and `appearanceOverrides` (object). No `sensorColors` change.
2. Defaults: `appearanceMode: "plugin"`.

**Verify (full pass):**
- Plugin default mode → dashboard pixel-identical to today.
- Follow Omarchy → switch Omarchy themes (e.g. `omarchy-theme set gruvbox`)
  → dashboard recolours from that theme's colors.toml without a restart
  (the FileView watch re-derives); switch back → returns.
- Custom → override "Load graphs" → every load graph + CPU/RAM/VRAM load
  values recolour; clear the override → back to base.
- Per-sensor colours: pre-existing picks still apply (same `sensorColors`
  keys); new picks work; reset-all clears.
- Ranges tab: min/max/Auto still work; the colour column is gone.
- `omarchy plugin validate .` clean; tests 8/8 + 7/7; qmllint 0 errors.

### C6. ✅ Live bar tooltip updates (shipped 2026-12-23, user-verified)
**Report:** the bar tooltip froze at the values from the moment the
pointer landed; the user wanted it to refresh at the sample cadence
(refreshRate / hiddenSampleRate) while hovered.
**Root cause (found 2026-12-23):** the bar-plugin facade
(`shell/Ui/PluginBarApi.qml`) exposes NO tooltip state — third-party
widgets receive the facade, not the bar root (`Bar.qml injectProps`).
The first attempt guarded on `bar.tooltipShown` / `bar.tooltipTarget`
and wrote `bar.tooltipText`: all undefined on the facade, so
`pushLiveTooltip()` early-returned on every sample and the bubble kept
the entry-time snapshot the bar takes in `WidgetButton.onEntered`.
**Fix:** `pushLiveTooltip()` now tracks the hovered target itself —
`hoveredBarSegment` (Value-mode delegate's `onTooltipHoveredChanged`)
or `iconButton.tooltipHovered` (Icon mode) — and re-calls the
facade's `bar.showTooltip(target, text)`, but only when the text
changed since the last push (`lastTipText`) and never within 600 ms
of hover start (`tipHoverAt`), so the bar's own 400 ms show delay is
never restarted by a push. The warm re-call re-shows at once; no new
window, no system patch.
**Fallback (not needed):** a plugin-owned tooltip window (PanelWindow,
same KeyboardPanel scaffolding as the dashboard) was designed as the
no-blink fallback in case the re-call blinked; user tested 2026-12-23 —
values update at the sample cadence with no visible blink.
**Verify:** hover icon and a Value segment → values update in place at
the sample cadence, no blink; tooltip still hides on pointer exit. ✔

---

## Priority order suggestion
1. ~~A1 release step~~ — done: official 1.4.0 cut 2026-12-23.
2. ~~C3/C4 bar options, C5 All/None — the user-requested batch~~ — done
   2026-12-23 (C1, C2, C6 also done).
3. ~~A2 theme adaptivity~~ — done via the appearance system (C7/C8),
   2026-12-24 → 2026-12-28 (see the A2 entry and the status notes below).
4. ~~B6 as the last streamlining session~~ — done 2026-12-28 (GraphCanvas
   extraction, all 29 graphs; B3 skipped: not worth the small balance risk;
   B5 done via ProcScrollColumn). Streamlining complete.
5. ~~A6 README portability notes~~ — done 2026-12-28 (sudo list +
   AMD-first defaults; Aquaero/degradation were already covered). A7
   publishing: 1.5.0 tagged/released and main pushed; remaining is
   screenshots/GIF for the README (needs the user). A3 optional, only on
   request; A4 dropped 2026-12-28.
Done so far: B1, B2 (2026-12-21); A5, B4, B7 and the A8 trim (2026-12-22);
the A8 Icon-mode tooltip summary (2026-12-22); C6 live bar tooltip
(2026-12-23); C7/C8 appearance system + theme adaptivity (2026-12-24 →
2026-12-28, see the status notes below); B5 ProcScrollColumn and B6
GraphCanvas (2026-12-28).

**C7/C8 status note (2026-12-24):** both are shipped and live. The three
appearance files now live in `appearance/` (AppearanceTab.qml,
RangeColorPicker.qml, AppearanceTheme.js) — an engine cache quirk kept
serving stale compilations for the original root-level URLs after
clearComponentCache, so the files were moved (new URLs) and a shell
restart picked everything up cleanly. Wiring instructions above were
followed with one deviation: the per-sensor colour rows live in the
Appearance tab, the Ranges rows keep only tick/min/max/unit/Auto, and
the AppearanceTab's "Reset all" is a Text-styled button (qs.Ui.Button
has no `font` property — Controls.Button with font.* must not be used in
plugin QML).

**C7/C8 review fixes (2026-12-24, later same day):**
- Repeater `visible` did nothing (delegates are parented to the Column), so the
  per-role rows showed in every mode. The redundant "Custom base palette" mode
  was dropped (overrides always apply on top of the base palette) and the rows
  are intentionally always visible, with the resolved base shown on the right.
- Theme dropdown now lists every installed theme (user + system dirs) by
  title-cased label and pins that theme's colors.toml regardless of the OS
  theme; the follow option uses a non-empty sentinel so FlatDropdown does not
  render the current selection in the muted placeholder colour.
- White / grey is a complete monochrome mode: it takes precedence over stored
  role overrides and per-sensor colours, and routes chrome/logo/urgent/disk
  card colours through grey-aware `ui*` properties in Panel.qml (settings
  popup keeps the shell theme).
- RangeColorPicker: added the missing `applyButton` id (ReferenceError on
  open), wrapped the presets in a Flow so they fit the popup, sized the hex
  field/Apply button properly, and trimmed the overflowing subtitle.

**Appearance tab redesign (2026-12-25):** reworked to match the other settings
tabs: one intro line, ALL-CAPS accent section headings (BASE PALETTE,
COLOURS), muted bold group headers, tight rules between groups and
two-column lists. The theme dropdown is nested under the Omarchy theme
option (always visible) with a follow/pinned status line. The separate part
and sensor lists are combined into one COLOURS list grouped by dashboard area
(CPU, MEMORY, GPU, VRAM, AQUAERO/Extra Sensors, WIFI, DISKS, AI, SHARED,
OTHER): each group lists its part colours first (effective hex shown) and
then its per-sensor overrides, with a note that a sensor swatch wins over the
part colour. `AT.ROLES` carries the `section` per role (no more ROLE_GROUPS);
one "Reset all colours" link clears both (new Panel.resetAllAppearanceColors).
RangeColorPicker gained `defaultValue` so an empty swatch previews the base
colour (Panel.sensorBaseColor for sensors). Rows dim and show grey values in
White / grey mode.

**Appearance tab: drop per-sensor overrides (2026-12-25, later):** the
per-sensor colour exceptions were removed altogether. `sensorColors`,
`rangeColor`, `setSensorColor`, `resetSensorColors`, `sensorBaseColor` and the
extra Ranges-tab "Reset colours" button are gone (manifest schema entry
removed too). The COLOURS list now contains only the 29 roles from
`AT.ROLES`, grouped by dashboard area; each element's colour is set once and
applies wherever that role is used (graphs, readouts, overlays and bar). The
list fits on screen without scrolling.

**Appearance swatches show resolved colours (2026-12-26):** `RangeColorPicker`
now renders its swatch with `shownColor` = override when set, else
`defaultValue` (the palette/theme base colour), so the COLOURS list is
populated in Plugin, Omarchy-theme and White / grey modes instead of slashed
empty boxes. A 1px muted border marks default rows and an accent border marks
rows with a custom override (the popup already seeded from the base colour).

**Theme backgrounds and logo colour (2026-12-26):** the appearance modes now
theme the whole UI, not just the role palette. `AppearanceTheme.js` gained
`resolveChrome(mode, colors)` (`PLUGIN_CHROME` Tokyo Night, `themeChrome()`
from a theme's colors.toml, `GREY_CHROME` monochrome): `Panel.qml` exposes
`uiBackground`, `uiForeground`, `uiMuted`, `uiAccent`, `uiUrgent`, `uiBrand`,
`uiBorder`, `uiChip*` and `uiBand` from it. The Omarchy logo/brand follows the
theme's `splash_accent` (the official startup-logo colour), else `accent`;
plugin default uses Tokyo Night blue; grey mode grey. Pinned/followed themes
also recolour the settings popup, Appearance tab, FlatDropdown, RangeColorPicker,
ProcTable and qs.Ui TextField/Dropdown/Button/ToggleSwitch controls via the
host `ui*` properties, and the popup card surfaces are overpainted by a
theme-coloured rounded backdrop (the shell KeyboardPanel owns the original
card background). Disk cards/graphs follow the theme background and the top
band is `Util.alpha(uiForeground, 0.07)` so light themes stay readable.
Verified live: Ristretto (warm dark), plugin default (blue), grey
(monochrome), Matte Black (live dropdown change), Catppuccin Latte (light);
settings restored to plugin / "" / {} and log clean.

**Independent colours per sensor (2026-12-26):** split every `AT.ROLES`
entry that was shared across sensor types so each sensor's elements can be
recoloured independently (43 roles now). CPU load graphs keep `LoadGraph`
while RAM/swap/VRAM/disk usage get `RamUsed`/`SwapUsed`/`VramBar`/`DiskBar`;
each temperature family has its own role (`CpuTemp`, `RamTemp`, `GpuTemp`,
`VramTemp`, `ExtraTemp`, `WifiTemp`, `DiskTemp`, with VRAM junction staying
`TjOrange`); RAM pressure gets `RamPsi`; AI gains `AiVram`/`AiBar`; process
title/list headers get `ProcTitle`/`ProcHeader`; `UsageWarn` is the shared
75-90% warning stop and `GraphHot` the shared graph redline. `levelColor` now
takes each bar's own base colour, `WifiGraphBg` is wired to the WiFi canvas
background, per-core values follow `CpuPct`, and `Processes` has an uppercase
default section title. Old saved `Temp` overrides migrate onto the six
temperature roles (`migrateAppearanceOverrides`); other role ids keep their
saved overrides. `AppearanceTab` adds a PROCESSES group. Verified live with
distinct overrides on every group (CPU value vs graph, RAM/swap/VRAM/disk
usage, all temps, fan/temp extras, disk read/write/temp, WiFi graph/background,
process title/headers, AI VRAM): each changed only its own elements; Reset
colours cleared them; migration of a saved `Temp` override was observed;
settings restored to plugin/""/{}; static 9/9 (new role-independence/coverage
test) + sampler 9/9; log clean.

**Base palette in Theme dropdown, overrides apply (2026-12-26):** user asked
why White / grey disabled every colour control, then asked to put the base
choices in the Theme dropdown and drop the checkboxes. The BASE PALETTE
radios are gone: one Theme dropdown now lists Plugin default (Tokyo Night),
Follow current OS theme, White / grey (monochrome), then installed themes.
Plugin/grey persist appearanceMode; follow/pinned persist
appearanceTheme and appearanceMode=omarchy. `Panel.palColor()` resolves
overrides first, then the grey palette, then the theme-derived palette, then
the plugin fallback, so per-role picks recolour elements on top of the
monochrome base (chrome stays grey via `resolveChrome`). Appearance rows are
no longer dimmed and the old "ignored" notes are gone; the disk-card tint now
also follows `palGraphBg`. Manifest schema descriptions updated; static test
covers dropdown placement and override precedence. Verified live: selecting
options in the dropdown sets the matching mode, grey base renders with full
colour controls active, an override recolours its element on top of grey,
and settings are restored afterwards.

**Show case diagram checkbox moved to Case tab (2026-12-26):** the "Show case
diagram tab (CASE)" checkbox moved from the Window tab to the top of the Case
tab, below the layout intro and above the "tab is hidden" note (reworded to
point above). Turning it off still drops the window back to SYSTEM if CASE was
active. Manifest description and README updated; new static test checks the
checkbox appears only in the Case tab section.

**Ranges tab two-column restyle (2026-12-26):** the per-sensor range list now
uses the other tabs' two-column layout: each group keeps its rule + muted
bold header, and the rows sit in a GridLayout (2 columns, 16px column gap).
Row content is unchanged (gradual tick, name, min/max fields, unit, Auto-max
tick) but compacted to half width — fields 54px, unit 26px, fixed-width Auto
label with the name eliding. The intro line now explains both ticks since the
Auto tick's meaning is no longer spelled out per row ("Auto" text stays as the
tick's label). Deployed and shell restarted clean; static+sampler tests pass.

**Appearance: merged load role, per-icon roles, process text, one-colour mode
(2026-12-26):** user asked for value/graph colour options to always match, a
colour option per icon, a process-text colour, and a one-swatch "everything
the same colour" option. Changes:
- `LoadGraph` removed; CPU load value and graphs share `CpuPct` (GPU already
  shared `GpuPct`). Saved `LoadGraph` overrides migrate to `CpuPct`.
- New icon roles `CpuIcon/RamIcon/GpuIcon/VramIcon/ExtraIcon/WifiIcon/
  DiskIcon/AiIcon/ProcIcon/CaseIcon` (defaults = their section title colour,
  so nothing changes until edited); every dashboard section icon now follows
  its own role.
- New `ProcText` role colours the process table rows (headers stay
  `ProcHeader`, chrome stays UI-coloured).
- New `appearanceSingle` setting + Appearance-tab "One colour for everything"
  swatch: when set it paints every element (`palColor` returns it first),
  `effectiveHex` shows it, the colours list notes it is ignored, and Reset
  colours clears it too. Manifest schema entry added.
- Tests extended (12 static); deployed, restart clean.

**One-colour fixes (2026-12-27):** user reported elements ignoring the
one-colour swatch, per-element picks dead while it was set, and the swatch
note text piled too high. Fixes:
- Precedence flipped: per-element overrides win, then one-colour, then base
  palette (panel palColor + tab effectiveHex); note text updated.
- Dashboard content tones (uiForeground/uiAccent/uiUrgent) now follow
  one-colour mode, so info lines, summaries, rename warnings, tab separators
  and the swap bar's urgent end respond; structure tones (background,
  borders, chips, brand logo) stay chrome for readability.
- Case diagram (both layouts) collapses to the one colour: its drawing
  tokens, die heat colour and coolant gradient route through a tone()
  helper; Range-driven elements blend within the same colour.
- Swatch row is swatch + title only; the description is a full-width line
  below, so the block takes two tidy lines.
- Tests updated (12/12 static, 9/9 sampler); deployed + restart clean.

**Colour picker stays on screen (2026-12-27):** the RangeColorPicker popup
opened straight below its swatch, so pickers in the Appearance tab's bottom
rows ran off the settings window. It now flips above the trigger when there
is not enough room below and is clamped horizontally inside the window.
Deployed; restart clean.

**Graph/disk/wifi background roles fixed (2026-12-27):** user reported the
Graph background picker also recolouring the disk card backgrounds, and not
touching the WiFi graph background. Changes:
- New `DiskBg` role (Disks section) owns the disk card tint; `GraphBg` now
  only feeds the shared graph fill.
- `WifiGraphBg` layers: its own pick wins; unset, it follows the shared
  Graph background (its grey/derived values aligned to GraphBg, fallback
  #24283b, label notes the layering).
- Audited every role's usage against its label; all others wired as labelled.
- Tests updated (12/12 static, 9/9 sampler); deployed + restart clean.

**Hidden sample rate on the rate row (2026-12-28):** the Window/Other tab's
"Hidden sample rate" field moved onto the same row as Refresh rate and Graph
range; its "0 pauses sampling" note is now a full-width line below the row.
Deployed; restart clean.

**Bar tab top ticks organised (2026-12-28):** the six stacked full-width rows
at the top of the Bar tab are now two compact rows: the Value/Icon display
mode as a single radio line, then the four ticks in a two-column layout
(tooltips + labels on the left, sensor icons + one-icon-per-category on the
right; icons off still turns the per-category refinement off). Deployed;
restart clean.

**"Icon only" aligned to the right column (2026-12-28):** the Bar tab's mode
radios now use the same half-width two-column grid as the ticks below, so
"Icon only" lines up with the right-hand column.

**VRAM clock + readout-label colours (2026-12-28):** two new roles answer
"how do I change the VRAM frequency text and the text before the values":
- `VramMclk` (VRAM section) colours the VRAM summary line (mclk/max MHz).
- `Label` (Shared section) colours every readout prefix — "Temp:", "PSI:",
  the CPU/GPU/RAM/VRAM/WiFi/Extra Sensors name prefixes, the WiFi ↓/↑
  arrows and the bar-widget's label before the value. Defaults and
  grey/theme derivation follow the former foreground tone, so nothing
  changes until picked.
- Tests 12/12 static, 9/9 sampler; deployed + restart clean.

**Everything gets a colour role (2026-12-28):** user asked for full colour
control. New roles:
- Content: CpuSummary, GpuSummary (model · clock lines), RamSpec, VramTotal,
  WifiEssid, WifiLink, DiskTotal, AiPct, AiInfo (model/ctx/slots/build/
  driver), CaseTitle, TabText (active dashboard tab).
- Chrome: CardBg, CardFg, Muted, Accent, Urgent, Brand, Border, ChipFill,
  ChipBorder — the ui* tones now route through palColor, so urgent reds,
  track fills, chips, border, logo, settings text and the kill menu all
  follow their picks. Theme derivation mirrors themeChrome; grey values
  mirror GREY_CHROME.
- One-colour mode skips the structural SINGLE_SKIP roles (CardBg, Border,
  ChipFill/Border, GraphBg, DiskBg, WifiGraphBg) so the card stays readable;
  effectiveHex mirrors that. Appearance tab gains a CHROME group.
- Tests 12/12 static, 9/9 sampler; deployed + restart clean.

**One-colour reflected in the colour list (2026-12-28):** with the one-colour
swatch set, each row's swatch now seeds from the colour in use
(effectiveHex), so every non-overridden option shows the one colour instead
of its base palette value; the picker popup seeds the same way. Rows with
their own pick still show (and render) that pick.

**Appearance tab compacted (2026-12-28):** to fit without scrolling: intro
line removed, palette description only shows in Omarchy mode (terse), the
one-colour hint is inline next to its title, the COLOURS note is one short
line, root spacing 4px, group dividers 10px, colour rows 18px. Tests pass;
deployed + restart clean.
