# Changelog

All notable changes to omasysinfo are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
semantic versioning. Development builds toward the next release carry an
`-alpha.N` suffix (e.g. `1.5.0-alpha.1`); official releases are tagged
`vX.Y.Z`.

## [Unreleased]

### Changed
- Settings surfaces now enforce a minimum contrast against the background
  (2026-12-30, review2 A2): when a chrome-role pick (foreground, muted,
  accent, border) lands below 2:1 WCAG contrast against the background, the
  settings popup/tabs render the un-overridden chrome value instead — then
  black/white by background luminance as a last resort. The dashboard still
  honours picks exactly as chosen, raw override values stay stored (swatches
  show the pick), and "Reset colours" keeps painting with the immune theme
  chrome accent. New `AT.settingsSafeColor`/`contrastRatio` in
  appearance/AppearanceTheme.js (node-tested); Panel.qml exposes the
  `ui*Safe` variants the settings surfaces bind.
- Portability hardening (2026-12-29, review2 P1–P12): sudo/nvidia-smi/
  vram-temp resolve via PATH with absolute-path fallback; RAPL zones are
  auto-detected (intel-rapl:0 first, then package-domain zones like
  amd-rapl); the CPU temp fast path tries k10temp → zenpower → coretemp;
  the NVMe index follows the sysfs device symlink chain for stacked mappers
  and disk temps prefer the channel labelled "composite"; Intel's `xe` GPU
  driver is recognised; LC_ALL=C is set at startup. README: Python 3.8+
  floor, keyboard-patch install step, and caveats for SATA temps, single
  GPU, hwmon reordering and VPN interface swaps. Details: docs/review2.md.
- Review2 low-priority polish (2026-12-29): the colour popup now shrinks to
  fit narrow settings windows instead of clipping (A3); GraphCanvas colour
  sentinels are tested with an explicit alpha check (`colourSet`) instead of
  truthiness, so an opaque-black pick is never mistaken for "unset" (A5);
  "Reset colours" uses the theme chrome accent so an Accent override can't
  hide the escape hatch (A2, partial — full contrast guard still open);
  `palWifiGraphBg`'s deliberate palette bypass is now documented (A4);
  Appearance-tab rows verified not to clip at 1080p (A6, no change).
