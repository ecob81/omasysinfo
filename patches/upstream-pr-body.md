## What changes

`KeyboardPanel.yielding` forces `WlrLayershell.keyboardFocus: None`, so a yielding panel receives no key input at all. That is right for panels that yield *because another window needs the keyboard* (the documented use case: a password manager asking for approval). But some panels stay open on purpose and still need their own keys: a system monitor in stay-open mode (process-list arrow navigation, `t`/`K` terminate keys) silently stops working the moment yielding is on.

Today the only way to get the keys back is to patch the system file (`keyboardFocus: open` unconditionally), which breaks on every Omarchy update and changes yielding semantics for every panel.

This PR adds an opt-in property:

```qml
property bool keyboardWhenYielding: false
WlrLayershell.keyboardFocus: open && (!yielding || keyboardWhenYielding)
  ? (focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
  : WlrKeyboardFocus.None
```

- Default `false` -> zero behaviour change for the 13 panels that use KeyboardPanel on `quattro` today (none of them set `yielding`).
- Panels that stay open by design opt in with `keyboardWhenYielding: true`.
- The yielding *pointer* pass-through (the mask) is untouched: clicks still flow to windows beneath the card, and focus is released as soon as the user clicks another window (OnDemand semantics).

Consumer: [omasysinfo](https://github.com/ecob81/omasysinfo) (bar widget + dashboard plugin) sets `yielding: stayOpen`; once this lands it will set `keyboardWhenYielding: true` and drop its local system-file patch.

## Verification

- `rg -n yielding shell/` on `quattro`: only `shell/Ui/KeyboardPanel.qml` mentions `yielding` — no existing consumer sets it, so the default-false gate cannot change any current behaviour. All 13 `KeyboardPanel {` consumers render exactly as before.
- `qmllint` on the modified file: no syntax errors (the import warnings are only because a bare clone has no `qs.Commons` import path configured).
- The same behaviour runs on my machine today as a local patch to `/usr/share/omarchy/shell/Ui/KeyboardPanel.qml` (unconditional-focus variant): the stay-open omasysinfo dashboard takes arrow / `t` / `K` input while yielding, and pointer pass-through to the windows beneath keeps working. This PR is the upstream-safe form of that change (opt-in, default off).

## Screenshots

No visible change: the new property defaults to `false`, so every existing panel renders identically; the opt-in behaviour is exercised by the consumer (omasysinfo), which is not part of this repo.