#!/bin/sh
# Build and install the VRAM temperature helper, then grant the invoking user
# the narrow sudo rule the omasysinfo sampler uses for passwordless reads.
#
#   ./install.sh
#
# Run from this directory. Requires a C compiler and sudo.
set -eu

target_user="${SUDO_USER:-$(id -un)}"

make
sudo make install

printf '%s ALL=(root) NOPASSWD: /usr/local/bin/vram-temp\n' "$target_user" \
    | sudo tee /etc/sudoers.d/vram-temp >/dev/null
sudo chmod 0440 /etc/sudoers.d/vram-temp
sudo visudo -cf /etc/sudoers.d/vram-temp

cat <<EOF

Installed /usr/local/bin/vram-temp for user '$target_user'.
Verify it (this clears any cached sudo timestamp first):

    sudo -k && sudo -n /usr/local/bin/vram-temp --json

Then reopen the omasysinfo dashboard. VRAM Temp and Tj should appear.

The kernel boot parameter iomem=relaxed is required. See
docs/nvidia-gddr6x-vram-temperature.md if the read fails.
EOF
