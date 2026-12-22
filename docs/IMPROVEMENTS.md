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

### A1. ✅ Commit + release — mostly done, one step left
The batch is committed and pushed (`d1ca43e`, rounds as `64c8dfa`,
`ae6f894`, `f4938f1`, naming as `185e9a0`/`f4938f1`; version
1.4.0-alpha.4).
**Remaining:** cut an official `1.4.0` release — move the CHANGELOG
`[Unreleased]` block into `1.4.0`, tag, and attach a tagged zip so
`omarchy plugin add <url>` installs a known version instead of HEAD.

### A2. ⬜ Theme adaptivity (biggest visual win)
**Problem:** the `pal*` palette (`palLoadGraph`, `palAqTemp`,
`palGraphHot`, …) is hardcoded Tokyo-Night hex (`#9ece6a`, `#e0af68`,
`#f7768e`, `#7dcfff`, …). On any other Omarchy theme the plugin clashes.
**Do:** map each `pal*` to a `Commons.Color` token (success/accent/urgent/
foreground + the existing `blendColor` fades) or add a small per-theme
override table. Keep the Ranges-tab colour swatches working (they override
per sensor, so they must keep precedence over the theme default).
**Verify:** switch Omarchy themes → dashboard stays legible and consistent;
Tokyo-Night looks unchanged.

### A3. ⬜ Continue QML modularisation (optional, incremental)
Done so far: SettingsPopup.qml, ProcTable.qml, CaseDiagram(+Ridge).qml.
Remaining candidates: split SettingsPopup per tab (`RangesTab.qml`,
`WindowTab.qml`, …) using the same `property var host` pattern. Only do
this if Panel/SettingsPopup churn continues; otherwise skip.

### A4. ⬜ Sampler additions (new sensors — only if the user wants them)
- `amd-smi` fallback for the GPU market name (ROCm-SMI is deprecated and
  prints a banner; currently suppressed at fd level).
- Battery/laptop sensors via `/sys/class/power_supply` (charge %, power
  draw, health) as flat-catalogue sensors, following the existing
  `sensor()` pattern. Note: new sensors are a feature — confirm first.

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

### A6. ⬜ README portability section
Document the machine assumptions: AMD-first defaults (k10temp/amdgpu),
Aquaero dependency for Extra Sensors/fans, `sudo -n` requirements (RAPL,
dmidecode, vram-temp, nvidia pmon), `iomem=relaxed` for the GDDR6X
helper, and how the plugin degrades without each (nulls → dashes).

### A7. ⬜ Publishing
GitHub release + tagged zip (A1); screenshots/GIF of the dashboard in the
README; consider an Omarchy marketplace listing.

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

### B3. 🔶 Replace `balanceGroups`' exhaustive bitmask search with its own greedy branch
`Panel.qml` enumerates 2^n subsets (≤65,536 × n) to balance two settings
columns; the `n > 16` path is a greedy bin-pack producing nearly
identical splits. Delete the bitmask path, keep greedy for all n.
**Needs user OK:** column balance may differ by one group.
**Verify:** visually check the Sensors/Window/Bar tabs' two-column layout.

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

### B5. ⬜ One Repeater for the process table (R4-O3 option b)
Eight `Repeater { model: host.procRows }` column blocks → one Repeater
with an 8-column row layout; removes the shared-signature cache
workaround (~200 lines). Own task; most bug-prone area.
**Verify:** sort/filter/select/right-click-kill/keyboard all behave; the
R4-O3 signature cache can be deleted once delegates are stable.

### B6. ⬜ Extract a shared `GraphCanvas` component
~60 canvases each re-declare `pts`/`maxValue`/`lineColor`/
`onPtsChanged: requestPaint()`/`onPaint:`. A component with `key`,
`maxValue`, `color` properties removes several hundred lines and makes
per-canvas repaint control trivial (enables revisiting the skipped
R4-O5 later). Own task; touches every graph at once — do one graph type
first (e.g. two-way disk graphs), then convert the rest in batches with
visual diffs.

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

## Priority order suggestion
1. A1 release step (finish what's shipped).
2. A2 theme adaptivity (biggest visible win).
3. B3 (with user OK), then B5, B6 as separate sessions.
4. A6/A7 docs & publishing whenever convenient; A4 only on request.
Done so far: B1, B2 (2026-12-21); A5, B4, B7 and the A8 trim (2026-12-22);
the A8 Icon-mode tooltip summary is next after B7.
