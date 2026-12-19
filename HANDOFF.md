# omasysinfo — session handoff (updated 2026-12-17)

Quickshell plugin for the Omarchy shell: a system-monitor dashboard card
(CPU/RAM/GPU/disk/WiFi/AI sections + a process table) that opens from the bar.

## Where things live
- Active repo: `/home/ecob/Projects/omasysinfo` — HEAD `27da30b` + uncommitted changes below
- Remote: `https://github.com/ecob81/omasysinfo.git` (origin)
- Deployed copy: `~/.config/omarchy/plugins/omasysinfo/` (Panel.qml + manifest.json)
- STALE, do not use: `/home/ecob/Projects/omasysinfo-backup`, `/home/ecob/Work/omasysinfo`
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
