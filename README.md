# omasysinfo

A system monitor plugin for [Omarchy](https://omarchy.dev) (Quickshell). A bar
widget shows live values; clicking it opens a dashboard with per-core CPU
graphs, RAM/GPU/VRAM graphs, disk cards, a sortable process table (with
per-process GPU load and VRAM), WiFi stats and an AI-inference section.

## Requirements

- Omarchy 4.x (tested on 4.0.0.alpha)
- Python 3.8+, standard library only — no pip packages
- Optional hardware: AMD or NVIDIA GPU (GPU/VRAM section), extra sensor
  hardware such as an Aquaero card or motherboard fan/temperature headers
  (Extra Sensors section), WiFi interface. Sections without their hardware
  hide or show dashes automatically; nothing breaks on machines that lack
  them.
- Optional: NVIDIA GDDR6/GDDR6X memory temperature on Linux needs the
  `vram-temp` helper in `contrib/vram-temp/` and the kernel parameter
  `iomem=relaxed`. Without it the VRAM temperature stays blank on GeForce
  cards; everything else works unchanged. See
  [`docs/nvidia-gddr6x-vram-temperature.md`](docs/nvidia-gddr6x-vram-temperature.md).
- Optional privileged reads — the sampler runs `sudo -n` for four things:
  the RAPL power counter (`/sys/class/powercap/intel-rapl:0/energy_uj`, CPU
  package power), `dmidecode -t memory` (RAM spec lines), `nvidia-smi pmon`
  (per-process GPU load on NVIDIA), and the `vram-temp` helper above.
  Without passwordless sudo for these, the affected numbers simply show a
  dash; nothing else needs root. The Bar tab's SYSTEM section lists any
  privileged read that is currently unavailable, with the exact sudoers
  line that would unlock it.

Section icons are Nerd Font glyphs drawn with your theme's font, so they
render wherever the theme font has them.

## Install

With the Omarchy CLI:

    omarchy plugin add https://github.com/ecob81/omasysinfo.git --enable

Update later with `omarchy plugin update omasysinfo --yes` (the prompt is
skipped without `--yes`).

Or manually: copy this folder into the plugin directory, then restart the
shell (or log out and back in):

    cp -r omasysinfo ~/.config/omarchy/plugins/

Optional — stay-open keyboard patch: stay-open mode keeps the dashboard open
when you click elsewhere, but the stock Omarchy shell gives up keyboard focus
in that state, so the panel's own keys (process-list arrows, `t`/`K`) stop
working. Apply the patch to fix it, and re-apply it after Omarchy shell
updates overwrite the file:

    sudo patch /usr/share/omarchy/shell/Ui/KeyboardPanel.qml < patches/KeyboardPanel-yield-focus.patch

Verify with `grep -n 'keyboardFocus: open' /usr/share/omarchy/shell/Ui/KeyboardPanel.qml`
(the match must not contain `&& !yielding`). Without the patch everything
still works, but the Bar tab's SYSTEM section will remind you.

## Files

| File | Purpose |
|---|---|
| `Panel.qml` | QML UI: bar widget + dashboard panel |
| `FlatDropdown.qml` | Borderless sensor selector used by the settings rows |
| `UsageBar.qml` | Usage bar with a full-track gradient clipped to the fill |
| `bin/omasysinfo` | Python 3 sampler — reads /sys, /proc and hwmon once per run and prints one JSON document |
| `manifest.json` | Plugin manifest and settings schema |
| `contrib/vram-temp/` | Optional C helper for NVIDIA GDDR6/GDDR6X memory temperature on Linux |
| `docs/nvidia-gddr6x-vram-temperature.md` | Setup, security and troubleshooting for the helper |
| `CHANGELOG.md` | Release notes |

## Settings

The gear icon in the dashboard header opens the settings popup:

- **Bar tab** — widget mode (Value/Icon), which sensors the bar shows, labels
- **Sensors tab** — tick which sensors appear everywhere in the plugin
  (dashboard, bar, Ranges tab, Case diagrams and alerts); unticked sensors are
  hidden from those surfaces but stay listed here to be re-enabled
- **Ranges tab** — per-sensor min/max, gradual colouring and threshold alerts;
  unset ranges fall back to the fixed per-kind defaults (e.g. 0–100 °C, 0–2000
  RPM) for graphs, readout colours, Case diagrams and temperature alerts
- **Window tab** — rename sections, enable/disable sections, targets and disks,
  disk order
- **Case tab** — show/hide the CASE tab, pick the case diagram layout and map
  sensors to its readouts
- **Other tab** — stay-open mode, refresh rate (1–10 s), graph range (1–30 min),
  process list in the main window

Settings persist in `shell.json` with a backup at
`~/.local/state/omasysinfo/settings.json`.

## Notes

- Disk temperatures come from the NVMe controller's hwmon (the channel the
  drive labels "composite" when it has one). SATA disks need the `drivetemp`
  kernel module (`sudo modprobe drivetemp`) to expose anything; USB bridges
  and some stacked-mapper setups expose nothing.
