# Review 2 — polish pass + portability findings (2026-12-28)

Context: after the 1.5.0 appearance work and the settings-split refactor, the
user asked for (a) one more polish/bug-smash pass and (b) a list of anything
that could break when installing on **another system with different
hardware**. Each item below is written so an AI (or human) can act on it
without re-doing the investigation.

## How to work on these

- Read `AGENTS.md` first (context-efficient workflow: `scripts/outline.sh`,
  `rg -n`, read ≤200–300-line slices). `docs/MAP.md` maps every file.
- All sampler code is `bin/omasysinfo` (Python 3, stdlib only — no pip deps).
- Verify with: `python3 tests/test_static.py`, `python3 tests/test_sampler.py`,
  `qmllint *.qml settings/*.qml appearance/*.qml` (no `[syntax]` lines), then
  deploy changed files to `~/.config/omarchy/plugins/omasysinfo/` and run
  `scripts/restart-shell`; check the newest
  `/run/user/1000/quickshell/by-id/*/log.qslog` for QML errors.
- Every fix needs fresh evidence (log line, screenshot, or command output),
  not just "should work".
- Update `docs/MAP.md` / `CHANGELOG.md` in the same change.

---

## A. Polish / bug-smash findings (this pass)

### A1. One-colour mode vs the alert red (medium, design)

> **RESOLVED by user decision (2026-12-28):** not exempt-from-override —
> full unification. One "Alarm red" setting (the `Urgent` role, relabelled)
> drives the alert red-out, graph redline, range heat blend, >=90% warnings
> and error text, and overrides other colour settings while an alert is
> latched (bar blends set `activeColor: palUrgent`). The `GraphHot` role was
> removed; its consumers use `palUrgent`. Icons keep category colours during
> alerts (explicit font tags beat the blend). Pinned by
> `test_unified_alarm_colour`.
- **Where:** `Panel.qml` `palColor()`, `uiUrgent` (= `palColor("Urgent", …)`),
  bar-red Loader at ~line 3246 gated on `alertRedText`.
- **Issue:** the "Urgent red" chrome role is now user-overridable, and the
  alert system's red bar/red top-bar text flow through it. A user who picks a
  yellow/green Urgent colour loses the visual "something is wrong" signal
  that thresholds rely on (UsageWarn/levelColor ≥90% also use `uiUrgent`).
- **Suggested fix:** keep Urgent overridable but exempt the *alert-latched*
  state from role overrides — e.g. alert paths call a dedicated
  `alertColor()` that returns the plugin/theme urgent colour and ignores
  `appearanceOverrides["Urgent"]` (one-colour mode may still apply). Or add a
  one-line note under the Urgent picker. Pick one and implement; add a static
  test guarding whichever is chosen.

### A2. Settings readability under extreme chrome picks (low)

**PARTIAL (2026-12-29):** the trap is defused — "Reset colours" now paints with
`uiChrome.accent` (the theme/default accent), which `appearanceOverrides`
cannot touch, so the escape hatch stays visible even when the user's own
Accent override hides it. The full minimum-contrast guard is still open: the
settings tabs bind `host.ui*` directly in ~230 places, so a settings-scoped
guard needs either a new resolution layer for the popup or an app-wide change
(the review deliberately scoped it to settings). Not a low-hanging fix.
- **Where:** `Panel.qml` chrome roles (`Muted`, `CardFg`, `CardBg`); the
  settings popup (`SettingsPopup.qml` + `settings/*.qml`) renders with them.
- **Issue:** picking a near-background Muted/foreground colour makes the
  settings UI unreadable; the user's only way back is the "Reset colours"
  link (accent-coloured — also overridable).
- **Suggested fix:** minimum-contrast guard: when computing a role's effective
  colour for settings surfaces, if contrast vs `uiBackground` is below ~2:1,
  fall back to the un-overridden chrome value (log nothing, render only).
  Keep raw override values stored so the swatch still shows the pick.

### A3. RangeColorPicker popup clamping edge cases (low)

**FIXED (2026-12-29):** `positionPopup()` now shrinks the popup to the window
width (min 60px) before the x clamp runs; the contentItem/svArea/hueBar/preset
Flow are width-bound to the popup, so they shrink with it and the SV/hue
canvases redraw at the new size. Recomputed from `spectrumWidth` on every
open, so widening the window restores the full size next time.
- **Where:** `appearance/RangeColorPicker.qml`, `positionPopup()`.
- **Issue:** the vertical flip works, but if the settings window is ever
  narrower than the popup (`spectrumWidth + padding`) the horizontal clamp
  `Math.min(0, maxX)` can still leave the popup clipped at both edges.
