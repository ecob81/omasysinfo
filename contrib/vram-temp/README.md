# vram-temp (optional helper)

Reads the GDDR6/GDDR6X memory temperature on NVIDIA GeForce cards from Linux.
Used by `bin/omasysinfo` to fill the VRAM temperature when `nvidia-smi`'s
`temperature.memory` is `N/A` (it is HBM-only).

The full background, boot-parameter setup and the sampler patch are in
[`docs/nvidia-gddr6x-vram-temperature.md`](../../docs/nvidia-gddr6x-vram-temperature.md).

## Quick start

Requirements: a C compiler, `sudo`, and the kernel boot parameter
`iomem=relaxed`. See the guide for how to add it on GRUB, systemd-boot, Limine
and rEFInd.

```sh
cd contrib/vram-temp
./install.sh
sudo -k && sudo -n /usr/local/bin/vram-temp --json
```

Expected output:

```json
{"vram_c":48,"junction_c":53}
```

## Usage

```sh
vram-temp                # one reading, plain integer °C
vram-temp --json         # {"vram_c":48,"junction_c":53}
vram-temp --watch=1      # repeat every second (plain)
vram-temp --watch=1 --json
```

`null` means that sensor was not readable on this card or at this moment.

## Why root?

The temperature lives in an undocumented GPU register reachable only through
`/dev/mem`, so the binary needs root (or `CAP_SYS_RAWIO`). `install.sh` adds a
sudoers rule scoped to this one binary so the plugin can run it with
`sudo -n` (no prompt). It is read-only and touches no other file.