- Graph lines now follow the readout text's colouring exactly (2026-12-29):
  the line gradient is gated by the same per-sensor **gradual** tick as the
  value text (a sensor ticked off draws a flat line, one ticked on climbs from
  its base colour through its range stops), instead of the old global "Red fade
  at graph top" switch. Mapped sensors fade base → their section's range
  colours across the same bands the text uses; unmapped sensors draw flat in
  their base colour (the alarm-red graph redline — gate, Colours-tab checkbox
  and `graphRedline` manifest key — was removed the same day by user
  decision; alarm red now drives only alerts, >=90 % warnings, the default
  gradient's top end, bar alert blends and error text). Separate **Line
  fade** and **Fill fade** checkboxes (Colours tab, both default on) gate
  the stroke and the fill independently.
- Ranges tab reorganised into three sub-tabs (2026-12-29): **Ranges** (min/max
  per sensor + the auto-range switch), **Colours** (gradual-colouring checkbox,
  BANDS fields, and the per-section RANGE COLOURS pickers, now grouped under
  each section name) and **Alerts** (the old top-level Alerts tab, moved in as
  a sub-tab). SettingsPopup's standalone Alerts tab is removed; Appearance and
  Case shift up one index.

### Added
- SYSTEM status section in the Bar tab (2026-12-29): the sampler now emits a
  `doc.sys` report — privileged reads that failed this tick (with the exact
  sudoers lines that would unlock them), whether the stay-open keyboard patch
  is applied to the system KeyboardPanel, and whether a notification daemon
  answers. The Bar tab shows one-line hints for anything missing and stays
  hidden while everything is fine.
- Case diagram has its own configurable band positions (2026-12-29):
  `diagramGradientBands` (Colours tab, DIAGRAM row under BANDS, default
  70/80/90) drives the diagram's range fades independently of the global
  BANDS, which keep driving the dashboard readouts, graphs and usage bars.
- Per-section range gradients: each Ranges-tab section (CPU, RAM, GPU, VRAM,
  Disks, WiFi, Extra Sensors) gets three colour selectors for the range fade —
  base colour held to the first band, then colour 1/2/3 centred within the
  configurable bands over the sensor's range, with smooth transitions. Unset
  stops fall back to theme defaults (UsageWarn amber, then alarm red).
  Dashboard readouts, per-core colours, graph line heat fades
  and the RAM/disk usage bars all follow the section gradient — no separate
  selectors. Band positions (default 70/80/90 %) are a global setting
  editable in the Ranges tab (BANDS fields) and drive readouts, graphs and
  bars alike. New `rangeGradientStops` object + `rangeGradientBands` array
  settings; test_range_gradients.

### Fixed
- Per-process GPU/VRAM silently empty under hardened procfs (2026-12-30,
  review2 P10): the sampler now records pids whose amdgpu fdinfo reads were
  permission-blocked (hidepid / other users' processes) and exposes a
  `gpu_partial` flag; the process table shows a "some processes' GPU data
  unreadable" hint instead of blank columns. Process-exit races (ENOENT)
  deliberately don't set the flag.
- Duplicate-chip sensor keys could re-bind after a reboot (2026-12-30,
  review2 P8): the `#2`/`#3` suffixes now follow stable device order (the
  hwmon's PCI/i2c bus address) instead of hwmon-number order, which kernel
  enumeration can reorder across boots. Key format unchanged, so saved
  settings stay valid. WiFi now prefers the interface with carrier over
  pure list order.
- Black readout values (ram-used, wifi-temp, …) after the redline removal
  (2026-12-29): `gradientColor()`'s second and third ramp segments divided
  by half the distance between neighbouring stop positions, so the blend
  factor reached 2 and extrapolated past the stop colours into invalid hex
  (`#108020d`, `#10a-907` …) that Qt's rich-text parser rejected, falling
  back to black. Denominators are now the full width between stop positions;
  regression-pinned in test_range_gradients.
- CPU/GPU power graph lines ignored the range colour settings (2026-12-29):
  the power overlays on the usage graphs were drawn with heat off (flat
  amber). `series()` takes a `heatKey`; the overlays now colour by their own
  sensor key against the canvas section's gradient (Line fade still gates
  the stroke). The negative direction of two-way graphs (disk write, wifi
  up) likewise colours by its own sensor key, so its gradual tick and stop
  pickers take effect.
- Case-diagram colour fades did nothing (2026-12-29): every live-coloured
  element (CPU/GPU/VRAM blocks, thermometers, fan blades, pumps, coolant
  loops) called `fadeColor` without section/key and drew flat. `rangeStyle`
  now passes the target's section + resolved key, so the diagram fades
  through the same Ranges-tab stops as the dashboard.
- Disk rate readouts (dashboard text + bar-widget values) and the vram-tj
  graph overlay ignored the range colours (2026-12-29): rates now fade
  through `statColor` like every other sensor, and the Tj overlay colours by
  its own sensor key against the VRAM gradient.
- Graph lines drew in alarm red instead of the per-section range colours for
  sensors whose resolved buffer key matched no section prefix (2026-12-29):
  WiFi throughput keys resolve to `net:<iface>:down/up`, extra-sensor slots
  resolve to arbitrary temp-sensor keys (nvme, aquero, …), and CPU temp
  resolves to the `k10temp` hwmon key — none start with a prefix `keySection()`
  matches, so they fell through to the no-section alarm-red fade. `GraphCanvas`
  now has a `section` property delegates set explicitly, `paintGraph` prefers
  it over `keySection(key)`, and `keySection` also recognises the `net:` prefix
  as WiFi.
- Process table: the Program/Command/User columns could render empty —
  `host: host` on the three ProcScrollColumn instances self-shadowed the
  instance's own property (null), silently killing the model binding.
  Call sites now use `host: procSec.host`.

### Added
- Custom themes: individual role colours (plus the one-colour swatch) can be
  saved under a name and re-selected from their own dropdown beside the base
  palette one, which re-applies their colours on top of the saved base. A
  theme captures the base palette mode it was made on (plugin default,
  white/grey, or a pinned/followed Omarchy theme). Saving over an existing
  theme asks for confirmation; built-in theme names are refused. Custom
  themes get their own labelled dropdown beside the base-palette one; an
  always-visible manager row — save-current-colours, then rename and delete
  (acting on the selected theme) right after — sits below it (deleting the selected one keeps the
  colours as unsaved "Custom" overrides). New `customThemes` object setting.

### Changed
- Theme and mode picks (including Follow OS / Plugin default / White-grey)
  now overwrite individual colours and reset the theme name, so a theme shows
  cleanly; while individual colours are set, the dropdown entry shows "Custom"
  until saved. A selected custom theme keeps its own name in the dropdown even
  in plugin/grey mode.
- Replaced the per-sensor Auto-max ticks with one master switch, "Auto-range
  everything" (new `autoRangeAll` bool setting): when on, every sensor's max
  chases the session peak; when off, sensors use their manual/default ranges.
  The legacy `autoRanges` array only seeds the switch on first load.
- Unified alarm colour: one "Alarm red" setting (the `Urgent` role, relabelled;
  the separate "Graph redline colour" role removed) now drives the alert
  red-out, graph redline, range heat blend, >=90% warnings and error text.
  While an alert is latched it overrides the gradual value colour and the
  shell's bar.urgent default; bar icons keep their category colours.
- Bar-segment sensor icons now use the same palette colours as the system
  tab's section icons (CPU blue, RAM purple, GPU/VRAM green, disk grey-blue,
  WiFi teal, extra sensors purple) via `barIconColor()`; icons keep their
  category colour during alert red-out (only the value text blends).
- Alert presentation is now configurable (three Ranges-tab checkboxes +
  manifest keys, all defaulting to the previous behaviour): `alertRedText`
  (top bar text turns red during an alert), `alertNotify` (desktop
  notifications on/off — alerts still latch for the red bar/tooltip when
  off), `alertNotifyPersistent` (notifications stay until dismissed via
  `-t 0`, or fade after 5 s).
- Main-window tab bar stays visible when a single tab remains (it used to
  hide itself when the process list was merged into the main window and
  the CASE tab was unticked) — user decision.
- Settings popup split (A3): `SettingsPopup.qml` is now a ~216-line shell;
  the tab bodies moved to `settings/SensorsTab.qml`, `WindowTab.qml`,
  `BarTab.qml`, `RangesTab.qml` and `CaseTab.qml` (which also owns
  `caseSensorRows`). Appearance was already `appearance/AppearanceTab.qml`.
- Extracted the graph canvases into a shared `GraphCanvas.qml` (B6): all
  29 dashboard graphs (CPU/RAM/GPU/VRAM temperatures and usage, extra
  sensor slots, two-way disk/WiFi, per-core sparklines) are instances;
  Panel.qml shrank ~5,850 → ~5,440 lines. The 16 hand-written per-core
  sparkline blocks collapsed into one Repeater delegate sized by
  `coreCount()`.
- Alerts are notification-only: the "Alert: …" banner at the top of the
  system tab is gone. Threshold crossings still fire a desktop
  notification, the bar still highlights red while the alert is latched,
  and the cause remains in the bar tooltip.

## [1.5.0] - 2026-12-28

### Added
- **Appearance tab — full colour control.** A new settings tab covers every
  colour in the plugin:
  - **Theme presets**: Plugin default, Follow OS theme, White-grey, or any
    installed Omarchy theme (pinned or following). The base palette is derived
    from the theme's `colors.toml`, so the dashboard matches the system theme
    instead of hardcoding Tokyo Night.
  - **A colour role per element** — graphs, readouts, summaries and spec
    lines, section icons, process-table text, and the chrome (card
    backgrounds, borders, chips, brand logo, settings controls) — grouped by
    dashboard area (CPU, MEMORY, GPU, VRAM, AQUAERO/Extra Sensors, WIFI,
    DISKS, AI, SHARED, OTHER, CHROME).
  - **Per-role overrides** with a full-spectrum colour picker; swatches show
    the colour actually in use, and the picker flips above its swatch near
    the window bottom.
  - **One colour for everything**: a single swatch paints every element,
    skipping structural roles (card background, border, chips, graph/disk/WiFi
    backgrounds) so the dashboard stays readable.
- **One icon per category** (Bar tab checkbox): with sensor icons on, each category's glyph shows only once — on the FIRST bar segment of that category — instead of in front of every segment. Unmapped hwmon sensors count as their own "Fans"/"Temps" icon categories for this; the split is icon logic only and changes nothing else.

- `barSensorIcons` setting (default off) with a Bar-tab checkbox: puts a
  device icon in front of each bar value — the same glyphs as the matching
  dashboard section header (CPU chip, GPU monitor, RAM/VRAM memory chip,
  disk, WiFi), plus fan and thermometer for those sensor types. Works in
  the Value bar mode; glyphs come from the JetBrainsMono Nerd Font the
  bar's monospace family resolves to.
- `barTooltips` setting (default on) with a Bar-tab checkbox: off hides the
  tooltips on bar items (icon chip and value segments).
- All/None buttons in the settings tabs: Sensors (all sensors on/off),
  Window ("Readings:" — all dashboard targets on/off, sections untouched),
  Bar (all sensors in/out of the bar) and Ranges (the Gradual and Auto tick
  columns). Instant, no confirm dialogs.
- The disk card's temperature readout has a sensor of its own
  (`disk:<mount>:temp`): it gets a Ranges-tab row with min/max and a colour
  swatch, a Window-tab binding row and a Sensors-tab checkbox, and the text
  fades from the base colour to red over the chosen range like every other
  temperature readout. Hiding its target or unticking the sensor hides the
  readout, as before.

### Changed

- Ranges-tab helper text rewritten in plain, compact language (intro,
  threshold note, both reset tooltips): about a third of the original
  length, no jargon.
- Ranges tab: the per-sensor list is two-column like the other tabs.
- Bar display modes: "Icon+Value" removed as redundant with Value mode plus
  the per-segment sensor icons; the Bar tab's top options reorganised into
  two compact rows.
- Window/Other tab: the hidden sample-rate field sits on the refresh/graph
  range row.
- The per-core CPU sparklines scale with the main CPU usage range (min/max
  and manual floor) instead of a fixed 0–100.

### Fixed

- The process table fills immediately on open: rows are rebuilt from the
  latest sample in `onOpenedChanged`, so the first open no longer shows an
  empty table until the next sample tick lands (the loop streams procs from
  shell start; only the rows were never built while closed).
- Case diagrams: the colour-collapse helper (`tone()`) now resolves in both
  diagram layouts, so one-colour and theme colours apply to the case diagram.

## [1.4.0] - 2026-12-23

### Added

- **Icon-mode bar tooltip summary** — hovering the bar icon in Icon mode now
  lists every active bar sensor as its own "name: value" line (the same
  readouts the Value-mode segments show), so Icon mode keeps the per-sensor
  information in one tooltip. Rendered as plain text like all bar tooltips.
- When an alert latches (temp, temp % of range, RAM, disk, or a fan dropping
  below its bound), the dashboard now shows a persistent banner naming the
  cause — e.g. "Alert: RAM usage above 95% (95% now)" — for as long as the
  alert holds, and hovering any red bar value (or the bar icon) appends the
  same cause to its tooltip. The notify-send notification still fires on the
  crossing, but it is transient; the banner and tooltips survive.
- The PROCESSES section title now carries a section logo (the  tasks
  glyph) before it, matching the icon treatment of the other sections —
  in the main window and on the dedicated Processes tab alike.
- Extra Sensors is a pool of twelve generic slots — up to six per dashboard
  row — and any sensor kind can be bound to any slot. Each row sizes its
  columns so the visible slots sit side by side across the full width. The
  sampler defaults fill row 1 with the Extra Sensors temps and row 2 with the
  machine's fans (board headers first, GPU fans last), with generic
  "Sensor N" names (N = the slot number).
- Sensor dropdowns gained an explicit "no sensor" option (Window tab and Case
  tab): picking it unbinds the target for good — a new `unboundTargets` list
  keeps the default binding from taking over again — and picking any sensor
  clears it.
- Process table keyboard navigation and kill: arrow keys move the row
  selection, `t` or Delete sends SIGTERM and `K` sends SIGKILL to the
  selected process; right-clicking a row offers both in a menu. The
  selection is pinned to the process's PID, so it follows the process
  through re-sorts and clears when the process exits.
- NVIDIA GDDR6/GDDR6X VRAM temperature on Linux through an optional
  `vram-temp` helper (`contrib/vram-temp/`). It reads the memory sensor
  registers that `nvidia-smi`/NVML do not expose on GeForce cards and feeds
  `vram.temp` plus a new `vram.tj` (junction) sensor.
- Setup and background guide:
  `docs/nvidia-gddr6x-vram-temperature.md`.
- GPU fan speed: RPM from NVML (`nvmlDeviceGetFanSpeedRPM`), with the
  `nvidia-smi` percentage kept as a separate GPU sensor and used as a fallback
  where the RPM API is unavailable. Settings group it with the other GPU
  sensors; the dashboard shows it in the Extra Sensors fan row. The Extra
  Sensors fan slots default to the machine's own fans — motherboard headers
  first, GPU fans last — instead of dashes.
- Per-process GPU use on NVIDIA: VRAM from `nvidia-smi` and utilization from
  `nvidia-smi pmon` when the driver exposes it. AMD keeps the DRM-fdinfo path;
  when a driver has no number, the process tab shows `—` rather than a
  misleading 0.
- Process table I/O column: per-process disk read/write rates from
  `/proc/<pid>/io` deltas (↓ read, ↑ write), human-readable (3.4K, 1.2M,
  8.9G), and sortable like the other columns.
- Process table sorting: clicking a column header sorts the table by that
  column and clicking it again reverses the direction; the chosen column
  and direction are persisted across restarts.
- The AI section now falls back to the built-in `omarchy.agents` usage
  records (plan, limit meters, reset times, today's tokens) when no local
  llama-server is running. The agents plugin's provider switches are honored.
  Only one agent is shown; the new **AI agent** setting in the Other tab
  chooses it (Auto uses the first available). Agent rows share the WiFi
  section's 4 px pitch, so the agent name lines up with the ESSID line and
  each limit with the download/upload stats.

### Changed

- Fan and pump segments on the bar now carry their unit: the compact reading
  shows "1250RPM" instead of a bare number (the dashboard reading already
  showed RPM + %).
- Case-diagram fan and pump spinners run at a quarter of their previous
  speed (single scale in the shared spin helper), so a max-speed fan stays
  legible instead of blurring.
- Extra Sensors are now fully generic: every temp/fan sensor from any chip
  (Aquaero card, motherboard headers, …) is picked up the same way, the slot
  defaults fill in channel order (board sensors first, GPU fans last) with
  neutral "Temp N"/"Fan N" names, and fan RPM shows its percentage against
  the Ranges-tab range (2000 RPM default) like any other fan. Saved
  `aq-temp-*`/`aq-fan-*` bindings, names and disabled targets migrate to the
  generic `extra-sensor-*` slot ids on first launch (idempotent; an existing
  key always wins).
- Colour fading and temperature alerts now use the fixed per-kind default
  ranges when a sensor has no saved manual range, instead of hardcoded
  per-element windows (Case diagram colours/thermometers) or staying silent
  (temperature alerts). Graph scales and redline gradients also fall back to
  the default range, including both directions of two-way graphs and
  overlays. Auto-range session peaks still never arm alarms.
- Unticking a sensor in the **Sensors** tab now hides it everywhere in the
  plugin, not only in the main-window rows: bound dashboard readouts and
  graphs, CPU/GPU/VRAM summary clocks, disk-card temperatures, section headers
  with nothing left to show, the Ranges tab, Case-diagram channels and
  thermometers, the bar's Value mode, and temperature/fan alerts. Sensors can
  still be re-enabled or rebound from the Sensors and Window/Case pickers.
- Default sensor ranges come from a fixed per-kind table instead of the
  sampler's per-sensor `max`: percent/memory 0–100, temp 0–100 °C, fan
  0–2000 RPM, rate 0–100 MB/s, power 0–200 W, clock 0–3000 MHz, freq 0–5
  GHz, in 0–12 V, curr 0–10 A. These apply to the Ranges-tab placeholders,
  fade colours and default graph scales until a range is saved. The sampler
  no longer emits a `max` field on sensors.
- NVIDIA GPUs that report more than one fan (dual-fan coolers) now expose one
  RPM sensor per fan instead of a single merged reading: `gpu.fan` is the
  first fan (same key, so saved ranges, bindings and the Extra Sensors default
  slot keep working) and `gpu.fan2`, `gpu.fan3`… follow, numbered in the
  Sensors tab as **GPU fan 1 RPM**, **GPU fan 2 RPM**. Percentages are split
  per fan too via NVML's per-fan speed call (`gpu.fan_pct` for fan 1,
  `gpu.fan_pct2` for fan 2 — **GPU fan 1 %**, **GPU fan 2 %**), falling back
  to `nvidia-smi`'s single percentage when per-fan values aren't available.
  Single-fan cards are unchanged. This lets the Case tab's two GPU fan
  channels follow each fan separately.
- Choosing an agent in **AI agent** now shows that agent in the main window
  even while a local llama-server is running; Auto keeps the local-first
  behaviour.
- RAM section: without a DIMM temperature sensor the freed half shows a
  memory-pressure (PSI) graph, and the usage graph keeps half width. If PSI
  is unavailable too, the usage graph spans the full width. When both a DIMM
  sensor and PSI are present, a checkbox in the Window settings tab chooses
  which right-hand graph is shown. PSI is also exposed as the **Memory
  pressure %** sensor.
- `vram.temp_c` now falls back to the helper when `nvidia-smi` returns `N/A`
  for `temperature.memory` (the HBM-only field). Cards that already report it
  are unaffected.
- The VRAM dashboard section shows **Tj** when the junction sensor is
  available, and **VRAM temp °C** can be selected for the bar's Value mode.
- Process-table scrollbars: every column reserves a blank strip at the top
  and the mini scrollbar appears only while the pointer is over the column
  or its bar (and stays visible and draggable while hovered); the main
  vertical scrollbar sits in a reserved blank column after I/O. Top padding
  and row spacing are tighter.
- Aquaero Fan 4 is categorised with the GPU sensors.
- Settings pages: the two columns auto-balance by real content height (rows,
  section headers, dividers and per-disk header rows), all tabs use a 20 px
  row/control height, the Window tab aligns section names to the sensor/name
  columns, and a 2 px inset divider with about 15 px of breathing room
  separates sections. Sensor dropdowns are borderless in the Window tab (the
  popup keeps the panel surface), and per-target description captions were
  dropped. The settings lists are catalog-backed, so they no longer rebuild
  on every sample and in-progress renames survive. Unmapped hwmon channels are
  now categorised as **Extra Sensors**, so both the Sensors and Bar tabs use
  that heading. The Window tab marks model/clock rows as **text only** and
  gives empty selectors a **select sensor** placeholder.

### Fixed

- Bar tooltips now update live: while a bar widget stays hovered, its
  tooltip text refreshes at the sample cadence instead of freezing at the
  values from pointer entry. The push only fires when the text actually
  changed, so there is no blink.
- Two-way graph lines honour the colour picker: the WiFi upload and disk
  write lines used the fixed fallback colour while the download/read line
  and the text readouts already followed the swatch.
- Switching case diagrams (king95 ↔ ridge) no longer flashes the desktop:
  both diagrams stay instantiated and only `visible` swaps, so the
  content-sized window no longer collapses for a frame while a Loader
  destroys and recreates the diagram. The hidden diagram's spin animation
  pauses with it.
- Temperature alarms ignore non-temperature sensors rebound to a temperature
  target and hidden window targets, so a fan RPM bound to an Aquaero temp
  slot can no longer raise a "GPU2 temperature above 2000°C"-style alert.
- Case diagrams only draw temperature sensors on temperature channels and fan
  sensors on fan/pump channels: a mismatched binding is hidden instead of
  rendering RPM as °C or °C as RPM, and its range/colour no longer bleeds into
  that diagram element.
- Fan alert labels ignore hidden or wrong-kind targets, and the bar's target
  colour lookup ignores hidden dashboard targets.
- Disk and RAM usage alerts now require their visible/enabled bound usage
  sensor, so disabling `ram.used` or a disk's `:used` sensor (or hiding its
  target) silences the corresponding alert instead of firing from raw sampler
  data.