- **Suggested fix:** in `positionPopup()`, also compute
  `popup.width = Math.min(popup.width, winW - 2 * popup.padding)` before
  clamping x. Verify by temporarily shrinking the settings contentWidth.

### A4. `palWifiGraphBg` bypasses the palette pipeline (low, consistency)

**FIXED (2026-12-29):** behaviour kept, comment added above the property
explaining the deliberate two-level fallback (own pick → Graph background with
overrides) that `palColor()` can't express, plus a pointer to the test that
pins the resolution order.
- **Where:** `Panel.qml` `palWifiGraphBg`.
- **Issue:** it reads `root.appearanceOverrides.WifiGraphBg` directly instead
  of going through `palColor`, so any future change to resolution order
  (e.g. A1-style exemptions, new migration of the role id) must remember this
  one-off. It already caused one special case in
  `test_appearance_roles_independent_per_sensor`.
- **Suggested fix:** leave behaviour as is, but add a comment above
  `palWifiGraphBg` cross-referencing the reason and the test, or factor a
  `palColorForWifiBg()` used by both.

### A5. GraphCanvas transparent-colour sentinel (low, fragility)

**FIXED (2026-12-29):** `paintGraph()` now tests the sentinels with
`root.colourSet()` — an explicit alpha check that handles both 0xAARRGGBB
numbers and colour objects (transparent is 0 under both; an opaque-black pick
no longer risks being mistaken for "unset") — for `bgFill`, `negLineColor`,
`overlayColor` and `overlay2Color`. GraphCanvas docblock updated to match.
- **Where:** `GraphCanvas.qml` header comment; `Panel.paintGraph()` fallbacks
  (`canvas.bgFill || root.palGraphBg` etc.).
- **Issue:** the "transparent = falsy" trick relies on QML colour→JS number
  conversion (0xAARRGGBB). A future Qt/quickshell change or someone setting
  an opaque colour by default would silently break the fallbacks.
- **Suggested fix:** replace the truthiness test with an explicit
  `canvas.bgFill.a > 0` style check (or `Qt.color(...).alpha`) in
  `paintGraph`, and note it in the GraphCanvas docblock.

### A6. Appearance-tab height on smaller screens (low, verify)

**VERIFIED (2026-12-29), no change needed:** rows are 18px tall with
`Style.font.bodySmall` = 11px (`fontPx(0.917)`); even at inflated font scales
the text clears the row, so nothing clips at 1080p or below. The popup scrolls
as designed.
- **Where:** `appearance/AppearanceTab.qml` (compacted to 18px rows,
  4px spacing).
- **Issue:** compaction was verified at 3440×1440. On 1920×1080 the settings
  popup caps height and the Appearance tab will scroll — acceptable, but
  confirm nothing clips mid-row (row height 18px with `font.bodySmall`).
- **Suggested fix:** verify at 1080p; if rows clip, raise row height back to
  20px only for the two-column grid (keep the reduced spacing).

---

## B. Portability / different-hardware findings

Priority order: P1, P2, P5, P6, P4, P7, then the rest.

**Batch status (2026-12-29):** all twelve addressed — P1–P7, P9, P12 fixed;
P8 partially (caveats documented; identity-key redesign deferred); P10
documented (optional `gpu_partial` marker deferred); P11 verified (3.8-clean)
with the README floor updated.

### P1. Absolute binary paths (high)
**FIXED (2026-12-29):** `SUDO`/`NVIDIA_SMI`/`VRAM_TEMP_HELPER` resolved once
at startup via `shutil.which` with the old absolute paths as fallback; all
four privileged call sites use them. `sudo -n` semantics unchanged.
- **Where:** `bin/omasysinfo` — `/usr/bin/sudo` (rapl_energy_uj ~line 424,
  dmidecode ~line 469, nvidia pmon ~line 633, vram-temp ~line 1191);
  bare `nvidia-smi`, `iwgetid`, `iw`, `lspci`, `notify-send` use PATH.
- **Issue:** on some distros sudo lives at `/usr/bin/sudo`, on others
  `/usr/local/bin/sudo` or `/bin/sudo`; nvidia-smi can be under
  `/usr/bin` or a driver-specific path. A missing absolute path silently
  disables those readings even when the tool exists.
