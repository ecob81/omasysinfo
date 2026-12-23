# omasysinfo — project notes

## AI context-efficient workflow (added 2026-12-19)

Project files have grown large (`Panel.qml` ~4,900 lines). Do not read whole files
or long logs into context. Start with `AGENTS.md` and `docs/MAP.md`, then:

```sh
scripts/outline.sh Panel.qml          # headings/sections/properties/functions + line numbers
rg -n 'procSec|paintBoard|Tab 2' FILE # locate the anchor
sed -n '120,240p' FILE                # read only the relevant range (or read_file offset/limit)
```

- Read only the section needed for the task (~≤200–300 lines per read).
- Do not read all of `Panel.qml`, `CaseDiagram.qml`, `SettingsPopup.qml`, or `HANDOFF.md`
  (`HANDOFF.md` is long history — read its top ~60 lines or `rg -n '^## ' HANDOFF.md`).
- When adding a file, renaming one, or moving a major section anchor, update `docs/MAP.md`
  in the same change. Keep `HANDOFF.md` concise at the top; no huge logs.
- If a section becomes self-contained or grows large, split it into its own QML component
  as a focused change (don't refactor all of `Panel.qml` at once). Wire it up, verify with
  `qmllint` + shell log, and update `docs/MAP.md`.
- Use subagents for broad exploration and ask them to return only paths/findings.
- Prefer `rg -n`, `scripts/outline.sh`, `git diff --stat`, `qmllint` and short test runs
  over dumping full output.
- Agents: review `docs/MAP.md` before working; it lists every file and the `Panel.qml` /
  `SettingsPopup.qml` section anchors.

## Loop breaker

If a tool call returns the same/unchanged result as an earlier call this turn (or Hermes
says "byte-identical"), do not issue it again. Never run the same command more than twice;
change approach, narrow the question, or stop and report the blocker/ask the user. After a
context compaction, check whether you were already looping and break out instead of
repeating the same plan.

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
  `scripts/restart-shell` (see Deploy).
- Verify: `grep -n 'keyboardFocus: open' /usr/share/omarchy/shell/Ui/KeyboardPanel.qml`
  must match (no `&& !yielding`).

## Deploy

Deploy = copy every changed QML file + `manifest.json` into
`~/.config/omarchy/plugins/omasysinfo/` (the plugin dir also contains `bin/` and
`qmldir` — don't delete them), verify matching md5s, then
`scripts/restart-shell`.
Never kill quickshell by hand. Check the newest
`/run/user/1000/quickshell/by-id/<instance>/log.qslog` with `grep -a` for
`qrc:`/errors (zero = clean load). Note the log embeds full QML sources, so
matches inside comment text (e.g. "TypeError" in a comment) are false
positives — check context before chasing one.

Do NOT use `omarchy-restart-shell` from a terminal, and do NOT
`rm -rf ~/.cache/quickshell/qmlcache`:
- The official script's single dispatch races a still-dying shell instance
  (quickshell `-n` refuses neighbours); when it loses the race it waits 60 s
  for a shell that never launched and the desktop stays black. Its restart
  cover also exits at once on this machine, so nothing covers the gap.
  `scripts/restart-shell` verifies each stage (kill → gone → dispatch →
  process up → ping) and retries the dispatch once; it refuses while the
  session is locked.
- The qmlcache is content-hash keyed (`*.jsc` named by hash), so changed
  files recompile on their own — clearing it forces a full recompile for no
  reason. Only clear it if an edit genuinely fails to take effect.
