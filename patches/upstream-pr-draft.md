# Upstream PR draft -- omacom/omarchy (branch: quattro)

**Title:** KeyboardPanel: optional keyboard focus in yielding mode

### Problem

`KeyboardPanel.yielding` forces `WlrLayershell.keyboardFocus: None`, so a
yielding panel receives no key input at all. That is right for panels that
yield *because another window needs the keyboard* (the documented use case: a
password manager asking for approval). But some panels stay open on purpose and
still need their own keys: omasysinfo's stay-open mode (a system monitor that
keeps the dashboard mapped while you work elsewhere) has process-list arrow
navigation and t/K terminate keys that silently stop working the moment
yielding is on.

Today the only way to get keys back is to patch the system file
(`keyboardFocus: open` unconditionally), which breaks on every Omarchy update
and changes yielding semantics for every panel.

### Proposal

Add an opt-in property:

```qml
property bool keyboardWhenYielding: false
WlrLayershell.keyboardFocus: open && (!yielding || keyboardWhenYielding)
  ? (focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
  : WlrKeyboardFocus.None
```

- Default `false` -> zero behaviour change for the 14 panels that use
  KeyboardPanel today (none of them set `yielding`).
- Panels that stay open by design opt in with `keyboardWhenYielding: true`.
- The yielding *pointer* pass-through (the mask) is untouched: clicks still
  flow to windows beneath the card, and focus is released as soon as the user
  clicks another window (OnDemand semantics).

### Consumer

omasysinfo (bar widget + dashboard plugin, github.com/ecob81/omasysinfo) sets
`yielding: stayOpen`; once this lands it will set `keyboardWhenYielding: true`
and drop its local system-file patch.

**Files:** `patches/KeyboardPanel-keyboardWhenYielding-upstream.patch`
(hunk line numbers approximate; apply by editing shell/Ui/KeyboardPanel.qml on
a branch off quattro)

**Submit workflow (needs user OK -- posts under ecob81):**
1. `gh repo fork omacom/omarchy --clone=false` (if no fork exists)
2. branch off quattro, edit shell/Ui/KeyboardPanel.qml, commit, push
3. `gh pr create --repo omacom/omarchy --title "KeyboardPanel: optional keyboard focus in yielding mode" --body-file patches/upstream-pr-draft.md`