- **Fix:** resolve once at startup: `SUDO = shutil.which("sudo") or "/usr/bin/sudo"`
  (and likewise for nvidia-smi / the vram-temp helper); fall back to PATH
  lookup before giving up. Keep the `sudo -n` semantics unchanged.

### P2. RAPL CPU power is Intel-only (high)
**FIXED (2026-12-29):** `rapl_path()` discovers the zone: `intel-rapl:0`
stays the first candidate, then any powercap zone named for the package
domain (e.g. `amd-rapl`), then the first zone with a counter; cached and
re-scanned when the cached path disappears. Verified on this machine
(AMD with `intel-rapl:0` → unchanged, power reads).
- **Where:** `bin/omasysinfo` line 167: `RAPL_PATH =
  "/sys/class/powercap/intel-rapl:0/energy_uj"`.
- **Issue:** AMD and other CPUs expose their RAPL zone under a different
  powercap name (`amd-rapl:0` on newer kernels; some systems only have
  `intel-rapl:0` for the package but the CPU socket zone differs). On
  non-Intel systems CPU power shows `—` even though the kernel provides it.
- **Fix:** discover the zone: scan `/sys/class/powercap/*/name` for a zone
  whose name contains an energy-usable package (prefer a name matching the
  package/core domain, e.g. "package-0"/"core"), cache the path, and re-scan
  if it disappears. Keep `intel-rapl:0` as the first candidate for
  compatibility. Test on this machine (Intel → unchanged) and note the AMD
  case for the user's next AMD box.

