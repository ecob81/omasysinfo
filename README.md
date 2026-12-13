# omasysinfo

A system monitor plugin for [Omarchy](https://omarchy.dev) (Quickshell). A bar
widget shows live values; clicking it opens a dashboard with per-core CPU
graphs, RAM/GPU/VRAM graphs, disk cards, a sortable process table (with
per-process GPU load and VRAM), WiFi stats and an AI-inference section.

## Requirements

- Omarchy 4.x (tested on 4.0.0.alpha)
- Python 3, standard library only — no pip packages
- Optional hardware: AMD or NVIDIA GPU (GPU/VRAM section), Aquaero card
  (Extra Sensors section), WiFi interface. Sections without their hardware
  hide or show dashes automatically; nothing breaks on machines that lack
  them.

Section icons are Nerd Font glyphs drawn with your theme's font, so they
render wherever the theme font has them.

## Install

Copy this folder into the plugin directory:

    cp -r omasysinfo ~/.config/omarchy/plugins/

Then restart the shell (or log out and back in). The widget appears in the
bar; click it to open the dashboard.

## Files

| File | Purpose |
|---|---|
| `Panel.qml` | QML UI: bar widget + dashboard panel |
| `bin/omasysinfo` | Python 3 sampler — reads /sys, /proc and hwmon once per run and prints one JSON document |
| `manifest.json` | Plugin manifest and settings schema |

## Settings

The gear icon in the dashboard header opens the settings popup:

- **Bar tab** — widget mode (Value/Icon), which sensors the bar shows, labels
- **Window tab** — rename sections, enable/disable sections, targets and disks,
  disk order
- **Other tab** — stay-open mode, refresh rate (1–10 s), graph range (1–30 min),
  process list in the main window

Settings persist in `shell.json` with a backup at
`~/.local/state/omasysinfo/settings.json`.

## Notes

- GPU metrics work on AMD (amdgpu sysfs) and NVIDIA (nvidia-smi); the panel
  falls back automatically. Per-process GPU load comes from the kernel's DRM
  engine counters (fdinfo), which works for all drivers including Vulkan and
  ROCm.
- The WiFi section reports the first wireless interface it finds.
- The sampler degrades gracefully: any missing sensor becomes null in the JSON
  and the panel shows a dash — one absent sensor never breaks the document.