- One GPU is monitored — the first the kernel reports — so an iGPU+dGPU
  laptop may show the iGPU. Intel's new `xe` driver's cards appear as GPU
  sensors. Per-process GPU/VRAM on AMD reads other processes' fdinfo, which
  hardened (`hidepid`) procfs or other users' processes can block; those
  processes then show no GPU column and the process table notes that some
  processes' GPU data is unreadable.
- Sensor keys for duplicate hwmon chips get `#2`, `#3`… suffixes in stable
  device order (the chip's PCI/i2c bus address), so saved per-sensor picks
  survive reboots even when kernel enumeration reorders the hwmon numbers.
  The WiFi section follows the interface with carrier when there is one; an
  active VPN can still swap which interface that is mid-session (counters
  reset, the display follows the new interface).
- CPU defaults favour AMD: temperature is read from `k10temp` first, then
  `zenpower`, then `coretemp` (`zenpower` also counts as a CPU chip). CPU
  package power comes from the RAPL powercap counter — the zone is found
  automatically (`intel-rapl:0` first, then any package-domain zone, e.g.
  `amd-rapl` on newer kernels) — read directly when it is user-readable,
  otherwise via `sudo -n` — and shows a dash on machines without one.
- GPU metrics work on AMD (amdgpu sysfs) and NVIDIA (nvidia-smi); the panel
  falls back automatically. Per-process GPU load comes from the kernel's DRM
  engine counters (fdinfo) on AMD. On NVIDIA, VRAM comes from `nvidia-smi`
  and utilization from `nvidia-smi pmon` when the driver exposes it (it may
  need passwordless sudo); where it has no number the column shows `—`.
- On NVIDIA GeForce cards `nvidia-smi` reports `temperature.memory` as `N/A`
  (that field is HBM-only). With the optional helper installed, the sampler
  reads the GDDR6X register directly and fills `vram.temp` plus the `Tj`
  junction reading.
- The GPU fan is reported in RPM via NVML, falling back to the `nvidia-smi`
  percentage where the RPM API is unavailable; the percentage is also kept as
  a separate GPU sensor. A card that reports several fans gets one RPM sensor
  per fan (`gpu.fan` is the first, `gpu.fan2` the second) and one percentage
  sensor per fan (`gpu.fan_pct` first, `gpu.fan_pct2` second) from NVML's
  per-fan speed call, falling back to `nvidia-smi`'s single percentage when
  that call has nothing. Settings group them
  with the other GPU sensors; the
  dashboard shows it in the Extra Sensors fan row with the motherboard
  headers. The Extra Sensors slots default to the machine's own extra
  sensors — whatever chip they come from — GPU fans last.
- The AI section shows local llama-server details when one is running. Without
  a local server it falls back to the usage records written by the built-in
  `omarchy.agents` plugin: each agent's plan, limit meters, reset times, and
  today's tokens. The agents plugin's provider enable/disable switches are
  honored. Only one agent is shown; the **AI agent** setting in the Other tab
  chooses it — a chosen agent shows even while a local llama-server is
  running, and Auto uses the local server first, then the first available
  agent.
- RAM section: without a DIMM temperature sensor the freed half shows memory
  pressure (PSI). When both a DIMM sensor and PSI are available, the Window
  settings tab has a checkbox to choose between the temperature and pressure
  graphs. PSI is also available as the **Memory pressure %** sensor.
- The WiFi section reports the first wireless interface it finds.
- The sampler degrades gracefully: any missing sensor becomes null in the JSON
  and the panel shows a dash — one absent sensor never breaks the document.