### P3. Passwordless-sudo dependencies (medium, mostly documented)
**FIXED (2026-12-29):** the sampler records privileged reads attempted-and-
failed this tick (`PRIV_ATTEMPTED`; absent binaries are not recorded — sudo
can't fix those) and reports them as `doc.sys.priv_failed` plus a generated
`doc.sys.sudoers_hint` with the exact lines. The Bar tab's new SYSTEM
section lists them and shows the hint. Sudoers is never written.
- **Where:** README "Optional privileged reads"; four `sudo -n` calls in
  `bin/omasysinfo`.
- **Issue:** on another system the user may not have passwordless sudo for
  `dmidecode` / RAPL cat / `nvidia-smi pmon` / the vram-temp helper. The
  sampler degrades to `—`, but the user gets no explanation.
- **Fix (UX, not sampler):** in the Other settings tab, show a one-line
  status of which privileged reads are currently unavailable (the sampler
  can report them in the doc, e.g. `doc.priv["dmidecode"] = false` on first
  failure), with the exact sudoers lines to add. Do not attempt to write
  sudoers.

### P4. Stay-open mode depends on a patched system file (high for installs)
**FIXED (2026-12-29):** README gained the install/re-apply step (the
`sudo patch ...` command from AGENTS.md plus the grep verification). Runtime
detection lives in the sampler rather than a QML FileView: `doc.sys.
keyboard_patch` checks the system KeyboardPanel for the patched
`keyboardFocus` line (or the upstream `keyboardWhenYielding` option), and
the Bar tab SYSTEM section shows a one-line hint when it's missing.
- **Where:** `patches/KeyboardPanel-keyboardWhenYielding-upstream.patch`,
  `patches/KeyboardPanel-yield-focus.patch`; `AGENTS.md` system-file section.
- **Issue:** stay-open (and its keyboard handling) relies on a local patch to
  `/usr/share/omarchy/shell/Ui/KeyboardPanel.qml`. A fresh install on another
  machine will not have it; stay-open silently behaves like the stock shell
  (panel closes on outside click, keys don't reach the dashboard).
- **Fix:** add an install step in README (apply `patches/` with sudo cp) and
  a runtime detection: the plugin can read the system KeyboardPanel for
  `keyboardWhenYielding` (FileView on that path) and, when absent, show a
  one-line hint in the Other tab instead of failing silently. Follow
  omarchy-contribute norms if upstreaming.

### P5. CPU temperature quick-path is AMD-only (medium)
**FIXED (2026-12-29):** the header fast path now tries `k10temp` →
`zenpower` → `coretemp` (temp1) in order, so Intel/zenpower machines get a
reading instead of None.
- **Where:** `bin/omasysinfo` ~line 2227: `k10 = hwmon_dir("k10temp");
  cpu_temp = read_int(k10/temp1_input) if k10 else None`.
- **Issue:** on Intel the CPU temp chip is `coretemp` (also `zenpower` on
  some AMD setups). The sensor *catalog* (line ~1670) knows both, but this
  fast-path fallback only checks k10temp, so the header CPU temp can be None
  on Intel machines even though a CPU sensor exists.
- **Fix:** try `k10temp`, then `zenpower`, then `coretemp` (temp1) in
  `hwmon_dir` order, or route this read through the same catalog lookup the
  Sensors tab uses so there is one source of truth.

### P6. Disk temperature coverage varies by hardware (medium)
**FIXED (2026-12-29):** (a) README documents `modprobe drivetemp` for SATA;
(b) new `_nvme_index()` walks the sysfs `device` symlink chain (6 levels)
for stacked mappers the slave walk can't resolve; (c) `disk_temp` prefers
the channel labelled "composite" over bare `temp1`, keeping the old
temp1 fallback when no labels exist, and the sensor key now matches the
channel actually read.
- **Where:** `bin/omasysinfo` `disk_temp()` ~line 89 (NVMe hwmon), plus the
  hwmon catalog.
- **Issue:** SATA disks only expose temperature via the `drivetemp` kernel
  module (often not loaded); NVMe mapping relies on `_resolve_block_dev`
  walking to `/sys/class/nvme/nvmeN` — LVM/mdraid/dm-crypt/bcache/.loop
  devices may not resolve, and USB bridges expose nothing. Also `temp1` is
  assumed to be the composite temperature.
- **Fix:** (a) document `modprobe drivetemp` in README as the way to get
  SATA temps; (b) in `disk_temp`, after resolving the block device, also try
  the sibling `device` symlink chain one level deeper for stacked mappers;
  (c) for NVMe prefer the hwmon channel named `composite` if present before
  falling back to `temp1`. Keep behaviour unchanged on this machine.

### P7. GPU family coverage (medium, verify)
**FIXED (2026-12-29, suggested scope):** `"xe": "GPU"` added to
`CHIP_CATEGORY` plus an `("xe", "temp1")` HWMON_OVERRIDES entry, so new
Intel GPUs surface as GPU sensors. Multi-GPU (iGPU+dGPU) stays the
documented single-GPU limitation — README Notes now says so.
- **Where:** `CHIP_CATEGORY` (~line 1349), `gpu()` discovery via
  `lspci -mm`, `hwmon_dir("amdgpu")` as the AMD/NVIDIA switch (~line 674).
- **Issue:** (a) new Intel GPUs on kernel ≥6.20-experimental use the `xe`
  driver, which is missing from `CHIP_CATEGORY`; (b) the AMD-vs-NVIDIA
  branch assumes exactly one discrete GPU ("first GPU only"); (c) laptops
  with an iGPU + dGPU pick whichever `lspci` lists first.
- **Fix:** (a) add `"xe": "GPU"` and an `("xe","temp1")` catalog entry;
  (b)+(c) document the single-GPU limitation in README, or (larger) list
  every GPU in the doc and let the Window tab bind per-card. Suggested
  scope: just `xe` now; multi-GPU stays a documented limitation.

### P8. Multi-interface / multi-NVMe naming (low)
**PARTIAL (2026-12-29):** the reboot caveat (hwmon `#2` suffixes can
reorder across boots, re-binding saved picks) and the VPN/default-iface
caveat are now documented in README Notes. The deeper fix — keying hwmon
identity on `realpath + chip + device model` — is deferred; carrier-
preferred WiFi selection too.
- **Where:** `wifi()` interface selection (default-route iface),
  `hwmon_chip_keys()` duplicate suffixing (`k10temp#2`).
- **Issue:** suffixing is stable per boot but hwmon enumeration order can
  differ across boots/kernels, which would silently re-bind saved sensor
  picks on another machine after a reboot. WiFi picks the route iface —
  fine, but VPNs (e.g. an active tun) can change the "default" iface and
  swap the counters mid-session (the state reset at line ~2222 already
  guards correctness, only the display flips).
- **Fix:** for hwmon identity, consider keying on
  `realpath + chip name + device model` (e.g. include the nvme model) so
  keys survive reordering; at minimum document the reboot caveat. For WiFi,
  prefer the interface with a carrier over pure default-route order.

### P9. Locale / number parsing from external tools (low)
**FIXED (2026-12-29):** `os.environ["LC_ALL"] = "C"` is set once at startup
before any subprocess spawns, so every external tool's output (iw, lspci,
dmidecode, nvidia-smi, sudo cat) is locale-independent. The sampler parses
nothing locale-sensitive otherwise.
- **Where:** `nvidia-smi` CSV parse (`float(parts[1])` ~line 623), `lspci`
  parsing, dmidecode parsing.
- **Issue:** these tools generally emit dot decimals, but a fully localized
  environment (LC_NUMERIC=de) can make `iw`/`lspci`/dmidecode output vary.
  The Python side parses with `float()`/`int()` which expect dots.
- **Fix:** set `env` with `LC_ALL=C` on the subprocesses that feed numeric
  parsers (one helper), so tool output is locale-independent everywhere.

### P10. Per-process GPU/VRAM visibility (low, kernel-dependent)
**FIXED (2026-12-30, marker implemented):** README Notes documents that
per-process GPU/VRAM on AMD reads other processes' fdinfo, which hardened
(`hidepid`) procfs or other users' processes can block — those processes
show no GPU column. The sampler now also sets `gpu_partial: true` in the
doc when an fdinfo/fd read fails with a permission error (process-exit
races are excluded), and the process table shows a persistent
"some processes' GPU data unreadable" hint next to the PROCESSES title
(latched in the Panel so it does not flicker between GPU-scan ticks).
- **Where:** `procs()` amdgpu fdinfo reads (`/proc/<pid>/fdinfo`).
- **Issue:** on kernels with `hidepid`-hardened procfs, or where the
  sampler's user can't read other users' fdinfo, per-process GPU/VRAM shows
  nothing for other users' processes (root's sudo pmon covers NVIDIA only).
