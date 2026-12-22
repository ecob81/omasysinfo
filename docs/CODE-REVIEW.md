# omasysinfo — code review findings (2026-12-20)

Read-only review of the project at `/home/ecob/Projects/omasysinfo` (state reviewed:
`Panel.qml` 5,483 lines, `SettingsPopup.qml` 1,280 lines, `CaseDiagram.qml` 728 lines,
`bin/omasysinfo` 1,990 lines, `manifest.json` v1.4.0-alpha.3).

Status at review time: `python3 -m py_compile bin/omasysinfo` OK,
`python3 tests/test_sampler.py` 6/6 pass, `qmllint` reports no errors (only
`block-scope-var-declaration` warnings). A live run of `bin/omasysinfo` on this
machine took ~2.5–3.1 s and printed a ROCm-SMI deprecation warning to stderr.

**Ten rounds are recorded here.** Rounds 1–3 (original + post-fix reviews),
Round 4 (post-ProcTable split + efficiency), Rounds 5–7 (hidden sampling,
alarms, --loop sampler, and their re-reviews), Round 8 (naming rework +
Ridge diagram), Round 9 (R8 fix review) — all fixed and committed
(`f4938f1`). **Round 10** (`R10-*`, 2026-12-22) reviews everything since
`f4938f1`: the `DiagramHelpers.js` extraction (with the H-shadowing
regression fixed), keep-both-diagrams-instantiated, generic Extra Sensors
slots, the alert banner/tooltips rework, the sampler fan% rework, and the
new static test suite. **Verdict: no S1/S2 defects.** The extraction is
clean (no shadowing, all 14 helpers used and signature-checked), the alert
guards hold end-to-end (the GPU2 fix chain is pinned by tests), and both
new test suites are sound. The items below are the polish list; R10-1 is
the only one with user-visible impact.

**How to work this round:** R8-1 and R8-2 first (both touch the Case-tab
dropdown rows — do them together, backup + visual pass). Then R8-3, R8-4,
R8-5, R8-6 in any order. R8-7 needs an answer from the user before touching
anything (two explicit questions listed there). R8-8 is safe deletions;
R8-9's helper extraction is its own separate task (like the ProcTable
split); R8-10 is doc-only. Everything here is QML/Python-level — no feature
changes anywhere.

How to use this document: items are ordered by seriousness (Section 1 first).
Each item gives file/line anchors, the defect, why it matters, and a suggested
direction. Line numbers are from the reviewed snapshot — re-verify with `rg -n`
before editing. Per `AGENTS.md`, deploy changed QML/manifest to
`~/.config/omarchy/plugins/omasysinfo/`, clear `~/.cache/quickshell/qmlcache`,
restart the shell, and check the quickshell log.

Legend: **S1** = crash / data loss / broken core interaction, **S2** = wrong
numbers or clearly visible malfunction, **S3** = edge case / inconsistency,
**S4** = minor polish / docs.

---

## S1 — Critical (crash, data loss, broken interaction)

### 1. ✅ Sampler run time exceeds the default refresh interval (graphs & bar drift)

> ✅ **DONE 2026-12-20** — Memoized the redundant sysfs reads (`read_int`/`read_str`/`hwmon_dir`) in `bin/omasysinfo`; sampler ~3 s → typically ~1 s. The residual bimodal Aquaero I2C cold-read latency is hardware, not code. The graph-cadence follow-up (size history from measured cadence) was raised and declined by the user. See HANDOFF.md "CODE-REVIEW #1".

- **Where:** `bin/omasysinfo` `hwmon_sensors()` (l.1237), `aquaero_fan_max()` (l.154),
  `aquaero()` (l.1040), `gpu_model_name()` (l.899); `Panel.qml` refresh timer
  (l.1958–1970), `sampleNow()` (l.1500–1505), `fullSamples` (l.1199),
  `pushGraphPoints()` (l.1610–1647), graph timer (l.1972–1980).
- **What:** A full sample takes ~2.5–3.1 s on this machine (profiled: ~2.0 s in
  `hwmon_sensors()` / `aquaero_fan_max()`, each Aquaero sysfs read ~0.2 s, plus
  `lspci` ~0.2 s). `refreshRate` defaults to 2 s. `sampleNow()` returns early while
  `sampleProc.running`, so every other timer tick is dropped. The graph timer fires
  independently every `refreshRate` seconds but `pushGraphPoints()` skips when
  `sampleSeq === lastGraphSeq`, so points actually arrive every ~4 s while
  `fullSamples = graphRange * 60 / refreshRate` assumes 2 s spacing.
- **Why it matters:** The graph x-axis covers roughly 2× the selected time range,
  and bar values lag. This is systematic on the author's own machine because the
  Aquaero hwmon reads are slow.
- **Suggested direction:** Reduce redundant Aquaero/hwmon reads (cache
  `hwmon_dir("aquaero")` and per-channel reads within one sample run; read each
  channel once and derive fan max/text from the same read; avoid re-globbing in
  `aquaero_fan_max`). Consider timing the sample and either adapting the graph
  point spacing to measured cadence, or lowering hwmon cost so a sample fits well
  inside 1 s. Do not simply skip graph ticks silently.
- **Verify:** `time python3 bin/omasysinfo >/dev/null` under 1 s, and graph range
  matches the selected minutes when `refreshRate` is 1–2 s.

### 2. ✅ Unhandled `KeyError` can kill the whole sampler in `ai()`

> ✅ **DONE 2026-12-20** — pr_mean now hoists `pr_tok = metrics.get(...)` and guards both operands (mirrors gen_mean), so a missing tokens counter no longer KeyErrors. See HANDOFF.md "CODE-REVIEW #2 / #28 / #29a".

- **Where:** `bin/omasysinfo` l.1622–1626.
- **What:**
  ```python
  pr_mean = (metrics["llamacpp:prompt_tokens_total"] / metrics["llamacpp:prompt_seconds_total"]
             if metrics.get("llamacpp:prompt_seconds_total") else None)
  ```
  If `llamacpp:prompt_seconds_total` is present but
  `llamacpp:prompt_tokens_total` is absent, this raises `KeyError`, which is not
  caught by the surrounding `except (OSError, ValueError)` (l.1699). The process
  exits with a traceback and no JSON is printed.
- **Why it matters:** The panel shows "Sampler failed (exit …)" for the entire
  dashboard because of one missing Prometheus metric. `gen_mean` right above
  (l.1622–1624) already guards both operands with `.get()`.
- **Suggested direction:** Mirror the `gen_mean` pattern: read both values with
  `.get()` and fall back to `None`.
- **Verify:** Unit-test `ai()` or add a test that a `/metrics` body containing
  only `llamacpp:prompt_seconds_total` does not raise.

### 3. ⛔ N/A — Import confirmation applies the import on Enter even though Cancel is pre-selected

> ⛔ **N/A (2026-12-20):** The import/export feature this targets was removed from the plugin before this review was written — there is no import-confirm dialog and no `importSettings()` path (verified: no `importSettings`/`exportSettings`/`importConfirm`/`omasysinfo-settings` anywhere in Panel.qml/SettingsPopup.qml). No action needed.

- **Where:** `SettingsPopup.qml` l.40–53 (`settingsKeyCatcher.onReturnRequested`),
  l.1263–1279 (`ConfirmDialog`), comment l.1264–1266.
- **What:** `ConfirmDialog` is declared with `selectedIndex: 0` (Cancel) and has a
  `handleKey()` method, but nothing calls it. `PanelKeyCatcher.onReturnRequested`
  unconditionally does:
  ```qml
  if (settingsPanel.importConfirmOpen) {
    settingsPanel.importConfirmOpen = false
    host.importSettings()
  }
  ```
  Arrow/Tab/move keys never change the dialog selection either
  (`PanelKeyCatcher` emits `moveRequested`, which SettingsPopup ignores).
- **Why it matters:** Contradicts the explicit safety gate ("Cancel is the
  pre-selected button… a stray Enter can never apply an import", stale-file
  incident 2026-12-17). A stray Enter overwrites settings from
  `~/omasysinfo-settings.json`.
- **Suggested direction:** Forward key events to `importConfirm.handleKey(...)`
  when `importConfirmOpen`, and apply the import only from `onConfirmed`.
- **Verify:** Open import confirm, press Enter → nothing imported; select Import
  (arrow/mouse) then Enter → imported; Escape cancels only the dialog.

### 4. ✅ Settings key catcher is never blocked while editing TextFields or dropdowns

> ✅ **DONE 2026-12-20** — Added a FocusScope seam (`settingsContentScope`) around the settings column; the catcher now uses `blocked: settingsContentScope.activeFocusItem !== null`, so it yields whenever any TextField or dropdown trigger holds focus. Covers all 13 fields + both dropdown types in one binding (no per-field ids, Repeater-safe). Deployed; shell restarted clean (0 Type/Reference/RangeErrors). See HANDOFF.md "CODE-REVIEW #4 / #8 / #9".

> **TRIAGE 2026-12-20 — REAL — S1:** SettingsPopup's PanelKeyCatcher (l.35) has no `blocked` binding; keys stolen from its 13 TextFields. (Review's 'Enter toggles stay-open' detail is stale; core defect live.)

- **Where:** `SettingsPopup.qml` l.40 (`PanelKeyCatcher`), vs the contract in
  `/usr/share/omarchy/shell/Ui/PanelKeyCatcher.qml` l.25–36.
- **What:** `PanelKeyCatcher` has no `blocked:` binding. Its `Keys.onPressed`
  consumes `j/k/h/l/x/Space/Tab/arrows/Return/Escape` with `Keys.BeforeItem`, so
  while a settings `TextField` has focus, typing those keys or pressing
  Escape/Return triggers panel-level actions (close settings, accept import,
  toggle rows) instead of field editing/navigation. Same for
  `FlatDropdown`/`Dropdown` popups.
- **Why it matters:** Core settings editing is unreliable; Escape closes the whole
  settings panel from inside a field.
- **Suggested direction:** Bind `blocked` to "any settings field has active focus
  or a dropdown popup is open" (check `activeFocus` on TextFields/NumberFields,
  and the dropdown `popupOpen`/`expanded` properties). Follow the pattern used by
  other Omarchy panels.
- **Verify:** Focus each settings TextField/NumberField and type `j`, `k`, `x`,
  space, Backspace, Escape, Return → normal text editing; arrow keys in an open
  dropdown move the selection without closing settings.

### 5. ✅ Ranges-tab rows are rebuilt on every sample tick (wipes in-progress edits)

> ✅ **DONE 2026-12-20** — `rangesGroups` converted from a live binding to a signature-cached `noteRangesGroups()` (same pattern as `rangesSensors`); it no longer rebuilds every sample, so Ranges-tab min/max edits survive. See HANDOFF.md "CODE-REVIEW #5".

- **Where:** `Panel.qml` `rangesGroups` (l.255–~295), `defaultBindings` (l.189),
  `defaultKeyFor()` (l.400–403), `applySample()` (l.1512); `SettingsPopup.qml`
  l.1079–1081.
- **What:** `rangesGroups` calls `root.defaultKeyFor(t.id)` → reads
  `root.defaultBindings` → reads `root.metrics`, which is reassigned every sample.
  Therefore `rangesGroups` returns a new array each tick, and the Ranges Repeater
  bound to `host.rangesGroups` destroys/recreates all delegates and their
  TextFields every refresh. `rangesSensors` was explicitly cached by signature to
  prevent this (`Panel.qml` l.247–251), but `rangesGroups` is not cached.
- **Why it matters:** Typing a min/max value in the Ranges tab gets thrown away
  every couple of seconds.
- **Suggested direction:** Cache `rangesGroups` by a signature covering
  `rangesSensorsSig`, `windowBindings`, section/target structure and disk list
  (same pattern as `rangesSensors`/`sensorCatalog`), or stop depending on live
  `metrics.defaults` for grouping (resolve default keys from the cached catalog).
- **Verify:** Open Ranges tab, focus a Min field, wait 10 s while typing → field
  keeps focus and text.

### 6. ✅ Editing only the Min range field silently discards the range

> ✅ **DONE 2026-12-20** — `rangeMinF`/`rangeMaxF` handlers now fall back to the current/default opposite bound when the other field is blank, so a Min-only or Max-only edit saves instead of being lost (or silently reset to 0). See HANDOFF.md "CODE-REVIEW #6".

- **Where:** `SettingsPopup.qml` `rangeMinF.onEditingFinished` l.1155–1172;
  `Panel.qml` `setSensorRange()` l.1026–1035.
- **What:** With no saved range, `rangeMaxF.text` is `""` (only a placeholder is
  shown). Editing Min calls
  `host.setSensorRange(modelData.key, v, parseFloat(rangeMaxF.text))` → max =
  `NaN`. `setSensorRange` sees `!(hi > lo)` and deletes the saved range (also
  stripping the Auto tick), so the edit is lost.
- **Why it matters:** A common operation (setting a Min threshold first) does
  nothing and can remove an existing Auto flag.
- **Suggested direction:** Fall back to `cur ? cur.max : host.defaultRangeOf(key).max`
  when the Max field is blank, mirroring the Max-field handler's fallback. The
  Max-field handler's `parseFloat(rangeMinF.text) || 0` should similarly fall
  back to current/default min.
- **Verify:** On a sensor with no saved range, set only Min → range saved with the
  default max; set only Max → range saved with default min.

### 7. ✅ Process-row click/right-click hit testing is misaligned with the rows

> ✅ **DONE 2026-12-20** — Hit test now uses the rows' actual geometry (`Style.space(16)+space(4)` pitch, `5+space(4)` top offset), matching the `procSelHi` band, so clicks/right-clicks select the row you actually clicked. See HANDOFF.md "CODE-REVIEW #7".

- **Where:** `Panel.qml` `procMouse.onPressed` l.4280–4287 vs selection band
  l.4253–4260.
- **What:** Hit testing uses `pitch = Style.space(16) + Style.space(6)` and no
  top offset. Rows start after a 5px spacer + 4px spacing and repeat at
  `Style.space(16) + Style.space(4)` (as `procSelHi` correctly computes:
  `y: procTable.y + 5 + Style.space(4) + selected * (16 + 4)`).
- **Why it matters:** Clicks and the kill menu select the wrong process
  progressively further down the list; the top blank strip hits row 0. Killing
  the wrong process via the right-click menu is a real hazard.
- **Suggested direction:** Share the row geometry (top offset + pitch) between
  `procMouse` and `procSelHi`, and compute
  `i = Math.floor((mouse.y - topOffset) / pitch)` with a bounds check.
- **Verify:** Click row k (top and bottom of list) → `procSelected === k`; click
  the top strip → no selection; right-click row k → menu targets row k's PID.

### 8. ✅ Stay-open mode: clicking the bar icon closes then immediately reopens

> ✅ **DONE 2026-12-20** — `iconButton.onPressed` now mirrors the value-mode segment / Escape path: sets `closingIntentionally = true`, calls `root.toggle()`, clears the flag on `Qt.callLater`. A bar click is now an intentional close that stay-open mode won't undo. Deployed; shell clean. See HANDOFF.md "CODE-REVIEW #4 / #8 / #9".

> **TRIAGE 2026-12-20 — REAL — S1:** iconButton.onPressed (Panel.qml:1987) toggles without closingIntentionally, so stay-open reopens; other close paths set the flag.

- **Where:** `Panel.qml` `iconButton.onPressed` l.2017–2020 vs Value-mode segment
  l.2048–2055, Escape l.2134, `onOpenedChanged` l.1982–1996.
- **What:** The icon calls `root.toggle()` without setting
  `closingIntentionally = true` (the value-mode segment and Escape do). In
  stay-open mode, `onOpenedChanged` sees `opened === false` with `stayOpen` true
  and an intentional-close flag false, and reopens on `Qt.callLater`.
- **Why it matters:** The main way to close the dashboard in stay-open mode
  appears not to work.
- **Suggested direction:** Use the same intentional-close guard as the value-mode
  segment (set flag, toggle, clear on `Qt.callLater`). Audit every other
  `root.toggle()`/close path for the same omission (e.g. bar-segment clicks).
- **Verify:** With stay-open on, click icon to close → dashboard stays closed;
  Escape still closes; Value-mode segment still closes.

### 9. ✅ RAM temperature / memory-pressure columns have wrong visibility and ignore target binding

> ✅ **DONE 2026-12-20** — (a) `showRamPsi()` now honours `windowTargetVisible` so hiding one target no longer blanks both. (b) ram-temp/ram-psi text use `targetText()` and their graphs use `boundKey()` (hist + paintGraph), matching the cpu-temp bound-aware pattern — they now follow the user's target binding. Display-identical at defaults. Deployed; shell clean. See HANDOFF.md "CODE-REVIEW #4 / #8 / #9".

> **TRIAGE 2026-12-20 — REAL — S1:** ram-temp/ram-psi hardcode ram_temp_c/psi_some + hist keys (3047-3083) while visibility/colour follow boundKey; showRamPsi() ignores target visibility.

- **Where:** `Panel.qml` `ramTempPresent()`/`ramPsiPresent()`/`showRamPsi()`
  l.1234–1246, RAM section l.3045–3098; also RAM/VRAM "used" text l.3025, 3372.
- **What:**
  - Temp column is `visible: ramTempPresent() && !showRamPsi() && windowTargetVisible("ram-temp")`.
    With `ramSidePsi` on and `ram-psi` hidden, the temp graph disappears even
    though `ram-temp` is visible. With `ramSidePsi` off and `ram-temp` hidden,
    the PSI column stays hidden even if `ram-psi` is available.
  - Values and history keys are hardcoded (`metrics.ram.ram_temp_c`,
    `hist["ram.temp"]`, `paintGraph(..., "ram.temp")`, `hist["ram.psi"]`,
    `paintGraph(..., "ram.psi")`, `metrics.ram.used_gib`) instead of following
    `root.boundKey("ram-temp")` / `boundKey("ram-psi")` / `boundKey("ram-used")`.
    If the user rebinds those targets, the graph/readout shows the hardware
    metric while colour/range/tooltip use the bound sensor.
  - RAM/VRAM used text (l.3025, 3372) likewise reads raw sampler fields while the
    graph follows `boundKey()`.
- **Why it matters:** Settings for `ramSidePsi`, hidden targets, and rebinding
  produce wrong/missing columns.
- **Suggested direction:** Derive each column's visibility and value from the
  bound sensor key and `windowTargetVisible(target)`; use the bound key for
  history/paint lookups. Keep the "RAM temp vs PSI" side-by-side choice
  independent of whether a target is hidden.
- **Verify:** Toggle `ramSidePsi`/hide targets/rebind `ram-temp` → column
  visibility and values match the bound sensors.

---

## S2 — High (wrong results / clearly visible malfunction)

### 10. ✅ CaseDiagram spin timer runs while the dashboard is closed

> ✅ **DONE 2026-12-20** — Timer `running` now also requires `diagram.host.opened`, so fan spin stops when the dashboard is closed (mainTab alone stayed true after closing). Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW #10 / #12 / #14".

> **TRIAGE 2026-12-20 — REAL — S2:** Timer gates only on mainTab===2, never on opened/visible (CaseDiagram.qml:174-177); runs while closed on CASE tab.

- **Where:** `CaseDiagram.qml` l.174–177.
- **What:** `Timer { interval: 50; running: diagram.host && diagram.host.mainTab === 2 }`.
  `mainTab` stays 2 after the popup closes, so the 50 ms timer keeps updating
  angles and calling `requestPaint()` on a hidden canvas indefinitely.
- **Why it matters:** Wasted CPU (20 fps timer + canvas repaint bookkeeping) for
  as long as the dashboard is closed with the CASE tab selected.
- **Suggested direction:** Require `diagram.host.opened` as well (and optionally
  `host.showCaseDiagram`). The comment at l.171–173 notes child `visible` stays
  true when a parent tab is hidden — so also check the real open state.
- **Verify:** Select CASE tab, close dashboard, watch idle CPU / add a temporary
  log in `onTriggered`.

### ✅ 11. Temperature alerts compare raw hardware values against the bound sensor's range (and auto-range causes repeat alerts)

> ✅ **DONE 2026-12-20** — Alert value now comes from the bound sensor (raw sampler field as fallback), and the threshold from the user's explicit saved range max only — an auto-range session peak is no longer used as an alarm limit, so repeat alerts on new session highs are gone. Unbound / no-explicit-max targets don't alert. Hysteresis latch unchanged. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL — S2:** tsrc uses raw temps but threshold from rangeOf(boundKey(target)) (1594-1597); Auto range = session peak so each new high re-fires.

- **Where:** `Panel.qml` `checkAlerts()` l.1563–1583, `rangeOf()` l.899–910,
  `alertLevel()`/`ALERT_HYSTERESIS` nearby.
- **What:**
  - `tsrc` values are raw fields (`m.cpu.temp_c`, `m.gpu.temp_c`,
    `m.ram.ram_temp_c`, `m.aquaero.temps[a]`), while the threshold comes from
    `root.rangeOf(root.boundKey(target))`. If `cpu-temp`/`gpu-temp`/`ram-temp`/
    `aq-temp-N` is rebound to another sensor, the alert compares sensor A's value
    to sensor B's max.
  - With Auto range on, `rangeOf()` returns the session peak as `max`. The
    threshold therefore rises with the peak: any new session high satisfies
    `value >= threshold`, and the hysteresis latch clears relative to a peak that
    never decreases → repeated notifications on successive new highs rather than
    one alert at a fixed configured threshold.
- **Why it matters:** Wrong/misfiring critical desktop notifications. The Case
  diagram has the same raw-value problem (item 14).
- **Suggested direction:** Read the value from the sensor bound to the target
  (`sensorByKey(boundKey(target)).value`), or drop the alert for targets that
  aren't bound to a temperature sensor. For alerts, use the user's explicit
  saved range max (not the auto session-peak max); an auto-ranging threshold
  should not be treated as an alarm limit unless that is the documented intent.
- **Verify:** Rebind `cpu-temp` to a different sensor → alert uses that sensor;
  enable Auto, slowly heat CPU past threshold → exactly one notification with a
  stable threshold.

### 12. ✅ CaseDiagram CPU/GPU/RAM temperatures ignore target rebinding

