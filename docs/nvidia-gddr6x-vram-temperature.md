# NVIDIA GDDR6/GDDR6X VRAM temperature on Linux

`nvidia-smi` and NVML expose `temperature.memory` only on HBM cards (A100,
H100, …). On GeForce GDDR6X cards the memory junction sensor exists but the
Linux driver never publishes it, so omasysinfo's VRAM temperature stays blank.
This optional helper reads the same reverse-engineered register that the
[`gddr6`](https://github.com/olealgoritme/gddr6) project uses and feeds it into
the existing `vram.temp` / `vram.tj` targets.

Everything here is unofficial and reverse-engineered. Treat the numbers as a
good approximation, not a calibrated measurement.

## Changelog entry

```markdown
## [Unreleased]

### Added
- NVIDIA GDDR6/GDDR6X VRAM temperature on Linux through an optional
  `vram-temp` helper (`contrib/vram-temp/`). It reads the memory sensor
  registers that `nvidia-smi`/NVML do not expose on GeForce cards and feeds
  `vram.temp` plus a new `vram.tj` (junction) sensor.

### Changed
- `vram.temp_c` now falls back to the helper when `nvidia-smi` returns `N/A`
  for `temperature.memory` (the HBM-only field). Cards that already report it
  are unaffected.

### Security
- The helper runs through a sudoers rule scoped to that single read-only
  binary. It maps `/dev/mem`, which also needs `iomem=relaxed`; see below.
```

## What this changes on a machine

| Path | Purpose |
|---|---|
| `/usr/local/bin/vram-temp` | The reader (one-shot, `--json`, `--watch`) |
| `/usr/local/src/vram-temp/vram-temp.c` | Installed copy of the source |
| `/etc/sudoers.d/vram-temp` | `NOPASSWD` for that one binary only |
| kernel cmdline | `iomem=relaxed`, so `/dev/mem` can map the GPU BAR |

## What this changes in the repo

- `contrib/vram-temp/` — helper source, `Makefile`, `install.sh`, short README.
- `bin/omasysinfo` — the sampler patch shown below.
- `CHANGELOG.md`, `README.md`, this document.

## Requirements

- An NVIDIA GPU with GDDR6 or GDDR6X memory. The helper carries the device-ID
  table and BAR0 offsets used by the `gddr6` project; the tested cards include
  RTX 4090/4080/4070 family, RTX 3090/3080/3070 family, and the RTX A-series.
- Kernel boot parameter `iomem=relaxed`.
- Secure Boot disabled, or at least no kernel lockdown (`/sys/kernel/security/lockdown`
  must be `[none]`). Lockdown blocks `/dev/mem` even for root.
- Root, or the narrow sudo rule installed below.

## Recreate it

### 1. Add `iomem=relaxed`

Arch and most hardened kernels set `CONFIG_STRICT_DEVMEM=y` and
`CONFIG_IO_STRICT_DEVMEM=y`. Without the parameter, mapping a PCI BAR that a
driver owns through `/dev/mem` fails (`EINVAL`/`EPERM`).

Check current state:

```sh
cat /proc/cmdline
zcat /proc/config.gz 2>/dev/null | grep -i devmem
```

Add the parameter for your bootloader, then reboot.

**GRUB**

```sh
sudoedit /etc/default/grub
# GRUB_CMDLINE_LINUX_DEFAULT="... iomem=relaxed"
sudo update-grub                       # Debian/Ubuntu
# or: sudo grub-mkconfig -o /boot/grub/grub.cfg
```

**systemd-boot, loader entries**

Add `iomem=relaxed` to the `options` line in the entry under
`/boot/loader/entries/` (or `/efi/loader/entries/`), then reboot.

**systemd-boot with a unified kernel image (UKI)**

```sh
sudoedit /etc/kernel/cmdline           # append iomem=relaxed
sudo mkinitcpio -P                     # or: sudo dracut --force
sudo bootctl update
```

**Limine** (what Omarchy uses)

```sh
sudoedit /etc/default/limine
# KERNEL_CMDLINE[default]+=" iomem=relaxed"
sudo limine-update
```

**rEFInd**

```sh
sudoedit /boot/refind_linux.conf
# append iomem=relaxed to the options string
```

To test without committing, edit the entry once in the bootloader menu and
append `iomem=relaxed`.

### 2. Build and install the helper

```sh
cd contrib/vram-temp
./install.sh
```

`install.sh` runs `make`, `sudo make install`, writes
`/etc/sudoers.d/vram-temp` for the invoking user, validates it with
`visudo -cf`, and prints the check command.

Manual equivalent:

```sh
make
sudo make install
printf '%s ALL=(root) NOPASSWD: /usr/local/bin/vram-temp\n' "$USER" \
  | sudo tee /etc/sudoers.d/vram-temp >/dev/null
sudo chmod 0440 /etc/sudoers.d/vram-temp
sudo visudo -cf /etc/sudoers.d/vram-temp
```

`PREFIX` must stay `/usr/local` unless you change the sudoers path too.

### 3. Verify the reader

Clear the sudo timestamp first so the test proves the `NOPASSWD` rule works,
not a cached password:

```sh
sudo -k
sudo -n /usr/local/bin/vram-temp --json
```

Expected on this machine:

```json
{"vram_c":48,"junction_c":53}
```

`vram_c` is the memory temperature; `junction_c` is the hottest point. Either
may be `null` if that sensor is unreadable right now.

### 4. Patch the sampler

**Already included since v1.3.0** — if you install the plugin from git there
is nothing to patch. The diff below is kept for reference and for anyone
still on v1.2.0. It adds one helper function and three small changes.

```diff
--- a/bin/omasysinfo
+++ b/bin/omasysinfo
@@ -563,6 +563,25 @@ def gpu_card():
     return None
 
 
+def gddr6_temps():
+    """VRAM and junction °C from the vram-temp helper, or None.
+
+    nvidia-smi's temperature.memory is HBM-only, so GeForce GDDR6X cards
+    expose nothing there. The privileged vram-temp helper reads the same
+    reverse-engineered sensor registers the gddr6 tool uses.
+    """
+    try:
+        out = subprocess.run(
+            ["/usr/bin/sudo", "-n", "/usr/local/bin/vram-temp", "--json"],
+            capture_output=True, text=True, timeout=2)
+        if out.returncode != 0 or not out.stdout.strip():
+            return None
+        doc = json.loads(out.stdout)
+        return doc if isinstance(doc, dict) else None
+    except (OSError, subprocess.SubprocessError, ValueError):
+        return None
+
+
 _nv_cache = {}
 
 def nvidia_smi():
@@ -602,6 +621,11 @@ def nvidia_smi():
                         "mem_used_gib": round(used / 1024, 1) if used is not None else None,
                         "mem_total_gib": round(total / 1024, 1) if total is not None else None,
                     }
+                    if row["mem_temp_c"] is None:
+                        extra = gddr6_temps()
+                        if extra:
+                            row["mem_temp_c"] = extra.get("vram_c")
+                            row["mem_junction_c"] = extra.get("junction_c")
         except (OSError, subprocess.SubprocessError):
             pass
         _nv_cache["row"] = row
@@ -712,7 +736,7 @@ def vram():
     card = gpu_card()
     if not card:
         row = {"mclk_mhz": None, "max_mclk_mhz": None, "used_gib": None,
-               "total_gib": None, "temp_c": None}
+               "total_gib": None, "temp_c": None, "junction_c": None}
         nv = nvidia_smi()
         if nv:
             row["used_gib"] = nv.get("mem_used_gib")
@@ -720,6 +744,7 @@ def vram():
             row["mclk_mhz"] = nv.get("mclk_mhz")
             row["max_mclk_mhz"] = nv.get("max_mclk_mhz")
             row["temp_c"] = nv.get("mem_temp_c")
+            row["junction_c"] = nv.get("mem_junction_c")
         return row
     mclk_cur, mclk_max = dpm_states(os.path.join(card, "pp_dpm_mclk"))
     used = read_int(os.path.join(card, "mem_info_vram_used"))
@@ -1097,6 +1122,12 @@ def build_sensors(cpu_usage_pct, cpu_power_w, cpu_freq_ghz, mem, gpu_row,
                           vram_row["temp_c"], f"{vram_row['temp_c']}°",
                           f"{vram_row['temp_c']}°C"))
 
+    # Memory junction (hottest point) from the same helper, when available.
+    if vram_row.get("junction_c") is not None and hwmon_dir("amdgpu") is None:
+        out.append(sensor("vram.tj", "VRAM junction °C", "VRAMTj", "GPU", "temp",
+                          vram_row["junction_c"], f"{vram_row['junction_c']}°",
+                          f"{vram_row['junction_c']}°C"))
+
     if vram_row.get("used_gib") is not None:
         frac = (vram_row["used_gib"] / vram_row["total_gib"]
                 if vram_row.get("total_gib") else None)
```

Why each hunk:

1. `gddr6_temps()` runs the helper non-interactively and parses its JSON.
   Failures return `None`, so a missing helper is harmless.
2. In `nvidia_smi()`, the helper is consulted only when
   `temperature.memory` is `N/A`. HBM cards keep their native value.
3. In `vram()`, the junction value is carried into the VRAM row.
4. In `build_sensors()`, a `vram.tj` sensor is added. The existing
   `vram-tj` target picks any GPU temp sensor whose name contains
   "junction", and `vram-temp` picks `vram.temp`, so both dashboard targets
   bind without further UI changes.

### 5. Reopen the dashboard

The Python sampler is executed on every refresh, so no shell restart is
needed. Open the omasysinfo dashboard; the VRAM section now shows **Temp**
and **Tj**, and **VRAM temp °C** appears in the sensor list for the bar's
Value mode.

Direct check without the UI:

```sh
bin/omasysinfo | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["vram"])'
# {'mclk_mhz': 405, 'max_mclk_mhz': 10501, 'used_gib': 0.4,
#  'total_gib': 12.0, 'temp_c': 48, 'junction_c': 53}
```

## How it works

The helper finds the first NVIDIA display device in
`/sys/bus/pci/devices`, takes BAR0 from that device's `resource` file, maps
the page through `/dev/mem`, and reads two 32-bit registers:

| Reading | BAR0 offset | Decode |
|---|---|---|
| VRAM | `0xE2A8` (`0xEE50` on GA104) | `(raw & 0xFFF) / 0x20` °C |
| Junction | `0x2046C` | `(raw >> 8) & 0xFF` °C |

A value of `0xFFFFFFFF`, a zero ADC word, or a result ≥ 127 °C is treated as
"not readable" and prints as `null`.

The offsets and decode come from the reverse-engineering in
`olealgoritme/gddr6` and `ThomasBaruzier/gddr6-core-junction-vram-temps`.
They are not documented by NVIDIA and may differ on other boards; verify with
the `gddr6` tool if a value looks wrong.

## Security notes

- `iomem=relaxed` widens what root can read through `/dev/mem`. It does not
  grant unprivileged access, but it is a real reduction in hardening. This is
  why the helper is opt-in and lives outside the default install.
- The sudoers rule is scoped to one root-owned, read-only binary. Do not put
  the binary in a user-writable directory, and do not widen the rule to a
  shell or an interpreter.
- The helper never writes to the GPU, the disk, or the network. Its only side
  effect is reading two registers.

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `cannot open /dev/mem: Operation not permitted` | not root, or kernel lockdown | run via `sudo`; disable Secure Boot / lockdown |
| `sensor not readable` / `Memory mapping failed` | `iomem=relaxed` missing | add the boot parameter and reboot |
| `no supported NVIDIA GPU found` | no NVIDIA display device, or unknown ID | `lspci -nn \| grep -i nvidia`, add the ID to `known[]` |
| `{"vram_c":null,...}` | sensor powered down, or wrong offset for the board | compare with `gddr6`; the register may be unpopulated on that SKU |
| `sudo: a password is required` | rule missing or wrong user | `sudo -l`, reinstall the rule for the correct user |
| dashboard still blank | no sample taken yet | open the dashboard (samples run when it is open or bar Value mode is on) |
| values look implausible | reverse-engineered offset/decode | cross-check with `gddr6`; do not trust an unverified reading |

## Uninstall

```sh
sudo rm -f /usr/local/bin/vram-temp /etc/sudoers.d/vram-temp
sudo rm -rf /usr/local/src/vram-temp
# revert the sampler patch
git checkout -- bin/omasysinfo
# remove iomem=relaxed from the bootloader config and regenerate it
```

## References

- NVIDIA forum thread on memory junction temperature on Linux:
  <https://forums.developer.nvidia.com/t/request-gpu-memory-junction-temperature-via-nvidia-smi-or-nvml-api/168346>
- `olealgoritme/gddr6`: <https://github.com/olealgoritme/gddr6>
- `ThomasBaruzier/gddr6-core-junction-vram-temps`:
  <https://github.com/ThomasBaruzier/gddr6-core-junction-vram-temps>
- Kernel `iomem=` parameter documentation:
  <https://www.kernel.org/doc/html/latest/admin-guide/kernel-parameters.html>