- **Fix:** document the limitation; optionally have the sampler mark
  `procs.gpu_partial = true` when some fdinfo reads fail with EACCES so the
  UI can hint "some processes unreadable".

### P11. Python version floor (low)
**VERIFIED (2026-12-29), docs updated:** the sampler is 3.8-clean (no
walrus, no match statements, no `f'{x=}'`); README Requirements now says
"Python 3.8+".
- **Where:** `bin/omasysinfo` (stdlib only, no type syntax beyond 3.8).
- **Issue:** Omarchy pins a modern python3, but other systems may ship 3.8.
  Confirm no walrus/match/f-string `=` specifiers crept in
  (`rg -n ':=|match .*:$' bin/omasysinfo`), and state the minimum version in
  README (suggest "Python 3.8+").

### P12. Notifications (low)
**FIXED (2026-12-29):** `doc.sys.notify_daemon` answers True/False when a
D-Bus notification daemon replies, or None when the check itself can't run
(no dbus-send/session bus — the UI stays silent rather than claiming a false
negative). The Bar tab SYSTEM section shows a one-line hint on false; the
`notify-send` fallback path is unchanged.
- **Where:** `Panel.qml` `alertProc` (`notify-send`), with the R5-5 watchdog.
- **Issue:** missing `notify-send` is handled (FailedToStart guard), but on
  systems without a notification daemon the watchdog path is the only
  feedback. Fine to keep.
- **Fix:** none required; optionally surface "notification daemon not
  answering" in the same Other-tab status line as P3.

---

## C. Colour audit + final bug/polish pass (2026-12-29)

After the redline removal, the Line/Fill fade toggles and the black-readout
fix, audited every colour consumer and every sensor's range controls.

### C0. Verified OK (no action needed)

- **Readouts:** every numeric readout goes through `statColor` →
  `fadeColor` → `gradientColor`; every target prefix maps to a section
  (`cpu-`/`gpu-`/`ram-`/`vram-`/`wifi-`/`disk:`/`extra-sensor-`), with
  `targetSection` falling back to `keySection` for rebound keys.
- **Graphs:** primary/negative/overlay series share one `gStops` builder at
  the configurable band positions; the fill reuses the line's stops (Fill
  fade) and the stroke is gated by Line fade.
- **Bars:** UsageBar (swap/disk) uses `sectionStops` (section level — correct
  for section bars); per-core sparkline/bar colours go through
  `coreStatColor` → `statColor`; bar-widget values through `keyStatColor` →
  `statColor`.
- **Alarm red** is intentional where it remains: alert red-out, >=90 %
  warnings, the default gradient's top end, bar alert blends, error text.