> ✅ **DONE 2026-12-20** — cpuT/gpuT/ramTemp now resolve through a new `boundVal()` (bound sensor's value, raw sampler field as fallback), so a rebound target moves its number together with its colour/scale. Defaults point at real catalog keys, so default behaviour is unchanged. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW #10 / #12 / #14".

> **TRIAGE 2026-12-20 — REAL — S2:** cpuT/gpuT/ramTemp read raw d.cpu/gpu/ram fields (CaseDiagram:360-368) while rangeStyle/aqVal use boundKey.

- **Where:** `CaseDiagram.qml` l.360–367 (`R.cpuT`, `R.gpuT`, `R.ramTemp`).
- **What:** Values come from `d.cpu.temp_c`, `d.gpu.temp_c`,
  `d.ram.ram_temp_c`, while `rangeStyle("cpu-temp"/"gpu-temp"/"ram-temp", …)`
  resolves colours/scales through `host.boundKey(target)`. The Aquaero temps
  already use the bound-sensor helper `aqVal()`; CPU/GPU/RAM don't.
- **Why it matters:** After rebinding a Window target, the diagram shows the old
  sensor's number coloured/scaled against the new sensor.
- **Suggested direction:** Resolve these values through the same helper used by
  `aqVal()` (bound key → `sensorByKey(key).value`), falling back to the raw field
  when the default target has no binding override.
- **Verify:** Rebind `cpu-temp` to e.g. an aquaero sensor → diagram number and
  colour both follow the new sensor.

### 13. ✅ Manual range `min` is ignored when plotting positive graph series

> ✅ **DONE 2026-12-20** — series() gained a `lo` floor param: one-way graphs with a manual min≠0 now plot `(v-lo)/(max-lo)` (clamped 0..1) so the trace height matches the [min,max] the range colour/thermometer use, instead of scaling from zero. Two-way graphs and zero-baseline (no range / min==0) are unchanged. Applied to the main series and both overlays (each from its own key's range). Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW #13".

> **TRIAGE 2026-12-20 — REAL — S2:** posMax=rng.max and f=arr[k]/max scale from 0 (paintGraph ~1764-1796); only negative side uses min; disagrees with fadeColor.

- **Where:** `Panel.qml` `paintGraph()` l.1735–1810 (`posMax` and `series()`).
- **What:** `posMax = rng.max` and inside `series()` the fraction is
  `f = max > 0 ? Math.min(1, arr[k] / max) : 0`, i.e. scaled from 0, not from
  `rng.min`. Only the negative side uses `rng.min` (`negMax`). The comment at
  l.1738–1740 says a manual `{min,max}` range is plotted exactly.
- **Why it matters:** A range such as `{min: 20, max: 100}` draws a 30 °C reading
  at 30% of graph height instead of 12.5% ((30-20)/80), while `fadeColor` and
  thermometer widgets use `[min, max]`. The trace position and the colour don't
  agree.
- **Suggested direction:** For a positive series with a manual range, map
  `(arr[k] - lo) / (hi - lo)` and clamp to `[0, 1]`; keep the zero-baseline
  behaviour when no manual range exists (or when `lo == 0`). Update `posMax`
  logic accordingly and check the overlay series and `fadeColor` stay consistent.
- **Verify:** Set 20–100 range on CPU temp, compare trace height against the
  readout and against the colour fade; check graphs without manual ranges are
  unchanged.

### 14. ✅ CaseDiagram ignores colour swatches and gradual-off without a manual range

> ✅ **DONE 2026-12-20** — rangeStyle() no longer bails when no manual range exists: picked swatch / gradual-off apply always, and the fade runs across the element's default window, matching statColor. Thermometer scales still use the manual range when one exists. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW #10 / #12 / #14".

> **TRIAGE 2026-12-20 — REAL — S2:** `if (!rng) return out` (CaseDiagram:119) precedes rangeColor/gradualOff; swatch/gradual-off inert without a range (no-range no-op partly intentional, but diverges from statColor).

- **Where:** `CaseDiagram.qml` `rangeStyle()` l.108–129.
- **What:** `if (!rng) return out` at l.119 returns before consulting
  `rangeColor(key)` and `gradualOff(key)`. In Panel's `statColor()`
  (l.1072–1086), a picked swatch or gradual-off toggle always applies (manual
  range or default scale).
- **Why it matters:** Clicking a colour swatch or unticking gradual colour in
  Ranges has no visible effect on the CASE diagram unless the user also enters a
  manual min/max.
- **Suggested direction:** Compute the default lo/hi first, determine the colour
  from `rangeColor`/`baseColor`, and apply the gradual-off branch regardless of
  whether a manual range exists; only use `rng.min`/`rng.max` for the fade scale
  when `rng` is present.
- **Verify:** With no manual range, pick a colour / toggle gradual off → CASE
  elements update.

### ✅ 15. Process table width is constrained to viewport on narrow windows

> ✅ **DONE 2026-12-20** — Sticky header row and the shared list both floor at the designed width via Math.max(procTableWidth, parent.width); the outer horizontal flicker provides scrolling on narrow windows and the Command column can no longer be squeezed. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL — S2:** 780 only on outer contentWidth; inner procScroll/procTable are parent.width, Command col `parent.width - 611 - 18` can go negative (review's '629' now 611).

- **Where:** `Panel.qml` `procTableWidth: 780` l.1394, `column`/`procTable`/
  `procScroll` around l.2221 and l.3679–3692, header widths `parent.width - 629`
  l.3719.
- **What:** 780 is applied only to the outer `flicker.contentWidth`;
  `column.width` is `parent.width` (viewport), `procScroll.width` and
  `procTable.width` derive from it. On windows narrower than 780px the table
  shrinks with the viewport instead of keeping 780px and scrolling the outer
  flicker as the comment claims; `parent.width - 629` can go negative.
- **Why it matters:** Columns collapse/overlap on narrower-than-designed
  windows; horizontal scrolling never happens.
- **Suggested direction:** Give the inner table/column a fixed `procTableWidth`
  (or `Math.max(procTableWidth, parent.width)`) and let the outer flicker
  provide horizontal scrolling; guard header column widths with
  `Math.max(minWidth, …)`.
- **Verify:** Resize/force a window narrower than 780px → table keeps column
  widths and scrolls horizontally.

### 16. ✅ Disk I/O and WiFi graphs use the wrong key when the read/download target is hidden

> ✅ **DONE 2026-12-20** — pts/negPts/lineColor/overlay metadata now derive from one active key (`readVisible ? readKey : writeKey`, `downVisible ? downKey : upKey`) shared with paintGraph's key argument, so hiding the read/download target no longer applies its range/colour/overlay to the visible series. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW #16".

> **TRIAGE 2026-12-20 — REAL — S2:** pts falls back to write/upload history but paintGraph still gets the read/download key (4861/5008), so hidden target's range/colour applied.

- **Where:** `Panel.qml` l.4842–4852 (`gDiskIo`), l.4989–4999 (`gWifiIo`).
- **What:** `pts` switches to the write/upload history when the read/download
  target is hidden, but `paintGraph()` is still called with
  `root.boundKey(readTarget)` / `root.boundKey("wifi-down")` as the primary key.
  The visible series is drawn with the hidden target's range, line colour, and
  overlay metadata while the actual history key's width/stride metadata is never
  registered.
- **Why it matters:** Hiding the Read/Download target gives the Write/Upload
  graph the wrong colour/scale; graph width measurement is also wrong.
- **Suggested direction:** Pick the active key first (`readVisible ? readKey :
  writeKey`, `downVisible ? downKey : upKey`) and use that key for both `pts`
  lookup and the `paintGraph` key argument (including overlay keys if any).
- **Verify:** Hide Read for a disk (and Download for WiFi) → remaining graph
  uses the right key's colour/range.

### 17. ✅ Settings changes do not repaint graphs while idle

> ✅ **DONE 2026-12-20** — Added a `paintRevision` counter bumped by persistSettings() (the central chokepoint every range/colour/redline/rebinding/visibility change routes through). A root-level onPaintRevisionChanged handler reassigns `hist` to a fresh object, re-evaluating every `pts: root.hist[...]` binding so onPtsChanged fires and each canvas calls requestPaint() — the same repaint path a new sample takes. Graphs now update immediately on a settings change instead of waiting for the next tick. (First attempt used per-canvas onPaintRevisionChanged handlers — invalid, that shorthand only exists on the property's owner; replaced with the root handler.) Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW #17".

> **TRIAGE 2026-12-20 — REAL — S2:** canvases repaint only on pts/negPts/doc/angle change; no revision/setting-change trigger for range/colour/redline/rebinding.

- **Where:** `Panel.qml` graph canvases e.g. l.2503–2512 and all others; they
  only call `requestPaint()` in `onPtsChanged` (and some overlay change
  handlers).
- **What:** `paintGraph()` also depends on `maxValue`, `lineColor`,
  `rangeOf(key)`/`rangeColor(key)`, `graphRedline` and `boundKey()`. Changing a
  range/colour/redline/rebinding in Settings leaves the canvas showing the old
  scale/colour until the next history update; if sampling is idle (panel
  hidden—though canvases aren't visible then) there is no repaint at all.
- **Why it matters:** Editing ranges/colours in the open settings popup shows no
  immediate effect (can be delayed ~3–4 s per item 1, longer if paused).
- **Suggested direction:** Add `on<SettingChanged>`/Connections or a repaint
  trigger property (e.g. a revision counter bumped by persistSettings/setSensorRange/
  clearSensorRange, or bind `lineColor`/`rangeOf` to properties and call
  `requestPaint()` in their change handlers) for all graph canvases.
- **Verify:** With the dashboard and settings open, change a range/colour → the
  graph updates immediately without waiting for the next sample.

### ✅ 18. `persistSettings` can permanently drop a backup save

> ✅ **DONE 2026-12-20** — saveSettingsBackup now queues via backupPending when settingsProc is busy, and a level-triggered retry Timer flushes it once the pipeline is idle — no save is dropped; the in-flight op's settingsOp is untouched. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL (edge) — S2:** saveSettingsBackup early-returns when settingsProc.running with no queue (~1892); busy-time save dropped, self-heals on next persist.

- **Where:** `Panel.qml` `persistSettings()` l.1183–1189 and
  `saveSettingsBackup()` l.1901–1908.
- **What:** `persistSettings` calls `saveSettingsBackup()`, which returns
  immediately if `settingsProc.running` (single shared `Process` for
  save/load/export/import). A change made while any settings command is in flight
  is never queued for the state-dir backup, so
  `$XDG_STATE_HOME/omasysinfo/state.json`→`settings.json` can lag behind the live
  entry.
- **Why it matters:** The backup exists specifically to survive a shell update
  wiping inline settings; the latest change can be lost on restore.
- **Suggested direction:** Queue a pending backup save (e.g. a `backupDirty` flag
  plus a single-shot timer, or save-on-idle) and run it when `settingsProc`
  finishes rather than dropping it. Be careful not to change `settingsOp` of an
  in-flight export/import/load.
- **Verify:** Trigger a settings change while another settings command runs
  (slow it with a stub) → after it finishes, `settings.json` contains the latest
  value.

### ✅ 19. `FlatDropdown` breaks its caller's `value` binding

> ✅ **DONE 2026-12-20** — FlatDropdown no longer assigns root.value on select (changed() → host updates the source → the value binding re-evaluates); procHeaderClick persists first and lets the setting(...) bindings re-evaluate; the AI-agent Dropdown (upstream, same pattern) gets a Connections re-sync so import/reset still lands. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL — S2:** FlatDropdown selectCurrent does `root.value = v` (~l.182), destroying caller's `value: host.boundKey(...)` binding.

- **Where:** `FlatDropdown.qml` l.179–184 (`root.value = v` in the delegate
  handler), caller `SettingsPopup.qml` l.605
  (`value: host.boundKey(modelData.id)`); same pattern with the upstream
  `Dropdown` at `SettingsPopup.qml` l.846–851.
- **What:** Imperatively assigning `root.value` destroys the declarative binding
  from the caller. Afterwards, external changes (settings import/reset, default
  binding change, rebind from elsewhere) no longer update the displayed value.
- **Why it matters:** Dropdown can show a stale name after import/reset; and the
  same class of bug exists in `procSortKey`/`procSortDesc` in `Panel.qml`
  l.1295–1296, 1325–1328 (bound to `setting(...)` then imperatively reassigned in
  `procHeaderClick`, so import/restore no longer updates the table sort).
- **Suggested direction:** Let the dropdown emit `changed(v)` and have the host
  update state; keep `value` as a property the host owns, or update the stored
  setting rather than assigning the bound property. For sort keys, read from
  `root.settings` after user action or re-establish bindings on import.
- **Verify:** Select a dropdown option, then import settings/reset defaults →
  displayed label matches new state. Sort processes, import settings → sort
  follows imported `procSortKey`.

---

## S3 — Medium (edge cases, inconsistencies, resource issues)

### 20. ✅ `ram.temp` history is pushed twice per tick

> ✅ **DONE 2026-12-20** — Removed the duplicate push block. The sampler emits ram.temp as a catalog sensor and the latestSensors loop already pushes it with graphStride applied, so the separate metrics.ram push (whose "not a catalog sensor" comment was stale) was double-adding the key every tick. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW #20".

> **TRIAGE 2026-12-20 — REAL — S3:** latestSensors loop already pushes ram.temp (sampler emits it), then a second metrics.ram block pushes the same key again (~1636-1666).

- **Where:** `Panel.qml` `pushGraphPoints()` l.1615–1626 and l.1640–1645.
- **What:** The sampler emits a `ram.temp` sensor (`build_sensors` l.1337), so
  the `latestSensors` loop already calls `pushHist(h, "ram.temp", value)`. The
  extra `metrics.ram.ram_temp_c` block pushes the same key a second time.
- **Why it matters:** `ram.temp` fills its history buffer twice as fast and its
  effective graph time span is halved; stride logic sees a higher rate for it.
- **Suggested direction:** Remove the duplicate block (unless the sampler ever
  drops `ram.temp` from the catalog, in which case guard on key presence rather
  than pushing unconditionally).
- **Verify:** One sample tick adds one `ram.temp` point (check `hist["ram.temp"].length`).

### ✅ 21. Bar-tab sensor reordering operates on hidden sensors

> ✅ **DONE 2026-12-20** — Reorder now swaps with the next/previous VISIBLE sensor (activeBarSensors) and maps back to raw list positions — disabled entries keep their saved slots; the dead rowIndex on the Bar-row delegate was removed. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL — S3:** rowIndex/arrows use barSensors.indexOf while the list renders category groups; moveBarSensor swaps in barSensors order, so up/down can target a sensor not visually adjacent.

- **Where:** `SettingsPopup.qml` l.712–718, 764–765, 786–788; `Panel.qml`
  `moveBarSensor` etc. l.854–863.
- **What:** The Bar tab renders `enabledSensorGroups` (disabled sensors filtered
  out), but `rowIndex`/arrow enablement and `moveBarSensor` operate on the raw
  `barSensors` list including disabled keys. Arrow "down" can swap with an
  invisible disabled sensor, and "down" may not move to the next visible row.
- **Why it matters:** Reordering feels broken whenever disabled entries sit in
  `barSensors`.
- **Suggested direction:** Operate on the visible (enabled) sequence, mapping
  visible positions back to `barSensors` indices, or keep disabled entries
  adjacent to their visible neighbours when swapping. Disable arrows when no
  visible neighbour exists in that direction.
- **Verify:** Add a disabled sensor between two enabled bar sensors, reorder →
  visible order changes as expected.

### ✅ 22. `killProc` failure message never clears

> ✅ **DONE 2026-12-20** — killProc's onExited now restarts procStatusTimer unconditionally, so the "Could not signal the process" banner clears after 3000 ms too (previously only the success path did). Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL (minor) — S3:** onExited sets 'Could not signal the process' on code!==0 but only restarts procStatusTimer on success (Panel.qml:2052-2053); error banner stays.

- **Where:** `Panel.qml` l.2081–2086.
- **What:** On nonzero exit, `procStatus` is set to "Could not signal the
  process" but `procStatusTimer.restart()` is not called (the success path does
  restart it).
- **Why it matters:** Error banner stays on screen indefinitely.
- **Suggested direction:** Restart the timer in both branches (or one common
  handler).
- **Verify:** Fail a kill (e.g. signal a root-owned process) → message disappears
  after the timer interval.

### ✅ 23. Window tab's "System" section toggle and rename do nothing

> ✅ **DONE 2026-12-20** — The header is now gated by the section toggle and hides when both sys-* targets are off, and the title comes from sectionTitle("System") so it can be renamed — previously hardcoded "Arch Linux" and ignored the toggle. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL — S3:** System header checks only windowTargetVisible('sys-kernel'/'sys-uptime') and hardcodes 'Arch Linux' (2258-2260); never windowSectionEnabled('System')/sectionTitle('System').

- **Where:** `Panel.qml` `windowTargets` l.656–659 (section `"System"`), System
  header l.2293–2300; `SettingsPopup.qml` l.356–395 renders section controls.
- **What:** Settings shows a section checkbox and renamed-title field for
  `"System"`, but the header only checks `windowTargetVisible("sys-kernel")` /
  `windowTargetVisible("sys-uptime")` and hardcodes `"Arch Linux"`. It never
  checks `windowSectionEnabled("System")` or uses `sectionTitle("System")`.
- **Why it matters:** Two visible controls in Settings have no effect.
- **Suggested direction:** Gate the header on `windowSectionEnabled("System")` and
  use `sectionTitle("System")` (with the existing default when unset), matching
  how other sections work. Check `sys-*` individual toggles still work.
- **Verify:** Uncheck/rename System in Window tab → header hides/renames.

### 24. ⛔ N/A — Import confirm state survives closing the settings panel

> ⛔ **N/A (2026-12-20):** Same as #3 — the import-confirm dialog (`importConfirmOpen`) was removed along with the import/export feature, so there is no stale confirm state to survive. No action needed.

- **Where:** `SettingsPopup.qml` l.38, 1270–1278; closures in `Panel.qml`
  l.1450 (`closeSettings()`), l.1985.
- **What:** `importConfirmOpen` is only cleared by confirm/cancel/Escape in the
  settings key catcher. If settings closes externally while the dialog is open,
  the flag stays true and the stale dialog reappears next time settings opens.
- **Why it matters:** Confusing modal state; combined with item 3 a stray Enter
  could import unexpectedly on reopen.
- **Suggested direction:** Reset `importConfirmOpen = false` when the settings
  popup closes (or in `onOpenedChanged`/`Component.onCompleted` of settings).
- **Verify:** Open import confirm, close settings via dashboard close → reopen
  settings → no dialog.

### 25. ◐ PARTIAL N/A — Settings TextFields show stale text after import/reset

> ◐ **PARTIAL N/A (2026-12-20):** The "import" trigger is gone (import/export removed), but the "reset" trigger is STILL LIVE — the "Reset ranges"/"Reset colours" buttons (SettingsPopup.qml l.985–992 → `resetSensorRanges`/`resetSensorColors`) can leave an already-edited field showing stale text, because a one-way `text:` binding is removed once the user edits it. Not fully moot; the reset half may warrant a fix. Left open pending user decision.

- **Where:** `SettingsPopup.qml` e.g. l.391, 433, 613, 808, 1156, 1179 (and
  similar one-way `text:` bindings).
- **What:** A QML one-way `text` binding is removed when the user edits the
  field, so later host changes (import settings, Reset ranges/colours) update
  state but not the field contents.
- **Why it matters:** Users see old values and may re-save them by accident.
- **Suggested direction:** Refresh field text from host state on import/reset
  (e.g. bump a `revision` property on the popup and set text in a
  `Connections`/handler, or use `Binding` elements that can be restored).
- **Verify:** Edit a name/range field, reset defaults/import → field shows the
  new state.

### 26. ✅ Process sort bindings destroyed by manual sort clicks

> ✅ **DONE 2026-12-20** — Fixed by the CODE-REVIEW #19 sort fix: procHeaderClick now persists first and lets the setting(...) bindings re-evaluate, so manual sort clicks no longer destroy the bindings (import/backup-restore paths included). Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — CHANGED/mostly moot — S3:** imperative reassignment breaks setting() binding, but import removal kills the main trigger; only narrow backup-restore path remains. SUPERSEDED 2026-12-20: fixed alongside #19 (procHeaderClick persists first; bindings re-evaluate).

- **Where:** `Panel.qml` l.1295–1296, 1325–1328.
- **What:** `procSortKey`/`procSortDesc` are bound to `setting(...)` but
  reassigned imperatively in `procHeaderClick`.
- **Why it matters:** After a manual sort, import/backup restore no longer
  changes the sort order (same class as item 19).
- **Suggested direction:** Read the initial value into state once (or keep a
  separate reactive source), update `settings` via `persistSettings`, and re-sync
  from settings when settings change/import.
- **Verify:** Change sort, import settings with different `procSortKey` → table
  re-sorts.

### ✅ 27. `wifi()` peak rates are not reset when the interface resets

> ✅ **DONE 2026-12-20** — Peaks are reset when the interface counters re-baseline (iface change / ifdown-ifup) instead of ratcheting forever. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL — S3:** peak only ratchets via max() and is persisted (bin/omasysinfo:1179-1180); never reset on counter reset/iface change while base is.

- **Where:** `bin/omasysinfo` `wifi()` l.1146–1169.
- **What:** `base` is re-baselined when counters decrease, but `peak` from
  state is only ever `max(peak, current)`, so a pre-reset spike stays as the
  peak forever (and after ifdown/ifup with zeroed counters).
- **Why it matters:** "peak_down"/"peak_up" can display an old maximum forever.
- **Suggested direction:** Reset peaks when re-baselining the baseline, or store
  peaks per interface/run.
- **Verify:** Reset counter (or simulate with state file) → peaks clear.

### 28. ✅ `disks()` can crash on a disappearing mount

> ✅ **DONE 2026-12-20** — mount_device + statvfs wrapped in try/except OSError: continue, so a vanished removable mount is skipped instead of aborting the sampler. See HANDOFF.md "CODE-REVIEW #2 / #28 / #29a".

- **Where:** `bin/omasysinfo` `disks()` l.1007–1013.
- **What:** `os.statvfs(mount)` is unguarded; a mount that disappears between
  `os.path.ismount(mount)` and `statvfs` raises `OSError`, aborting the whole
  sampler (no JSON).
- **Why it matters:** Unplugging a USB drive at the wrong moment blanks the
  dashboard.
- **Suggested direction:** Wrap per-disk collection in `try/except OSError:
  continue` (or skip that disk), and keep the remaining rows.
- **Verify:** Unit-test with a mount removed between discovery and stat
  (monkeypatch), or unplug a removable drive while sampling.

### 29. ✅ Other backend robustness / correctness items

> ✅ **DONE 2026-12-20** — All seven sub-items fixed: (a) _ram_temp_c ValueError (Tier 1); (b) gpu_pct negative clamp + procs() dt staleness guard; (c) sys.exit(main()); (d) boot cleanup clears ai rate state; (e) net state keyed by iface; (f) absolute /usr/bin/sudo; (g) rsmi deprecation banner suppressed at fd level. Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 5".

> **TRIAGE 2026-12-20 — REAL — S3:** (a) ✅ FIXED 2026-12-20 (_ram_temp_c catches ValueError); (b)–(g) ✅ FIXED 2026-12-20 — see DONE note above.

- **`_ram_temp_c()` l.395–405:** catches only `OSError`; an empty/unparseable
  `temp1_input` raises `ValueError` and kills the sampler. Use
  `with open(...)` and catch `(OSError, ValueError)`; skip bad readings.
- **`procs()` negative GPU% / stale `prev_ts`:** on AMD `gpu_pct = min((engines -
  pprev[0]) / (...) * 100, 100.0)` is not clamped below 0; a PID reuse/reset can
  yield a negative percentage. Clamp with `max(0.0, …)`. Also CPU% uses raw
  `dt = now - prev_ts` even when `prev_ts` is older than `STALE_AFTER_S` (e.g.
  first run after reboot: boot cleanup clears `proc_ticks` but `prev_ts` is the
  old timestamp; first-run deltas average over unbounded time). Clear `ts`/or
  ignore deltas when stale, consistent with `delta_rate`.
- **`main()` exit code:** `if __name__ == "__main__": main()` discards the int
  returned by `main()`; `settings-save` with bad JSON returns 1 internally but
  the process exits 0. Use `sys.exit(main())` if callers rely on the code.
- **Reboot cleanup l.1907:** pops per-pid maps but leaves the `ai` rate state
  (`busy_since`, `pr_first`, `pr_last`, `pr_peak`, `gen_tok`, `gen_tps`,
  `pr_tps`). Stale timestamps can distort the first request's rates after boot
  (mostly guarded by `0 < dt <= 300`, but `pr_first`/`pr_last` and held `pr_tps`
  survive). Clear `ai` on boot change too (or drop timestamp-dependent fields).
- **`net` state not keyed by interface:** if the active WiFi iface changes
  between samples, `state["net"]` counters from the old interface are diffed
  against the new one (negative/huge rate). Store the iface alongside `net`
  and reset when it changes.
- **`rapl_energy_uj()` l.376:** invokes bare `"sudo"` while the other privileged
  helpers use `/usr/bin/sudo`. Use the absolute path for consistency/PATH
  safety.
- **`_rsmi_market_names()` l.863:** loading `librocm_smi64` prints a ROCm-SMI
  deprecation warning to stderr on every sample on this machine. Harmless to the
  JSON stdout contract but noisy; consider suppressing/caching or reading the
  name once and caching it in state.

---

## S4 — Low / documentation / polish

### 30. ✅ Manifest schema is missing 6 settings that the plugin reads and persists

> ✅ **DONE 2026-12-20** — Added all 6 schema entries (preferCloudAI/alertDiskPct/alertRamPct/infoNames/gradualColorOff/autoRanges) with labels + descriptions matching the settings UI, plus defaults for the three scalar keys; barSensor stays out (legacy, deliberately). Also corrected two stale "Other settings tab" descriptions (that tab merged into Window). Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 6".

> **TRIAGE 2026-12-20 — REAL — S4:** preferCloudAI/alertDiskPct/alertRamPct/infoNames/gradualColorOff/autoRanges all absent from manifest.json (verified).

- **Where:** `manifest.json` schema l.178–197; readers `Panel.qml` l.68
  (`preferCloudAI`), l.90 (`alertDiskPct`), l.91 (`alertRamPct`), l.613
  (`infoNames`), l.893 (`gradualColorOff`), l.954 (`autoRanges`); writers
  `SettingsPopup.qml` l.453, 961, 970, 1135 and `Panel.qml` l.634, 941–946,
  969–978, 1038.
- **What:** None of these keys exist in `barWidget.schema` or `defaults`, contrary
  to `docs/MAP.md` ("Adding a setting needs a schema/default entry here and a
  matching setting() read in Panel.qml"). `barSensor` is a deliberate legacy key
  and is excluded from export.
- **Why it matters:** Schema-based tooling/settings UI cannot see these keys;
  they are undocumented and may be dropped by shell-side sanitization/reset.
- **Suggested direction:** Add schema entries (and defaults where sensible) for
  the six keys, with labels/descriptions matching how SettingsPopup exposes
  them. Keep `barSensor` out as legacy.
- **Verify:** Manifest parses; SettingsPopup still edits each value; shell
  preserves them after restart.

### 31. ✅ Minor backend display/label issues

> ✅ **DONE 2026-12-20** — All five sub-items fixed: (a) disk rate bar label now scales MB/s to G at ≥1024 instead of treating it as KiB; (b) aquaero fan4 category GPU → Extra Sensors; (c) discover_disks docstring corrected to the 3-tuple (label, mount, fstype); (d) ram_spec no longer lets a literal "Unknown" configured speed hide the real Speed: line; (e) cpu_usage total excludes guest/guest_nice (already inside user/nice). Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 6".

> **TRIAGE 2026-12-20 — REAL (all 5 sub-items) — S4:** a disk rate label off by 1024; b fan4 category 'GPU' typo; c discover_disks docstring; d ram_spec 'Unknown' speed; e guest double-count (negligible).

- **Disk rate bar label off by 1024 at ≥1024 MB/s** — `bin/omasysinfo`
  `build_sensors()` l.1412–1417: `compact = netShort(value) + "M"` treats a value
  already in MB/s as KiB (`netShort(1500)` → `"1.5"` → `"1.5M"`). Use a direct
  format for MB/s (e.g. `f"{value:.0f}M"` or `f"{value/1024:.1f}G"`), keeping
  `netShort` for KiB inputs.
- **Aquaero fan4 category typo** — `HWMON_OVERRIDES` l.1233:
  `("aquaero", "fan4"): (…, "GPU")` while fan1–fan3 are `"Extra Sensors"`.
  Likely should be `"Extra Sensors"` (affects Sensors-tab grouping).
- **`discover_disks()` docstring** (l.100) says `(label, mount)` but returns
  `(label, mount, fstype)`.
- **`ram_spec()` "Configured Memory Speed: Unknown"** (l.444–447, 452): treats
  `"Unknown"` as a truthy speed and prefers it over the real `Speed:` line,
  losing the MT/s figure when dmidecode reports Unknown configured speed. Only
  accept `cfg` if it matches `\d+` (or isn't "Unknown").
- **`cpu_usage()` guest double-count** (l.295–314): `sum(vals)` includes guest
  time fields (already part of user/nice on Linux) — negligible on this machine
  but slightly under-reports usage on busy VMs; ignore unless precision matters.

### 32. ✅ `docs/MAP.md` line anchors are stale

> ✅ **DONE 2026-12-20** — MAP.md regenerated against the current files: Panel.qml section index rebuilt (~5,570 lines, all anchors re-verified against `rg -n '// ----'`), SettingsPopup index rewritten for the 4-tab layout, CaseDiagram entry points at the `var L` layout block (~250) instead of the old LAYOUT block, and all references to the removed import/export + import-confirm dialog deleted. Also fixed the leftover "Tab 5" comment in SettingsPopup.qml and removed the 3 stale tests for the settings-export/import CLI subcommands (deleted 2026-12-20 per HANDOFF; suite now 3/3 — the review checklist's "6/6" predates that removal). Deployed; shell restarted clean. See HANDOFF.md "CODE-REVIEW Tier 6".

> **TRIAGE 2026-12-20 — REAL — S4:** MAP.md anchors off by 100-580 lines (e.g. PROCESSES 2860 vs actual 3435, AI 4487 vs 5091), "~4,900 lines" vs 5,492, and still references removed import/export + import-confirm dialog.

- **Where:** `docs/MAP.md` lines 32–56 vs current files.
- **What:** MAP.md says `Panel.qml` is ~4,900 lines and lists Extra Sensors
  3783–4032, Disks 4033–4285, WiFi 4286–4486, AI 4487–4880. Current file is
  5,483 lines: Extra Sensors starts 4357, Disks 4607, WiFi 4867, AI 5082, CASE
  4306, PROCESSES 3434. `SettingsPopup.qml` is 1,280 lines (Ranges tab ~1079,
  import dialog ~1263). Many anchors are off by 500–800 lines.
- **Why it matters:** `AGENTS.md` tells AI sessions to rely on MAP.md anchors;
  stale numbers send readers to the wrong sections.
- **Suggested direction:** Regenerate section anchors (e.g.
  `scripts/outline.sh Panel.qml`) and update the table after fixes land.

---

---

# Round 2 — re-review after the fixes (2026-12-20, same day)

Snapshot reviewed: `Panel.qml` 5,567 lines, `SettingsPopup.qml` 1,316 lines,
`CaseDiagram.qml` 740 lines, `FlatDropdown.qml` 230 lines, `bin/omasysinfo` 2,009
lines, `manifest.json` (31 schema keys). `py_compile` OK, sampler tests 3/3
(`settings-export`/`settings-import` tests removed with that feature),
`qmllint` 0 errors, sampler stderr empty, sampler runtime measured 0.98–1.99 s
across 5 runs (bimodal, Aquaero I2C reads).

Round 1 items marked ✅ above were spot-checked and are mostly in place. The
items below are **regressions introduced by the fixes, incomplete Round-1 fixes,
or newly found issues**. Ordered by seriousness; verify line numbers with
`rg -n` before editing.

## R2-S1 — Critical (broken interaction)

### R2-1. ✅ Settings key catcher is permanently blocked — Escape cannot close Settings
> ✅ **DONE 2026-12-20** — `blocked:` now reads `settingsContentScope.activeFocus` (FocusScope has no `activeFocusItem`, so the old binding was permanently true). Plus an Escape fallback (`Keys.onEscapePressed` on settingsColumn) so Escape closes Settings even while an editor holds focus. Deployed; shell restarted clean (log 1h6lxj9dqt, PID 988165, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier A".
> **TRIAGE 2026-12-20 — REAL — S1 (critical):** Confirmed — `FocusScope` declares no properties of its own in the QtQuick qmltypes (`activeFocusItem` exists only on Window/popup types), so `settingsContentScope.activeFocusItem` is `undefined`, `undefined !== null` is always true, and `blocked` has been permanently true since the Tier-2 deploy — Escape and the catcher shortcuts are dead in Settings. Only one `activeFocusItem` use in the plugin. Fix: `blocked: settingsContentScope.activeFocus` (true while any editor inside the scope holds focus, matching the upstream `procFilterInput.activeFocus` pattern) plus focus-clearing on background/tab clicks so the catcher can never stay stuck blocked.

- **Where:** `SettingsPopup.qml:42` (`blocked: settingsContentScope.activeFocusItem !== null`).
- **What:** `FocusScope` has no `activeFocusItem` property (that property is on
  `Window`/`Popup`, not on `Item`/`FocusScope`). Reading it yields `undefined`,
  so `undefined !== null` is always `true`, and there is no dependency to
  re-evaluate the binding. `PanelKeyCatcher.blocked` is therefore permanently
  `true`: `onCloseRequested` never fires, Escape is dead in Settings, and every
  catcher shortcut is disabled. Confirmed with a PyQt6/QML probe under offscreen:
  `scope.activeFocusItem === undefined`, `scope.activeFocus === false`,
  `blockedProbe === true`.
- **Why it matters:** Regression of Round-1 item #4; Escape/close and panel keys
  are completely inert in the settings popup.
- **Suggested direction:** Use `settingsContentScope.activeFocus` (true while a
  descendant in the scope has focus, false otherwise). Be aware: (a) a focused
  TextField keeps `activeFocus` true until focus moves elsewhere, and the
  tab/checkbox MouseAreas do not take focus, so after editing a field the catcher
  can stay blocked until another focusable item is clicked or the tab is hidden
  — consider clearing focus (`forceActiveFocus()` on the catcher / panel) when a
  field's `onEditingFinished`/`activeFocusChanged` loses editing, or when switching
  tabs; (b) dropdown popups (`optionList` in the overlay) are outside the scope
  and have their own `Keys.onPressed` handlers. Alternative: check
  `Window.activeFocusItem` against a helper that walks up the item tree to see
  whether it is a descendant of `settingsContentScope`.
- **Verify (minimum):** Open Settings → press Escape → settings closes. Focus a
  TextField → type `j`, `k`, space, Backspace → text edits normally, then click
  a non-editor area/close button → Escape works again. Switch tabs while a field
  is focused → keys still work.

## R2-S2 — High (visible malfunction)

### R2-2. ✅ CASE fans/pumps are permanently red without a manual range
> ✅ **DONE 2026-12-20** — `rangeStyle()` no longer falls back to a `{0,1}` window: with no saved range AND no `defLo/defHi` (the six fan/pump sites) it returns the element's identity colour (`hexColor(base)`); temp elements keep their default-window fade and manual ranges fade as before. Fan blades/captions and pump-RPM readouts stay green/blade/label until a Ranges-tab range is set. Deployed with Tier B; shell restarted clean (log v4hlg2adqt, PID 1001983, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier B".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed — `rangeStyle()` (CaseDiagram l.119–142) falls back to a `{0, 1}` window for the six fan/pump call sites that pass no `defLo/defHi`, so any RPM ≥ 1 fades fully to `palGraphHot` (red) with no manual range. Introduced by the Ranges-tab integration (rangeStyle is new in the working tree), not by #14 itself. Fix: when there is no manual range AND no default window, return the element's fallback (identity) colour; temp elements keep their default-window fade; manual ranges still fade as now.

- **Where:** `CaseDiagram.qml:568, 573–574, 585, 716–718`; `rangeStyle()` at
  `CaseDiagram.qml:119–142`.
- **What:** After the #14 fix, `rangeStyle()` no longer returns early when
  `rangeOf(key)` is null; callers that omit `defLo`/`defHi` fall back to
  `out = { lo: 0, hi: 1 }`. `fadeColor(base, value, {min:0,max:1})` maps any fan
  or pump RPM > 1 to fraction 1 → `palGraphHot` (red). Fan captions, fan blades
  and pump-RPM readouts are therefore always red whenever the bound sensor
  exists and no manual range is set, discarding the intended `fanGreen` /
  `fanBlade` / `label` colours (and contradicting the blade comment at l.571–572).
- **Suggested direction:** Pass the same fallback windows `rangeSpin()` already
  uses: `0, 2500` for `aq-fan-1`/`aq-fan-3` (rad fans, blade colours, captions),
  `1800, 4000` for `aq-fan-2`/`aq-fan-4` (pump RPM text).
- **Verify:** With no manual range set, CASE tab shows fans/pumps in their
  identity colours (green/blade/label colours), not red. Set a manual range →
  fade works as before.

### R2-3. ✅ A renamed section title deletes itself when the field loses focus unchanged
> ✅ **DONE 2026-12-20** — new `defaultSectionTitle(name)` (built-in default, AI tracks agent mode); `setSectionName` compares against it instead of `sectionTitle()` (which returned the stored override). Blurring an unchanged renamed field no longer deletes the rename; typing the default still clears it. Deployed; shell restarted clean (log 1h6lxj9dqt, PID 988165, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier A".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed — `setSectionName` compares against `sectionTitle()`, which returns the saved override, so blurring an unchanged renamed field deletes the override and reverts to the default title. Fix: compare against the built-in default title (including the AI dynamic default); no-op when the text equals the saved override.

- **Where:** `Panel.qml:623–629` (`setSectionName`), with `sectionTitle()` at
  `Panel.qml:618–622`; caller `SettingsPopup.qml` section-name field
  `onEditingFinished`.
- **What:** `if (!clean || clean === root.sectionTitle(name)) delete m[name]`.
  `sectionTitle(name)` returns the stored override when one exists. Clicking into
  an already-renamed section's field and clicking out re-submits the same custom
  text, it matches the override, and the override is deleted — the title reverts
  to the default.
- **Suggested direction:** Compare against the built-in default title instead of
  the resolved one, e.g. `defaultSectionTitles[name] || name`, plus the dynamic
  AI default (`aiMode() === "local" ? "LOCAL AI" : "AI AGENTS"` for `"AI"`). Or
  short-circuit when `clean === root.sectionNames[name]`. `setName()` and
  `setBarName()` already compare against their default-name helpers and are fine.
- **Verify:** Rename a section → click in the field, click out without typing →
  name stays. Type the default name → override removed.

### R2-4. ✅ "Reset ranges" does not clear `autoRanges`
> ✅ **DONE 2026-12-20** — `resetSensorRanges()` now persists `{ sensorRanges: {}, autoRanges: [] }` — Reset clears the Auto ticks and stops the tracker from ratcheting maxima afterwards. Deployed; shell restarted clean (log 1h6lxj9dqt, PID 988165, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier A".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed — `resetSensorRanges` persists only `{sensorRanges: {}}`; `autoRanges` survives, so the Auto ticks stay on and the tracker keeps ratcheting maxima after Reset. Fix: clear `autoRanges` to `[]` in the same persist.

- **Where:** `Panel.qml:1075` (`resetSensorRanges()`), button
  `SettingsPopup.qml:1008–1012`.
- **What:** `resetSensorRanges()` persists only `{ sensorRanges: {} }`. Sensors
  with the Auto tick keep their `autoRanges` entry, so `rangeOf()` keeps
  returning the session peak and the Ranges fields/graphs do not go back to the
  default scale; the tick stays on. `clearSensorRange()` (Panel.qml:987–997)
  removes the key from `autoRanges`, but reset does not.
- **Suggested direction:** Persist `{ sensorRanges: {}, autoRanges: [] }` (or
  whichever reset semantics are intended — at minimum clear Auto so the button
  matches its "reset to default" tooltip). Keep `resetSensorColors()` as is.
- **Verify:** Tick Auto on a sensor, note the peak max, click Reset ranges →
  field clears, Auto tick off, `autoRanges` empty.

### R2-5. ✅ Edited range fields stay stale after Reset and can re-save the old range
> ✅ **DONE 2026-12-20** — each range row has a `Connections` on the host's `paintRevisionChanged` that rewrites Min/Max text from the saved range (typing destroys the one-way `text:` bindings, and the Repeater never rebuilds). After Reset the fields show empty (placeholders show defaults) and a later blur cannot re-save the old range. Deployed; shell restarted clean (log 1h6lxj9dqt, PID 988165, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier A".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed — range Min/Max fields are one-way `text:` bindings destroyed by typing; the Ranges Repeater is not rebuilt on Reset, so edited fields keep stale text and blurring re-saves it (the R2-6 guard change would make this worse). Fix: refresh field text on reset (revision-driven) and don't re-save stale text; pairs with R2-4/R2-6.

- **Where:** `SettingsPopup.qml:1194` (`rangeMinF.text`), `1225`
  (`rangeMaxF.text`), reset button `1008–1012`; Min/Max fallback parsing at
  `1214` and `1242`.
- **What:** The fields use one-way `text:` bindings destroyed as soon as the
  user types. `resetSensorRanges()` changes host state, but the Ranges Repeater
  is not rebuilt (rangesGroups signature depends only on keys), so an
  already-edited field keeps its old text. On the next focus loss,
  `onEditingFinished` treats that stale text as a real edit (`v !== curMin`) and
  calls `setSensorRange()` again; if the sibling field was also edited, the
  Min/Max fallback parses the stale sibling text and re-applies the old bound.
  This is Round-1 item #25's reset case (marked partial).
- **Suggested direction:** Refresh the field text from host state when settings
  are reset or changed externally (e.g. a revision counter on the popup/settings
  that the fields watch, or imperative `text = ...` in reset handlers), or avoid
  destroying bindings (use `Binding`/explicit sync on host state changes). Same
  class applies to other edited settings fields (refreshRate/graphRange/alert
  fields) after external settings changes.
- **Verify:** Edit Min/Max, click Reset ranges → fields show empty (placeholders
  show defaults); clicking away does not re-save the old range.

### R2-6. ✅ An explicit Max equal to the default max is silently not saved (blocks arming alerts at the default max)
> ✅ **DONE 2026-12-20** — Min/Max save guards now suppress only when a SAVED range already holds that value (`!(cur !== null && v === cur.min/max)`), instead of comparing against the default. Typing Max == default max now saves an explicit range, which is what arms the alert at the default max (per #11). Deployed; shell restarted clean (log 1h6lxj9dqt, PID 988165, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier A".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed — `rangeMaxF` guard `v !== curMax` (curMax = default max when nothing is saved) suppresses saving Max == default; after #11 (alerts arm only from an explicit saved max) this blocks arming an alert at the default max. Fix: suppress only when a saved range already holds that value; same treatment for the Min handler.

- **Where:** `SettingsPopup.qml:1236–1237` (`rangeMaxF.onEditingFinished`);
  alert threshold read at `Panel.qml:1618–1619`.
- **What:** With no saved range (`cur === null`), `curMax` is taken from
  `host.defaultRangeOf(key).max` (100 for temperature sensors) and the guard
  `if (!isNaN(v) && v !== curMax)` suppresses the save. Typing `100` into a
  CPU/GPU temp Max saves nothing. Since temperature alerts arm only from an
  explicit `sensorRanges[key].max` (and never from defaults/auto peaks), the user
  cannot arm an alert at the default/placeholder maximum.
- **Suggested direction:** Only suppress when a *saved* range already has that
  value: e.g. `if (!isNaN(v) && !(cur !== null && v === curMax))` — or just save
  whenever the text differs from what the field currently displays and is a
  valid number. Check the Min handler (`v !== curMin`) for the same issue if min
  0 should create a saved range.
- **Verify:** With no range on CPU temp, type `100` in Max → `sensorRanges[key]`
  saved `{min: 0, max: 100}`, alert fires above 100 (with hysteresis).

### R2-7. ✅ Ranges-tab row labels go stale after a rename
> ✅ **DONE 2026-12-20** — `noteRangesGroups()` signature now includes each sensor's rendered `short` (renames applied by `noteRangesSensors`), so a Window-tab rename rebuilds the Ranges rows once instead of leaving stale labels. Rebinds/section moves already worked; renames now too. Deployed; shell restarted clean (log 33tlpbadqt, PID 1017471, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier C".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed — `noteRangesGroups`' signature uses section names + sensor keys but not the per-sensor `windowNames` overrides that `noteRangesSensors` tracks via `nameSig`, so Ranges-tab rows/headers go stale after a rename until the next structural change. Fix: include the rename signature in the groups cache key.

- **Where:** `Panel.qml:290–299` (`noteRangesGroups` signature) vs
  `Panel.qml:311–339` (`noteRangesSensors` with `nameSig`); rendered at
  `SettingsPopup.qml:1180` (`modelData.short || modelData.name`).
- **What:** The `noteRangesGroups()` signature contains only section names and
  sensor keys. `noteRangesSensors()` rebuilds `rangesSensors` when
  `windowNames`/catalog names change (new `short`), but `noteRangesGroups()` then
  computes the same key/section signature and returns early, keeping the old
  sensor objects in `rangesGroups`. The Ranges row keeps the pre-rename label
  until a key/section change happens. Contradicts the comment at l.289 ("a real
  rebinding / section move / rename changes it").
- **Suggested direction:** Include each sensor's rendered `short`/`name` (and
  anything else displayed in the row, e.g. default max if shown in placeholder)
  in the signature, or update the existing group objects' sensor entries when
  `rangesSensors` changes. Alternatively, render the row label from a host lookup
  (`host.rangesLabel(modelData.key)`) instead of the cached object.
- **Verify:** Rename a Ranges-listed target in the Window tab, close/reopen
  Settings after one sample → Ranges row shows the new name.

### R2-8. ✅ RAM temp/PSI availability and column width still keyed to raw sampler fields
> ✅ **DONE 2026-12-20** — `ramTempPresent()`/`ramPsiPresent()` are bound-aware: they check the bound target's sensor value first (falling back to the raw DIMM field when nothing is bound), so a rebound ram-temp/ram-psi shows its column on machines without the raw reading, and the Settings `ramSidePsi` toggle follows. New `ramSecondColVisible()` drives the used-column width from the actually-visible second column, so hiding both gives the used readout the full row instead of an empty half. Deployed; shell restarted clean (log 33tlpbadqt, PID 1017471, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier C".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed — `ramTempPresent()`/`ramPsiPresent()` (l.1261–1268) read the raw `ram_temp_c`/`psi_some` fields regardless of bindings, and the shared column width (l.3076) + DIMM readout (l.3105) are gated on them; rebinding or hiding a target doesn't reclaim the column. Fix: bound-aware presence checks (same resolution the graphs use).

- **Where:** `Panel.qml:1261–1276` (`ramTempPresent`, `ramPsiPresent`,
  `showRamPsi`), used at `3076` (used-column width), `3105` (temp column visible),
  `3134` (PSI column visible); `SettingsPopup.qml:277` (`ramSidePsi` toggle
  visibility).
- **What:** `ramTempPresent()` / `ramPsiPresent()` inspect
  `metrics.ram.ram_temp_c` / `psi_some`. If `ram-temp`/`ram-psi` is rebound to a
  real sensor on a machine without the raw DIMM-temp/PSI reading (or the raw
  reading is null), the column stays hidden even though `boundKey()`/`targetText()`
  would work, and the `ramSidePsi` toggle disappears. Also, when the temp/PSI
  column is hidden by `windowTargetVisible`, the used column stays half-width
  (`(ramTempPresent() || ramPsiPresent()) ? half : full`), leaving an empty half.
- **Suggested direction:** Base presence on the bound target's sensor (e.g.
  `boundKey("ram-temp")`/`sensorByKey` value non-null) or on
  `windowTargetVisible(target)` alone, and compute the used-column width from the
  *actually visible* second column (`showRamPsi() ? ... : tempVisible ? ... : full`).
- **Verify:** Hide `ram-psi` with `ramSidePsi` on → temp column shows and used
  column takes full width; rebind `ram-temp` to another sensor on a machine with
  no raw reading → column appears.

### R2-9. ✅ RAM/VRAM "used" readouts still read raw sampler fields (Round-1 #9 incomplete)
> ✅ **DONE 2026-12-20** — both readouts follow the bound target: percent via `targetFrac`, used/total text via `targetText` of the bound sensor (the native ram.used/vram.used sensors' text is already "usedG/totalG", so native look is unchanged apart from the G on both figures). VRAM's percent no longer computed from raw fields that could disagree with the bound statColor/graph. Deployed; shell restarted clean (log 33tlpbadqt, PID 1017471, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier C".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed — the RAM/VRAM used readouts (l.3084 and the VRAM card) mix a bound-aware `targetFrac` percentage with raw `used_gib`/`total_gib` figures, so a rebound target shows its percent over the wrong GiB numbers. Fix: readouts follow the bound target; GiB figures shown only for the native sensor.

- **Where:** `Panel.qml:3083–3084` (RAM used text), `Panel.qml:3430–3431`
  (VRAM used text).
- **What:** The GiB part still uses `metrics.ram.used_gib/total_gib` and
  `metrics.vram.used_gib/total_gib`; VRAM even computes its percentage from the
  raw fields while `statColor` uses the bound sensor. Rebinding `ram-used` or
  `vram-used` makes the readout disagree with the graph, colour and UsageBar.
- **Suggested direction:** Read the bound sensor's value/text (`targetText` /
  `sensorByKey(boundKey(...))`) for the whole readout, with the percent computed
  from `targetFrac` (see R2-10) and the used/total GiB text from the bound
  sensor's `text` (the sampler's `ram.used`/`vram.used` sensor text is
  `used/totalG`). Fall back to the raw fields only when no bound sensor exists.
- **Verify:** Rebind `ram-used` to another numeric sensor → RAM readout matches
  that sensor's text/graph/colour.

### R2-10. ✅ `targetFrac()` / `statColor(..., pct=true)` break for percent/temp sensors
> ✅ **DONE 2026-12-20** — new `fracOf(s)`: sampler frac when set, else value/100 for percent-kind sensors, else value/max, clamped 0..1 (null when no usable value). `sensorFrac` uses it (rebound ram-used/disk targets no longer read a flat 0%), and `statColor`'s pct branch uses it too, so the colour fade works for rebound percent/temp sensors. The '100% red' half of the item did not reproduce (statColor returns base for null frac) — no change needed there. Deployed; shell restarted clean (log 33tlpbadqt, PID 1017471, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier C".
> **TRIAGE 2026-12-20 — PARTIAL REAL — S3:** The 0% part is real — `sensorFrac()` forces 0 for non-percent sensors, so a rebound non-percent target reads 0%. The '100% red' part does not reproduce: `statColor`'s pct branch yields `null` for a null frac and `fadeColor` returns the base colour (the RAM bar uses `levelColor(0)` = green). Fix: show the bound sensor's value for non-percent targets instead of forcing 0%.

- **Where:** `Panel.qml:201` (`sensorFrac` returns 0 when `frac` is null),
  `Panel.qml:1100–1111` (`statColor` pct branch returns null when `frac` null),
  callers `3084`, `4802`, `4838`.
- **What:** `sensorFrac()` only reads `s.frac`, which is set by the sampler for
  memory sensors and disk-used sensors, not for percent/temp/rate/fan sensors
  (their value is already the percent/reading). If the user rebinds `ram-used` or
  a disk `:used` target to `cpu.usage`/`gpu.busy`/`ram.psi` (offered in the
  binding dropdown), the graph plots real 0–100 values but the text shows `0%`,
  the UsageBar is empty, and the colour fade is disabled. For a temp/rate sensor
  used in a pct context, `frac` is also null.
- **Suggested direction:** In `sensorFrac`/`targetFrac`/`statColor(pct)`, fall
  back to `value / 100` (or `value / max`) when `frac` is null and the sensor
  kind/value is numeric, clamped to 0..1. Decide what "used %" means for
  non-memory sensors (probably `value` when kind is `percent`, else `value/max`).
- **Verify:** Rebind `ram-used` to `cpu.usage` → readout shows the usage %,
  UsageBar fills, colour fades, graph matches.

## R2-S3 — Medium (edge cases, inconsistencies)

### R2-11. ✅ Alert threshold disagrees with Auto range
> ✅ **DONE 2026-12-20** — user picked option (b): `setAutoRange(on)` now clears the sensor's saved range when Auto is ticked, so the fields and the tracker agree (a saved range without a max can't be stored, so the whole range resets to defaults). Unticking Auto still commits the session peak as the saved max, which then arms the alert. Deployed with Tier B; shell restarted clean (log v4hlg2adqt, PID 1001983, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier B".
> **TRIAGE 2026-12-20 — REAL — S3, design decision:** Deliberate #11 behaviour (Auto-range maxima are excluded from alerts so a tracking max can't silently re-arm one), but the visible Max field that Auto chases implies the alarm limit. Options: (a) leave as-is and document, (b) clear the saved max when Auto is toggled on so the fields agree, (c) hint in the UI. User to pick.

- **Where:** `Panel.qml:1618–1619` with `rangeOf()` `925–936` and
  `setAutoRange()` `999–1018`.
- **What:** `setAutoRange(true)` does not remove an existing `sensorRanges[key]`.
  With Auto on, `rangeOf()` returns the session peak (used by the Ranges tab,
  colour fade and graph scale) while `checkAlerts()` reads the old saved
  `sensorRanges[key].max` as the alarm limit. Conversely, an auto-only row (no
  saved max) shows a numeric session-peak max in the field but alerts with
  threshold 0 (never). The comment says "explicit saved max only" (intentional
  to avoid repeat alerts), but the visible Max field and the alarm limit can
  disagree.
- **Suggested direction:** Either display/communicate that Auto disables the
  alarm threshold (e.g. placeholder/tooltip) and clear the saved max when
  toggling Auto on, or keep the two consistent by using a separate persisted
  alarm threshold. At minimum, avoid showing a numeric Max field that looks like
  an alarm limit when Auto is on.
- **Verify:** Enable Auto on CPU temp → Ranges field shows peak; alerts behave as
  documented/tooltipped; toggling Auto off commits the peak and the alert uses it.

### R2-12. ✅ `sendAlert()` reuses one `Process` with no busy guard
> ✅ **DONE 2026-12-20** — alerts now queue: `sendAlert()` appends to `alertQueue` and `flushAlerts()` runs one notification at a time, draining the rest on `alertProc.onExited`. Two sources crossing threshold in one sample (e.g. temp + disk/RAM) can no longer overwrite each other's command. Deployed with Tier D; shell restarted clean (log 8zxlgfadqt, PID 1023812, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier D".
> **TRIAGE 2026-12-20 — REAL — S3:** Confirmed — `sendAlert` reuses one `Process` (`running = true` with no busy guard) from three call sites (temp, disk, RAM); two alerts in one sample silently drop the second. Fix: busy guard (skip while running) or a small queue.

- **Where:** `Panel.qml:1645–1648`; called in the temperature loop at `1624` and
  again at `1634`/`1640`.
- **What:** If two sources cross threshold in the same sample (e.g. temp + RAM,
  two Aquaero channels, or both on the first sample), the second `sendAlert()`
  overwrites `alertProc.command` and sets `running = true` while the first
  `notify-send` is still running. **Confirmed** against the installed Quickshell
  `quickshell-io.qmltypes`: `Process.command`/`running` are plain writable
  properties with no queueing API, so the first command is replaced and its
  notification is lost (not merely delayed).
- **Suggested direction:** Queue alerts (array + flush on `onExited`, or a small
  Timer/process pool), or skip while `alertProc.running` and keep the latch for
  the skipped alert so it retries next tick.
- **Verify:** Trigger two alert sources in the same sample (or stub
  `notify-send` slow) → both notifications appear.

### R2-13. ✅ `live.temp_c` dereferenced without null guard in disk cards
> ✅ **DONE 2026-12-20** — the disk card's temp text and colour are guarded with `live &&`/`live ?` (visible: alone doesn't stop bindings evaluating). An unplugged disk no longer throws a TypeError per disk per sample. Deployed with Tier D; shell restarted clean (log 8zxlgfadqt, PID 1023812, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier D".
> **TRIAGE 2026-12-20 — REAL — S3:** Confirmed — disk-card `text:`/`color:` bindings dereference `live.temp_c` unguarded; `visible:` is guarded but bindings still evaluate, so a disappearing disk sensor raises a TypeError. Fix: null-guard both bindings.

- **Where:** `Panel.qml:4731` (`property var live: root.diskRowFor(...)`),
  `4810–4814` (`text: " - " + live.temp_c + "°C"`,
  `color: root.fadeColor(..., live.temp_c, ...)`).
- **What:** `visible: live && live.temp_c !== null` only controls visibility; the
  `text` and `color` bindings still evaluate `live.temp_c` unconditionally. When
  a mount disappears (USB unplug), `metrics` is reassigned before
  `refreshDiskRows()` removes the delegate, so `diskRowFor()` returns null and
  the bindings throw `TypeError: Cannot read property 'temp_c' of null` (one per
  vanished disk).
- **Suggested direction:** Guard the bindings: `text: (live && live.temp_c !== null) ? ... : ""`,
  `color: live ? root.fadeColor(..., live.temp_c, ...) : ...`, or make `live`
  fall back to a safe object with `temp_c: null`.
- **Verify:** Unplug/remove a monitored disk while the Disk section is visible →
  no TypeError in the shell log, card disappears cleanly.

### R2-14. Backup restore overwrites all live settings when one key is missing
> **⚠️ ROUND-3 CORRECTION 2026-12-20 — the triage below was WRONG; the defect is live.** The
> "N/A" verdict described the trigger guards, not the overwrite scope. The copy-all
> `restore` loop is real (verified in the current code, see Round-3 item R3-1); fix is
> still needed.

- **Where:** `Panel.qml:1965–1971` (`onSettingsCmd` load path); comment at
  `1904–1905`.
- **What:** The guard checks whether *any* backup key is absent from
  `root.settings`, then builds `restore` from the entire backup doc and calls
  `persistSettings(restore)`, writing every key. A shell update that drops one key
  rolls back every other setting changed since the last backup write, contrary to
  the comment "if the live entry is missing keys the backup has, they are written
  back".
- **Suggested direction:** Copy only the keys not present in `cur`
  (`for (var k in doc) if (!(k in cur)) restore[k] = doc[k]`), and only call
  `persistSettings` if `restore` is non-empty.
- **Verify:** Simulate a live settings object missing one key while another key
  differs from backup → only the missing key is restored.

## R2-S4 — Low / polish / docs

### R2-15. ✅ `autoRanges` / `gradualColorOff` are not normalized with `arrayFrom()`
> ✅ **DONE 2026-12-20** — both settings properties now wrap `setting(...)` in `arrayFrom(...)`, so container-backed shell.json values become real JS arrays and the setters' `indexOf`/`slice` paths work. Same pattern as the #13 fix. Deployed with Tier D; shell restarted clean (log 8zxlgfadqt, PID 1023812, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier D".
> **TRIAGE 2026-12-20 — REAL — S4:** Confirmed — `autoRanges` (l.919) and `gradualColorOff` (l.980) read `setting()` directly while the other six array settings go through `arrayFrom()`; a container-backed array from a shell reload would break `indexOf`/`slice` in the toggles. Fix: wrap both in `arrayFrom()`.

- **Where:** `Panel.qml:919` (`gradualColorOff`), `980` (`autoRanges`), and
  users `967–973`, `999–1018`.
- **What:** Other `string[]` settings use `arrayFrom()` because shell.json arrays
  can arrive as container objects that fail `Array.isArray`/method checks (see
  the comment at Panel.qml:145–146). `gradualOff()`/`autoOn()` rely on
  `arr.indexOf`, and the setters call `.slice()`; after a shell reload the
  toggles can silently evaluate false or throw on click.
- **Suggested direction:** `readonly property var gradualColorOff: arrayFrom(setting("gradualColorOff", []))`
  and same for `autoRanges` (and use `arrayFrom` inside setters before
  `slice()`/`indexOf`).
- **Verify:** Simulate a non-array-backed settings container after reload →
  toggles still read/write without throwing.

### R2-16. ✅ Manifest still stale in places
> ✅ **DONE 2026-12-20** — the three stale "Edit via the Other settings tab." descriptions now say "Edit via the Window tab." (matching the #30 wording), and `procSortKey`'s description lists `io_bps` (a clickable sort header the sampler provides). Deployed with Tier D; shell restarted clean (log 8zxlgfadqt, PID 1023812, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier D".
> **TRIAGE 2026-12-20 — REAL — S4:** Confirmed — three more stale 'Edit via the Other settings tab.' descriptions (l.138 procsInMain, l.145 aiAgent, l.185 graphRedline; the #30 pass fixed two and missed these), and `procSortKey`'s description omits `io_bps`, which is a clickable header (Panel l.3729). Fix: update all four descriptions.

- **Where:** `manifest.json:138` (`procsInMain`), `145` (`aiAgent`), `185`
  (`graphRedline`) still end with "Edit via the Other settings tab." (tab merged
  into Window); `manifest.json:172` (`procSortKey` description) lists sortable
  columns but omits `io_bps`, which is a clickable header at `Panel.qml:3729`.
- **Suggested direction:** Update the three descriptions to the current tab
  names, add `io_bps` to `procSortKey`'s description.
- **Verify:** `python3 -c "import json; json.load(open('manifest.json'))"`; grep
  for "Other settings tab" returns nothing.

### R2-17. ✅ CaseDiagram uses different default fade windows for the same sensor
> ✅ **DONE 2026-12-20** — user approved harmonisation: CPU/GPU thermometers 0–90 → 30–90 (their block's die window), TOP RAD margin 0–50 → 30–40 (GPU loop band), BOT RAD margin 0–50 → 20–40 (CPU loop band). Only the no-saved-range defaults change; Ranges-tab ranges still win everywhere, and thermometer fill levels now scale with the same window as their block/loop. Deployed with Tier B; shell restarted clean (log v4hlg2adqt, PID 1001983, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier B".
> **TRIAGE 2026-12-20 — REAL — S4, design decision:** Confirmed — same sensor fades over different windows in different elements (CPU block 30,90 vs thermometer 0,90; loops 20–40/30–40 vs margin thermometers 0–50). Per-element heat scales may be intentional, but the intra-sensor mismatch looks accidental. Proposed fix: harmonise each thermometer with its block's window and the margin thermometers with their loop bands; user to confirm.

- **Where:** `CaseDiagram.qml:597` (CPU block outline `30, 90`) vs `685` (CPU
  thermometer `0, 90`); GPU block vs thermometer likewise; loops vs margin
  thermometers (`20–40`/`30–40` vs `0–50`).
- **What:** Without a manual range, `rangeStyle()` fades over each call's
  `defLo/defHi` window, so the block outline and the adjacent thermometer for the
  same CPU/GPU reading render different colours at e.g. 70 °C, and neither
  matches Panel's `statColor()` default window (`defaultRangeOf`, i.e. 0–100 for
  temps). Could be partly intentional per-element heat scales, but the
  intra-sensor mismatch looks accidental.
- **Suggested direction:** Pick one default window per target/sensor and use it
  in every `rangeStyle()` call for that target (or pass the panel's
  `defaultRangeOf(key)` window when no manual range is set).
- **Verify:** No manual ranges → CPU block outline and CPU thermometer show the
  same colour at the same temperature; likewise loops/margin thermometers.

### R2-18. ✅ `docs/MAP.md:14` CaseDiagram documentation stale
> ✅ **DONE 2026-12-20** — "760×600" → "760×616" to match `logicalWidth`/`logicalHeight` (the `var L` location note was already corrected in Tier 6; `var L` is still inside `onPaint` at ~line 258). Repo-only doc, not deployed. Deployed with Tier B; shell restarted clean (log v4hlg2adqt, PID 1001983, 0 errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier B".
> **TRIAGE 2026-12-20 — REAL — S4:** Confirmed — MAP.md:14 still says '760×600 logical space' (actual `logicalWidth: 760`, `logicalHeight: 616`, CaseDiagram l.207–208) and 'change `LAYOUT`' (the block is now `var L` inside `onPaint`) — the #32 pass updated only half of that row. Fix: complete the row.

- **What:** Says "760×600 logical space" and "change `LAYOUT`"; actual is
  `logicalWidth: 760`, `logicalHeight: 616` (`CaseDiagram.qml:207–208`) and the
  layout block is `var L` inside `onPaint` (l.250).
- **Suggested direction:** Update the row to 760×616 and `var L` in `onPaint`.

### R2-19. ✅ Stale comments / dead code in fixed areas
> ✅ **DONE 2026-12-20** — comments corrected: the header's ring-buffer note (buffers are canvas-width sized, up to 400 points, not "fixed 60"), the alert-threshold comments now state the #11 rule (saved max only, auto peaks excluded, no explicit max → no alert) in all three places, and the selection-band note says Style.space(16)/Style.space(4) instead of "16px rows at 6px pitch". Dead code removed: the never-read `fixedScale` property on the four fixed-scale canvases and the unused `coreFrac()`. Deployed with Tier D; shell restarted clean (log 8zxlgfadqt, PID 1023812, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R2 Tier D".
> **TRIAGE 2026-12-20 — REAL — S4:** All five verified — selection-band comment says '16px rows at 6px pitch' but geometry is `Style.space(16)` rows at `Style.space(4)` pitch (l.4317–4321); 'fixed 60 points' comment vs `graphPoints()` sizing per canvas width up to 400 (l.1239–1243); alert comment omits #11's auto-range exclusion; `fixedScale` set on four canvases and never read; `coreFrac()` never called. Fix: comments + dead-code removal, no behaviour changes.

- `Panel.qml:4307–4308` still documents the selection band as "16px rows at 6px
  pitch" while hit-test and band now use `Style.space(4)` pitch.
- `Panel.qml:16–18` still says each buffer holds a "fixed 60 points" although
  buffers are sized per canvas width up to 400 (`graphPoints`, 1239–1243).
- `Panel.qml:85–89` says alerts use "the max of its bound sensor's range" though
  auto-range maxima are now excluded.
- `fixedScale` is set on four canvases (`2581, 3127, 3350, 3478`) and never read
  in `paintGraph`.
- `coreFrac()` (`1697–1700`) is unused after switching per-core colours to
  `coreStatColor()`.
- **Suggested direction:** Fix the comments / remove dead properties when
  touching those areas (don't make behavior changes here).

### R2-20. Known residual (not new): sampler runtime still occasionally exceeds refresh
> **TRIAGE 2026-12-20 — NO ACTION:** Known residual, already documented; the measured-cadence fix was declined by the user on 2026-12-20 and this item says leave as-is. No change.

- Five consecutive live runs of `bin/omasysinfo`: 1.94 s, 0.98 s, 0.99 s,
  1.99 s, 0.98 s (bimodal Aquaero I2C hardware latency). At the default 2 s
  refresh an occasional tick is still dropped and the graph cadence can drift;
  the measured-cadence fix for `fullSamples` was explicitly declined by the user
  on 2026-12-20. Leave as-is unless asked; stderr is now clean (RSMI banner
  suppressed) and output is valid JSON (124 sensors, 6 disks, 491 procs).

---

# Round 3 — re-review of the R2 fixes (2026-12-20)

Snapshot: `Panel.qml` 5,641 lines, `SettingsPopup.qml` 1,343 lines,
`CaseDiagram.qml` 754 lines. `py_compile` OK, sampler tests 3/3, `qmllint`
0 errors on all five QML files, manifest valid (31 schema keys, no stale
"Other settings tab" text), sampler runtime 0.98–1.99 s, stderr empty.

**Verdict:** all R2 fixes (R2-1 through R2-19 as implemented) are present and
correct — including the Escape fallback/double-close propagation analysis, the
paintRevision field-refresh reachability, the alert queue, the CASE identity
fallback and harmonised windows, and the brighter inactive tab labels. The
items below are the leftovers: one wrong triage (now live), one incomplete fix,
and several low-impact edges.

## R3-1 (S2) ✅ — R2-14 is still live: backup restore overwrites all live settings when one key is missing
> ✅ **DONE 2026-12-20** — Backup restore now copies ONLY the keys the live entry is missing (onSettingsCmd), so one dropped key no longer rolls every diverged setting back to the backup. Empty-restore case unchanged (whole entry missing = full recovery). Deployed; shell restarted clean (log atmmy2cdqt, PID 1055998, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R3".
> **TRIAGE 2026-12-20 — REAL — S2:** Confirmed against current code — `onSettingsCmd` (l.2033–2035) copies the ENTIRE backup doc into `restore` once any key is missing, then `persistSettings(restore)` writes every key. The R2-14 N/A verdict was wrong (guards stop pointless restores, not the overwrite scope); the correction note above stands. Fix: copy only keys absent from `cur`, skip the persist when nothing to restore.

- **Where:** `Panel.qml:2026–2035` (`onSettingsCmd` load path).
- **What:** When *any* backup key is absent from live settings, `restore` copies
  the **entire** backup doc (`for (var k2 in doc) restore[k2] = doc[k2]`) and
  `persistSettings(restore)` writes every key. A shell update that drops one key
  still rolls back all other settings changed since the last backup write, which
  contradicts the comment at `Panel.qml:1966–1967` ("if the live entry is missing
  keys the backup has, they are written back"). The R2 triage of this item was
  N/A for the wrong reason (it described the trigger guards, not the copy scope);
  the triage note in this file has been corrected above.
- **Suggested direction:** Copy only missing keys:
  `for (var k2 in doc) if (!(k2 in cur)) restore[k2] = doc[k2]`, and skip
  `persistSettings` when `restore` is empty.
- **Verify:** With a backup containing a key absent from live settings and
  another key deliberately different from the backup → only the missing key is
  restored; the differing key survives.

## R3-2 (S3) ✅ — `fracOf()` residual: non-percent sensors still read 0% (R2-10 incomplete)
> ✅ **DONE 2026-12-20** — Readouts no longer invent a 0%: usedReadout/usedChip show the used percent (+ sensor text) when the bound sensor carries a usage fraction, else the sensor's own text; statColor fades temp/fan/power/clock bindings by their position in the effective range instead of staying flat. RAM, VRAM and disk chips all routed through the helpers. Deployed; shell restarted clean (log atmmy2cdqt, PID 1055998, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R3".
> **TRIAGE 2026-12-20 — REAL — S3 (display-only):** Confirmed — temp/fan/power/clock sensors carry `max: 0` and no sampler `frac`, so `fracOf` returns null and a pct-context target rebound to one reads a flat 0% (colour/graph still work via `rangeOf`/`defaultRangeOf`). Two candidate fixes — (a) show the bound sensor's `text` instead of a percent, (b) fall back to position-in-effective-range `(value-lo)/(hi-lo)` so the readout stays a percent and the UsageBar fills. NEEDS USER DECISION.

- **Where:** `Panel.qml:205–213` (`fracOf`/`sensorFrac`), callers `3154`, `3502`,
  `4873`.
- **What:** Temp/fan/power/clock sensors have `max: 0` and no sampler `frac`
  (only percent and memory/disk-used sensors carry one). Rebinding
  `ram-used`/`vram-used`/a disk `:used` target to a temp/fan/power/clock sensor
  still yields `null` → `sensorFrac` returns 0: the readout shows a flat "0%"
  next to the sensor's real text and the UsageBar stays empty. Colour and graph
  still work (`rangeOf`/`defaultRangeOf` provide a window), so it is
  display-only, but the R2-10 triage itself said non-percent targets should show
  the bound sensor's value.
- **Suggested direction:** For a pct-context target bound to a sensor with no
  `frac` and no usable `max`, either show the sensor's `text` (not a percent) or
  fall back to `fadeColor`-style position using the effective range
  (`(value - lo) / (hi - lo)` over `rangeOf(key) || defaultRangeOf(key)`).
- **Verify:** Rebind `ram-used` to a temp or power sensor → readout shows the
  sensor's value/level, not 0%, and the UsageBar fills.

## R3-3 (S3) ✅ — Alert-queue same-tick ordering is unproven
> ✅ **DONE 2026-12-20** — flushAlerts() gates on a synchronous alertBusy flag (set before the command assignment, cleared in alertProc.onExited) instead of reading alertProc.running back, so a deferred process start can't let a second same-sample alert overwrite the first. Deployed; shell restarted clean (log atmmy2cdqt, PID 1055998, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R3".
> **TRIAGE 2026-12-20 — REAL (risk) — S3:** `flushAlerts()` reads `alertProc.running` back synchronously after `running = true`; if Quickshell defers the start, a second same-sample `sendAlert` overwrites the command (the R2-12 bug partially returns). Cheap defensive fix removes the dependency: a synchronous `alertBusy` boolean set before the assignment, cleared in `onExited`. The manual multi-alert check still closes it empirically.

- **Where:** `Panel.qml:1704–1714` (`sendAlert`/`flushAlerts`), `alertProc.onExited` drain at `:1981`.
- **What:** `flushAlerts()` relies on `alertProc.running` reading back `true`
  synchronously after `running = true` so that the second same-sample
  `sendAlert` (checkAlerts can fire 3+ times synchronously) queues instead of
  overwriting `command`. If Quickshell's `Process.running` reflects the
  assignment only later (deferred start), the R2-12 bug partially returns. The
  "multi-alert same sample" manual check is still pending — run it before
  considering R2-12 closed.
- **Suggested direction:** Keep a synchronous `alertBusy` boolean set in
  `flushAlerts` before assignment and cleared in `onExited`, independent of the
  `Process.running` property readback; or verify empirically and leave as is.
- **Verify:** Trigger two alert sources in one sample (or stub `notify-send`
  slow) → both notifications appear in order.

## R3-4 (S3) ✅ — `setAutoRange` on→off with no peak silently drops a saved max
> ✅ **DONE 2026-12-20** — Accepted per user decision 2026-12-20: unticking Auto before any sample arrives commits nothing and the range cleared on tick stays cleared. Documented in the setAutoRange comment; no restore logic added. Deployed; shell restarted clean (log atmmy2cdqt, PID 1055998, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R3".
> **TRIAGE 2026-12-20 — REAL — S3 (edge of the R2-11 decision):** Confirmed — ticking Auto deletes the saved range (l.1029–1039, user decision); unticking commits the session peak only if `peak > 0` (l.1040–1052), so untick-before-any-sample loses the saved range with nothing committed. Options: (a) remember the deleted range on Auto-on and restore it on untick when no peak exists; (b) accept and document (consistent with the R2-11 'clear it' decision). NEEDS USER DECISION.

- **Where:** `Panel.qml:1029–1052`.
- **What:** Ticking Auto deletes the saved range (R2-11 decision). Unticking
  commits the session peak only if `peak > 0`; if the sensor never reported a
  value while Auto was on (e.g. toggled twice quickly, or a null-valued sensor),
  the previously saved range is gone with nothing committed.
- **Suggested direction:** Either remember the deleted range on Auto-on (restore
  it if no peak exists at untick), or accept and document the behaviour.
- **Verify:** Save a range, tick Auto, immediately untick (no samples) → the
  saved range is either restored or the loss is acknowledged in the UI.

## R3-5 (S4) ✅ — On an Auto row, typing the displayed peak max is suppressed
> ✅ **DONE 2026-12-20** — Min/Max field suppress checks now compare against the SAVED range (host.sensorRanges) instead of the effective one, so retyping the displayed Auto peak saves and pins the range (switching Auto off) instead of being suppressed. Deployed; shell restarted clean (log atmmy2cdqt, PID 1055998, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R3".
> **TRIAGE 2026-12-20 — REAL — S4:** Confirmed — the Min/Max guards (SettingsPopup l.1233/1264) compare against `host.rangeOf(key)`, the EFFECTIVE range; under Auto that's the live session peak, so retyping the displayed peak is suppressed and the range can't be pinned. Fix: compare against the SAVED range (`root.sensorRanges[key]`) instead — typing the peak then saves and unticks Auto.

- **Where:** `SettingsPopup.qml:1233` (Min guard), `1264` (Max guard), with the
  effective range from `Panel.qml:948–955` (`rangeOf` under Auto).
- **What:** The R2-6 guard compares against `cur.max` where `cur` is the
  Auto-derived peak range, so retyping the currently displayed peak value is
  suppressed — the user cannot "pin" the range at the peak they see without
  first typing a different value. Wording of the guard ("a SAVED range already
  holds that value") doesn't quite match using the effective range.
- **Suggested direction:** Compare against the *saved* range
  (`root.sensorRanges[key]`) rather than the effective one, so typing the
  displayed peak commits `setSensorRange` (which also switches Auto off).
- **Verify:** On an Auto row, type the peak value shown in the field → the range
  is saved and Auto unticks.

## R3-6 (S4) ✅ — `paintRevision` field refresh can clobber uncommitted text (theoretical)
> ✅ **DONE 2026-12-20** — The paintRevision field refresh skips the rewrite while rangeMinF/rangeMaxF has focus, so a persist can never clobber text mid-typing (defensive — the only mid-typing persist path was the one-shot startup restore). Deployed; shell restarted clean (log atmmy2cdqt, PID 1055998, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R3".
> **TRIAGE 2026-12-20 — REAL but unreachable — S4:** Confirmed the Connections (SettingsPopup l.1175–1182) rewrite both fields on every persist; the only mid-typing persist path is the one-shot startup backup restore, so it can't fire via normal interaction. Recommend the 1-line focus gate (`!rangeMinF.activeFocus && !rangeMaxF.activeFocus`) — skipping the rewrite while a field has focus preserves the user's text and the field re-syncs on the next persist/blur; otherwise leave and document.

- **Where:** `SettingsPopup.qml:1175–1182` (per-row `Connections`).
- **What:** Every `persistSettings()` rewrites both range fields. Normal
  interaction commits on focus loss before a persist, so it is unreachable via
  mouse/keyboard today; the only mid-typing persist path is the one-shot startup
  backup restore (`onSettingsCmd` → `persistSettings`). No background persist
  exists in steady state. Leave as-is or gate the rewrite on
  `!rangeMinF.activeFocus && !rangeMaxF.activeFocus`.
- **Verify:** n/a (documented trade-off).

## R3-7 (S4) ✅ — CaseDiagram repaint doesn't watch `paintRevision`
> ✅ **DONE 2026-12-20** — CaseDiagram adds a Connections on the host's paintRevision that requests a canvas repaint, so Ranges-tab range/colour changes update the diagram immediately while the CASE tab is visible instead of waiting for the next sampler doc. Deployed; shell restarted clean (log atmmy2cdqt, PID 1055998, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R3".
> **TRIAGE 2026-12-20 — REAL — S4 (cosmetic):** Confirmed — CaseDiagram's repaint drivers are `doc` changes and fan/pump angles only (l.25–50); a Ranges-tab range/colour change while the CASE tab is visible waits for the next sampler doc (≤ refreshRate), stale with idle fans. Fix: a `Connections { target: host; onPaintRevisionChanged → canvas.requestPaint() }` — valid here (Connections watching the host's property signal, not the per-canvas handler pattern that was invalid in Round 1).

- **Where:** `CaseDiagram.qml:29–50` (repaint drivers are only `doc` changes and
  fan/pump angle changes); `Panel.qml` root `onPaintRevisionChanged` reassigns
  `hist`, which the CASE canvas doesn't bind to.
- **What:** A Ranges-tab range/colour change while the CASE tab is visible
  repaints only via the next sampler doc (≤ refreshRate) or the spin timer. With
  idle fans (0 RPM → zero angle delta) a stale colour can persist until the next
  sample. Cosmetic.
- **Suggested direction:** Bump a `paintRevision`-derived property (e.g. watch
  `host.paintRevision` in a Connections and `canvas.requestPaint()`).
- **Verify:** With the CASE tab open and pumps/fans idle, change a range/colour
  → elements update immediately.

## R3-8 (S4) ✅ — Cosmetic
> ✅ **DONE 2026-12-20** — Root KeyboardPanel opening/closing braces dedented to column 0 (the root element carried a stray 2-space indent; the review's '14-space' figure didn't reproduce — the oddity was the non-zero root indent). Deployed; shell restarted clean (log atmmy2cdqt, PID 1055998, 0 real errors); qmllint clean; tests 3/3. See HANDOFF.md "CODE-REVIEW R3".
> **TRIAGE 2026-12-20 — REAL — S4 (cosmetic):** SettingsPopup.qml l.14 `KeyboardPanel {` carries odd leading indentation (14 spaces per the review snapshot); normalise to the file's 2-space style. No functional impact.

- `SettingsPopup.qml:14` has odd 14-space indentation before `KeyboardPanel {`
  (valid QML, inconsistent with the file style).

---

# Round 4 — post-ProcTable-split review + efficiency audit (2026-12-21)

Snapshot: `Panel.qml` 4,794 lines, `ProcTable.qml` 909 (new), `SettingsPopup.qml`
1,352, `CaseDiagram.qml` 761, `FlatDropdown.qml` 230, `UsageBar.qml` 49,
`bin/omasysinfo` 2,009. `py_compile` OK, tests 3/3, `qmllint` 0 errors on all
six QML files, deployed md5s match. Sampler emits ~130 KB JSON per tick
(procs dominate: ~468 rows), state.json ~26 KB written per sample.

**Extraction verdict:** ProcTable.qml was diffed against the pre-split block in
`omasysinfo-backup-2026-12-21/Panel.qml` (l.3598–4480) with `root.` → `host.`
normalisation — no behavioural drift. All `host.*` references resolve on
Panel's root (21 properties + 6 functions + the 4 `card*` chrome props);
visibility gating, implicitHeight plumbing, the `filterInput` alias, the
keyCatcher rewiring, pid-pinned selection and the kill-menu move are all
correct; `procMenu`/`procMouse` have no stale references elsewhere; exactly one
sort/filter/array build happens per sample (no per-column sorts).

## R4-C — Correctness nits from the split (all minor)

### R4-C1. ✅ Deprecation warnings: implicit signal-handler parameters (fix in one pass)

> ✅ **DONE 2026-12-21** — All 7 implicit-handler sites in `ProcTable.qml` made explicit: the three Keys handlers (`function(event)`), the row MouseArea `onPressed` and the three mini-scrollbar `onPressed`/`onPositionChanged` pairs (`function(mouse)`). Deployed; user exercised filter/Escape/Tab/sort/right-click; log shows zero "is not declared" warnings.

- **Where:** `ProcTable.qml:71, 73, 76` (`Keys.onEscapePressed/onTabPressed/
  onBacktabPressed` using implicit `event`), `ProcTable.qml:864`
  (`onPressed` using implicit `mouse`), and the three mini-scrollbar
  `onPressed`/`onPositionChanged` handlers (~l.428/440, 538/550, 645/657) using
  implicit `mouse`.
- **What:** Qt 6 deprecates parameter injection into signal handlers; the live
  log warns each time one of these handlers actually runs
  (`Parameter "event"/"mouse" is not declared...`).
- **Fix:** `onPressed: function(mouse) { … }`,
  `Keys.onEscapePressed: function(event) { … }` (arrow form equally valid).
- **Verify:** Trigger filter, Escape, Tab, scrollbar drag, row click → no
  deprecation warnings in the newest quickshell log.

### R4-C2. ✅ `polish()` loop warning on the title row (one-shot)

> ✅ **DONE 2026-12-21** — `procTitleRow` gets an explicit `height: Math.max(procTitleText.implicitHeight, procFilterInput.implicitHeight)`; children's implicit heights are stable during polish, so the Row stops re-polishing. Log clean of polish warnings after deploy.

- **Where:** `ProcTable.qml:40` (`procTitleRow` Row); live log shows
  `QML Row ...: possible QQuickItem::polish() loop` once during filter
  show/hide.
- **What:** The Row re-polishes while updating polish — likely triggered by the
  TextField's `visible`/`focus` toggling during layout. One-shot, renders fine,
  but it can escalate under stress.
- **Fix direction:** Give `procTitleRow` an explicit `height` (or replace Row
  with anchored Items), so the implicit-size update during polish doesn't
  re-trigger layout.
- **Verify:** Toggle `/` filter repeatedly → warning gone from the log.

### R4-C3. ✅ Stale/misleading comments

> ✅ **DONE 2026-12-21** — Fixed the ProcTable menu-parenting comment (menu parents to `procMouse` inside the card window) and the Panel `refreshProcRows` comment (it is true again as of R4-O3a: rows only rebuild when the rendered signature changes).

- `ProcTable.qml:882–884` still justifies procMenu parenting as "declared at
  root level, in the bar's window" — the menu now lives inside ProcTable (in
  the card window). Update the comment; the code is right.
- `Panel.qml:1439–1443` claims `procRows` delegates "are only rebuilt when the
  data actually changes" — false: `refreshProcRows()` assigns a fresh array
  every sample and all Repeaters in ProcTable model `host.procRows`, so
  delegates are recreated every tick. See R4-O3 (the real fix) and correct the
  comment with it.
- Cosmetic, no action needed: `ProcTable.qml:2–4` imports `qs.Commons` twice;
  `procMenu`'s `x: 0; y: 0` (l.898) is dead — `popup()` overrides it.

## R4-O — Optimisation opportunities (ranked by benefit; no features lost)

### R4-O1. ✅ (biggest single win, risk-free) — stop copying untouched history arrays every tick

> ✅ **DONE 2026-12-21** — `pushGraphPoints` now shares refs for untouched keys (`h[k] = hist[k]`); `pushHist` slices before mutating, so shared refs stay immutable. The forced-repaint copy in `onPaintRevisionChanged` deliberately keeps slicing (identity change is the point there). User verified graphs scroll correctly.

- **Where:** `Panel.qml:1758` (`pushGraphPoints`): `for (var k in hist) h[k] = hist[k].slice()`.
- **What:** Every tick copies ~124 sensor keys + 16 core keys × up to 400 points
  ≈ 50k+ element copies and ~140 array allocations — pure waste, because
  `pushHist()` (l.1802–1810) already slices any array it mutates.
- **Fix:** `h[k] = hist[k]` (share references for untouched keys). One line.
- **Verify:** Graphs still scroll identically; a `console.log` of
  `hist["cpu.usage"].length` increments once per stride tick.

### R4-O2. ✅ (biggest idle win, risk-free) — don't rebuild the process table while the panel is closed

> ✅ **DONE 2026-12-21** — `applySample` gates `refreshProcRows()` on `root.opened`; graphs/history/alerts/peaks/sampleSeq keep running while hidden (R4-G requirement). `onOpenedChanged`'s `sampleNow()` refills on open. User verified: close ~10 s, reopen → table fresh + graphs keep their history.

- **Where:** `Panel.qml:1444` (`refreshProcRows`) called unconditionally from
  `applySample` (l.1636); graph timer running when `!opened && barMode === "Value"`
  (l.2050–2058, 2076–2081); `noteCatalog()` (l.1632) builds/sorts/joins a
  124-entry signature string per tick; `trackSessionPeaks()` walks all sensors.
- **What:** With the dashboard closed in Value bar mode, every 1–2 s still does:
  a ~468-row sort, a fresh `procRows` array → the Repeaters in ProcTable.qml
  (l.318, 359, 482, 589, 686) see a model-identity change and rebuild ~500
  delegate items in the hidden window, plus the catalog signature work.
- **Fix:** Gate `refreshProcRows()` (and optionally `noteCatalog`) on
  `root.opened`, with the existing `onOpenedChanged → sampleNow()` guaranteeing
  fresh data on open. Alerts and session peaks must keep running while closed.
- **Verify:** Close the panel with barMode Value; profile `applySample` cost or
  watch CPU — drops noticeably; open the panel → table is fresh.
- **Behaviour note:** the proc list is transient data (live processes only), so
  a stale-while-hidden table that refills on open loses nothing meaningful —
  unlike graphs, there is no "5 minutes ago" proc view. Do not extend this
  gating to `pushGraphPoints`/history/alerts/peaks (see R4-O9).

### R4-O3. ✅ option (a) (fixes the churn at its root; medium effort) — stable identity for procRows delegates

> ✅ **DONE 2026-12-21 (option a)** — `refreshProcRows` builds a rendered signature (pid order + pid/name/command/user/cpu/mem/gpu/vram/io of shown rows) and reassigns `procRows` only when it changes; unchanged ticks keep the same array identity so the Repeaters don't rebuild ~800 delegates. Options (b)/(c) not pursued. User verified values still tick and sorting works.

- **Where:** `ProcTable.qml` Repeaters listed above; `Panel.qml:1428–1447`
  (`procSort`/`refreshProcRows`, `rows.slice(0, 100)`).
- **What:** A fresh `procRows` array per sample means every tick destroys and
  recreates ~100 rows × 8 columns of `Text` items (~800) whenever the panel is
  open — the single largest QML allocation in the hot path (independent of
  R4-O2).
- **Fix options (pick one):**
  a. Keep the per-tick sort but only reassign `procRows` when the rendered
     signature changes (pid order + displayed values) — mirrors the
     `rangesGroups`/`sensorCatalog` cache pattern already in the codebase;
  b. One Repeater per row with per-column layout instead of 8 Repeaters;
  c. A `ListModel`/stable-object-array updated in place.
  Option (a) is the least invasive and keeps text refresh via per-item bindings
  (rows are plain objects; a signature that includes the displayed values keeps
  updates flowing).
- **Verify:** Panel open, ticking; delegate churn drops (log or `Component.onCompleted`
  counter in a temporary test build); values still update each sample.

### R4-O4. ✅ (risk-free, broad) — O(1) `sensorByKey`

> ✅ **DONE 2026-12-21** — `noteCatalog()` builds a `key → sensor` map (`sensorMap`) on every sample (ungated — bar values read through it); `sensorByKey` reads it in O(1). User verified readouts and settings rows.

- **Where:** `Panel.qml:192–195`; called from dozens of per-tick bindings
  (`sensorText/Display/Frac`, `checkAlerts`, bar segments, settings rows).
- **What:** Linear scan over ~124 sensors, thousands of comparisons per tick.
- **Fix:** Build a `key → sensor` object in `noteCatalog()` (where fresh
  `doc.sensors` arrives) and have `sensorByKey` read it.
- **Verify:** Readouts still update per tick; settings rows unaffected.

### R4-O5. ⏭️ SKIPPED — repaint only canvases whose data changed

> ⏭️ **SKIPPED 2026-12-21** — Medium-risk repaint-cadence change, deferred. R4-O1 already removed the per-tick history copies; graphs repaint correctly as-is.

- **Where:** `Panel.qml:1781` (`hist = h` reassigns identity every tick → all
  ~60 canvas `pts` bindings re-evaluate and `onPtsChanged: requestPaint()`), so
  every graph repaints each tick even when its array didn't change (CPU-core
  canvases repaint because the shared object changed). `paintGraph` iterates up
  to 400 points × series + `holdMax`/`scaleMax` scans.
- **Fix (medium risk — only repaint cadence changes):** mutate only pushed
  arrays in a shared `hist` object and drive repaints explicitly for touched
  keys (a key→canvas registry, or extend the existing `paintRevision`
  mechanism). At long graph ranges (stride > 1) most canvases skip a full
  repaint per tick.
- **Behaviour note:** no data is recorded less often — only *when* canvases
  repaint changes. The R4-O9 requirement (record while hidden) is unaffected
  because history is still pushed every tick.
- **Verify:** Graphs still update on every sample; idle CPU with the panel open
  drops; visual diff before/after over one minute.

### R4-O6. ✅ (risk-free) — sampler: cache boot-static values in state.json (btime-keyed)

> ✅ **DONE 2026-12-21** — Boot-statics (RAM spec via dmidecode, GPU model, CPU topology + per-core map) cached in `state.json` under `statics`/`statics_btime`; recomputed only when btime changes. Topology getters additionally invalidate on an online-thread-count mismatch (hotplug-safe). Verified: output identical old-vs-new (124 sensors, same spec/model/topology, identical keys); cached runs skip the dmidecode/lspci subprocesses.

- **Where:** `bin/omasysinfo`: `ram_spec()` (l.442, `sudo -n dmidecode -t memory`
  every sample — static across boot); `gpu_model_name()` → `lspci -mm`
  (l.948, ~0.2 s/sample, static); `cpu_core_map()` (l.340) and
  `cpu_topology()` re-read 2 topology files per thread per sample (static).
- **Fix:** Persist the computed values in `state.json` keyed by `btime`
  (same invalidation pattern as the proc maps, l.1907–1913). Benefits:
  removes 1 privileged subprocess + 1 subprocess + ~64 sysreads per sample
  (~0.25–0.35 s wall).
- **Behaviour caveats:** (a) CPU topology/core-map can change mid-boot on
  setups with CPU hotplug/offlining — invalidate the cached `cmap`/topology
  when the online-thread count differs from the cached one, not only on
  `btime`; (b) `ram_spec`/GPU model are safe to cache per boot (hardware swap
  requires a reboot in practice).
- **Verify:** Output JSON unchanged (124 sensors); runtime drops; state file
  carries the cache keys.

### R4-O7. ✅ (risk-free) — sampler: avoid needless subprocesses and opens

> ✅ **DONE 2026-12-21** — (a) `rapl_energy_uj` tries a direct read first, falls back to `sudo -n cat` (this machine's counter is root-only, so the fallback path is preserved and exercised). (b) `procs()` gates cmdline+io reads on `rss_kb > 0` (kernel threads have neither). (c) `_proc_gpu` scans `/proc/<pid>/fd` and opens fdinfo only for `/dev/dri/*` targets — note: the review's suggested fdinfo size filter can't work (procfs reports `st_size` 0 for fdinfo files); the readlink filter is exact. Old-vs-new compared across all 469 pids: 0 diffs, all 12 GPU processes identical. (d) `disk_stats()` memoized per run (7 parses → 1). py_compile + 3/3 tests + output identical.

- `rapl_energy_uj()` (l.399): try a direct `open(RAPL_PATH)` first, fall back to
  `sudo -n cat` only when the direct read is denied — removes one fork per
  sample wherever `energy_uj` is world-readable.
- `procs()` (l.613): gate the `cmdline` and `io` reads on `rss_kb > 0`
  (status/`VmRSS` is read before both; kernel threads have rss 0, do no disk
  I/O, and their `io` read usually fails on permission anyway; cmdline falls
  back to the stat name exactly as the OSError path does). Saves ~2 opens ×
  ~200 kernel-thread pids per sample; row output unchanged.
- `_proc_gpu()` (l.542): scan ticks open every `fdinfo/<fd>` of every rss>0
  process. `os.scandir` + skip entries with `st_size` below ~200 bytes (drm
  engine lines make fdinfo substantially larger) replaces hundreds of
  open+read calls with stats. Small risk: a process that *just* started using
  the GPU could be skipped for one scan tick.
- `main()` (l.1954): `disk_stats()` is re-read for `save_state` although
  `disks()` already read it this tick — pass the dict out of `disks()` or
  memoize. One redundant parse per sample.
- **Verify:** Output diff between before/after over several samples shows no
  semantic change (kernel threads keep name/mem 0.0, GPU rows unchanged).

### R4-O8. ✅ DONE (2026-12-21 — long-lived `--loop` sampler)

> ✅ **Implemented 2026-12-21** — `--loop N` sampler mode + QML `SplitParser`
> streaming reads. Cadence question (R2-20) settled: defaults unchanged
> (`refreshRate` 2s / `hiddenSampleRate` 5s), both still user-adjustable
> (user: "keep the defaults the same as long as the user can change it if they
> need to"). Full details + md5s in HANDOFF.md ("R4-O8").

- **Where:** the fresh-process-per-sample design itself: Python startup
  (~30–50 ms), full `load_state()` JSON parse and `save_state()` serialise +
  atomic write of ~26 KB (four per-pid maps over ~470 pids) every 1–2 s.
- **Fix:** a long-lived sampler (`--loop N`: one process, state in memory, one
  JSON line per tick). Eliminates the state round-trip and startup entirely and
  makes R4-O6/O7 caches trivial. Touches the QML side (streaming reads instead
  of one-shot `Process` + `StdioCollector`) — treat as its own task with the
  cadence question (R2-20) settled at the same time.

### R4-O9 (⛔ DO NOT APPLY — conflicts with a hard requirement) — graph timer while closed

- **USER REQUIREMENT (2026-12-21): data must be recorded at all times, including
  while the dashboard is hidden.** The user relies on graphs showing what
  happened minutes ago while the window was closed. Gating the graph timer on
  `opened` would pause history while hidden and destroy exactly that. Do not
  gate the graph timer, the sampling timer, or `applySample`'s history path.
  After R4-O1 the closed-timer cost is small anyway.
- **Related facts to preserve (checked 2026-12-21):**
  - Recording while hidden currently only happens in **Value** bar mode: both
    timers gate on `running: root.opened || root.barMode === "Value"`
    (`Panel.qml:2050–2058`, `:2076–2081`). In Icon mode nothing is recorded
    while hidden. If always-recording is a hard requirement, the correct change
    is to run both timers unconditionally — a user decision, not an efficiency
    item.
  - While hidden, sampling runs at `idleSampleRate = max(5, refreshRate)`
    seconds (`Panel.qml:93–95`), so hidden history fills at 5 s granularity,
    not the 2 s setting. The graph timeline stays honest (index-based x-axis
    plus the `sampleSeq` skip), just coarser. If full-resolution hidden history
    is needed, run the sampling timer at `refreshRate` while hidden too (more
    sampler spawns — R4-O8's long-lived sampler would make that cheap).
  - Do NOT clear `hist` on open either — that would erase exactly the
    hidden-period data the user wants to inspect.
- **R4-O2 does NOT conflict:** it only stops rebuilding the *process table*
  while hidden; graphs/history/alerts/session peaks keep running, and the
  table refills on open.

### R4-O9a. ⏹️ NOT DONE (minor, optional) — procSort

> ⏹️ **NOT DONE 2026-12-21** — `refreshProcRows` is already signature-gated (R4-O3a) and the sort only runs while the panel is open; low value, left as-is.

- `procSort()` sorts all ~468 rows to keep the top 100 (l.1428–1447): a
  pre-filtered array or partial selection saves a few ms; only touch when
  editing `refreshProcRows` anyway.

### R4-G — Behaviour guardrails for this optimisation round (read before applying)

- **Recording while hidden is a hard requirement** (R4-O9 above): never gate
  the sampling timer, graph timer, or history/alert/peak paths on `open`.
  Per-tick cost savings must come from doing less *per* tick (R4-O1/O3/O4/O5,
  R4-O6/O7), not from doing fewer ticks.
- Items that change *when* something is drawn/repainted but not what data is
  recorded: R4-O5 (repaint cadence), R4-O2 (hidden proc-table rebuild —
  transient data only). Everything else in R4 is behaviour-preserving.
- R4-O8 (long-lived sampler) was the only item that restructures behaviour
  (streaming vs one-shot); it preserves all three guardrails: always-on
  recording including hidden (the loop runs whenever `samplerWanted`, i.e.
  open OR hiddenSampleRate > 0), the JSON contract (one identical doc per
  line), and state.json's role shrinking without losing the reboot-
  invalidation logic (btime checks live in `run_tick`, shared by both modes).

---

# Round 5 — review of hidden-sample-rate, threshold alarms, and the --loop sampler (2026-12-21 evening)

Snapshot: `Panel.qml` 5,010 lines (+1 uncommitted alert-label diff),
`SettingsPopup.qml` 1,446, `bin/omasysinfo` 2,128, manifest 33 schema keys.
`py_compile` OK, tests 3/3, `qmllint` 0 errors on all six QML files, deployed
md5s match. A live `--loop 1` process runs continuously; note that any
second sampler instance (manual one-shot runs, tests) now contends with the
loop for the Aquaero I2C reads — one-shot timings measured 1.98–3.38 s, which
is contention, not a regression.

**Verified as sound (do not re-litigate):** `run_tick` one-shot/loop parity;
per-tick clearing of `_READ_CACHE`/`_HWMON_DIR_CACHE`/`_nv_cache`/
`_DISKSTATS_CACHE` (delta counters unaffected); statics hotplug invalidation
by online-thread count; per-pid maps rebuilt from a live /proc listing (no
memory growth); rate clamping incl. NaN/inf; deadline sleep; orphan guard
runs at the top of each iteration so it fires within one rate period even if
Quickshell dies mid-sleep; stdin reader thread race-free; `SplitParser` line
handling incl. empty/whitespace/malformed lines; clamp parity
hiddenSampleRate/alertTempPct; pause-while-hidden (`hiddenSampleRate: 0`
truly stops the loop, floor `Math.max(1, …)`); crash backoff with
`samplerStopRequested` guards; `alertLevelLow` inverted latch with 50 RPM
hysteresis; `fanSpun` never-spun exemption; alert-queue drain on `onExited`.

## R5-1 (S2) ✅ — `hiddenSampleRate` missing from manifest schema and defaults

> ✅ **DONE 2026-12-21** — Added the schema entry (`type: int`, `defaultValue: 5`,
> description incl. the R4-G guardrail: controls recording while hidden — do not
> default to 0) and `defaults.hiddenSampleRate: 5`. Manifest parses; deployed,
> shell restarted clean. Row-persistence check pending user confirmation.

- **Where:** `manifest.json` (verified: zero occurrences); read at
  `Panel.qml:104` (`setting("hiddenSampleRate", 5)`), edited in the settings
  row (`SettingsPopup.qml:425–459`).
- **What:** Every other user-tunable setting is declared in `barWidget.schema`
  (33 keys, even `procSortKey`); `hiddenSampleRate` is neither in `schema` nor
  in `defaults` (`alertTempPct`/`alertFanRpm` from the same feature batch are).
  Same class as Round-1 item #30.
- **Why it matters:** Shell-side settings tooling/export flows may not know the
  key; it works today only because `setting()` falls back to the literal 5.
- **Fix:** Add a schema entry `{key: "hiddenSampleRate", type: "int",
  label: "Hidden sample rate (seconds)", defaultValue: 5, description: "0
  pauses sampling while the dashboard is hidden. 0-600."}` and a `defaults`
  entry `hiddenSampleRate: 5`. (Keep the R4-G guardrail comment: this setting
  controls recording while hidden — do not default it to 0.)
- **Verify:** Manifest parses; shell restart; the row persists; grep shows the
  key in schema, defaults and Panel reads.

## R5-2 (S2) ✅ — No watchdog for a hung (not crashed) loop

> ✅ **DONE 2026-12-21** — `applySample` stamps `lastSampleAt` on every line; a
> 5 s repeating watchdog (threshold 5× rate, 15 s floor) restarts a silent loop
> through the existing stop+restart path, surfaces "Sampler stalled — restarting"
> in `errorText`, and clears it on the first healthy sample. Kill uses
> `samplerProc.signal(9)`: `running = false` only SIGTERMs, which a wedged loop
> (D state) or SIGSTOPped process never acts on. Verified live: SIGSTOP →
> watchdog fired, process killed, loop restarted. Caveat found while testing:
> killing a loop mid-USB-transfer wedged the Aquaero endpoint (kernel-level,
> not fixable by any signal) — recovered via USB device reset
> (`authorized` toggle on 8-8); a real deadlock self-recovers via the kernel
> I2C/USB timeout once the transfer aborts.

- **Where:** `Panel.qml` sampler lifecycle (`samplerProc.onExited` crash
  backoff only, :2192–2204).
- **What:** Restart/backoff triggers only on process exit. If the loop
  deadlocks (e.g. a subprocess hang inside a tick), `samplerProc.running`
  stays true, no lines arrive, and the entire dashboard — bar values, graphs,
  all alarms — freezes silently forever with no error text. The old per-tick
  spawn was immune; this is a new failure mode introduced by R4-O8.
- **Fix direction:** A staleness watchdog: track `lastSampleAt` in
  `applySample`; a Timer checks `Date.now() - lastSampleAt > k × rate`
  (e.g. 3–5×, and > some absolute floor) while `samplerWanted` — on breach,
  stop + restart the loop (existing backoff path). Also consider surfacing
  "sampler stalled" in `errorText` so the freeze is visible.
- **Verify:** Suspend (`SIGSTOP`) the loop process → dashboard freezes →
  watchdog restarts it within the threshold; normal 1 s ticking does not
  trigger it (watch for false positives when statics are cold).

## R5-3 (S3) ✅ — No per-tick exception guard in loop mode: a transient error restarts the loop and resets all rate state

> ✅ **DONE 2026-12-21** — `run_tick` wrapped in try/except inside the loop: on
> failure emits `{"error": ...}` NDJSON (ignored by `applySample`'s doc-key
> guard), logs `omasysinfo: tick failed: %r` to stderr, advances the deadline
> and continues — in-memory rate/GPU/ai state survives. Verified with a
> sentinel raise injected into a scratch copy: error line first, healthy ticks
> after, deltas live, process alive throughout.

- **Where:** `bin/omasysinfo` main loop (`run_tick` call at :1989).
- **What:** Any unguarded transient raise inside `run_tick` (not exhaustively
  provable that every path is guarded) kills the loop; the traceback goes to
  the child's stderr (nowhere surfaced), Panel flashes "Sampler failed (exit
  1)", and the backoff restart loses all in-memory rate/GPU-ns/ai state — an
  unclean reset (worse than the documented clean one).
- **Fix direction:** Wrap the per-tick body in `try/except Exception` inside
  the loop: on error, print a compact error line (or an error JSON doc the QML
  already tolerates? — safer: `print(json.dumps({"error": …}), flush=True)` or
  simply log to stderr and skip the tick), keep the loop alive and the state
  intact. One-shot mode can keep raising (tests rely on exit codes).
- **Verify:** Inject a sentinel raise in a scratch copy → loop survives, next
  tick healthy; one-shot still exits non-zero on real failure.

## R5-4 (S3) ✅ — Statics cached from a failed first tick are kept for the whole boot

> ✅ **DONE 2026-12-21** — `ram_spec()`/`gpu_model_name()` now return `None` on
> failure (sudo/dmidecode/lspci/rsmi unavailable or no match); display fallbacks
> ("32G"-style meminfo total / "GPU") are computed at the call site, and the raw
> `None` is what lands in the statics cache, so the next tick retries instead of
> freezing the fallback for the whole boot. An nvidia-smi model is promoted into
> the cache when `gpu_model_name()` failed but nvidia-smi worked. Verified with
> a simulated-failure copy: fallbacks displayed, statics cached as null, second
> run retried.

- **Where:** `bin/omasysinfo` statics persistence (`statics`/`statics_btime`,
  :2112–2118) with `ram_spec()` fallback "32G"/"Unknown" and
  `gpu_model_name()` fallback "GPU".
- **What:** If `dmidecode`/`lspci` fail on the first tick (sudo timestamp not
  warm yet, early-boot race), the *fallback* strings are cached as if real,
  with `statics_btime` set — never retried until reboot/restart. One-shot mode
  persists the same bad values into state.json.
- **Fix direction:** Mark fallbacks: don't store the static when the underlying
  source returned a fallback (e.g. `ram_spec` returning the meminfo fallback,
  `gpu_model_name` returning "GPU"), so the next tick retries; or store a
  `statics_ok` flag and retry while false.
- **Verify:** Simulate a failing dmidecode on first tick → second tick retries
  instead of showing "32G"/"GPU" forever.

## R5-5 (S3) ✅ — `alertQueue` unbounded and `alertBusy` has no timeout

> ✅ **DONE 2026-12-21** — `sendAlert` caps the queue at the newest 20
> (`slice`); `alertBusyAt` + a 2 s repeating timer kill a stuck notify-send
> after 10 s (`alertProc.running = false`) — `alertProc`'s onExited resets
> `alertBusy` and re-flushes, so alerts can't be silenced forever by one hung
> process.

- **Where:** `Panel.qml:1867–1883` (queue + serial flush), drain on
  `alertProc.onExited` (:1981).
- **What:** If `notify-send` blocks (hung notification daemon), the queue grows
  on every rising edge and nothing drains. A normal sample bursts at most ~18
  alerts, so growth requires a hang — but then it's unbounded, and alerts are
  permanently silent.
- **Fix direction:** Cap the queue (e.g. keep the newest N=20, drop the rest)
  and add a timeout (e.g. if `alertBusy` older than ~10 s, force-drain: kill/
  reset `alertProc` and continue). Low priority but cheap.
- **Verify:** Stub `notify-send` with a sleeping script, cross several alert
  sources → queue stays bounded; unblocking drains.

## R5-6 (S4) ✅ — `alertTempPct` 100 duplicates the range-max alarm

> ✅ **DONE 2026-12-21** — Suppression approach (keeps the 0–100 slider
> semantics): when `alertTempPct === 100` the pct threshold equals the range
> max, so the pct alarm is suppressed as a duplicate (`pctDup`) — one crossing,
> one toast. The latch is held false while suppressed, so lowering the pct later
> re-arms correctly against the current value.

- **Where:** `Panel.qml:1808–1814`; clamp is 0–100 (`SettingsPopup.qml:1146`).
- **What:** At 100%, `pctThreshold == threshold`, so one crossing fires two
  notifications with different wording ("above X°C" and "above 100% of range").
- **Fix:** Either clamp the field to 0–99 with a hint, or suppress the pct
  alarm when `pctThreshold === threshold`.
- **Verify:** Set 100 → single notification per crossing.

## R5-7 (S4) ✅ — `alertFanRpm` has no upper clamp

> ✅ **DONE 2026-12-21** — `fanAlertField.onEditingFinished` clamps to 0–60000
> (`Math.max(0, Math.min(60000, v))`), so a typo like 50000 can't arm a
> low-speed alarm that fires for every spun fan.

- **Where:** `SettingsPopup.qml:1171` (`v = Math.max(0, v)` only); manifest
  type `int` unbounded.
- **What:** A typo (e.g. 50000) silently arms a "low-speed" alarm that fires
  for every spun fan. Nuisance only.
- **Fix:** Clamp to a sane upper bound (e.g. 0–60000 or a hint), matching the
  other fields' clamp style.
- **Verify:** Type 50000 → clamped.

## R5-8 (S4) ✅ — Sampler lifecycle hardening (two benign-but-unguarded races)

> ✅ **DONE 2026-12-21** — (a) `samplerStart` is a no-op when already running at
> the wanted rate (guard added), so a right-click "now" landing in the restart
> gap can't have its command reassigned / rate rewritten by the pending restart
> timer. (b) The slow-old-process-exit race is documented in
> `onSamplerRateSecChanged`: if the old process hasn't exited when the restart
> timer fires, its `running = true` is a no-op and onExited treats it as a crash
> and restarts — self-healing either way.

- **Restart-gap "now" race** (`Panel.qml:2160–2168` + `:2211`): a right-click
  during the 60 ms restart gap calls `samplerStart()` directly; the still-
  pending `samplerRestartTimer` then fires and re-calls `samplerStart()` on a
  running process (command reassigned, `samplerRunningRate` rewritten,
  `samplerStopRequested` cleared). Benign today (Quickshell ignores the command
  change; exit path self-heals) — guard it: skip the timer's work if
  `samplerProc.running && samplerRunningRate === samplerRateSec`.
- **Slow old-process exit during rate change** (`:2171–2180`): if the old loop
  hasn't exited when `samplerRestartTimer` fires, `running = true` is a no-op
  and the old cadence persists until that process dies (handled as a "crash").
  Transient, self-healing — a comment or a re-check in `onExited` would make
  the contract explicit.

## R5-9 (S4) ✅ — Scheduler uses wall clock

> ✅ **DONE 2026-12-21** — Loop deadlines and sleep arithmetic now use
> `time.monotonic()` (init, post-tick, and sleep branches), so an NTP step or
> manual clock jump can't skew the cadence. `run_tick`'s internal `time.time()`
> stays — it feeds the doc timestamp and delta baselines, not scheduling.

- **Where:** `bin/omasysinfo` main loop (`time.time()` for deadlines).
- **What:** An NTP step or manual clock jump makes one long sleep or skips
  slots; self-corrects. `time.monotonic()` is the one-line fix.
- **Verify:** Change system clock while looping → cadence stays steady.

## R5-10 (S4) ✅ — Doc/comment rot

> ✅ **DONE 2026-12-21** — Panel.qml's stale "onOpenedChanged's sampleNow()"
> comment corrected (the function was replaced by `samplerRequestTick`);
> HANDOFF.md's "Other tab" wording fixed (the hidden-sample-rate row lives
> beside Refresh rate/Graph range — the Other tab was dissolved).

- `Panel.qml:1673` comment still says "onOpenedChanged's sampleNow() refills it
  on open" — `sampleNow()` no longer exists. Also note the real behaviour it
  hides: if `hiddenSampleRate == refreshRate`, opening does NOT restart the
  loop (`onSamplerRateSecChanged` early-returns at :2175), so the proc table
  stays stale up to hiddenSampleRate seconds after open. If that matters,
  refresh proc rows once in `onOpenedChanged` (`if (root.opened) refreshProcRows()`).
- HANDOFF's hidden-sample-rate section says the settings row is in the "Other
  tab" (dissolved); it now lives beside Refresh rate/Graph range.

---

# Round 6 — review of the Round-5 fixes (2026-12-21 night)

Snapshot: `Panel.qml` 5,081 lines, `bin/omasysinfo` 2,161 lines, commit
`64c8dfa`. `py_compile` OK, tests 3/3, `qmllint` 0 errors on all six QML
files, one-shot runtime 1.85–2.97 s (Aquaero I2C contention with the live
loop, not a regression).

**Verified sound (both reviewers, do not re-litigate):** watchdog gating
(`running: samplerWanted`, silent during restart gaps/backoff via the
`!samplerProc.running` guard, grace re-stamped on every restart path — no
false-positive path for slow cold ticks); `lastSampleAt` stamped on error
lines too (proves the loop alive — intended; error lines correctly do not
touch metrics/sampleSeq/alerts/graphs); alert-queue cap keeps the newest 20
and `samplerStopRequested` is cleared before the `samplerStart` no-op guard
(no stale stop flag); the kill→restart chain closes with no dead-end
(including the D-state linger case); kill timer is per-notification
(`alertBusyAt` re-stamped each flush, 10 s budget, healthy notify-send never
killed); `alertFanRpm` clamp 0–60000 and temp clamp 0–100; alarm toast names
use the window's names with latch keys unchanged (renames don't reset
latches); error JSON shape safely ignored by `applySample`'s doc-key guard;
`None` statics never leak to QML (display fallbacks stay at call sites);
nvidia-smi model promotion when lspci fails; monotonic deadlines vs
time.time() ts/deltas never mixed; orphan guard clock-independent.

## R6-1 (S2) ✅ — Loop error path never sleeps: persistent failure becomes a full-CPU tight spin

> ✅ **DONE 2026-12-21** — Error path now runs the same advance/wait logic as the healthy path (deadline += rate; skip-wait if behind; tick_now.wait otherwise), plus R6-8: a "now" set during the failed tick skips the wait. Verified with a scratch copy carrying a PERMANENT raise at rate 1: 8 error lines in 8 s (exact cadence — a tight spin would emit thousands), full traceback per failure, process alive throughout.

- **Where:** `bin/omasysinfo:2002–2010`.
- **What:** The `except` block does `deadline += rate; continue`, which skips
  the loop's only wait (`tick_now.wait(deadline - now2)` at :2025–2026). If
  `run_tick()` raises on *every* tick — the programming-error case this guard
  exists for — each iteration raises immediately, prints an NDJSON error line
  + a stderr line, and loops with zero delay: full-CPU spin, unbounded log
  spam, an error line every few ms. The guard handles transient failures but
  turns persistent ones into a hot loop.
- **Fix:** On the error path, take the same advance/wait logic as the healthy
  path: `now2 = time.monotonic(); deadline += rate; if (deadline <= now2)
  deadline = now2; else tick_now.wait(deadline - now2)` (or
  `deadline = max(deadline, now2 + rate)` then wait).
- **Verify:** Scratch copy with a permanent raise in `run_tick` → CPU flat,
  error lines at the normal cadence, loop survives; transient single failure
  → one error line, next tick on time.

## R6-2 (S3) ✅ — A persistently-failing loop is alive but the UI freezes silently (watchdog masking)

> ✅ **DONE 2026-12-21** — applySample counts consecutive error lines (new `consecutiveErrors` property); at 3 it sets `errorText = "Sampler error: <msg>"`. A healthy sample resets the counter and clears errorText (existing path), so recovery is automatic. No restart on error lines — the loop stays alive and state-preserving per the resolution above.

- **Where:** `Panel.qml:1660` (lastSampleAt stamped on any line) +
  `:2280` (watchdog threshold); error lines never set `errorText` (only
  healthy docs clear it).
- **What:** Error lines feed the watchdog (correct — the loop is alive), so a
  loop that raises every tick is never restarted and the watchdog never
  fires; meanwhile `metrics` is never updated and nothing is shown on screen:
  the panel sits on stale numbers indefinitely with no indication. (The two
  reviewers read this differently — "should the watchdog fire?" vs "it's
  intended" — the resolution: keep the watchdog as is, surface the failure
  instead.)
- **Fix direction:** Count consecutive error lines in `applySample`; after N
  (e.g. 3), set `errorText = "Sampler error: <message>"` (cleared by the next
  healthy sample, which already clears `errorText`). Do not restart on error
  lines — R6-1's fix keeps the cadence, and the state-preservation property of
  the loop is worth keeping.
- **Verify:** Scratch loop with a permanent raise → error text appears after N
  error lines and clears when the fault is removed.

## R6-3 (S3) ✅ — No traceback in the tick-failure log

> ✅ **DONE 2026-12-21** — `traceback.print_exc(file=sys.stderr)` replaces the bare `%r` line; the quickshell log now carries file/line for deep failures (verified in the R6-1 scratch run).

- **Where:** `bin/omasysinfo:2008–2009`.
- **What:** The stderr line logs only `%r` of the exception message — a deep
  `TypeError` surfaces without file/line. `traceback.print_exc()` to stderr
  makes the cause diagnosable from the quickshell log.
- **Verify:** Injected failure → quickshell log shows a full traceback.

## R6-4 (S4) ✅ — After a late watchdog kill, `onExited` overwrites the stall message

> ✅ **DONE 2026-12-21** — `watchdogKillPending` flag set at the watchdog kill, consumed at the top of onExited: keep the accurate "Sampler stalled — restarting" text, skip the crash backoff, restart immediately if still wanted. Covers both the fast-kill case (onExited restarts directly; the 60 ms restart timer then no-ops) and the D-state-linger case (restart timer no-ops while the wedged process counts as running; the late exit restarts).

- **Where:** `Panel.qml:2197–2198`.
- **What:** A watchdog SIGKILL that lands late (after the kernel aborts the
  USB transfer) exits non-zero while `samplerStopRequested` is already false
  (cleared by the restartTimer's no-op `samplerStart`), so `onExited` sets
  "Sampler failed (exit 137)", replacing the more accurate "Sampler stalled —
  restarting", and adds a 1 s backoff delay on top of the restart the user
  was already promised. Cosmetic + small extra delay.
- **Fix:** A `watchdogKillPending` flag set at kill and consumed in `onExited`
  (suppress the error text and shorten/skip the backoff).

## R6-5 (S4) ✅ — `pctDup` uses exact float equality on a derived value

> ✅ **DONE 2026-12-21** — `pctDup = threshold > 0 && root.alertTempPct === 100` (exact integer comparison on the setting itself; the derived float is never compared).

- **Where:** `Panel.qml:1817` (`pctThreshold === threshold` where
  `pctThreshold = threshold * alertTempPct / 100`).
- **What:** For range maxes whose double isn't round-trip exact through
  ×100/÷100 (e.g. 0.1, 33.3), `alertTempPct === 100` still produces two
  toasts — the duplicate R5-6 was meant to kill. Typical integer/one-decimal
  maxes are exact, so rare.
- **Fix:** `var pctDup = threshold > 0 && root.alertTempPct === 100` (exact
  and simpler).

## R6-6 (S4) ✅ — A cap-dropped alert is never retried (documented trade-off, spell it out)

> ✅ **DONE 2026-12-21** — Trade-off spelled out in HANDOFF.md (R5-5 bullet): a cap-dropped alert is never retried; the event re-shows only after a full hysteresis re-cross. Marked accepted / do-not-fix.

- **Where:** `Panel.qml:1885–1889` (queue cap) with latches stored in
  `checkAlerts` regardless of queue survival.
- **What:** If ≥20 alerts are queued behind a hung notify-send, a newly
  crossed threshold's notification is dropped while its latch is set — the
  event is never shown until the value re-crosses after a full hysteresis
  clear. Only reachable when alerts are already degraded. Accepted trade-off;
  add one sentence to HANDOFF so it isn't rediscovered as a bug.

## R6-7 (S4) ✅ — Retry cost when statics keep failing: `lspci -mm` (5 s timeout budget) every tick

> ✅ **DONE 2026-12-21** — Comment added at gpu_model_name() documenting the per-tick `lspci -mm` retry cost when statics keep failing and why it is accepted. Backoff skipped as unrequested complexity (item itself says acceptable + comment).

- **Where:** `bin/omasysinfo:988–1000` + None-not-cached (:2147).
- **What:** On a machine where lspci exists but yields no VGA/3D line, the
  ~0.2 s subprocess runs every tick for the whole boot (previously cached
  "GPU" after the first tick). Correct-retry behaviour (R5-4) at the cost of
  a per-tick subprocess on such machines; `sudo -n dmidecode` fails instantly
  so only the lspci case is measurable. Acceptable — add a comment; optionally
  back off statics retries (e.g. every 30th tick) while still not caching a
  fallback as final.

## R6-8 (S4) ✅ — "now" arriving during a failed tick is dropped

> ✅ **DONE 2026-12-21** — Folded into the R6-1 fix: the error path checks `tick_now.is_set()` before waiting and skips the wait when a "now" landed during the failed tick.

- **Where:** `bin/omasysinfo:1999` (`tick_now.clear()` before the try) with
  the error path `continue`-ing without re-checking the event.
- **What:** A right-click refresh issued exactly during a failing tick is
  lost (next tick at the normal deadline). Negligible; fold into the R6-1 fix
  (check `tick_now.is_set()` on the error path before waiting).

## R6-9 (S4, minor) ✅ — No-op `samplerStart` re-stamps `lastSampleAt`

> ✅ **DONE 2026-12-21 (no change needed)** — The grace stamp already sits AFTER the R5-8 no-op check in samplerStart, so a no-op start does not re-stamp it. The residual wedged-cycle case (restart timer firing while the D-state process still counts as running) is handled by R6-4's flag + immediate restart on the late exit.

- **Where:** `Panel.qml:2174–2180`.
- **What:** In the wedged-loop cycle (kill → 60 ms restartTimer fires while
  the D-state process still runs), the no-op start re-stamps the grace
  window, delaying the next watchdog kill by up to 5×rate/15 s. Bounded by the
  15 s floor; negligible. Optionally move the stamp after the no-op check.

## R6-10 (S4, minor) ✅ — `alertBusy` wedge if `alertProc` never emits `exited`

> ✅ **DONE 2026-12-21** — CONFIRMED REAL via Quickshell source (process.cpp): FailedToStart emits runningChanged but NOT exited, so alertBusy would wedge forever. Fixed with an onRunningChanged safety net on alertProc: if running goes false while alertBusy is set, clear it and re-flush. Normal path unaffected (onFinished emits exited BEFORE runningChanged, so alertBusy is already false).

- **Where:** `Panel.qml:2310–2314`.
- **What:** If a failed process start emitted no exited signal, `alertBusy`
  would stay true and the kill timer couldn't help (alerts silenced until
  shell restart). Likely moot (Quickshell emits exited for failed starts);
  not actionable without confirming Quickshell's behaviour.

---

# Round 7 — review of the Round-6 fixes (2026-12-21 late)

Snapshot: commit `28300c9`, `Panel.qml` 5,123 lines, `bin/omasysinfo` 2,181
lines. `py_compile` OK, tests 3/3, `qmllint` 0 errors on all six QML files,
working tree clean, deployed md5s match. Post-reboot Aquaero verification
passed (hwmon present, no dmesg errors, loop ticking, one-shot rc=0 in
1.86 s); note direct hwmon reads still ~250–420 ms (slower than the ideal
0–30 ms, watch for it improving).

**Verified sound (do not re-litigate):** R6-1 error path advances the deadline
and takes the same wait/skip logic (no tight spin; 1 error line per `rate`);
R6-3 traceback to stderr; R6-8 "now" events cannot be lost or double-handled
(every path to `clear()` is followed by an honoring tick); R5-4 statics retry
with `None` never cached and never leaked to QML; R5-9 monotonic scheduling;
R6-2 consecutive-error counter (error lines only, reset by any non-error
line, watchdog-fed via `lastSampleAt`, no fight with the stall message); R6-4
`watchdogKillPending` consumed unconditionally at the top of `onExited` (no
stuck-true state, fast-kill and D-state-linger paths both close, rate-change
during linger safe); R6-10 `onRunningChanged` reads live `running` so the
normal exited→flush order is a no-op and even a reversed order can't loop
(queue cap 20 bounds it); R6-5 exact `alertTempPct === 100` (also fixes the
non-exact-max case the old derived comparison missed); R6-6 documented.

## R7-1 (S4) — Deadline drift when "now" spam coincides with persistent tick failure ✅

> ✅ **DONE 2026-12-21** — The suggested `max(deadline, now2)` form was
> empirically shown insufficient: `max` keeps a deadline that has already
> run into the future, so spam still drifted (test: healthy tick arrived
> ~10 s late). Real fix: clamp the wait to one rate ahead of now —
> `deadline = min(deadline, now2 + rate)` — applied to BOTH the error path
> (bin ~2044) and the healthy path (~2058), which carries the identical
> runaway mechanism ("now"-woken ticks add `rate` to the deadline while
> wall clock barely moves). Verified with an instrumented scratch run:
> every err-wait during 10×"now" spam is exactly +1.000 s (pre-fix: ~+0.95 s
> runaway per spam tick); the tick resumes within ~0.4 s of fault clearance.
> Residual test latency was cold statics + the degraded ~250–420 ms hwmon
> reads noted in this review's snapshot — environmental, not scheduling.

- **Where:** `bin/omasysinfo:2030–2034`.
- **What:** The error path does `deadline += rate` then
  `if tick_now.is_set(): continue` — skipping the `deadline = now2`
  normalization. Repeated "now" refreshes while ticks keep failing advance
  `deadline` N×rate ahead of wall clock with zero progress; the first healthy
  tick then waits out that accumulated gap (up to N×rate of silence) before
  cadence resyncs. No data loss, self-healing after one tick.
- **Fix (one line, if touched again):** normalize before the continue —
  `now2 = time.monotonic(); deadline = max(deadline, now2)`.
- **Verify:** Scratch loop with a permanent raise + repeated `now` writes →
  after clearing the fault, the next tick lands within one `rate`.

## R7-2 (S4) — `consecutiveErrors` not reset across restart boundaries ✅

> ✅ **DONE 2026-12-21** — `root.consecutiveErrors = 0` added in
> `samplerStart` (Panel.qml:2203), next to the watchdog grace stamp, after
> the no-op guard — a fresh loop always starts with a fresh count; a no-op
> start (loop already running) leaves the counter untouched.

- **Where:** `Panel.qml:2185` (decl), `:1668–1676` (counter), `onOpenedChanged`
  clears `errorText` but not the counter.
- **What:** 2 error lines → crash → backoff restart → 1 error line from the
  *new* process already surfaces "Sampler error" (counter carried at 2).
  Cosmetic: the surfaced message is still accurate; watchdog unaffected.
- **Fix (optional tidy-up):** `root.consecutiveErrors = 0` in `samplerStart`.

## R7-3 (S4) — Long error messages render as one clipped line ✅

> ✅ **DONE 2026-12-21** — `wrapMode: Text.WordWrap` on `errorMeasure`
> (Panel.qml:2877). Layout note from the review applies: fixed
> implicitHeight, contentHeight covers it — wrapping is cosmetic-only.

- **Where:** `errorMeasure` (`Panel.qml:2864–2871`) has no `wrapMode`; the
  error text is `str(exc)`.
- **What:** Layout is unaffected (fixed implicitHeight, contentHeight covers
  it), but a long exception message truncates visually on narrow panels.
- **Fix (optional):** `wrapMode: Text.WordWrap` on the error Text.

## R7-4 (S4, pre-existing observations — no action required unless touched) ✅ acknowledged, no change

- JSON-parse-garbage lines return silently without touching the error counter
  (`Panel.qml:1666`): an loop emitting undecodable output forever would keep
  the UI on stale numbers with no overlay (watchdog still fed). Negligible
  edge; could route parse failures through the same consecutive-error counter
  if ever desired.
- `print(json.dumps(doc))` sits outside the try, so a `BrokenPipeError` (QML
  side torn down mid-line) still kills the loop; the orphan guard makes this
  benign in practice.

---

# Round 8 — naming/label rework + Ridge case diagram (2026-12-21 evening)

Snapshot: commit `185e9a0` (v1.4.0-alpha.4), `Panel.qml` 5,181 lines,
`SettingsPopup.qml` 1,601, new `CaseDiagramRidge.qml` 579,
`CaseDiagram.qml` 806, `bin/omasysinfo` 2,203, manifest 35 schema keys.
`py_compile` OK, tests 3/3, `qmllint` 0 errors on all seven QML files.

**Verified sound (do not re-litigate):** `caseSensorOptionLabel()` reads only
`windowNames` + `defaultKeyFor` (no `windowBindings` anywhere in the
option-label path — the b9730a5 self-referential relabel loop is gone); on
this machine no two targets share an automatic default key, so no
cross-target rename collision is reachable; `setBinding` stores
default-equal picks and `boundKey` resolves identically either way (no
snap-back); Case-tab left labels are hard-coded literals matching the
diagram captions one-to-one; Ranges rows render the rename-else-catalogue
name and their group signatures include it (renames invalidate the row
cache once it runs); Window tab keeps raw catalogue names and no Bar renames
leak into pickers; Ridge's `host.*` contract fully resolves, its fan
channels are generic pick-your-own targets with no aquaero index
assumptions, spinners gated on `host.opened && mainTab === 2` with
unassigned channels staying still, and geometry has no NaN/overlap issues;
`_AQUA_FAN_MAX_CACHE` keys on channel, never caches `None`, is correctly
*not* cleared by `run_tick` (configured limit, not a measurement), and the
RPM% text derives from the same call; `caseDiagramLayout` is in schema
(enum king95/ridge), defaults, and both radio values agree with the code.

## R8-1 (S2) — Case-tab dropdown options rebuild every sampler tick

- **Where:** `Panel.qml:289–294` (`caseSensorOptions`), via
  `caseSensorOptionLabel()` → `defaultKeyFor()` → `defaultBindings` →
  `metrics` (reassigned every sample); FlatDropdown's option Repeater
  (FlatDropdown.qml:165).
- **What:** The options array gets a new identity each sample, so an open
  Case-tab dropdown recreates its rows every 1–4 s tick — hover highlight and
  `currentIndex` reset mid-browse. The Window tab avoided this by reading the
  signature-gated `sensorCatalog` cache; the Case tab reintroduced the live
  `metrics` dependency through the label function.
- **Fix:** Cache `caseSensorOptions` by signature (catalog sig + rendered
  label string + enabled-set), same pattern as `rangesSensors`/`rangesGroups`
  — or have `caseSensorOptionLabel` read the cached catalog/default-snapshot
  instead of live `metrics.defaults`.
- **Verify:** Open a Case dropdown, wait 10 s while hovering → rows keep
  identity, highlight stays.

## R8-2 (S2) — Case pick-your-own channels can never be unassigned

- **Where:** `setBinding()` (`Panel.qml:687–696`, deletes only on empty pick)
  + no sensor dropdown offers a blank option (only the AI-agent list does).
- **What:** Once a Ridge channel (VRAM/case/RAM temp, fans) is assigned there
  is no way back to hidden — but the intro text promises "stays hidden until
  you assign it" (`SettingsPopup.qml:1558`). Also, a stale stored binding
  whose sensor disappears shows the raw key in the Case trigger (FlatDropdown
  `currentLabel` falls back to `value`) while the Window tab silently falls
  back to the default.
- **Fix:** Give the Case-channel dropdowns a blank "— hidden —" option
  (value `""`) for the pick-your-own rows, or a small clear button. The
  existing `setBinding("")` deletion path then becomes reachable as
  designed.
- **Verify:** Assign a channel, clear it → dropdown blank, diagram element
  hidden; intro text matches behaviour.

## R8-3 (S3) — Fan-alarm toasts can't name Ridge-only channels

- **Where:** `targetForSensor()` (`Panel.qml:1801–1806`) scans only
  `windowTargets`; the Ridge channels (`gpu-fan-1/2`, `exhaust-fan`,
  `intake-fan`, `cpu-fan`) aren't there, so a stalled fan bound through one
  toasts with the key-derived `fanLabel()` ("Aquaero fan1") while the Case
  tab calls it "GPU fan 1"/"Top Exhaust Fan". Also `targetForSensor` returns
  the *first* window target bound to a key, so a sensor shared between an
  Extra-Sensors slot and a Case channel wears whichever comes first.
- **Fix:** Include the Case-only channel names in the lookup (a small
  channel-id → display-name table shared with `caseSensorRows`), or prefer
  the user's Window rename over the first-target default.
- **Verify:** Stall a fan bound through a Ridge channel → toast uses the
  Case-tab name.

## R8-4 (S3) — Duplicate-chip sensors are indistinguishable in lists

- **Where:** `bin/omasysinfo:1370–1402`: duplicate chips get a `#N` key
  suffix but `name`/`short` stay identical (two spd5118 DIMMs → two
  "spd5118 temp1" rows in every picker with the same label); also
  `HWMON_OVERRIDES` keys on `(chip, base)`, so a hypothetical second
  aquaero would masquerade as "Fan 1 RPM".
- **Fix:** Append the `#N` suffix to `name`/`short` for duplicate chips (or
  their DIMM slot labels from `dmi`/`label`), and key overrides on
  `(chip_key, base)` including the suffix.
- **Verify:** Simulate two same-name hwmon chips → picker shows
  distinguishable labels.

## R8-5 (S3) — Ranges-row labels lag a Window-tab rename by up to one tick

- **Where:** `noteRangesSensors()`/`noteRangesGroups()` run only from
  `applySample` (`Panel.qml:1720–1722`); `setName()` (`:697`) doesn't call
  them.
- **What:** A renamed Ranges row shows the old label until the next sample
  (2–4 s at current cadence; indefinitely while the sampler is stalled).
  The signature machinery is correct once it runs.
- **Fix:** Call `noteRangesSensors()` + `noteRangesGroups()` at the end of
  `setName()` (and any other rename path).
- **Verify:** Rename a Window target → Ranges row updates immediately.

## R8-6 (S3) — Case-tab intro text contradicts the dropdowns

- **Where:** `SettingsPopup.qml:1558` ("CPU and GPU temps are automatic")
  vs the live dropdowns on those rows whose picks change the diagram
  (`CaseDiagramRidge.qml:320–321` follows `boundVal("cpu-temp")`).
- **Fix (default direction):** update the text to match the code — e.g. "CPU
  and GPU temps default to their usual sensors; pick another if you like" —
  unless the user prefers locking those rows (bigger change, ask first).
- **Verify:** Intro text no longer claims the two rows are unpickable.

## R8-7 (S4) — Casing + blank-state asymmetry (needs a user decision — do not guess)

Two design choices, both cosmetic; ask the user, then apply whichever is
picked:
1. **Casing:** `SettingsPopup.qml:39–61` mixes Title Case ("Top Exhaust Fan",
   "CPU Fan") with sentence case ("CPU temperature", "GPU fan 1") in one
   column. Pick one convention for the Case-tab labels and apply it to the
   rows + the diagram captions so they stay in sync.
2. **Blank-state asymmetry:** Case-tab aq-fan rows read
   `windowBindings[target] || ""` (blank) even though `aq-fan-1..4` have
   automatic defaults feeding the Extra Sensors section — the same target
   shows "bound" on the Window tab and "blank" on the Case tab. This matches
   commit 7022cf5's design ("dropdowns start blank except CPU/GPU"), so
   either keep it and document it, or show the effective default like the
   Window tab does. Either is acceptable; consistency is the goal.

## R8-8 (S4) — Dead code + stale comments from the revert cycle (straight deletions)

Delete, then re-run `qmllint` + one sampler run to confirm nothing broke:
- Unused functions: `targetName()` (CaseDiagramRidge.qml:95–101), `aqName()`
  (CaseDiagram.qml:95–101), `tempText()` (CaseDiagramRidge.qml:354),
  `infoSectionHas()` (Panel.qml:770), `netShort()` (bin/omasysinfo:1566,
  comment at 1541 still references it — remove the reference too).
- Stale comments: CaseDiagramRidge.qml:459–460 (captions show the hard-coded
  role name + RPM, not the "panel label"); sampler memo comment
  (bin:179–183) says "these memos live for exactly one sample" — add a note
  that `_AQUA_FAN_MAX_CACHE` is the deliberate exception (configured limit,
  persists across loop ticks).

## R8-9 (S4) — Structure/polish (each independent, listed smallest first)

- Ridge GPU thermometer x hardcoded `560` (CaseDiagramRidge.qml:538) — use
  `L.gpuX + L.gpuW + L.blockThermoDx` (=558); visual-diff the CASE tab after.
- The layout radio hardcodes the two options (SettingsPopup.qml:1514/1540)
  instead of iterating the manifest enum — only worth doing if a third
  layout is planned; otherwise leave.
- Every fresh one-shot sampler invocation re-pays the ~1.8 s `fan_max`
  warmup (cache is per-process) — fine; add one sentence to the
  `aquaero_fan_max()` docstring.
- ~90 lines of helpers duplicated verbatim between CaseDiagram.qml and
  CaseDiagramRidge.qml (`sensorVal`/`boundVal`/`selSensor`/`selVal`/
  `dieColor`/`rangeStyle`/`rangeSpin` + palette). Extract the shared
  plumbing into one file both diagrams consume — do this as its own focused
  task with the usual backup + visual pass, since it touches every CASE
  colour/rate path (a future one-side fix like R2-2 currently has to be
  applied twice and can silently miss).

## R8-10 (S4) — Docs

- HANDOFF.md has no entries for the Ridge diagram, the
  `caseSensorOptionLabel` relabelling fix, or the exhaust/intake/CPU-fan
  channel split (they live only in commit messages) — add a short section
  pointing at the commit range.
- Document the fan_max staleness consequence: the RPM% text and the
  `max_value` sensor field are frozen per process, so changing fan limits in
  Aquasuite mid-session updates only after a shell restart (or a one-shot
  run).

---

# Round 9 — review of the Round-8 fixes (2026-12-21 night)

**Status: R8 fixes are all in and correct. Only the two small fixes below
(R9-1, R9-2) remain to be applied. Nothing else in this round needs code
changes.**

Snapshot: commit `f4938f1`, `Panel.qml` 5,215 lines, `CaseDiagram.qml` 797,
`CaseDiagramRidge.qml` 564, `bin/omasysinfo` 2,205. `py_compile` OK, tests
3/3, `qmllint` 0 errors on all seven QML files, deployed md5s match.

**What the R8 fixes did (all verified working — background, no action):**

- **R8-1 (options cache):** the Case-tab dropdown lists are now built once
  into `caseSensorOptions` (Panel.qml:289–308) instead of recomputing every
  sample tick. The cache is refreshed (a) once per sample in `applySample`,
  and (b) immediately when the user renames a target in `setName`. So open
  dropdowns no longer flicker/reset mid-browse.
- **R8-2 (undo a pick):** Case-tab rows whose target has NO automatic
  default now show a "— hidden —" entry (value `""`). Choosing it calls
  `setBinding("")`, which deletes the stored binding, and the diagram
  element hides. Two safety properties confirmed: `boundKey()` validates a
  stored binding against the live sensor catalog (a stale key shows as
  hidden, not as raw text), and the diagram's `selSensor()` reads only
  explicit bindings, so clearing really hides the element.
- **R8-3 (toast names):** `caseChannelNames` (Panel.qml:519–533) maps the
  five Ridge channel ids (`gpu-fan-1`, `gpu-fan-2`, `exhaust-fan`,
  `intake-fan`, `cpu-fan`) to display names; `targetForSensor()` checks
  these channels too, so a fan-alarm toast can now say "Top exhaust fan"
  instead of "Aquaero fan1".
- **R8-4 (duplicate chips):** when two hwmon chips share a name, the second
  gets `#2` in its `name`/`short` (live output: "spd5118 temp1" vs
  "spd5118#2 temp1"). IMPORTANT: the sensor **key format did not change**
  — `hwmon.{chip_key}.{base}` already carried the suffix — so no saved
  setting needs migrating, the first instance keeps its unsuffixed key (so
  `HWMON_OVERRIDES` and `build_defaults` preferred keys still match), and a
  hypothetical second aquaero no longer masquerades as "Fan 1 RPM".
- **R8-5..R8-10:** rename now refreshes the Ranges rows immediately; intro
  text matches the dropdowns; casing resolved to sentence case; the
  blank-vs-default asymmetry resolved by showing the effective default;
  dead helpers deleted (`targetName`, `aqName`, Ridge `tempText`,
  `infoSectionHas`, `netShort`) with the genuinely-used
  `tempTextCentred`/`tempTextRight` kept; Ridge thermometer x now uses the
  layout constant (`gpuThermoX`); `_AQUA_FAN_MAX_CACHE` docstring and
  HANDOFF notes added.

## R9-1 (S3) — DO THIS FIRST: "— hidden —" is missing on several Case rows, so a pick there is still permanent

**The problem, step by step.** The Case tab has two kinds of rows:

1. Rows with no automatic default (Ridge's pick-your-own channels). These
   got the "— hidden —" option in R8-2 and work.
2. Rows WITH an automatic default (ridge `vram-temp`/`ram-temp`, king95
   `aq-temp-1..4`, `aq-fan-1..4`). The R8-2 code only adds the blank option
   when `defaultKeyFor(target)` is empty (`SettingsPopup.qml:1589–1590`),
   so these rows never see it. But their diagram elements hide whenever
   there is no EXPLICIT binding — `selSensor()` in `CaseDiagramRidge.qml`
   (:439, :533) and the aq gates in `CaseDiagram.qml` (:218–229, :597–773)
   read `windowBindings` directly, no default fallback.

   Result: once you pick a sensor on one of those rows, the element shows
   and the pick can never be undone — the "— hidden —" escape hatch R8-2
   added doesn't reach them. (Also: `defaultKeyFor` returns the raw key
   with no existence check, `Panel.qml:501–503` — on a machine without an
   Aquaero the aq rows default to a nonexistent key and still offer no
   blank.)

**Fix:**
- In `SettingsPopup.qml` (~l.1589), offer the "— hidden —" blank option
  whenever the row is a Case pick-your-own row — the simplest correct rule
  is: show it when the row's target id appears in the Case channel list
  (`caseChannelNames` keys in Panel.qml), regardless of whether a default
  exists.
- Optionally (defensive), make `defaultKeyFor` return `""` when the default
  key has no live sensor (`sensorByKey(key)` null) so rows default to
  blank on machines lacking that hardware. Check callers first — some may
  rely on the raw key.

**Verify:** pick a sensor on the ridge vram-temp row → the element shows;
select "— hidden —" → the element hides and the dropdown stays blank. On a
machine without Aquaero, aq rows offer "— hidden —" and start hidden.

## R9-2 (S4) — DO THIS SECOND: disabling a sensor doesn't refresh the Case dropdowns/Ranges rows immediately

**The problem.** `toggleSensorEnabled()` (Panel.qml:250–252) persists
`disabledSensors` but never refreshes the caches. The Case-tab options and
the Ranges rows only rebuild on the next sampler tick (2–4 s; forever if
the sampler is stalled) — same class as R8-5, only the disable path was
missed.

**Fix:** at the end of `toggleSensorEnabled()`, call
`noteCaseSensorOptions()`, `noteRangesSensors()` and `noteRangesGroups()`
(the same calls `setName()` already makes — mirror those).

**Verify:** untick a sensor in the Sensors tab → it disappears from the
Case dropdowns immediately (not after seconds).

## R9-3 (S4, no action — recorded so it isn't rediscovered)

`targetForSensor()` (Panel.qml:1828–1831) returns the FIRST window target
bound to a sensor, so a sensor feeding two renamed targets wears whichever
comes first in toast text. Deliberately accepted in R8-3. If it ever
matters, prefer the renamed target over the first match — a one-line
comparison in the loop. Do not change it now.

---

# Round 10 — review of the helper extraction, generic Extra Sensors, and the alert rework (2026-12-22)

Snapshot: commit `b2dc069`, `Panel.qml` 5,424 lines, `CaseDiagram.qml` 652,
`CaseDiagramRidge.qml` 435, `DiagramHelpers.js` 230, `ProcTable.qml` 930,
`bin/omasysinfo` 2,290, plus new `tests/test_static.py`. `py_compile` OK,
sampler tests 8/8, static tests 7/7 (<1 s), `qmllint` 0 errors on all seven
QML files, deployed md5s match, live shell log clean.

**Verified sound (do not re-litigate):** the `DiagramHelpers.js` extraction
(no local `DH` shadowing anywhere — checked both files; all 14 helpers used,
signatures match every wrapper; no `Qt.*` in the JS, `parseColor()` shape
matches `hexColor`/`blendColor`/`fadeColor`; no divergence between the two
diagram files — remaining per-file bodies are genuinely layout-specific);
keep-both-diagrams-instantiated (both `fanSpin` timers require
`opened && mainTab === 2 && diagram.visible`, so the hidden diagram's timer
stops; neither diagram writes any `host.*` property; height stable via
`Math.max`); the fan-speed quartering applied identically in both files;
generic Extra Sensors mapping (king95's old `aq-temp-1/2/3` →
`extra-sensor-1/2/3`, `aq-fan-1..4` → `extra-sensor-7..10` via the
migration remap; Aquaero machines resolve to the same hwmon keys as the old
hardcoded defaults; the alert loop guards all 12 slots for kind);
`setBinding("")` → `unboundTargets` blocks defaults from sneaking back and
the "no sensor" option now covers all Case rows except cpu/gpu-temp (the
R9-1 rule); the alert rework (banner naming the cause, bar tooltips, hidden/
wrong-kind guards in temp alerts, `targetSensorKind` +
`DiagramHelpers.targetKindMismatch` across `selSensor`/`rangeSpin`/
`rangeStyle`, `targetForSensor`/`keyStatColor`/disk & RAM alert loops
skipping hidden or non-usage sources) — all present and pinned by
`test_hidden_and_kind_mismatched_sources_never_leak`; sampler cache-clear
list still correct with the new code (`_RANGES_CACHE` intentionally
survives ticks with self-validation); manifest 35→37 keys consistent both
ways (enforced by `test_manifest_schema_matches_qml`).

## R10-1 ✅ (S3) — king95 "coolant" readouts render any bound kind as °C (vacuous kind guard)

> ✅ **DONE 2026-12-22** — `targetSensorKind()` now returns a fixed `"temp"` for
> `extra-sensor-1/2/3` (the king95 coolant/thermometer sites) and a fixed
> `"fan"` for `extra-sensor-7/8/9/10` (its fan/pump channels), so the existing
> `targetKindMismatch` guard rejects wrong-kind bindings there instead of
> drawing an RPM reading through the °C path. Slots 4/5/6/11/12 stay generic
> (kind of the bound sensor) per the user's "just extra sensor slots" rule;
> the Ridge diagram uses no extra-sensor slots and is unaffected.

- **Where:** `CaseDiagram.qml:110–120` (`extraSensor`/`boundVal`) +
  `Panel.qml:571–580` (`targetSensorKind`).
- **What:** For `extra-sensor-*` targets, `targetSensorKind()` returns the
  *bound sensor's own kind*, so `targetKindMismatch()` compares `s.kind`
  against a `want` derived from the same `s` — always equal, never rejects.
  Binding a fan/usage/power sensor to the "CPU rad coolant" dropdown (which
  offers all enabled sensors) draws its value through `fmtT` ("45°") on a
  thermometer and colours the coolant loop against a 20–40 °C default.
  The Ridge equivalents (cpu/gpu/ram/vram/case-temp) are properly
  kind-coded; only the three king95 generic temp slots are exposed.
  Cosmetic wrong-unit readout, user-induced.
- **Fix:** Give `targetSensorKind("extra-sensor-N")` a fixed kind for slots
  1–4 (temp) and 7–12 (fan) when the slot's target is one of the coolant/
  thermometer sites — the slots have known display semantics in the king95
  diagram (temps as °C, fans as RPM). Then the existing
  `targetKindMismatch` guard starts rejecting mismatches there. Leave
  slots 5/6/12 (unbound generics) as pass-through.
- **Verify:** Bind a fan sensor to "CPU rad coolant" → the row shows no
  wrong-unit readout (element hidden or shown with correct unit).

## R10-2 ✅ (S4) — Alert banner and bar tooltips don't escape rich-text

> ✅ **DONE 2026-12-22** — the alert banner Text now sets
> `textFormat: Text.PlainText`, so renames containing `<…>` render literally.
> The two tooltip strings need no change: they feed `tooltipText` on
> Omarchy's `Button`/`BarIconButton`, whose ToolTip contentItem already
> renders `Text.PlainText` (checked `/usr/share/omarchy/shell/Ui/Button.qml`
> l.158–159) — the review's "if their host control renders rich text"
> conditional is not met.

- **Where:** `Panel.qml:3271` (`text: "Alert: " + root.alertSummary`, no
  `textFormat`, no `escXml()`); tooltip concatenations at l.2853 and l.2890.
- **What:** Cause strings embed user renames and sensor names; a rename
  containing `<…>` renders as markup in the banner (AutoText). The wifi
  rows already use `escXml()` — the banner doesn't.
- **Fix:** Set `textFormat: Text.PlainText` on the banner (simplest — no
  markup needed) or wrap `alertSummary` in `escXml()`. Same for the two
  tooltip strings if their host control renders rich text.
- **Verify:** Rename a sensor to `<b>x</b>` → banner shows the literal
  text.

## R10-3 ✅ (S3, resolved: collapse) — a section whose targets are all "no sensor" keeps an empty header

> ✅ **DONE 2026-12-22** — user decision: an all-"no-sensor" section collapses
> (header + frames gone), like a fully unticked one. Implemented via a new
> `sectionTargetLive(id)` (= `windowTargetEnabled(id) && boundKey(id) !== ""`):
> `sectionHasVisibleTarget` and `diskCardVisible` now count only targets that
> resolve to a live sensor, so explicitly unbound targets (and text/info
> targets that never bind one) no longer keep a section alive. The review's
> literal "treat `k === ""` as not visible in `windowTargetVisible`" would
> also have hidden every info row (kernel/uptime/models/ESSID) — the
> discriminator is the stricter `boundKey` check instead. The System row needs
> no change: its targets are info-only and have no "no sensor" picker, so it
> already collapses via its section/target toggles.

- **Where:** `rawBoundKey()` returns `""` for `unboundTargets` and
  `windowTargetVisible()` treats `k === ""` as visible.
- **What:** Unticking a sensor removes its section header; setting every
  target in a section to "no sensor" leaves the header (and empty graph
  frames) in place. Asymmetric, deliberate-looking, but odd.
- **Decision for the user:** should an all-"no sensor" section collapse
  (like hidden sensors) or keep its frame? If collapse:
  `sectionHasVisibleTarget` should treat `k === ""` as not visible — one
  condition change; then verify each section header appears/disappears as
  targets are unbound/rebound.

## R10-4 (S3) — `gpu.fan` disappears for a tick when NVML partially fails

- **Where:** `bin/omasysinfo` `build_sensors()`: `fan_rpms = [None, 1500]`
  emits only `gpu.fan2` that tick.
- **What:** A binding/range/graph on `gpu.fan` blinks off for one tick and
  self-heals. Rare (NVML partial failure).
- **Fix (optional):** fall back to the last known good `fan.speed` or emit
  `gpu.fan` with the next available fan's value; or leave (self-healing).

## R10-5 (S4) — Fan % can exceed 100

- **Where:** `bin/omasysinfo` `hwmon_sensors()` fan text:
  `raw*100/rmax` with `rmax` = saved max or fixed 2000; a 3000 RPM header
  reads "(150%)".
- **Fix (optional):** clamp the displayed percent to ≤100, or accept as
  "above configured max is possible" and document it.

## R10-6 (S4) — `saved_sensor_ranges()` mtime cache edges

- **Where:** `bin/omasysinfo` l.~1392.
- **What:** (a) a same-second settings rewrite can serve one stale tick of
  ranges; (b) the file-deleted branch returns `{}` without clearing the
  cached mtime, so a recreate with an identical mtime stays stale.
  Edge-of-edge; the mtime validation is otherwise the right call for
  `--loop`.
- **Fix (optional):** store `(mtime_ns, size)` instead of mtime, and clear
  the cached mtime in the deleted branch.

## R10-7 ✅ (S4) — `DiagramHelpers.js` is not linted and lacks a trailing newline

> ✅ **DONE 2026-12-22** — appended the trailing newline; `tests/test_static.py`
> now lints `JS_FILES` (the repo's single `.js` file) alongside `QML_FILES`
> in `test_qmllint_no_syntax_errors`. qmllint gives JS limited checks (no QML
> type resolution) but catches syntax errors — noted in the test comment.

- **Where:** `tests/test_static.py` passes only `*.qml` to qmllint;
  `DiagramHelpers.js` has no final newline.
- **Fix:** add the .js file to the static test's qmllint invocation (and
  note that QuickShell-adjacent JS gets limited checks), add the newline.
  This is the closest guard to the R9-era H-shadowing class short of a
  headless QML smoke-load (which would be the only real catch for that
  class — consider as a future test).

## R10-8 (S4, no action) — Weak tripwire tests noted

- `test_ranges_use_fixed_defaults_not_sampler_max` greps `\bs\.max\b` (a
  rename defeats it); `panel.count("model: 6") >= 2` can false-pass;
  per-function regexes are formatting-coupled. Acceptable as tripwires —
  don't strengthen unless they start firing spuriously.

---

## Quick verification checklist for the fixing session

1. `python3 -m py_compile bin/omasysinfo`, `python3 tests/test_sampler.py`
   (**8/8**) and `python3 tests/test_static.py` (**7/7**, includes the
   qmllint gate and the manifest-schema ↔ QML consistency check).
2. Tests: the old "items 2, 27, 28, 29" line referred to Round-1 findings
   (`bin/omasysinfo` `ai()` KeyError, wifi peak reset, disks statvfs race,
   misc backend hardening). All four are FIXED (Round 1 ✅) and mock-based
   tests for them were declined by decision (black-box CLI harness; loop
   tests would be flaky against live Aquaero I2C). **SKIPPED BY DECISION —
   do not write these tests, do not re-open the question.** The previously
   suggested schema-consistency and qmllint-gate tests now EXIST in
   `tests/test_static.py` — do not duplicate them.
3. Run `qmllint` on changed QML files; confirm no new errors beyond the existing
   `block-scope-var-declaration` warnings.
4. Deploy changed files (including `DiagramHelpers.js` when touched) to
   `~/.config/omarchy/plugins/omasysinfo/`, verify md5s,
   `rm -rf ~/.cache/quickshell/qmlcache && omarchy-restart-shell`, check the
   newest quickshell log for errors.
   NOTE (2026-12-21 incident): run this only at a moment the user accepts a
   desktop restart — the restart tears down and redraws the whole shell.
5. Manual exercises (Round 10):
   a. R10-1: bind a fan sensor to the king95 "CPU rad coolant" row → the
      diagram must not render the value as °C on a thermometer.
   b. R10-2: rename a sensor to `<b>x</b>` → the alert banner shows the
      literal text, no markup.
   c. R10-3 (after the user picks a behaviour): set every target of a
      section to "no sensor" → header collapses or stays, matching the
      decision.
   The old outstanding R5 checks (single toast at 100%, fan clamp 60000,
   hiddenSampleRate persistence, alarm-naming toasts) are ✅ user-verified
   as of the Round 9 outcome — no longer outstanding.
5. Manual exercises — do them in this order, they take a few minutes:
   a. **R9-1/R9-2 first** (the two fixes in this round): pick then "— hidden —"
      on the ridge vram-temp row and a king95 aq row; disable a sensor in the
      Sensors tab → Case dropdown updates immediately.
   b. **The outstanding R5 manual checks — exercise them NOW, do not leave
      them:** they verify live features, are quick, and are the last
      unconfirmed items in the doc:
      - R5-6: set `alertTempPct` to 100 with a range set → exactly ONE toast
        per crossing (not two).
      - R5-7: type `50000` into the fan-alarm field → it clamps to 60000.
      - R5-1: change `hiddenSampleRate` in settings → still there after
        shell restart.
      - Alarm naming: trigger a temp and a fan alarm → toast titles use the
        Window-tab/Ridge names (incl. Ridge channels, via R8-3's
        `caseChannelNames`). Set the fan alarm low (e.g. 900) with fans
        ~880 running, then back to 0.
6. After all fixes + checks: commit the round, per the usual convention
   (backup first if anything risky, then deploy/md5/cache-clear/restart/log
   per item 4).

---

## Post-Round-7 field finding — 2026-12-21 (fan_max cache fix, commit 4b45cf2) ✅ done, deployed, user-verified

Context for reviewers: the aquaero cadence complaint (ticks at 2-4 s instead
of ~1 s) was tracked from Round 5 onward. A reboot and a USB-isolation retest
(minimal USB config: mouse + soundcard + one keyboard; Keychron and hubs
unplugged; PSU power-cycle; fresh boot) are documented in HANDOFF.md.
Findings:

- The aquaero's individual HID round-trips are ~0.2-0.5 s per attribute
  (healthy: ~1-10 ms) and are **device-internal** — the isolation retest
  changed nothing. Host side fully ruled out.
- **Root cause of the tick cadence:** `aquaero_fan_max()` (bin/omasysinfo)
  read `fan{N}_max` for every aquaero fan channel on every sample, for the
  RPM% display. The aquacomputer_d5next driver does **not** cache `_max`
  attributes (unlike `_input`, which uses the 2 s STATUS_UPDATE_INTERVAL
  sensor-report cache — re-reads are 0 ms). Each `_max` read pays
  CTRL_REPORT_DELAY (200 ms, shared across processes) plus the slow HID
  round-trip → 4 channels ≈ 1-2 s per tick.
- **Fix:** `_AQUA_FAN_MAX_CACHE` — cached per process. The value is the
  channel's configured limit, not a live measurement. Read failures (None)
  are not cached, so transient errors retry next tick. First tick after
  start pays a one-time ~1.8-2 s warmup.
- **Verification:** 17 samples/25 s (was 6), mean gap ~1.2 s at rate=1. The
  bimodal 0.1 s/2.0 s gap pattern is expected — the driver's 2 s cache
  window (fast cached tick alternating with slow legacy-read tick). User
  confirmed the dashboard updates noticeably faster.
- **Reviewer notes:** the cache is intentional — do not remove it or
  re-read fan_max per tick. Trade-off: if the user changes an aquaero max
  RPM setting, the panel keeps the old scaling hint until the plugin
  restarts (acceptable; it is only a scaling hint, and the panel
  auto-scales when the value is 0).


### Fixing session outcome (2026-12-21, commit f4938f1)

All ten findings fixed per the plan above (R8-7 applied as decided:
sentence-case labels + triggers show the effective default). R8-9's large
item — extracting the ~90 duplicated helper functions shared by
CaseDiagramRidge/CaseDiagram — is deliberately left for its own focused
task. py_compile OK, tests 3/3, qmllint 0 errors, deployed + shell
restarted, log clean, settings intact. User manually verified: "looks
good".


### Round 9 fixing-session outcome (2026-12-21, commit 0aa47cc)

R9-1 and R9-2 applied per the plan above. R9-1: the "— hidden —" option is
now offered on every Case row except CPU/GPU temp (the only rows whose
diagram elements always show via their default); the doc's caseChannelNames
parenthetical only covered the five Ridge fan channels, so the target-id
rule was used instead. As agreed, the trigger keeps showing the effective
default (R8-7) — after picking "— hidden —" the element hides and the
trigger snaps back to the default's name rather than staying blank. The
optional defaultKeyFor existence-check was skipped: boundKey already
validates the default via sensorByKey. R9-2: toggleSensorEnabled() now
mirrors setName()'s refresh calls. R9-3: no action, as recorded. The
"items 2, 27, 28, 29" test item was skipped by decision, per the checklist.

py_compile OK, tests 3/3, qmllint 0 errors, deployed + shell restarted,
log clean. User manually verified everything: the R9-1/R9-2 exercises AND
the outstanding R5 checks (R5-6 single toast at alertTempPct 100, R5-7
fan-alarm clamp to 60000, R5-1 hiddenSampleRate persistence, alarm-naming
toasts incl. Ridge channels): "they all look good". Round 9 closed.
