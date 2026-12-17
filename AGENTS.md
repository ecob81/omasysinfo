# omasysinfo — project notes

## System-file patch: KeyboardPanel focus in stay-open mode

`/usr/share/omarchy/shell/Ui/KeyboardPanel.qml` is patched (root-owned, applied
with sudo cp): `WlrLayershell.keyboardFocus` no longer drops to `None` while
`yielding` is true. Without it, stay-open mode (the plugin's `stayOpen`
setting → KeyboardPanel `yielding`) gives the card no keyboard at all, so the
process-list arrow keys / t / K / Delete never fire. The stay-open click
pass-through is the surface `mask`, not this property, so outside-click
behavior is unchanged; the card now takes keyboard focus while open and gives
it up when the user clicks another window.

- Patch file: `patches/KeyboardPanel-yield-focus.patch`
- Re-apply after an Omarchy shell update overwrites the file:
  `sudo patch /usr/share/omarchy/shell/Ui/KeyboardPanel.qml < patches/KeyboardPanel-yield-focus.patch`
  (or re-run the sudo cp of a freshly patched copy), then
  `rm -rf ~/.cache/quickshell/qmlcache && omarchy-restart-shell`.
- Verify: `grep -n 'keyboardFocus: open' /usr/share/omarchy/shell/Ui/KeyboardPanel.qml`
  must match (no `&& !yielding`).

## Deploy

Deploy = `cp Panel.qml manifest.json ~/.config/omarchy/plugins/omasysinfo/`
then `rm -rf ~/.cache/quickshell/qmlcache && omarchy-restart-shell`.
Never kill quickshell by hand.