- Dashboard graphs no longer flicker on each refresh: their canvases use the
  cooperative renderer instead of immediate mode, which repainted in the
  middle of the frame.
- Disk-card graphs no longer flicker: the disk card model keeps its identity
  between samples, so their canvases are not recreated every tick.
- Usage bars keep their gradient anchored to the full track and clipped to
  the fill, so a short bar stays green instead of fading through orange/red;
  the red end only appears as the bar approaches full.
- Per-process GPU/VRAM values no longer leak across reboots: the sampler
  records the boot time and drops its per-pid state when it changes, and
  kernel threads never carry GPU values. Previously a pid reused by a kernel
  thread inherited a dead process's VRAM (an iwlwifi IRQ thread showed
  ~22.5 GB taken from a former llama-server).
- king95 case diagram: the coolant/temperature slots (Extra Sensors 1–3) and
  the fan/pump channels (Extra Sensors 7–10) now reject wrong-kind bindings,
  so an RPM sensor bound to a temperature channel no longer renders as °C —
  the readout is hidden instead. The remaining Extra Sensors slots stay
  generic and accept any sensor kind.
- The alert banner renders its cause text as plain text, so a sensor renamed
  to something like `<b>x</b>` shows literally instead of vanishing into
  markup.
- Dashboard sections whose every sensor target is set to "no sensor" now
  collapse completely (header and empty frames removed), matching what
  unticking all their sensors already did; disk cards follow the same rule
  (a live disk-temperature readout still keeps its card alive).

### Security

- The helper runs through a sudoers rule scoped to that single read-only
  binary. It maps `/dev/mem`, which also needs the kernel parameter
  `iomem=relaxed`; see the guide.

Earlier releases are documented in the git history.