- **Sensor coverage:** `rangesGroups` = windowTargets x resolved keys x
  enabled/detected sensors, so every sensor target gets a Min/Max row, a
  gradual tick and three stop pickers (Colours tab); rebound sensors get
  controls via their resolved key. Text-only targets (model, kernel, uptime,
  ESSID/IP, spec lines) have no sensor key and are correctly excluded.
- Latest shell log: zero invalid-colour warnings. `#aarrggbb` string
  concatenations (`palLabel` etc.) are accepted by Qt's rich-text parser —
  only `hexColor`'s malformed hex (the black-readout bug) was rejected.

### C1. FIXED: power overlays were flat (`heat = false`)

- **Where:** `Panel.qml` `paintGraph()` overlay branch.
- **Issue:** the cpu/gpu power lines (overlays on the usage graphs) never
  followed the range colours — drawn flat amber regardless of settings,
  since the overlay was introduced.
- **Fix (commit `21ccfca`):** `series()` takes a `heatKey`; overlays colour
  by their own sensor key (gradual tick + per-sensor/section stop cascade)
  against the canvas section's gradient, positioned by the overlay's own
  value on its own scale. Line fade still gates the stroke; overlays keep no
  fill. Regression-pinned.

### C2. FIXED: two-way negative direction used the primary sensor's controls

- **Where:** `Panel.qml` `paintGraph()` negative-series call.
- **Issue:** disk-write / wifi-up lines coloured by the PRIMARY (read/down)
  sensor's gradual tick and stops — the write/up sensor's own Ranges
  controls were dead for the line colour.
- **Fix:** the negative series now passes `extraKey` (= its own sensor key)
  as `heatKey`. Regression-pinned.

### C3. FIXED: stale fixed-band comments

- Comments in `Panel.qml` (4 spots), `settings/RangesTab.qml` and
  `docs/MAP.md` still described the gradient as fixed "70-80 / 80-90 /
  90-100 %" bands; the band positions are configurable (`rangeGradientBands`).
  Reworded to band-agnostic phrasing.

### C4. FIXED: disk rate readouts were flat (decided: fade them)

- **Where:** `Panel.qml` disk read/write text and `keyStatColor`'s rate branch.
- **Issue:** rate sensors have a gradual tick and stop pickers in Ranges, but
  their readout text ignored them (flat base colour); their graph lines did
  follow the gradient.
- **Fix (2026-12-29):** readouts and bar-widget values now route through
  `statColor` (raw value positioned in the sensor's range, Disks-section
  stops). Regression-pinned.

### C5. FIXED: vram-tj overlay line was flat

- **Where:** `Panel.qml` `paintGraph()` ov2 branch.
- **Issue:** the Tj readout faded, but the Tj overlay line on the VRAM graph
  was flat (`heat = false`) — same class as C1.
- **Fix (2026-12-29):** ov2 now passes `heat = true` + `extraKey2`, so it
  colours by the Tj sensor's own controls against the VRAM gradient.
  Regression-pinned.

### C6. FIXED: case-diagram colour fades were dead (missed in the first pass)

- **Where:** `DiagramHelpers.js` `rangeStyle()`.
- **Issue:** every live-coloured diagram element (CPU/GPU/VRAM blocks,
  thermometers, fan blades, pumps, coolant loops) called
  `host.fadeColor(base, value, rng)` without `section`/`key` — and
  `fadeColor` returns the flat base colour when no section is given, so the
  diagram's range fades did nothing. The gradual-off check was wired, which
  masked it (ticking a sensor off/on appeared to do nothing either way).
- **Fix:** `rangeStyle` now passes `host.targetSection(target)` and the
  resolved key — the diagram fades through the same sensor → section-ALL →
  section stops cascade as the dashboard readouts. Regression-pinned.

---

## Suggested order for the fixing agent

1. Run the two test suites + qmllint to establish a green baseline.
2. A1 (alert colour) — behaviour change, add a static test.
3. P1 + P2 (sampler paths + RAPL discovery) — pure sampler, add
   `tests/test_sampler.py` cases with fake `/sys` fixtures where possible.
4. P5 (CPU temp fallback) — small sampler change + test.
5. P4 (patch detection + README install step) — README + Other-tab hint.
6. A3/A5/A6, P6–P12 as time allows; each its own commit with evidence.
