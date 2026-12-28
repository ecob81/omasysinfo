import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
import "appearance/AppearanceTheme.js" as AT
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Omasysinfo — system monitor bar widget + dashboard panel.
//
// The QML only renders state; every number comes from the bundled CLI
// (bin/omasysinfo), a Python 3 stdlib script that samples /sys, /proc and
// hwmon once per run and prints a single JSON document. Configurable timers
// (refreshRate 1-10 s, graphRange 1-30 min) keep the bar value and the
// panel graphs alive. The panel keeps one ring buffer per metric sized to its
// canvas width (up to 400 points; graphPoints) and draws each graph with one
// shared Canvas paint function.
//
// IPC:
//   omarchy-shell omasysinfo open|close|toggle
//
// Settings (inline in shell.json, see manifest barWidget.schema):
//   barMode     "Value" | "Icon" — live values (optionally with per-sensor
  //                 icons) or a plain icon in the bar
//   barSensors  ordered list of sensorOptions — which metrics the bar shows
//               (Value mode); edited via the cog settings popup in the
//               dashboard header
//   barLabels   bool — show each value's short description ("CPUTemp 51°")
//   barTooltips bool — show hover tooltips on bar items (icon chip + segments)
//   barSensorIcons bool — device icon in front of each bar value segment
//   barIconsPerCategory bool — with icons on: each category's glyph once,
//               on its first bar segment only (see iconCategory)
//   stayOpen    bool — keep the dashboard visible while working elsewhere;
//               outside clicks pass through (shell's native KeyboardPanel
//               `yielding` mode, shell >= 4.0.0.alpha); Escape or switching
//               to another bar panel still closes it
//   refreshRate int 1-10 s — how often system values are read
//   hiddenSampleRate int 0-600 s — sampling cadence while the dashboard is
//               hidden (both bar modes record identically); 0 pauses sampling
//               while hidden (no history recorded while hidden)
//   graphRange  int 1-30 min — time span covered by the graph x-axis
//   procsInMain bool — show the process list in the main window (below
//               GPU/VRAM) instead of on its own tab
//   disabledDisks string[] — mount points hidden from the main window
//   diskOrder   string[] — display order of disks (arrows in the Window tab)

Panel {
  id: root
  moduleName: "omasysinfo"
  ipcTarget: "omasysinfo"

  property var hostWidget: null

  // ---- Paths -------------------------------------------------------------
  readonly property string cliPath: decodeURIComponent(Qt.resolvedUrl("bin/omasysinfo").toString().replace(/^file:\/\//, ""))

  // ---- Settings (inline in shell.json, see manifest barWidget.schema) ----
  readonly property string barMode: {
      var m = setting("barMode", "Icon")
      // "Icon+Value" was removed as redundant (Value + barSensorIcons covers
      // it); a saved value migrates to Value so the live segments survive.
      return m === "Icon+Value" ? "Value" : m
  }
  // Show the short description in front of each bar value ("CPUTemp 51°").
  readonly property bool barLabels: setting("barLabels", true)
  // Hover tooltips on bar items (icon chip and value segments).
  readonly property bool barTooltips: setting("barTooltips", true)
  readonly property bool barSensorIcons: setting("barSensorIcons", false)
  // With sensor icons on: show each icon category's glyph only once, on the
  // FIRST bar segment of that category; later segments of the same category
  // stay plain. Unmapped ("extra") hwmon sensors split into Fans / Temps
  // icon categories by kind — see iconCategory(); the split is icon-only.
  readonly property bool barIconsPerCategory: setting("barIconsPerCategory", false)
  // Keep the dashboard visible while working elsewhere. In the shell's
  // native KeyboardPanel `yielding` mode, outside clicks pass straight
  // through the panel (only the card takes input). Escape, clicking the bar
  // segment, or switching to another bar panel still closes it.
  readonly property bool stayOpen: setting("stayOpen", false)
  // Main window tabs: 0 = system dashboard, 1 = process list, 2 = case
  // diagram (only when showCaseDiagram is on). With procsInMain the list
  // lives in the main window, so tab 1 is merged into tab 0 — but the CASE
  // tab still gets its own row entry when enabled.
  readonly property bool procsInMain: setting("procsInMain", false)
  readonly property string aiAgent: setting("aiAgent", "")
  // "Show cloud AI" checkbox: forces the agents view even when a local
  // llama-server is running (aiMode honours it like an explicit agent pick).
  readonly property bool preferCloudAI: setting("preferCloudAI", false)
  readonly property bool ramSidePsi: setting("ramSidePsi", false)
  // CASE tab: schematic of the build (CaseDiagram.qml). Off by default;
  // the tab row only grows the third entry while it is on.
  readonly property bool showCaseDiagram: setting("showCaseDiagram", false)
  // CASE tab layout: "king95" (Montech KING 95 PRO, water-cooled — the
  // original) or "ridge" (Fractal Ridge, air-cooled, GPU on a top riser with
  // two separately controlled GPU fans). Selected in the settings Case tab.
  readonly property string caseDiagramLayout: setting("caseDiagramLayout", "king95")
  readonly property int mainTab: {
    var stored = Math.max(0, setting("mainTab", 0))
    if (root.showCaseDiagram)
      // A stored PROCESSES pick falls back to SYSTEM when the list is merged
      // into the main window (that tab does not exist there).
      return root.procsInMain && stored === 1 ? 0 : Math.min(2, stored)
    return root.procsInMain ? 0 : Math.min(1, stored)
  }
  // How often system values are read (text), and how much time the graph
  // x-axis covers. See the Other settings tab.
  readonly property int refreshRate: root.rateClamped(setting("refreshRate", 2))
  readonly property int graphRange: root.rangeClamped(setting("graphRange", 1))
  // Threshold alerts. Temperature alerts are driven by the Ranges tab: each
  // temperature source (CPU/GPU/RAM/any Extra Sensors slot) alerts when it climbs past
  // the max of its bound sensor's saved range, else its fixed per-kind
  // default range max — auto-range peaks don't count (#11), and an unbound or
  // disabled source never alerts. Disk % and RAM % have no Ranges-tab
  // sensors, so they keep their user-tunable settings (0 disables a check).
  readonly property int alertDiskPct: setting("alertDiskPct", 90)
  readonly property int alertRamPct: setting("alertRamPct", 95)
  // Independent temp alarm as a % of each source's Ranges-tab max (saved or
  // fixed default; 0 = off)
  // and global fan lower bound (0 = off, inverted: a fan alarms when it drops
  // BELOW the bound).
  readonly property int alertTempPct: setting("alertTempPct", 80)
  readonly property int alertFanRpm: setting("alertFanRpm", 0)
  // Sampling cadence while the dashboard is hidden. Both bar modes record
  // identically (Icon and Value); 0 pauses sampling entirely while hidden.
  // The sampler spawns subprocesses (nvidia-smi & co) per run, so this is
  // usually slower than refreshRate to save CPU while nobody is looking.
  readonly property int hiddenSampleRate: root.hiddenRateClamped(setting("hiddenSampleRate", 5))
  // Appearance (docs/IMPROVEMENTS.md C8): base-palette mode + per-role
  // colour overrides, edited in the settings Appearance tab.
  readonly property string appearanceMode: {
    var m = setting("appearanceMode", "plugin")
    return (m === "omarchy" || m === "grey") ? m : "plugin"
  }
  readonly property var appearanceOverrides: copyObj(setting("appearanceOverrides", {}))
  // "" = follow the current OS theme; a theme name pins that theme's palette
  // regardless of what the OS is set to (dropdown in the Appearance tab).
  readonly property string appearanceTheme: setting("appearanceTheme", "")
  function setAppearanceMode(m) { root.persistSettings({ appearanceMode: m }) }
  // Picking a theme (or Follow current OS theme) from the dropdown always
  // switches the base palette to Omarchy mode, so the dropdown works from
  // any mode.
  function setAppearanceTheme(t) {
    root.persistSettings({ appearanceTheme: t, appearanceMode: "omarchy" })
  }
  function setAppearanceColor(role, hex) {
    var m = copyObj(root.appearanceOverrides)
    if (hex) m[role] = hex
    else delete m[role]
    root.persistSettings({ appearanceOverrides: m })
  }
  function resetAppearanceOverrides() {
    root.persistSettings({ appearanceOverrides: {}, appearanceSingle: "" })
  }
  // Installed theme folder names and their paths (built-in first, user themes
  // override by name); feeds the Appearance-tab dropdown and the FileView.
  property var omarchyThemes: []
  property var omarchyThemePaths: ({})
  // Parsed colors.toml of the selected theme (null until read); the
  // "omarchy" appearance mode derives its base palette from this.
  property var omarchyThemeColors: null

  // Measured against the reference widget layout: each graph's top edge sits 4px
  // below the baseline of the text line above it (voffsets + Xft point-size
  // metrics at 96 DPI). The value rows' boxes extend one
  // descent below that baseline, so pull the graph up by (descent - 4).
  FontMetrics {
    id: fmBody
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.body
  }
  FontMetrics {
    id: fmBodySm
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
  }
  readonly property real textGraphGap: 4 - (fmBody.height - fmBody.ascent)
  readonly property real textGraphGapSm: 4 - (fmBodySm.height - fmBodySm.ascent)
  // Widest used-amount string across all disks; the hidden Text below measures it
  // so every disk's bar starts at the same x position.
  readonly property string diskWidestUsed: {
    var s = ""
    if (metrics && metrics.disks) {
      for (var i = 0; i < metrics.disks.length; i++) {
        var u = metrics.disks[i].used || ""
        if (u.length > s.length) s = u
      }
    }
    return s
  }
  Text {
    id: diskUsedMeasure
    visible: false
    textFormat: Text.PlainText
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    text: root.diskWidestUsed
  }
  function rateClamped(v) {
    var n = parseInt(v, 10)
    if (isNaN(n)) return 2
    return Math.min(10, Math.max(1, n))
  }
  function hiddenRateClamped(v) {
    var n = parseInt(v, 10)
    if (isNaN(n)) return 5
    return Math.min(600, Math.max(0, n))
  }
  function rangeClamped(v) {
    var n = parseInt(v, 10)
    if (isNaN(n)) return 1
    return Math.min(30, Math.max(1, n))
  }
  property bool closingIntentionally: false

  // shell.json arrays/objects can arrive as JSValue containers that fail
  // Array.isArray / Object.keys, so normalise them by hand.
  function arrayFrom(v) {
    if (!v || typeof v.length !== "number" || typeof v === "string") return []
    var out = []
    for (var i = 0; i < v.length; i++) out.push(String(v[i]))
    return out
  }
  function objectFrom(v) {
    var out = {}
    if (!v || typeof v !== "object") return out
    for (var k in v)
      if (v[k] !== undefined && v[k] !== null) out[k] = String(v[k])
    return out
  }

  // ---- Discovered sensors ------------------------------------------------
  // The sampler publishes every sensor this machine exposes (see
  // bin/omasysinfo). Keys are stable; names/labels are defaults the user
  // can override in the settings popup.
  readonly property var sensorList: (metrics && metrics.sensors) ? metrics.sensors : []
  // Sensor catalog: which sensors exist (key/name/short/category), cached by
  // membership. The settings Repeater models must keep their identity across
  // the 2 s samples or every row rebuilds and in-progress renames vanish;
  // live values are read per-key from sensorList above, not from here.
  property var sensorCatalog: null
  property string sensorCatalogSig: ""
  // key -> sensor object, rebuilt every sample in noteCatalog() so
  // sensorByKey() is O(1) instead of a linear scan per call (R4-O4).
  property var sensorMap: ({})
  function noteCatalog(sensors) {
    // O(1) lookup map (R4-O4): rebuilt every sample — sensorByKey is called
    // from dozens of per-tick bindings (bar segments, readouts, alerts).
    var map = {}
    if (sensors)
      for (var i = 0; i < sensors.length; i++)
        map[sensors[i].key] = sensors[i]
    root.sensorMap = map
    if (!sensors || sensors.length === 0) return
    var parts = []
    for (var i = 0; i < sensors.length; i++)
      parts.push(sensors[i].key + "=" + (sensors[i].name || "") + "/" + (sensors[i].short || ""))
    parts.sort()
    // Keys AND labels: the settings rows must survive across samples (a fresh
    // array every tick rebuilds them and wipes in-progress edits), but a
    // sampler-side rename (CPU -> CPUload) has to reach them too — labels in
    // the signature give exactly that: stable between samples, refreshing the
    // rows once when a label actually changes.
    var sig = parts.join(",")
    if (root.sensorCatalogSig !== sig) {
      root.sensorCatalogSig = sig
      root.sensorCatalog = sensors
    }
  }
  readonly property var defaultBindings: (metrics && metrics.defaults) ? metrics.defaults : ({})

  function sensorByKey(key) {
    if (!key) return null
    var s = root.sensorMap[key]
    return s ? s : null
  }
  function sensorDisplay(key) { var s = root.sensorByKey(key); return s ? s.display : "—" }
  function sensorText(key) { var s = root.sensorByKey(key); return s ? s.text : "—" }
  function sensorName(key) { var s = root.sensorByKey(key); return s ? s.name : "" }

  // Bar sensor icons (barSensorIcons setting): the SAME glyphs as the
  // dashboard section headers (cpuSec/gpuSec/ramSec/vramIcon and the disk/
  // network/fan sections below), so bar and window read as one family.
  // Only the requested devices get icons — CPU, GPU, memory, VRAM, wifi,
  // disk, plus fan and thermometer sensor kinds; everything else is
  // text-only. All material-design glyphs in the JetBrainsMono Nerd Font.
  // Written as literal characters, NOT "\uF061A"-style escapes: QML \u
  // consumes exactly 4 hex digits, so a 5-digit code point silently became
  // the wrong glyph plus a stray letter (same trap as aiIcon below).
  function sensorIcon(key) {
      if (!root.barSensorIcons) return ""
      var s = root.sensorByKey(key)
      if (!s) return ""
      if (s.kind === "fan") return "󰈐"           // md-fan, fan-section glyph
      if (s.kind === "temp") return "󰔏"          // md-thermometer
      if (key.indexOf("vram.") === 0) return "󰍛" // vram-section glyph
      var map = {
          "CPU": "󰘚",      // md-chip, cpu-section glyph
          "GPU": "󰍹",      // md-monitor, gpu-section glyph
          "Memory": "󰍛",   // md-memory, ram-section glyph
          "Disks": "󰋊",    // md-harddisk, disk-section glyph
          "Network": "󰖩"   // md-wifi, network-section glyph
      }
      return map[s.category] || ""
  }

  // Icon category of a sensor, for barIconsPerCategory: the five mapped
  // categories keep their identity; unmapped ("extra") hwmon sensors split
  // into "Fans" / "Temps" by kind. This split exists ONLY for icon
  // assignment — the settings list, dashboard and sampler keep their own
  // categories untouched.
  function iconCategory(key) {
      var s = root.sensorByKey(key)
      if (!s) return ""
      if (["CPU", "GPU", "Memory", "Disks", "Network"].indexOf(s.category) >= 0)
          return s.category
      if (s.kind === "fan") return "Fans"
      if (s.kind === "temp") return "Temps"
      return ""
  }

  // True when `key` is the FIRST bar segment of its icon category — the one
  // that carries the glyph when barIconsPerCategory is on.
  function isFirstOfIconCategory(key) {
      var cat = root.iconCategory(key)
      if (cat === "") return false
      var list = root.activeBarSensors
      for (var i = 0; i < list.length; i++)
          if (root.iconCategory(list[i]) === cat) return list[i] === key
      return false
  }
  function sensorShort(key) { var s = root.sensorByKey(key); return s ? s.short : "" }
  // Fraction 0..1 for a sensor: the sampler's frac when it sets one (memory/
  // disk-used sensors), else value/100 for percent-kind sensors — so a
  // rebound ram-used/disk target reads its real level instead of a flat 0%.
  // Other kinds have no fraction: their readouts fade by raw value against
  // the range. null when there's no usable value.
  function fracOf(s) {
    if (!s) return null
    if (s.frac !== null && s.frac !== undefined) return s.frac
    if (s.value === null || s.value === undefined || isNaN(s.value)) return null
    if (s.kind === "percent") return Math.max(0, Math.min(1, s.value / 100))
    return null
  }
  function sensorFrac(key) { var f = root.fracOf(root.sensorByKey(key)); return f !== null ? f : 0 }
  // Default full-scale for a bound sensor from the fixed per-kind table
  // (defaultMaxForSensor) — never the sampler's own max.
  function sensorMax(key) {
    var s = root.sensorByKey(key)
    return s ? root.defaultMaxForSensor(s) : 0
  }

  // Checked in the Sensors tab. Only unchecked keys are stored, so newly
  // discovered hardware shows up enabled without any migration.
  readonly property var disabledSensors: arrayFrom(setting("disabledSensors", []))
  function sensorEnabled(key) { return root.disabledSensors.indexOf(key) < 0 }
  function toggleSensorEnabled(key) {
    var v = root.disabledSensors.slice()
    var i = v.indexOf(key)
    if (i >= 0) v.splice(i, 1)
    else v.push(key)
    root.persistSettings({ disabledSensors: v })
    // R9-2: refresh the cached pickers now — same calls setName() makes — so
    // a disabled sensor leaves the Case dropdowns/Ranges rows immediately
    // instead of at the next sample.
    root.noteCaseSensorOptions()
    root.noteRangesSensors()
    root.noteRangesGroups()
  }
  readonly property var enabledSensors: {
    var out = []
    // Catalog-backed (not sensorList): stable identity across samples so the
    // settings rows don't rebuild every tick and wipe in-progress renames.
    var list = root.sensorCatalog || []
    for (var i = 0; i < list.length; i++)
      if (root.sensorEnabled(list[i].key)) out.push(list[i])
    return out
  }
  // Window-tab pickers use the raw catalogue name, exactly as they always
  // did. The Case tab's pickers get the rename-derived labels instead —
  // see caseSensorOptions.
  readonly property var enabledSensorOptions: {
    var out = []
    for (var i = 0; i < root.enabledSensors.length; i++)
      out.push({ value: root.enabledSensors[i].key, label: root.enabledSensors[i].name })
    return out
  }
  // Case-tab dropdown label for a sensor — stable by design: the Window-tab
  // name of the target the sensor feeds by AUTOMATIC default, else the
  // sensor's catalogue name (what the Sensors tab shows). Live bindings are
  // deliberately NOT consulted: these dropdowns write bindings, so reading
  // them here would let one pick re-label every other option (a sensor could
  // wear another channel's rename and get mis-picked). Bar-tab renames and
  // short labels are not part of it.
  function caseSensorOptionLabel(key) {
    var ts = root.windowTargets
    for (var i = 0; i < ts.length; i++) {
      var id = ts[i].id
      if (root.defaultKeyFor(id) === key && root.windowNames[id])
        return root.windowNames[id]
    }
    var s = root.sensorByKey(key)
    return s ? s.name : key
  }
  // R8-1: signature-cached like rangesSensors — a fresh array identity every
  // tick made open Case-tab dropdowns recreate their rows mid-browse.
  property var caseSensorOptions: []
  property string caseSensorOptionsSig: ""
  function noteCaseSensorOptions() {
    var out = []
    for (var i = 0; i < root.enabledSensors.length; i++) {
      var k = root.enabledSensors[i].key
      out.push({ value: k, label: root.caseSensorOptionLabel(k) })
    }
    var sig = JSON.stringify(out)
    if (sig === root.caseSensorOptionsSig) return
    root.caseSensorOptionsSig = sig
    root.caseSensorOptions = out
  }
  // R8-2: pick-your-own rows get a blank option so an assigned channel can be
  // unassigned (setBinding("") deletes the binding and hides the readout).
  readonly property var caseSensorOptionsWithBlank:
    [{ value: "", label: "no sensor" }].concat(root.caseSensorOptions)

  readonly property var sensorCategoryOrder: ["CPU", "GPU", "Memory", "Disks",
    "Network", "Extra Sensors", "Motherboard", "Other"]
  function groupsOf(list) {
    var groups = []
    for (var c = 0; c < root.sensorCategoryOrder.length; c++) {
      var rows = []
      for (var i = 0; i < list.length; i++)
        if (list[i].category === root.sensorCategoryOrder[c]) rows.push(list[i])
      if (rows.length > 0) groups.push({ name: root.sensorCategoryOrder[c], sensors: rows })
    }
    return groups
  }
  readonly property var allSensorGroups: groupsOf(root.sensorCatalog || [])
  readonly property var enabledSensorGroups: groupsOf(root.enabledSensors)
  // The Ranges tab lists only sensors that feed a main-window target, not the
  // whole catalog. Cached by signature (like sensorCatalog) so the settings
  // rows keep their identity across samples — a fresh array every tick would
  // rebuild the rows and wipe in-progress edits. Keys resolve from
  // windowTargets + bindings (override, else default), never the live list.
  property var rangesSensors: []
  property string rangesSensorsSig: ""
  // Ranges rows grouped by Window-tab section, same order the Window tab
  // shows them: a sensor belongs to the section of the first window target
  // bound to it (first-wins, so a shared key never lists twice). Cached by a
  // structure signature (like rangesSensors/sensorCatalog): this used to be a
  // live binding reaching metrics.defaults via defaultKeyFor(), so `metrics`
  // being reassigned every sample rebuilt the array each tick and the Ranges
  // Repeater destroyed/recreated its delegates — throwing away a min/max field
  // mid-typing. noteRangesGroups() only reassigns when the section/key layout
  // actually changes, so the rows (and in-progress edits) survive the samples.
  property var rangesGroups: []
  property string rangesGroupsSig: ""
  function noteRangesGroups() {
    var groups = []
    var seen = {}
    var rs = root.rangesSensors || []
    var ts = root.windowTargets
    for (var i = 0; i < ts.length; i++) {
      var t = ts[i]
      var k = root.windowBindings[t.id]
      if (!k) k = root.defaultKeyFor(t.id)
      if (!k || !root.sensorEnabled(k) || seen[k]) continue
      var sensor = null
      for (var j = 0; j < rs.length; j++)
        if (rs[j].key === k) { sensor = rs[j]; break }
      if (!sensor) continue
      seen[k] = true
      var group = null
      for (var g = 0; g < groups.length; g++)
        if (groups[g].name === t.section) { group = groups[g]; break }
      if (!group) {
        group = { name: t.section, sensors: [] }
        groups.push(group)
      }
      group.sensors.push(sensor)
    }
    // Signature = the rendered layout (section order + each sensor's key in
    // order). Stable between samples, so the Repeater keeps its delegates;
    // a real rebinding / section move / rename changes it and rebuilds once.
    var sig = ""
    for (var g2 = 0; g2 < groups.length; g2++) {
      sig += groups[g2].name + "["
      for (var s = 0; s < groups[g2].sensors.length; s++)
        // The rendered row label is the sensor's name (renames applied by
        // noteRangesSensors) — include it so a rename rebuilds the rows
        // (R2-7), not just a rebind or section move.
        sig += groups[g2].sensors[s].key + "=" + (groups[g2].sensors[s].name || "") + ","
      sig += "]|"
    }
    if (sig === root.rangesGroupsSig) return
    root.rangesGroupsSig = sig
    root.rangesGroups = groups
  }
  function noteRangesSensors() {
    var keys = {}
    var nameByKey = {}
    var ts = root.windowTargets
    for (var i = 0; i < ts.length; i++) {
      var id = ts[i].id
      var k = root.windowBindings[id]
      if (!k) k = root.defaultKeyFor(id)
      if (!k || !root.sensorEnabled(k)) continue
      keys[k] = true
      // A target renamed on the Window tab names its Ranges row too, so
      // "Fan 1" reads as the user's "CPUfan" instead of the catalog label.
      var nm = root.windowNames[id]
      if (nm) nameByKey[k] = nm
    }
    var keyList = Object.keys(keys).sort()
    // Renames must invalidate the cache too, else renamed rows stay stale
    // until the next binding/catalog change.
    var nameSig = ""
    var nameKeys = Object.keys(nameByKey).sort()
    for (var n = 0; n < nameKeys.length; n++)
      nameSig += nameKeys[n] + "=" + nameByKey[nameKeys[n]] + ","
    var sig = keyList.join(",") + "|" + (root.sensorCatalogSig || "") + "|" + nameSig
    if (sig === root.rangesSensorsSig) return
    root.rangesSensorsSig = sig
    var out = []
    var cat = root.sensorCatalog || []
    for (var j = 0; j < cat.length; j++) {
      if (!keys[cat[j].key]) continue
      var renamed = nameByKey[cat[j].key]
      if (renamed) {
        var row = Object.assign({}, cat[j])
        row.name = renamed
        out.push(row)
      } else {
        out.push(cat[j])
      }
    }
    root.rangesSensors = out
  }
  // Height-based column balance: each row is 20 px, and each section adds a
  // header plus (except the first in a column) a divider. Matching real
  // heights matters now that the section gaps are large; the split uses names
  // only, so it stays stable across samples.
  function groupHeight(group, listKey, headerHeight) {
    var list = group[listKey] || []
    var h = headerHeight + list.length * 20 + list.length * 2
    if (listKey === "targets") {
      var mounts = {}
      for (var i = 0; i < list.length; i++) {
        var t = list[i]
        if (t.mount !== undefined && t.id && t.id.endsWith(":used") && !mounts[t.mount]) {
          mounts[t.mount] = true
          h += 20   // per-disk on/off header row
        }
      }
    }
    return h
  }
  function balanceGroups(groups, listKey, headerHeight, dividerHeight) {
    var n = groups.length
    if (n === 0) return [[], []]
    var heights = []
    for (var g = 0; g < n; g++)
      heights.push(groupHeight(groups[g], listKey, headerHeight))
    if (n > 16) {
      var gl = [], gr = []
      var glh = 0, grh = 0
      for (var i = 0; i < n; i++) {
        if (glh <= grh) {
          if (gl.length > 0) glh += dividerHeight
          gl.push(groups[i]); glh += heights[i]
        } else {
          if (gr.length > 0) grh += dividerHeight
          gr.push(groups[i]); grh += heights[i]
        }
      }
      return [gl, gr]
    }
    var bestMask = 0
    var bestDiff = Infinity
    var bestMax = Infinity
    var limit = 1 << n
    for (var mask = 0; mask < limit; mask++) {
      var hl = 0, hr = 0, cl = 0, cr = 0
      for (var j = 0; j < n; j++) {
        if (mask & (1 << j)) { hl += heights[j]; cl++ }
        else { hr += heights[j]; cr++ }
      }
      hl += Math.max(0, cl - 1) * dividerHeight
      hr += Math.max(0, cr - 1) * dividerHeight
      var diff = Math.abs(hl - hr)
      var maxSide = Math.max(hl, hr)
      if (diff < bestDiff - 0.001 ||
          (Math.abs(diff - bestDiff) <= 0.001 && maxSide < bestMax)) {
        bestDiff = diff
        bestMax = maxSide
        bestMask = mask
      }
    }
    if (n > 1 && !(bestMask & 1))
      bestMask = ((1 << n) - 1) ^ bestMask
    var left = [], right = []
    for (var k = 0; k < n; k++) {
      if (bestMask & (1 << k)) left.push(groups[k])
      else right.push(groups[k])
    }
    return [left, right]
  }
  readonly property var sensorColumnSplit: balanceGroups(root.allSensorGroups, "sensors", 20, 28)
  readonly property var windowColumnSplit: balanceGroups(root.windowTargetGroups, "targets", 20, 32)
  readonly property var barColumnSplit: balanceGroups(root.enabledSensorGroups, "sensors", 14, 30)

  // ---- Main-window bindings ----------------------------------------------
  // Per dashboard target: which sensor feeds it and what the dashboard calls
  // it. Only overrides are stored, so defaults follow the detected hardware.
  readonly property var windowBindings: objectFrom(setting("windowBindings", ({})))
  readonly property var windowNames: objectFrom(setting("windowNames", ({})))
  // Targets the user explicitly set to "no sensor": they stay unbound even
  // though a default binding exists, so the readout hides instead of falling
  // back to the detected hardware.
  readonly property var unboundTargets: arrayFrom(setting("unboundTargets", []))

  function defaultKeyFor(target) {
    var d = root.defaultBindings[target]
    return d ? String(d.key) : ""
  }
  function defaultNameFor(target) {
    var d = root.defaultBindings[target]
    return d ? String(d.name) : ""
  }
  // Resolve the sensor key a target points at, ignoring the Sensors-tab
  // checkbox. Used by windowTargetVisible() and the Case diagrams to tell a
  // disabled sensor apart from an unbound target.
  function rawBoundKey(target) {
    if (root.unboundTargets.indexOf(target) >= 0) return ""
    var key = root.windowBindings[target]
    if (key && root.sensorByKey(key)) return key
    var def = root.defaultKeyFor(target)
    if (def && root.sensorByKey(def)) return def
    return ""
  }
  // True when the target's resolved sensor exists but is unticked in the
  // Sensors tab. Callers that fall back to raw sampler fields use this to
  // hide instead of falling back.
  function targetSensorDisabled(target) {
    var key = root.rawBoundKey(target)
    return key !== "" && !root.sensorEnabled(key)
  }
  // The sensor feeding a target, or "" when unbound or unticked in the
  // Sensors tab. Keeping the checkbox in this single resolver makes an
  // unticked sensor disappear from every bound readout, graph, range row,
  // Case diagram channel and alert threshold.
  function boundKey(target) {
    var key = root.rawBoundKey(target)
    if (key && !root.sensorEnabled(key)) return ""
    return key
  }
  // R8-3: Case-tab-only channels (not Window targets) need display names so
  // fan-alarm toasts can call them what the Case tab calls them. Sentence
  // case, kept in sync with SettingsPopup's caseSensorRows.
  readonly property var caseChannelNames: ({
    "gpu-fan-1": "GPU fan 1", "gpu-fan-2": "GPU fan 2",
    "exhaust-fan": "Top exhaust fan", "intake-fan": "Bottom intake fans",
    "cpu-fan": "CPU fan"
  })
  function targetName(target) {
    if (root.caseChannelNames[target]) return root.caseChannelNames[target]
    var name = root.windowNames[target]
    return name !== undefined ? name : root.defaultNameFor(target)
  }
  // Sensors that carry a semantic unit on a target — a temperature target
  // renders its reading as °C, a fan target as RPM — only accept sensors of
  // that kind. Generic readout targets (usage, rates, power, clocks) accept
  // any sensor and display the sensor's own unit. Used by the Case diagrams,
  // alert labels and the bar's target-colour lookup to stop an RPM reading
  // being drawn/alerted as °C (and vice versa).
  function targetSensorKind(target) {
    if (!target) return ""
    // Extra Sensors slots 1-3 are the Case diagram's temperature channels and
    // 7-10 its fan/pump channels, so they only accept sensors of that kind —
    // an RPM reading can never render as °C on a thermometer there (R10-1).
    // The remaining slots stay generic and take the kind of whatever sensor
    // is bound to them; an unbound slot has no kind.
    if (target === "extra-sensor-1" || target === "extra-sensor-2"
        || target === "extra-sensor-3")
      return "temp"
    if (target === "extra-sensor-7" || target === "extra-sensor-8"
        || target === "extra-sensor-9" || target === "extra-sensor-10")
      return "fan"
    if (target.indexOf("extra-sensor-") === 0) {
      var es = root.sensorByKey(root.boundKey(target))
      return es ? es.kind : ""
    }
    if (target === "cpu-temp" || target === "gpu-temp" || target === "ram-temp"
        || target === "vram-temp" || target === "vram-tj" || target === "wifi-temp"
        || target === "case-temp")
      return "temp"
    if (target === "gpu-fan-1" || target === "gpu-fan-2" || target === "exhaust-fan"
        || target === "intake-fan" || target === "cpu-fan")
      return "fan"
    return ""
  }
  // Values that had no description stay unlabelled until the user renames
  // them; rows that already had a label (disks, extra sensors) keep it.
  function targetLabel(target) {
    var n = root.targetName(target)
    if (!n) return ""
    // Capitalise the first letter; the value follows in its own colour.
    return n.charAt(0).toUpperCase() + n.slice(1) + ": "
  }
  function targetText(target) { return root.sensorText(root.boundKey(target)) }
  // Value part of a usage readout (R3-2): the used percent (+ the sensor's
  // text) when the bound sensor carries a usage fraction; just the sensor's
  // own text otherwise — a temp/fan/power/clock binding gets the real
  // reading, not an invented 0% sitting beside it.
  function usedReadout(target) {
    var key = root.boundKey(target)
    var f = root.fracOf(root.sensorByKey(key))
    if (f === null) return root.sensorText(key)
    return root.padVal(Math.round(f * 100) + "%") + " " + root.targetText(target)
  }
  // Disk usage chip (R3-2): zero-padded percent, or the sensor's text when
  // there's no usage fraction — same rule as usedReadout.
  function usedChip(target) {
    var key = root.boundKey(target)
    var f = root.fracOf(root.sensorByKey(key))
    if (f === null) return root.sensorText(key)
    var pct = Math.round(f * 100)
    return (pct < 10 ? "0" : "") + pct + "%"
  }
  // Pad single-digit readings with a leading non-breaking space so labels
  // don't shift when a value crosses from one to two digits.
  function padVal(s) {
    if (!s || !/^\d/.test(s)) return s
    return /^\d\d/.test(s) ? s : "\u00A0" + s
  }
  function fmtTokens(value) {
    if (value === null || value === undefined) return ""
    if (value >= 1e9) return (value / 1e9).toFixed(1) + "B"
    if (value >= 1e6) return (value / 1e6).toFixed(1) + "M"
    if (value >= 1e3) return Math.round(value / 1e3) + "k"
    return String(Math.round(value))
  }
  // Escape a string for embedding in a rich-text segment (ESSID/IP can hold
  // &, < or >).
  function escXml(s) {
    return String(s === null || s === undefined ? "" : s)
      .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
  }
  // Extra Sensors rows keep the reference widget's split: sensor name in body white,
  // value in its colour.
  function extraRowText(id, valueColor) {
    return '<font color="' + root.palLabel + '">' + root.targetLabel(id)
         + '</font><font color="' + root.statColor(id, valueColor) + '">' + root.targetText(id) + '</font>'
  }
  // Extra Sensors rows only make sense when the slot has a sensor bound;
  // unbound slots would otherwise render as dashes.
  function extraRowVisible(id) {
    return root.windowTargetVisible(id) && root.boundKey(id) !== ""
  }
  // Extra Sensors section: hide the whole block when every slot is hidden
  // (unticked in the Sensors tab, toggled off, or unbound) so no empty header
  // remains on the dashboard.
  function anyExtraRowVisible() {
    for (var i = 1; i <= 12; i++)
      if (root.extraRowVisible("extra-sensor-" + i)) return true
    return false
  }
  function extraSensorsVisible() {
    return root.windowSectionEnabled("Extra Sensors")
        && root.anyExtraRowVisible()
  }
  // Extra Sensors rows: two rows of up to six generic slots (row 1 =
  // extra-sensor-1..6, row 2 = extra-sensor-7..12). Each row counts its own
  // visible slots and sizes every column so they sit side by side across the
  // full width; a slot renders whatever kind of sensor is bound to it.
  function extraRowCount(row) {
    var n = 0
    for (var i = (row - 1) * 6 + 1; i <= row * 6; i++)
      if (root.extraRowVisible("extra-sensor-" + i)) n++
    return n
  }
  function extraColWidth(row, rowWidth) {
    var n = Math.max(1, root.extraRowCount(row))
    return (rowWidth - Style.space(8) * (n - 1)) / n
  }
  // Colour a generic slot takes: the bound sensor's kind colour (fan green,
  // temp blue), neutral foreground for other kinds.
  function extraSlotColor(slotId) {
    var bs = root.sensorByKey(root.boundKey(slotId))
    if (bs && bs.kind === "fan") return root.palFan
    if (bs && bs.kind === "temp") return root.palExtraTemp
    return root.uiForeground
  }
  // The AI section shows local llama-server details when one is running, and
  // falls back to the usage records written by the built-in omarchy.agents
  // plugin when there is no local server.
  readonly property var agentRows: (root.metrics && root.metrics.agents)
    ? root.metrics.agents : []
  function agentsPresent() { return root.agentRows.length > 0 }
  function aiAgentOptions() {
    var out = [{ value: "", label: "Auto (first available)" }]
    for (var i = 0; i < root.agentRows.length; i++) {
      var a = root.agentRows[i]
      out.push({ value: a.id, label: a.tier ? a.name + " · " + a.tier : a.name })
    }
    return out
  }
  readonly property var displayAgent: {
    if (!root.agentRows || root.agentRows.length === 0) return []
    if (root.aiAgent) {
      for (var i = 0; i < root.agentRows.length; i++)
        if (root.agentRows[i].id === root.aiAgent) return [root.agentRows[i]]
    }
    return [root.agentRows[0]]
  }
  function aiMode() {
    var a = root.metrics ? root.metrics.ai : null
    // An explicit agent choice or the "show cloud AI" checkbox shows agents,
    // even with a local server up.
    if ((root.aiAgent !== "" || root.preferCloudAI) && root.agentsPresent()) return "agents"
    if (a && a.running) return "local"
    return root.agentsPresent() ? "agents" : "none"
  }
  function aiPresent() { return root.aiMode() !== "none" }
  function targetField(target, field) {
    var s = root.sensorByKey(root.boundKey(target))
    return s && s[field] !== undefined ? s[field] : ""
  }
  function targetFrac(target) { return root.sensorFrac(root.boundKey(target)) }
  function targetMax(target) { return root.sensorMax(root.boundKey(target)) }
  // Model and memory-clock rows read directly from the sampler, so a sensor
  // selector does not apply to them.
  function textOnlyTarget(id) {
    return id === "cpu-model" || id === "gpu-model" || id === "vram-mclk"
  }
  // One-line CPU summary: model · cores/threads · freq/maxfreq. Temp lives
  // above the graphs now, so it's no longer duplicated here.
  function cpuSummaryLine() {
    var parts = []
    if (root.windowTargetVisible("cpu-model"))
      parts.push(root.targetName("cpu-model") || "—")
    if (root.metrics && root.metrics.cpu) {
      parts.push(root.metrics.cpu.cores + "C/" + root.metrics.cpu.threads + "T")
      if (root.sensorEnabled("cpu.freq"))
        parts.push(fmt(root.metrics.cpu.freq_ghz, "GHz", 2) + "/" + fmt(root.metrics.cpu.max_freq_ghz, "GHz", 2))
    }
    return parts.join(" - ")
  }
  // One-line GPU summary: model · sclk/max_sclk. Temp lives above the graphs
  // now, so it's no longer duplicated here.
  function gpuSummaryLine() {
    var parts = []
    if (root.windowTargetVisible("gpu-model"))
      parts.push(root.targetName("gpu-model") || "—")
    if (root.metrics && root.metrics.gpu && root.sensorEnabled("gpu.sclk"))
      parts.push(fmt(root.metrics.gpu.sclk_mhz, "MHz") + "/" + fmt(root.metrics.gpu.max_sclk_mhz, "MHz"))
    return parts.join(" - ")
  }
  // One-line VRAM summary: mclk/max_mclk · total. Temps live above the temp
  // graph now, so they're no longer duplicated here.
  function vramSummaryLine() {
    var parts = []
    if (root.metrics && root.metrics.vram) {
      if (root.windowTargetVisible("vram-mclk") && root.sensorEnabled("vram.mclk"))
        parts.push(fmt(root.metrics.vram.mclk_mhz, "MHz") + "/" + fmt(root.metrics.vram.max_mclk_mhz, "MHz"))
    }
    return parts.length ? parts.join(" - ") : ""
  }
  // Label for the VRAM temp graph: mem temp and/or junction, whichever of the
  // two targets is on. Names in white, values in their line colours.
  function vramTempLabel() {
    var fg = root.palLabel
    var parts = []
    if (root.windowTargetVisible("vram-temp")) {
      var t = root.targetText("vram-temp")
      if (t !== "" && t !== "—")
        parts.push('<font color="' + fg + '">Temp: </font><font color="' + root.statColor("vram-temp", root.palVramTemp) + '">' + root.padVal(t) + '</font>')
    }
    if (root.windowTargetVisible("vram-tj")) {
      var tj = root.targetText("vram-tj")
      if (tj !== "" && tj !== "—")
        parts.push('<font color="' + fg + '">Tj: </font><font color="' + root.statColor("vram-tj", root.palTjOrange) + '">' + root.padVal(tj) + '</font>')
    }
    return parts.length ? parts.join(" - ") : ""
  }
  // btop-style per-direction stats: peak rate and cumulative total since the
  // first sample. Empty string when no data yet, so lines can hide themselves.
  function wifiTop(dir) {
    var w = (root.metrics && root.metrics.wifi) ? root.metrics.wifi : null
    return w ? ((dir === "down" ? w.peak_down : w.peak_up) || "") : ""
  }
  function wifiTotal(dir) {
    var w = (root.metrics && root.metrics.wifi) ? root.metrics.wifi : null
    return w ? ((dir === "down" ? w.total_down : w.total_up) || "") : ""
  }
  function setBinding(target, key) {
    var m = objectFrom(root.windowBindings)
    var u = root.unboundTargets.slice()
    // Store any picked sensor, even when it equals the target's automatic
    // default: the Case-tab rows read windowBindings directly (no default
    // fallback), so dropping a default-equal pick would make the dropdown
    // snap back to blank and leave the readout hidden. An empty pick is the
    // explicit "no sensor" choice: record it so the default binding does not
    // take over again.
    if (!key) {
      delete m[target]
      if (u.indexOf(target) < 0) u.push(target)
    } else {
      m[target] = key
      var ui = u.indexOf(target)
      if (ui >= 0) u.splice(ui, 1)
    }
    root.persistSettings({ windowBindings: m, unboundTargets: u })
  }
  function setName(target, name) {
    var m = objectFrom(root.windowNames)
    var clean = String(name || "").trim()
    if (!clean || clean === root.defaultNameFor(target)) delete m[target]
    else m[target] = clean
    root.persistSettings({ windowNames: m })
    // R8-5: refresh the cached row lists now — the Ranges rows and the
    // Case-tab option labels embed renames, so they must not lag until the
    // next sampler tick (indefinitely while the sampler is stalled).
    root.noteRangesSensors()
    root.noteRangesGroups()
    root.noteCaseSensorOptions()
  }
  // Section titles in the main window. Only overrides are stored, so a
  // section that is never renamed keeps its built-in title.
  readonly property var sectionNames: objectFrom(setting("windowSectionNames", ({})))
  // Built-in display titles; most are just the section name itself.
  readonly property var defaultSectionTitles: ({ "Disks": "DISKS", "Extra Sensors": "EXTRA SENSORS", "Processes": "PROCESSES", "RAM": "SYSTEM MEMORY", "WiFi": "WIFI" })
  // Built-in default title with no override applied — AI tracks the agent
  // mode. setSectionName compares against this, not sectionTitle(): the
  // latter returns the stored override, so blurring an unchanged renamed
  // field would delete it (CODE-REVIEW R2-3).
  function defaultSectionTitle(name) {
    if (name === "AI")
      return root.aiMode() === "local" ? "LOCAL AI" : "AI AGENTS"
    return root.defaultSectionTitles[name] || name
  }
  function sectionTitle(name) {
    return root.sectionNames[name] || root.defaultSectionTitle(name)
  }
  function setSectionName(name, text) {
    var m = objectFrom(root.sectionNames)
    var clean = String(text || "").trim()
    if (!clean || clean === root.defaultSectionTitle(name)) delete m[name]
    else m[name] = clean
    root.persistSettings({ windowSectionNames: m })
  }
  // Info-line readings the user can rename (kernel, uptime, wifi ESSID/IP,
  // RAM spec). Only overrides are stored; an empty value falls back to the
  // detected/default text.
  readonly property var infoNames: objectFrom(setting("infoNames", ({})))
  function infoName(key, def) {
    var n = root.infoNames[key]
    return (n !== undefined && n !== null && n !== "") ? String(n) : def
  }
  // Live default text for an info reading, shown as the settings placeholder.
  function infoPlaceholder(key) {
    var m = root.metrics
    if (!m) return ""
    if (key === "kernel") return m.header ? m.header.kernel : ""
    if (key === "uptime") return m.uptime || ""
    if (key === "wifi-essid") return m.wifi ? (m.wifi.essid || "") : ""
    if (key === "wifi-ip") return m.wifi ? (m.wifi.ip || "") : ""
    if (key === "ram-spec") return m.ram ? (m.ram.spec || "") : ""
    return ""
  }
  function setInfoName(key, text) {
    var m = objectFrom(root.infoNames)
    var clean = String(text || "").trim()
    if (!clean) delete m[key]
    else m[key] = clean
    root.persistSettings({ infoNames: m })
  }
  // Info-line readings that can be renamed, grouped by dashboard section.
  // These are NOT sensor targets: they sit in windowTargets only so their
  // section exists and the row lands at the section top. The settings
  // Repeater filters them out of the sensor-target list and renders them
  // via infoForSection instead.
  function infoForSection(name) {
    var labels = { "kernel": "Kernel", "uptime": "Uptime",
      "ram-spec": "RAM spec", "wifi-essid": "WiFi ESSID", "wifi-ip": "WiFi IP" }
    var out = []
    var ts = root.windowTargets
    for (var i = 0; i < ts.length; i++)
      if (ts[i].section === name && ts[i].info !== undefined)
        out.push({ key: ts[i].info, id: ts[i].id,
          label: labels[ts[i].info] || ts[i].info })
    return out
  }

  // Targets offered in the Window tab. Disk targets are appended from the
  // sampler's current disk list.
  readonly property var windowTargets: {
    var out = [
      { section: "System", id: "sys-kernel", desc: "kernel · text", info: "kernel" },
      { section: "System", id: "sys-uptime", desc: "uptime · text", info: "uptime" },
      { section: "CPU", id: "cpu-model", desc: "model · text" },
      { section: "CPU", id: "cpu-usage", desc: "usage · graph + text" },
      { section: "CPU", id: "cpu-temp", desc: "temperature · text" },
      { section: "CPU", id: "cpu-power", desc: "power · graph + text" },
      { section: "RAM", id: "ram-spec", desc: "spec · text", info: "ram-spec" },
      { section: "RAM", id: "ram-used", desc: "used · text + graph" },
      { section: "RAM", id: "ram-temp", desc: "temperature · text" },
      { section: "RAM", id: "ram-psi", desc: "pressure · text" },
      { section: "GPU", id: "gpu-model", desc: "model · text" },
      { section: "GPU", id: "gpu-busy", desc: "busy · graph + text" },
      { section: "GPU", id: "gpu-temp", desc: "temperature · text" },
      { section: "GPU", id: "gpu-power", desc: "power · graph + text" },
      { section: "VRAM", id: "vram-mclk", desc: "memory clock · text" },
      { section: "VRAM", id: "vram-temp", desc: "temperature · text" },
      { section: "VRAM", id: "vram-tj", desc: "junction temp · text + graph" },
      { section: "VRAM", id: "vram-used", desc: "used · text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-1", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-2", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-3", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-4", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-5", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-6", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-7", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-8", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-9", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-10", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-11", desc: "text + graph" },
      { section: "Extra Sensors", id: "extra-sensor-12", desc: "text + graph" },
      { section: "WiFi", id: "wifi-essid", desc: "essid · text", info: "wifi-essid" },
      { section: "WiFi", id: "wifi-ip", desc: "ip · text", info: "wifi-ip" },
      { section: "WiFi", id: "wifi-temp", desc: "temperature · text" },
      { section: "WiFi", id: "wifi-down", desc: "download · graph + text" },
      { section: "WiFi", id: "wifi-up", desc: "upload · graph + text" }
    ]
    var catalog = root.sensorCatalog || []
    for (var i = 0; i < catalog.length; i++) {
      var s = catalog[i]
      if (!s.key || s.key.indexOf("disk:") !== 0 || !/:used$/.test(s.key))
        continue
      var mount = s.key.slice(5, -5)
      var label = s.short || String(s.name || "").replace(/ used %$/, "")
      var base = "disk:" + mount
      out.push({ section: "Disks", id: base + ":used", mount: mount,
                 label: label, desc: label + " used · text + bar" })
      out.push({ section: "Disks", id: base + ":read", mount: mount,
                 label: label, desc: label + " read · graph + text" })
      out.push({ section: "Disks", id: base + ":write", mount: mount,
                 label: label, desc: label + " write · graph + text" })
      // C2: the temp readout is a target like the others (synthetic
      // disk:<mount>:temp sensor), so it gets a Window-tab row and a Ranges
      // row with the colour picker.
      if (root.sensorByKey(base + ":temp"))
        out.push({ section: "Disks", id: base + ":temp", mount: mount,
                   label: label, desc: label + " temp · text" })
    }
    return out
  }

  readonly property var windowTargetGroups: {
    var groups = []
    for (var i = 0; i < root.windowTargets.length; i++) {
      var t = root.windowTargets[i]
      var group = null
      for (var g = 0; g < groups.length; g++)
        if (groups[g].name === t.section) group = groups[g]
      if (!group) {
        group = { name: t.section, targets: [] }
        groups.push(group)
      }
      group.targets.push(t)
    }
    // AI is a single block with no per-sensor targets; give it an empty group
    // so it still gets a section checkbox in settings.
    groups.push({ name: "AI", targets: [] })
    return groups
  }
  // Main-window sections that can be hidden from the dashboard. Only disabled
  // names are stored, so new sections default to on.
  readonly property var disabledWindowSections: arrayFrom(setting("disabledWindowSections", []))
  function windowSectionEnabled(name) { return root.disabledWindowSections.indexOf(name) < 0 }
  function toggleWindowSection(name) {
    var v = root.disabledWindowSections.slice()
    var i = v.indexOf(name)
    if (i >= 0) v.splice(i, 1)
    else v.push(name)
    root.persistSettings({ disabledWindowSections: v })
  }
  // Individual dashboard targets hidden from the main window. Only disabled
  // ids are stored, so new targets default to on.
  readonly property var disabledWindowTargets: arrayFrom(setting("disabledWindowTargets", []))
  function windowTargetEnabled(id) { return root.disabledWindowTargets.indexOf(id) < 0 }
  function toggleWindowTarget(id) {
    var v = root.disabledWindowTargets.slice()
    var i = v.indexOf(id)
    if (i >= 0) v.splice(i, 1)
    else v.push(id)
    root.persistSettings({ disabledWindowTargets: v })
  }
  // Dashboard visibility for one target: the Window-tab toggle is on AND the
  // sensor feeding it is still checked in the Sensors tab. Unchecked sensors
  // hide every row and graph bound to them; targets with no sensor binding
  // (model names, mclk) follow the toggle alone.
  function windowTargetVisible(id) {
    if (!root.windowTargetEnabled(id)) return false
    var k = root.rawBoundKey(id)
    return k === "" || root.sensorEnabled(k)
  }
  // R10-3: a target only keeps its section alive when it resolves to a live
  // sensor — one explicitly set to "no sensor" (or a text/info target that
  // never binds one) does not. A dashboard section is shown when its Window-
  // tab switch is on and at least one of its sensor targets is live, so
  // unticking or unbinding every sensor in a section removes the header too
  // instead of leaving an empty block behind.
  function sectionTargetLive(id) {
    return root.windowTargetEnabled(id) && root.boundKey(id) !== ""
  }
  function sectionHasVisibleTarget(name) {
    var ts = root.windowTargets
    for (var i = 0; i < ts.length; i++)
      if (ts[i].section === name && root.sectionTargetLive(ts[i].id)) return true
    return false
  }
  function cpuSectionVisible() {
    return root.windowSectionEnabled("CPU") && root.sectionHasVisibleTarget("CPU")
  }
  function ramSectionVisible() {
    return root.windowSectionEnabled("RAM") && root.sectionHasVisibleTarget("RAM")
  }
  function gpuSectionVisible() {
    return root.windowSectionEnabled("GPU") && root.sectionHasVisibleTarget("GPU")
  }
  function vramSectionVisible() {
    return root.windowSectionEnabled("VRAM") && root.sectionHasVisibleTarget("VRAM")
  }
  function wifiSectionVisible() {
    return root.windowSectionEnabled("WiFi") && root.sectionHasVisibleTarget("WiFi")
  }
  // Per-disk on/off for the main window. Stores disabled mount points, so
  // disks that appear later default to on.
  readonly property var disabledDisks: arrayFrom(setting("disabledDisks", []))
  function diskEnabled(mount) { return root.disabledDisks.indexOf(mount) < 0 }
  function toggleDisk(mount) {
    var v = root.disabledDisks.slice()
    var i = v.indexOf(mount)
    if (i >= 0) v.splice(i, 1)
    else v.push(mount)
    root.persistSettings({ disabledDisks: v })
    refreshDiskRows()
  }
  // Display order of disks in the main window (mount points, edited with the
  // arrows in the Window tab). Disks not in the list append at the end.
  readonly property var diskOrder: arrayFrom(setting("diskOrder", []))
  function orderedDisks() {
    var all = root.metrics ? root.metrics.disks : []
    var out = []
    for (var i = 0; i < root.diskOrder.length; i++)
      for (var j = 0; j < all.length; j++)
        if (all[j].mount === root.diskOrder[i]) out.push(all[j])
    for (var k = 0; k < all.length; k++) {
      var seen = false
      for (var m = 0; m < out.length; m++)
        if (out[m] === all[k]) { seen = true; break }
      if (!seen) out.push(all[k])
    }
    return out
  }
  function moveDisk(mount, dir) {
    var disks = root.orderedDisks()
    var mounts = []
    for (var i = 0; i < disks.length; i++) mounts.push(disks[i].mount)
    var i = mounts.indexOf(mount)
    var j = i + dir
    if (i < 0 || j < 0 || j >= mounts.length) return
    var t = mounts[i]; mounts[i] = mounts[j]; mounts[j] = t
    root.persistSettings({ diskOrder: mounts })
    refreshDiskRows()
  }
  // Sensors tab: one checkbox per category toggles every sensor in it.
  function categoryAllEnabled(name) {
    var list = root.sensorCatalog || []
    for (var i = 0; i < list.length; i++)
      if (list[i].category === name && !root.sensorEnabled(list[i].key)) return false
    return true
  }
  function toggleCategory(name) {
    var list = root.sensorCatalog || []
    var dis = root.disabledSensors.slice()
    var on = root.categoryAllEnabled(name)
    for (var i = 0; i < list.length; i++) {
      if (list[i].category !== name) continue
      var key = list[i].key
      var idx = dis.indexOf(key)
      if (on) { if (idx < 0) dis.push(key) }
      else if (idx >= 0) dis.splice(idx, 1)
    }
    root.persistSettings({ disabledSensors: dis })
    root.noteCaseSensorOptions()
    root.noteRangesSensors()
    root.noteRangesGroups()
  }
  // ---- C5: All/None bulk toggles for the settings tabs ----
  function allSensorKeys() {
    var list = root.sensorCatalog || []
    var keys = []
    for (var i = 0; i < list.length; i++) keys.push(list[i].key)
    return keys
  }

  function setAllSensors(enabled) {
    root.persistSettings({ disabledSensors: enabled ? [] : root.allSensorKeys() })
    root.noteCaseSensorOptions()
    root.noteRangesSensors()
    root.noteRangesGroups()
  }

  function setAllWindowTargets(enabled) {
    var ids = []
    for (var i = 0; i < root.windowTargets.length; i++) ids.push(root.windowTargets[i].id)
    root.persistSettings({ disabledWindowTargets: enabled ? [] : ids })
  }

  function setAllBarSensors(enabled) {
    root.setBarSensors(enabled ? root.allSensorKeys() : [])
  }

  // enabled = the column's ticks all checked: gradual ON everywhere (empty
  // exclusion list) or off everywhere (every key excluded).
  function setAllGradual(enabled) {
    root.persistSettings({ gradualColorOff: enabled ? [] : root.allSensorKeys() })
  }

  function setAllAutoRanges(enabled) {
    root.persistSettings({ autoRanges: enabled ? root.allSensorKeys() : [] })
  }
  // ---- Bar sensor selection ----------------------------------------------
  readonly property var barNames: objectFrom(setting("barNames", ({})))
  readonly property var barSensors: {
    var v = setting("barSensors", undefined)
    if (v === undefined || v === null) {
      var legacy = setting("barSensor", undefined)
      if (legacy !== undefined && legacy !== null) v = [legacy]
    }
    if (v === undefined || v === null) return ["cpu.usage"]
    var arr = root.arrayFrom(v)
    var out = []
    for (var i = 0; i < arr.length; i++) out.push(root.migrateSensor(arr[i]))
    return out
  }
  // Sensors the Bar tab shows; disabled ones are hidden without losing their
  // place in the saved order.
  readonly property var activeBarSensors: root.barSensors.filter(function(key) {
    return root.sensorEnabled(key)
  })
  // Settings saved before discovery used description labels ("CPU temp °C")
  // rather than keys; match them against the catalogue's name/short label.
  function migrateSensor(value) {
    var s = String(value)
    if (root.sensorByKey(s)) return s
    for (var i = 0; i < root.sensorList.length; i++)
      if (root.sensorList[i].name === s || root.sensorList[i].short === s)
        return root.sensorList[i].key
    return s
  }
  function setBarSensors(v) { root.persistSettings({ barSensors: v }) }
  function toggleBarSensor(key) {
    var v = root.barSensors.slice()
    var i = v.indexOf(key)
    if (i >= 0) v.splice(i, 1)
    else v.push(key)
    root.setBarSensors(v)
  }
  function moveBarSensor(key, delta) {
    // Swap with the next/previous VISIBLE bar sensor: disabled entries keep
    // their saved slot, so an arrow always moves past what the user can see.
    var vis = root.activeBarSensors
    var vi = vis.indexOf(key)
    if (vi < 0) return
    var vj = vi + delta
    if (vj < 0 || vj >= vis.length) return
    var v = root.barSensors.slice()
    var i = v.indexOf(key)
    var j = v.indexOf(vis[vj])
    if (i < 0 || j < 0) return
    var t = v[i]
    v[i] = v[j]
    v[j] = t
    root.setBarSensors(v)
  }
  function barName(key) {
    var n = root.barNames[key]
    return n !== undefined ? n : root.sensorShort(key)
  }
  function setBarName(key, name) {
    var m = objectFrom(root.barNames)
    var clean = String(name || "").trim()
    if (!clean || clean === root.sensorShort(key)) delete m[key]
    else m[key] = clean
    root.persistSettings({ barNames: m })
  }

  // Like objectFrom but preserves object values (sensorRanges stores {min,max}
  // objects; objectFrom's String() would collapse them to "[object Object]").
  function copyObj(v) {
    var out = {}
    if (!v || typeof v !== "object") return out
    for (var k in v)
      if (v[k] !== undefined && v[k] !== null) out[k] = v[k]
    return out
  }
  // ---- Per-sensor manual ranges -----------------------------------------
  // Full-manual scaling: a sensor's graph/readout uses its user-set {min, max}
  // range instead of auto-scaling to the observed peak. With no range set the
  // canvas keeps its own fixed maxValue (so nothing moves until configured).
  readonly property var sensorRanges: copyObj(setting("sensorRanges", ({})))
  // Sensor keys whose gradual stat-colouring is ticked off (flat colour).
  // arrayFrom: container-backed settings arrays break indexOf/slice (R2-15).
  readonly property var gradualColorOff: arrayFrom(setting("gradualColorOff", []))
  readonly property bool graphRedline: setting("graphRedline", true) !== false
  // Manual max/min for a sensor key, or null when unset. Auto-tracked keys
  // report the session peak (highest value since shell start, tracked for
  // every sensor) so colouring, graphs and the Ranges field follow it live;
  // with no peak yet they fall through to the saved/default range.
  function rangeOf(key) {
    var r = root.sensorRanges[key]
    if (root.autoOn(key)) {
      var am = root.sessionMaxOf(key)
      if (am > 0)
        return { min: (r && r.min !== undefined && r.min !== null) ? Number(r.min) : 0,
                 max: am }
    }
    if (!r || r.max === undefined || r.max === null) return null
    return { min: (r.min !== undefined && r.min !== null) ? Number(r.min) : 0,
             max: Number(r.max) }
  }
  // Scale a sensor falls back to with no manual range: a fixed per-kind
  // default (0-100 %/°C, 0-2000 RPM, ...), never the sampler's per-sensor
  // max. Shown in the Ranges-tab placeholders and used for fades and graph
  // scales until a range is saved.
  readonly property var defaultRangeMaxByKind: ({
    temp: 100, percent: 100, memory: 100, fan: 2000, rate: 100,
    power: 200, clock: 3000, freq: 5, in: 12, curr: 10
  })
  function defaultMaxForSensor(s) {
    if (!s) return 100
    var m = root.defaultRangeMaxByKind[s.kind]
    return m > 0 ? m : 100
  }
  function defaultRangeOf(key) {
    return { min: 0, max: root.defaultMaxForSensor(root.sensorByKey(key)) }
  }
  // Unit suffix for the Ranges page min/max fields, from the sensor kind,
  // so it is obvious what to type in (°C, %, RPM, MB/s, …).
  readonly property var rangeUnits: ({
    temp: "°C", percent: "%", fan: "RPM", rate: "MB/s", power: "W",
    freq: "GHz", clock: "MHz", memory: "GiB", in: "V", curr: "A"
  })
  function rangeUnitOf(key) {
    var s = root.sensorByKey(key)
    if (!s || !s.kind) return ""
    // RAM/VRAM used rows range in percent of total (graphs, readouts and the
    // fade all use used/total %), even though the raw sensor value is GiB.
    if (s.kind === "memory" && s.frac !== null && s.frac !== undefined) return "%"
    return root.rangeUnits[s.kind] || ""
  }
  function gradualOff(key) {
    if (!key) return false
    var arr = root.gradualColorOff
    return !!(arr && arr.indexOf && arr.indexOf(key) >= 0)
  }
  function setGradualColorOff(key, off) {
    var arr = (root.gradualColorOff || []).slice()
    var i = arr.indexOf(key)
    if (off && i < 0) arr.push(key)
    else if (!off && i >= 0) arr.splice(i, 1)
    root.persistSettings({ gradualColorOff: arr })
  }
  // Sensor keys whose range max is auto-tracked: while ticked, the max is
  // the session peak (highest value since shell start) — tracked for EVERY
  // sensor each sample, so ticking mid-session immediately reflects the max
  // seen so far, not just the values after the tick. In memory only, no
  // config writes; a restart starts fresh. Unticking commits the peak into
  // the sensor's saved range (fixes it) and stops the row using it.
  // arrayFrom: container-backed settings arrays break indexOf/slice (R2-15).
  readonly property var autoRanges: arrayFrom(setting("autoRanges", []))
  function autoOn(key) {
    var arr = root.autoRanges
    return !!(arr && arr.indexOf && arr.indexOf(key) >= 0)
  }
  // Empty min/max fields: drop the saved range so the row falls back to its
  // default (the placeholder). Like a manual edit, switches Auto off.
  function clearSensorRange(key) {
    var m = copyObj(root.sensorRanges)
    delete m[key]
    var vals = { sensorRanges: m }
    var arr = (root.autoRanges || []).slice()
    var i = arr.indexOf(key)
    if (i >= 0) {
      arr.splice(i, 1)
      vals.autoRanges = arr
    }
    root.persistSettings(vals)
  }
  function setAutoRange(key, on) {
    var arr = (root.autoRanges || []).slice()
    var i = arr.indexOf(key)
    if (on && i < 0) arr.push(key)
    else if (!on && i >= 0) arr.splice(i, 1)
    var vals = { autoRanges: arr }
    if (on) {
      // R2-11: ticking Auto clears the sensor's saved range (user decision
      // 2026-12-20) — the tracker works from the session peak, so a saved
      // max would make the fields and the behaviour disagree. A range
      // without a max can't be stored, so the whole range goes back to
      // defaults; unticking later commits the session peak as the new max.
      var m = copyObj(root.sensorRanges)
      if (m[key] !== undefined) {
        delete m[key]
        vals.sensorRanges = m
      }
    }
    if (!on) {
      // Fix the value: commit the session peak into the saved range so it
      // sticks. Tracking itself keeps running for all sensors (negligible).
      // R3-4 (user decision 2026-12-20): unticking before any sample has
      // arrived commits nothing, and the range cleared on tick stays cleared
      // — accepted deliberately, not restored.
      var peak = root.sessionPeaks[key]
      if (peak !== undefined && peak !== null && Number(peak) > 0) {
        var m = copyObj(root.sensorRanges)
        var r = m[key]
        var lo = (r && r.min !== undefined && r.min !== null) ? Number(r.min) : 0
        m[key] = { min: lo, max: Number(peak) }
        vals.sensorRanges = m
      }
    }
    root.persistSettings(vals)
  }
  // Session peak map: highest value per sensor since shell start, in-memory
  // only. Reassigned as a fresh object when anything ratchets so bindings
  // re-evaluate.
  property var sessionPeaks: ({})
  function sessionMaxOf(key) {
    var p = root.sessionPeaks[key]
    return (p !== undefined && p !== null) ? Number(p) : 0
  }
  function trackSessionPeaks() {
    if (!root.metrics) return
    var list = root.metrics.sensors || []
    if (!list.length) return
    var peaks = root.sessionPeaks
    var changed = false
    for (var i = 0; i < list.length; i++) {
      var s = list[i]
      if (!s || !s.key || s.value === null || s.value === undefined) continue
      var v = Number(s.value)
      // Memory sensors range in percent of total (the graphs and the fade use
      // frac*100), so the session peak must track the same scale, not GiB.
      if (s.kind === "memory" && s.frac !== null && s.frac !== undefined)
        v = Number(s.frac) * 100
      var cur = peaks[s.key]
      if (cur === undefined || cur === null || v > Number(cur)) {
        if (!changed) {
          peaks = copyObj(peaks)
          changed = true
        }
        peaks[s.key] = v
      }
    }
    if (changed) root.sessionPeaks = peaks
  }
  function setSensorRange(key, min, max) {
    var m = copyObj(root.sensorRanges)
    var lo = Number(min), hi = Number(max)
    if (hi > lo) m[key] = { min: lo, max: hi }
    else delete m[key]                       // empty/invalid = back to default
    // A manual edit wins over auto-tracking: fix the value and stop the
    // tracker for this key so it doesn't ratchet the field away again.
    var vals = { sensorRanges: m }
    var arr = root.autoRanges
    if (arr && arr.indexOf && arr.indexOf(key) >= 0) {
      arr = arr.slice()
      arr.splice(arr.indexOf(key), 1)
      vals.autoRanges = arr
    }
    root.persistSettings(vals)
  }
  // Reset clears the saved ranges AND the Auto-tracking list (R2-4): leaving
  // autoRanges behind kept the ticks on and the tracker ratcheting maxima.
  function resetSensorRanges() { root.persistSettings({ sensorRanges: {}, autoRanges: [] }) }

  // ---- Gradual stat colouring -------------------------------------------
  // Mirror the graph's redline on the numeric readouts: hold the base colour
  // through the lower 62% of the sensor's manual range, then blend toward
  // palGraphHot (red), full red at 100%. With no range set (or no numeric
  // value) the readout keeps its base colour, so nothing moves until a range
  // is configured. Colours are QML `color` values; results are "#rrggbb".
  function hex2(n) { var s = Math.round(n).toString(16); return s.length < 2 ? "0" + s : s }
  function hexColor(c) { return "#" + hex2(255 * c.r) + hex2(255 * c.g) + hex2(255 * c.b) }
  function blendColor(c1, c2, t) {
    return "#" + hex2(255 * (c1.r + (c2.r - c1.r) * t))
                + hex2(255 * (c1.g + (c2.g - c1.g) * t))
                + hex2(255 * (c1.b + (c2.b - c1.b) * t))
  }
  // Colour for a target's readout value, matching its graph line: baseColor
  // by default, then gradual base→red by the value's position within the
  // effective range — base held through the lower 62%, full red at 100%. The
  // effective range is the manual one when set, else the sensor's default
  // scale (defaultRangeOf), so the fade works out of the box; gradualOff
  // keeps the flat base colour.
  function statColor(target, baseColor, pct) {
    var key = root.boundKey(target)
    if (root.gradualOff(key)) return root.hexColor(baseColor)
    var rng = root.rangeOf(key) || root.defaultRangeOf(key)
    var s = root.sensorByKey(key)
    if (!s) return root.hexColor(baseColor)
    // Memory sensors report their raw value in GiB, but the readout and the
    // user-set range are a percentage — compare the displayed used/total
    // percent (frac*100), not the GiB figure, or the fade never triggers.
    // fracOf (R2-10) covers rebound percent sensors with no frac; sensors
    // with no frac (temp/fan/power/clock — R3-2) fade by their raw value's
    // position in the effective range instead of a flat 0%.
    var f = root.fracOf(s)
    var val = (pct && f !== null) ? f * 100 : s.value
    return root.fadeColor(baseColor, val, rng)
  }

  // Shared base→red fade used by statColor and coreStatColor: holds the base
  // through the lower 62% of the range, blends to palGraphHot by 100%.
  function fadeColor(base, val, rng) {
    if (val === null || val === undefined || isNaN(val)) return root.hexColor(base)
    if (!rng) return root.hexColor(base)
    var span = rng.max - rng.min
    if (span <= 0) return root.hexColor(base)
    var frac = (val - rng.min) / span
    if (frac < 0) frac = 0
    if (frac > 1) frac = 1
    if (frac <= 0.62) return root.hexColor(base)
    return root.blendColor(base, root.palGraphHot, (frac - 0.62) / 0.38)
  }

  // Per-core % has no sensor of its own — it follows the main CPU (cpu-usage)
  // effective range (manual or default), fading each core's own value against
  // it. Its base is the CPU load value role (CpuPct); ticked off keeps the old
  // levelColor thresholds.
  function coreStatColor(i, baseColor) {
    var key = root.boundKey("cpu-usage")
    var cp = root.metrics && root.metrics.cpu ? root.metrics.cpu.core_pct : null
    if (!cp || i >= cp.length || cp[i] === null) return root.hexColor(baseColor)
    if (root.gradualOff(key)) return root.levelColor(baseColor, cp[i] / 100)
    var rng = root.rangeOf(key) || root.defaultRangeOf(key)
    return root.fadeColor(baseColor, cp[i], rng)
  }

  // Disk used %: gradual fade over the effective range (manual or default);
  // ticked off reverts to the old levelColor thresholds.
  function diskStatColor(target) {
    var key = root.boundKey(target)
    if (root.gradualOff(key)) return root.levelColor(root.palDiskBar, root.targetFrac(target))
    return root.statColor(target, root.palDiskBar, true)
  }

  // The base colour each dashboard readout uses, so the bar can match the
  // main window exactly.
  function targetBaseColor(target) {
    switch (target) {
      case "cpu-usage": return root.palCpuPct
      case "cpu-temp": return root.palCpuTemp
      case "cpu-power": return root.palCpuPower
      case "ram-used": return root.palRamUsed
      case "ram-temp": return root.palRamTemp
      case "ram-psi": return root.palRamPsi
      case "gpu-busy": return root.palGpuPct
      case "gpu-temp": return root.palGpuTemp
      case "gpu-power": return root.palGpuPower
      case "vram-used": return root.palVramBar
      case "vram-temp": return root.palVramTemp
      case "vram-tj": return root.palTjOrange
      case "wifi-temp": return root.palWifiTemp
      case "wifi-down": return root.palWifiDown
      case "wifi-up": return root.palWifiUp
    }
    if (target.indexOf("extra-sensor-") === 0) return root.extraSlotColor(target)
    if (/^disk:.*:used$/.test(target)) return root.palDiskBar
    if (/^disk:.*:temp$/.test(target)) return root.palDiskTemp
    if (/^disk:.*:read$/.test(target)) return root.palDiskRead
    if (/^disk:.*:write$/.test(target)) return root.palDiskWrite
    return root.uiForeground
  }

  // Bar segment colour: match the main window — a bar sensor is coloured
  // exactly like the dashboard readout bound to it (same base colour, same
  // fade; percent sensors on used %, disk read/write keep their fixed
  // identity colour there and so do here). Sensors with no window target
  // keep the kind-based fallback (temps blue, fans green).
  function keyStatColor(key) {
    var s = root.sensorByKey(key)
    var targets = root.windowTargets
    for (var i = 0; i < targets.length; i++) {
      if (!root.windowTargetVisible(targets[i].id)) continue
      if (root.boundKey(targets[i].id) !== key) continue
      var t = targets[i].id
      if (/^disk:.*:used$/.test(t)) return root.diskStatColor(t)
      if (/^disk:.*:(read|write)$/.test(t))
        return root.hexColor(root.targetBaseColor(t))
      return root.statColor(t, root.targetBaseColor(t), s && s.frac !== null)
    }
    var base = root.uiForeground
    if (s && s.kind === "temp") base = root.palExtraTemp
    else if (s && s.kind === "fan") base = root.palFan
    if (root.gradualOff(key)) return base
    var rng = root.rangeOf(key) || root.defaultRangeOf(key)
    var val = s ? (s.frac !== null && s.frac !== undefined ? s.frac * 100 : s.value) : null
    return root.fadeColor(base, val, rng)
  }

  // Persist a settings change to this widget's inline shell.json entry —
  // same pattern as the first-party clock panel. barSensor is the legacy
  // single-sensor key; it is dropped so barSensors stays the only source.
  function persistSettings(values) {
    var entry = { id: root.moduleName }
    for (var existing in root.settings)
      if (existing !== "id" && existing !== "barSensor") entry[existing] = root.settings[existing]
    for (var key in values) entry[key] = values[key]
    root.settings = entry
    if (root.hostWidget && "settings" in root.hostWidget) root.hostWidget.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
    root.saveSettingsBackup()
    root.paintRevision++
  }

  // ---- Data --------------------------------------------------------------
  // Graph history sizing: fullSamples is how many raw samples span the
  // x-axis. Each key's buffer stores one point per pixel column of its own
  // canvas (measured in paintGraph via graphWidths) — the densest layout
  // that still scrolls at >=1px per tick; denser means sub-pixel scrolling
  // and the antialiased line shimmers (the old flicker). Until a canvas
  // reports its width, keys fall back to 60 points.
  readonly property int fullSamples: Math.max(2, Math.round(root.graphRange * 60 / root.refreshRate))
  property var graphWidths: ({})        // key -> canvas pixel width

  function noteGraphWidth(key, wv) {
    var pw = Math.round(wv || 0)
    if (pw < 2) return                  // hidden or unlaid-out canvas: keep last known
    if ((graphWidths[key] || 0) === pw) return
    var g = {}
    for (var k in graphWidths) g[k] = graphWidths[k]
    g[key] = pw
    graphWidths = g
  }

  function graphPoints(key) {
    var wv = graphWidths[key] || 0
    var pts = wv > 0 ? wv : 60
    return Math.max(2, Math.min(400, pts))
  }

  function graphStride(key) {
    return Math.max(1, Math.ceil(root.fullSamples / root.graphPoints(key)))
  }

  // Usage-zone tint for a sensor's own base colour: below 75% keeps the
  // sensor's role colour, 75-90% uses the shared usage warning, 90%+ the
  // theme urgent colour. baseColor keeps each sensor independent.
  function levelColor(baseColor, frac) {
    return frac >= 0.9 ? root.uiUrgent
      : (frac >= 0.75 ? root.palUsageWarn : baseColor)
  }

  // Swap usage fraction (0 when the machine has no swap).
  function swapFrac() {
    return (metrics && metrics.ram && metrics.ram.swap_total_gib > 0)
      ? metrics.ram.swap_used_gib / metrics.ram.swap_total_gib : 0
  }
  // Bound-aware presence (R2-8): a rebound ram-temp/ram-psi target gets its
  // column on any machine where the bound sensor reads, not just where the
  // raw DIMM field exists. No bound sensor → fall back to the raw field.
  function ramTempPresent() {
    var s = root.sensorByKey(root.boundKey("ram-temp"))
    if (s) return s.value !== null && s.value !== undefined
    var r = root.metrics ? root.metrics.ram : null
    return !!(r && r.ram_temp_c !== null && r.ram_temp_c !== undefined)
  }
  function ramPsiPresent() {
    var s = root.sensorByKey(root.boundKey("ram-psi"))
    if (s) return s.value !== null && s.value !== undefined
    var r = root.metrics ? root.metrics.ram : null
    return !!(r && r.psi_some !== null && r.psi_some !== undefined)
  }
  // The RAM row's second column (DIMM temp or PSI) is actually on screen?
  // Drives the used-column width so a hidden second column gives the used
  // readout the full row instead of leaving an empty half (R2-8).
  function ramSecondColVisible() {
    if (root.showRamPsi()) return true
    return root.ramTempPresent() && root.windowTargetVisible("ram-temp")
  }
  function showRamPsi() {
    // Decide which column takes the shared temp/psi slot. Target visibility
    // wins: a hidden target never shows, so it can't suppress the other.
    if (!root.ramPsiPresent()) return false
    if (!root.windowTargetVisible("ram-psi")) return false
    if (!root.ramTempPresent() || !root.windowTargetVisible("ram-temp")) return true
    return root.ramSidePsi
  }

  // ---- Process list (PROCESSES tab) --------------------------------------
  // Sort key for the table header; clicking a column toggles direction.
  readonly property var aiInfo: (root.metrics && root.metrics.ai) ? root.metrics.ai : null
  // Height of the system tab's content: header + tab buttons + all six
  // sections (each with its 12px bottom margin), plus the 14px column gap
  // after each visible child. Each part's implicitHeight stays valid even
  // while hidden; the process and Extra Sensors sections are only counted when
  // they are actually shown, so the window never reserves space for a
  // hidden section.
  // Height of the bottom key-legend + separator strip pinned to the card. The
  // process Flickable reserves this via its bottomMargin AND tabBaseHeight adds
  // it, so the window grows to fit the strip instead of clipping the bottom.
  // 27 = the separator's 20px gap above the legend + 1px rule + 6px clearance.
  readonly property real procBottomStrip: procLegend.visible ? procLegend.implicitHeight + 27 : 0

  readonly property real tabBaseHeight: {
    // CASE tab: the diagram is the only content, so it sizes the window.
    // The +12 is the CASE rectangle's own bottom margin (its implicitHeight
    // is caseSec + space(12)); without it the window is 12px too short and
    // the flickable clips the bottom of the diagram (case bottom edge).
    if (root.mainTab === 2)
      return headerRow.implicitHeight + Style.space(14)
           + tabBar.implicitHeight + Style.space(14)
           + caseSec.implicitHeight + Style.space(12)
    var h = headerRow.implicitHeight + Style.space(14)
          + tabBar.implicitHeight + Style.space(14)
    var cpuVis = root.cpuSectionVisible()
    var ramVis = root.ramSectionVisible()
    if (cpuVis || ramVis) {
      var cpuRamH = (cpuVis && ramVis) ? Math.max(cpuSec.implicitHeight, ramSec.implicitHeight)
                    : (cpuVis ? cpuSec.implicitHeight : ramSec.implicitHeight)
      h += cpuRamH + Style.space(12) + Style.space(14)
    }
    var gpuVis = root.gpuSectionVisible()
    var vramVis = root.vramSectionVisible()
    if (gpuVis || vramVis) {
      var gpuVramH = (gpuVis && vramVis) ? Math.max(gpuSec.implicitHeight, vramSec.implicitHeight)
                     : (gpuVis ? gpuSec.implicitHeight : vramSec.implicitHeight)
      h += gpuVramH + Style.space(12) + Style.space(14)
    }
    if (root.procsInMain) h += procTableSec.implicitHeight + Style.space(14)
    if (root.extraSensorsVisible()) h += extraSec.implicitHeight + Style.space(12) + Style.space(14)
    if (root.disksSectionVisible()) h += disksSec.implicitHeight + Style.space(12) + Style.space(14)
    // WiFi and AI sit side by side: the row takes the taller of the visible
    // ones, and only exists when at least one is shown.
    var wifiVis = root.wifiSectionVisible()
    var aiVis = root.windowSectionEnabled("AI") && root.aiPresent()
    if (wifiVis || aiVis) {
      var rowH = (wifiVis && aiVis) ? Math.max(wifiSec.implicitHeight, aiSec.implicitHeight)
                 : (aiVis ? aiSec.implicitHeight : wifiSec.implicitHeight)
      h += rowH + Style.space(12)
    }
    // Reserve the bottom key-legend + separator strip so the window is tall
    // enough for it (otherwise the bottom section gets clipped).
    h += root.procBottomStrip
    return h
  }

  // Sort state persists across shell restarts (same pattern as mainTab).
  property string procSortKey: setting("procSortKey", "cpu_pct")
  property bool procSortDesc: setting("procSortDesc", true)
  // Process-list filter: "/" enters filter mode, typed characters narrow rows
  // by PID/name/command; Esc or Enter clears and leaves filter mode. The
  // selection is pinned by PID, so it survives filtering (and comes back when
  // the filter is cleared).
  property string procFilter: ""
  property bool procFilterActive: false
  function procFilterClear() {
    root.procFilterActive = false
    procTableSec.filterInput.text = ""
  }
  function procSort() {
    if (!root.metrics || !root.metrics.procs) return []
    var rows = root.metrics.procs.slice()
    var f = root.procFilter.trim().toLowerCase()
    if (f !== "")
      rows = rows.filter(function(r) {
        return String(r.pid).indexOf(f) >= 0 ||
               (r.name || "").toLowerCase().indexOf(f) >= 0 ||
               (r.command || "").toLowerCase().indexOf(f) >= 0
      })
    var key = root.procSortKey, desc = root.procSortDesc
    rows.sort(function(a, b) {
      var x = (a[key] === undefined || a[key] === null) ? -1 : a[key]
      var y = (b[key] === undefined || b[key] === null) ? -1 : b[key]
      return desc ? (y > x ? 1 : (y < x ? -1 : 0)) : (x > y ? 1 : (x < y ? -1 : 0))
    })
    return rows.slice(0, 100)
  }
  function procHeaderClick(key) {
    // Persist first and let the setting(...) bindings re-evaluate — assigning
    // the properties here would destroy those bindings (CODE-REVIEW #19).
    var desc = root.procSortKey === key ? !root.procSortDesc : true
    root.persistSettings({ procSortKey: key, procSortDesc: desc })
    refreshProcRows()
  }
  // Rows for the process table: sorted once per sample (or per sort click)
  // and shared by every column Repeater. The array is only reassigned when
  // the rendered signature changes (R4-O3a), so unchanged ticks keep the
  // same identity and the Repeaters don't rebuild ~800 delegates.
  property var procRows: []
  property string procRowsSig: ""
  function refreshProcRows() {
    var rows = root.procSort()
    // Signature of what's rendered: pid order + every displayed field of
    // the shown rows. Raw values, not formatted text — slightly over-
    // inclusive, but never misses a visible change.
    var sig = ""
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      sig += r.pid + "|" + (r.name || "") + "|" + (r.command || "") + "|" +
             (r.user || "") + "|" + r.cpu_pct + "|" + r.mem_mib + "|" +
             r.gpu_pct + "|" + r.vram_mib + "|" + (r.read_bps || 0) + "|" +
             (r.write_bps || 0) + ";"
    }
    if (sig !== root.procRowsSig) {
      root.procRowsSig = sig
      root.procRows = rows
    }
    // Selection is pinned to a PID, not an index: the table re-sorts every
    // tick, so an index would silently point at a different process by the
    // time a key lands. Re-resolve the index from the stored PID; clear the
    // selection if that process has left the table.
    if (root.procSelectedPid >= 0) {
      var i = -1
      for (var j = 0; j < root.procRows.length; ++j)
        if (root.procRows[j].pid === root.procSelectedPid) { i = j; break }
      if (i >= 0) root.procSelected = i
      else { root.procSelected = -1; root.procSelectedPid = -1 }
    } else if (root.procSelected >= root.procRows.length)
      root.procSelected = root.procRows.length - 1
  }
  // Selection in the process table: an index into procRows, -1 when nothing
  // is selected. Arrow keys move it; t sends SIGTERM, K sends SIGKILL
  // (Delete/x also sends SIGTERM); right-clicking a row offers both.
  property int procSelected: -1
  // PID of the selected process; keeps the selection on the same process
  // across re-sorts and table refreshes (see refreshProcRows).
  property int procSelectedPid: -1
  property string procStatus: ""
  function procMove(dy) {
    var n = root.procRows.length
    if (n === 0) return
    var i = root.procSelected + dy
    if (i < 0) i = 0
    else if (i > n - 1) i = n - 1
    root.procSelected = i
    root.procSelectedPid = root.procRows[i].pid
  }
  function procKillRow(i, sig, name) {
    if (i < 0 || i >= root.procRows.length) return
    var pid = root.procRows[i].pid
    killProc.exec(["/bin/kill", sig, String(pid)])
    root.procStatus = "Sending " + name + " to " + pid + "…"
  }
  // Tab cycles the main tabs (the key catcher's tabRequested target). Only
  // the tabs that exist are visited: PROCESSES when it is a real tab, CASE
  // when the diagram is enabled.
  function switchPanel(direction) {
    var tabs = [0]
    if (!root.procsInMain) tabs.push(1)
    if (root.showCaseDiagram) tabs.push(2)
    if (tabs.length < 2) return
    var idx = tabs.indexOf(root.mainTab)
    if (idx < 0) idx = 0
    var next = (idx + (direction >= 0 ? 1 : -1) + tabs.length) % tabs.length
    root.persistSettings({ mainTab: tabs[next] })
  }
  // Fallback table width for small screens (the outer flicker scrolls
  // horizontally when the window is narrower than this). At normal size the
  // table is flexible instead: fixed columns PID 36, Program 175, User 48,
  // CPU 50, Mem 48, GPU 42, VRAM 40, I/O 76 plus eight 12px gaps, and Command
  // takes the rest so the table ends exactly 4px short of the section's right
  // edge (780 = 515 fixed + 96 gaps + 169 minimum Command width; stays under
  // the ~788px tab viewport so no column is ever clipped).
  readonly property real procTableWidth: 780
  // ProcTable.qml (extracted) needs the card chrome for its tab-mode height;
  // ids don't cross files, so expose them here.
  readonly property var cardFlicker: flicker
  readonly property var cardHeaderRow: headerRow
  readonly property var cardTabBar: tabBar
  readonly property var cardErrorMeasure: errorMeasure
  // Capped height of the process list when embedded in the main window
  // (procsInMain); the table scrolls inside it (procScroll).
  readonly property real procListHeight: 300
  property var metrics: null                     // latest CLI JSON document
  property var hist: ({})                        // key -> number[] ring buffer
  property var heldMax: ({})                     // key -> remembered graph peak (range hold)

  // Palette: base is the plugin's Tokyo Night set; the Appearance tab
  // (docs/IMPROVEMENTS.md C8) can override each role, derive the base from
  // an Omarchy theme, or pick the white/grey monochrome base palette.
  // Resolution order per role: appearanceOverrides[role] > white/grey
  // palette ("grey" mode) > Omarchy-theme-derived ("omarchy" mode) > the
  // hardcoded fallback below. Overrides apply on top of every base palette.
  function palColor(role, fallback) {
    // Per-role picks win; otherwise one-colour mode paints the rest with a
    // single colour; then the base palette (grey / theme / plugin default).
    var o = root.appearanceOverrides[role]
    if (o) return Qt.color(o)
    if (root.appearanceSingle !== "" && !AT.SINGLE_SKIP[role])
      return Qt.color(root.appearanceSingle)
    if (root.appearanceMode === "grey") {
      var g = AT.greyPalette()
      return Qt.color(g[role] || fallback)
    }
    if (root.appearanceMode === "omarchy" && root.omarchyThemeColors) {
      var p = AT.derivePalette(root.omarchyThemeColors, {})
      if (p[role]) return Qt.color(p[role])
    }
    return Qt.color(fallback)
  }
  // Chrome colours (card background, labels, icons, alerts, logo, chips)
  // follow the selected appearance theme — plugin default, pinned/OS
  // Omarchy theme or white/grey — rather than the shell's current OS theme.
  readonly property var uiChrome: AT.resolveChrome(root.appearanceMode, root.omarchyThemeColors)
  // Chrome tones are roles now: per-element picks > one-colour (except the
  // structural SINGLE_SKIP roles) > grey / theme chrome > plugin chrome.
  readonly property color palCardBg:     root.palColor("CardBg", root.uiChrome.background)
  readonly property color palCardFg:     root.palColor("CardFg", root.uiChrome.foreground)
  readonly property color palMuted:      root.palColor("Muted", root.uiChrome.muted)
  readonly property color palAccent:     root.palColor("Accent", root.uiChrome.accent)
  readonly property color palUrgent:     root.palColor("Urgent", root.uiChrome.urgent)
  readonly property color palBrand:      root.palColor("Brand", root.uiChrome.brand)
  readonly property color palBorder:     root.palColor("Border", root.uiChrome.border)
  readonly property color palChipFill:   root.palColor("ChipFill", root.uiChrome.chipFill)
  readonly property color palChipBorder: root.palColor("ChipBorder", root.uiChrome.chipBorder)
  readonly property color uiBackground: root.palCardBg
  readonly property color uiForeground: root.palCardFg
  readonly property color uiMuted: root.palMuted
  readonly property color uiAccent: root.palAccent
  readonly property color uiUrgent: root.palUrgent
  readonly property color uiBrand: root.palBrand
  readonly property color uiBorder: root.palBorder
  readonly property color uiChipBorder: root.palChipBorder
  readonly property color uiChipFill: root.palChipFill
  // Slightly lifted band behind the header and tab row, readable on both
  // dark and light theme backgrounds.
  readonly property color uiBand: Util.alpha(root.uiForeground, 0.07)
  readonly property string appearanceSingle: String(setting("appearanceSingle", ""))
  function setAppearanceSingle(hex) { root.persistSettings({ appearanceSingle: hex || "" }) }

  readonly property color palCpuTitle:   root.palColor("CpuTitle", "#7aa2f7")
  readonly property color palCpuPct:     root.palColor("CpuPct", "#9ece6a")
  readonly property color palCpuPower:   root.palColor("CpuPower", "#e0af68")
  // Line colour for CPU load graphs (main plus per-core).
  readonly property color palCpuTemp:    root.palColor("CpuTemp", "#7dcfff")
  readonly property color palRamTitle:   root.palColor("RamTitle", "#bb9af7")
  readonly property color palRamUsed:    root.palColor("RamUsed", "#9ece6a")
  readonly property color palRamTemp:    root.palColor("RamTemp", "#7dcfff")
  readonly property color palRamPsi:     root.palColor("RamPsi", "#e0af68")
  readonly property color palSwapUsed:   root.palColor("SwapUsed", "#9ece6a")
  readonly property color palGpuTitle:   root.palColor("GpuTitle", "#9ece6a")
  readonly property color palGpuPct:     root.palColor("GpuPct", "#9ece6a")
  readonly property color palGpuPower:   root.palColor("GpuPower", "#e0af68")
  readonly property color palGpuTemp:    root.palColor("GpuTemp", "#7dcfff")
  readonly property color palVramTitle:  root.palColor("VramTitle", "#9ece6a")
  readonly property color palVramBar:    root.palColor("VramBar", "#9ece6a")
  readonly property color palVramMclk:   root.palColor("VramMclk", "#a9b1d6")
  readonly property color palVramTemp:   root.palColor("VramTemp", "#7dcfff")
  // Junction-temp overlay line on the VRAM graph.
  readonly property color palTjOrange:   root.palColor("TjOrange", "#ff9e64")
  readonly property color palExtraTitle: root.palColor("ExtraTitle", "#bb9af7")
  readonly property color palExtraTemp:  root.palColor("ExtraTemp", "#7dcfff")
  readonly property color palFan:        root.palColor("Fan", "#9ece6a")
  readonly property color palDiskTitle:  root.palColor("DiskTitle", "#a9b1d6")
  readonly property color palDiskBar:    root.palColor("DiskBar", "#9ece6a")
  readonly property color palDiskTemp:   root.palColor("DiskTemp", "#7dcfff")
  // Between muted and foreground.
  readonly property color secondaryText: root.blendColor(root.uiMuted, root.uiForeground, 0.5)
  readonly property color palDiskRead:   root.palColor("DiskRead", "#7aa2f7")
  readonly property color palDiskWrite:  root.palColor("DiskWrite", "#f7768e")
  readonly property color palWifiTitle:  root.palColor("WifiTitle", "#449dab")
  readonly property color palWifiDown:   root.palColor("WifiDown", "#bb9af7")
  readonly property color palWifiUp:     root.palColor("WifiUp", "#449dab")
  readonly property color palWifiTemp:   root.palColor("WifiTemp", "#7dcfff")
  readonly property color palWifiBarLit: root.palColor("WifiBarLit", "#449dab")
  readonly property color palWifiBarOff: root.palColor("WifiBarOff", "#414868")
  // WiFi graph background: the WifiGraphBg pick wins; unset it follows the
  // shared Graph background (overrides included).
  readonly property color palWifiGraphBg: root.appearanceOverrides.WifiGraphBg
    ? Qt.color(root.appearanceOverrides.WifiGraphBg) : root.palGraphBg
  readonly property color palAiTitle:    root.palColor("AiTitle", "#e5c07b")
  readonly property color palAiValue:    root.palColor("AiValue", "#e5c07b")
  readonly property color palAiVram:     root.palColor("AiVram", "#9ece6a")
  readonly property color palAiBar:      root.palColor("AiBar", "#9ece6a")
  readonly property color palProcTitle:  root.palColor("ProcTitle", "#bb9af7")
  readonly property color palProcHeader: root.palColor("ProcHeader", "#7dcfff")
  readonly property color palProcText:   root.palColor("ProcText", "#a9b1d6")
  readonly property color palCpuIcon:    root.palColor("CpuIcon", "#7aa2f7")
  readonly property color palRamIcon:    root.palColor("RamIcon", "#bb9af7")
  readonly property color palGpuIcon:    root.palColor("GpuIcon", "#9ece6a")
  readonly property color palVramIcon:   root.palColor("VramIcon", "#9ece6a")
  readonly property color palExtraIcon:  root.palColor("ExtraIcon", "#bb9af7")
  readonly property color palWifiIcon:   root.palColor("WifiIcon", "#449dab")
  readonly property color palDiskIcon:   root.palColor("DiskIcon", "#a9b1d6")
  readonly property color palAiIcon:     root.palColor("AiIcon", "#e5c07b")
  readonly property color palProcIcon:   root.palColor("ProcIcon", "#bb9af7")
  readonly property color palCaseIcon:   root.palColor("CaseIcon", "#7aa2f7")
  readonly property color palCpuSummary:  root.palColor("CpuSummary", "#a9b1d6")
  readonly property color palGpuSummary:  root.palColor("GpuSummary", "#a9b1d6")
  readonly property color palRamSpec:     root.palColor("RamSpec", "#a9b1d6")
  readonly property color palVramTotal:   root.palColor("VramTotal", "#a9b1d6")
  readonly property color palWifiEssid:   root.palColor("WifiEssid", "#a9b1d6")
  readonly property color palWifiLink:    root.palColor("WifiLink", "#a9b1d6")
  readonly property color palDiskTotal:   root.palColor("DiskTotal", "#a9b1d6")
  readonly property color palAiPct:       root.palColor("AiPct", "#a9b1d6")
  readonly property color palAiInfo:      root.palColor("AiInfo", "#a9b1d6")
  readonly property color palCaseTitle:   root.palColor("CaseTitle", "#a9b1d6")
  readonly property color palTabText:     root.palColor("TabText", "#a9b1d6")
  readonly property color palLabel:      root.palColor("Label", "#a9b1d6")
  readonly property color palRule:       root.palColor("Rule", "#2f3549")
  readonly property color palGraphBg:    root.palColor("GraphBg", "#24283b")
  readonly property color palDiskBg:     root.palColor("DiskBg", "#24283b")
  // Hot endpoint of the graph redline gradient: the top third of every main
  // series fades to this so a trace climbing toward max reads red.
  readonly property color palGraphHot:   root.palColor("GraphHot", "#f7768e")
  readonly property color palUsageWarn:  root.palColor("UsageWarn", "#e0af68")
  property string errorText: ""
  // Samples and graph points run on independent timers: every completed
  // sample bumps sampleSeq, the graph timer pushes to hist only when a new
  // sample is available (so the graph never advances faster than the data).
  property int sampleSeq: 0
  // Bumped by every persistSettings() so graph canvases repaint immediately when
  // a range/colour/redline/rebinding/visibility changes, instead of waiting for
  // the next sample tick (CODE-REVIEW #17).
  property int paintRevision: 0
  property int lastGraphSeq: -1
  property var latestSensors: []
  // The Value-mode delegate currently hovered, so the live tooltip push knows
  // which segment (if any) the bar's tooltip is showing.
  property var hoveredBarSegment: null
  // Last tooltip text pushed to the bar, and when the current hover began —
  // the bar's tooltip is re-shown (warm) only when the text changed, and not
  // at all in the first moments of a hover so its 400 ms show delay is never
  // restarted by a push.
  property string lastTipText: ""
  property int tipHoverAt: 0

  // Settings popup (cog in the bar) — separate from the dashboard panel.
  property bool settingsOpen: false
  function openSettings() { settingsOpen = true }
  function closeSettings() { settingsOpen = false }

  readonly property real graphH: Style.space(30)
  // Section graphs (CPU/GPU/VRAM/Extra Sensors) are taller so the CPU graphs reach
  // the bottom of the System Memory section; disk cards keep graphH.
  readonly property real sectionGraphH: Style.space(40)
  // Disk rows for the main-window Repeater: the enabled disks in display
  // order. Refreshed from applySample and from the settings toggles, keeping
  // one stable array so the disk blocks (and their canvases) don't rebuild
  // every tick — a model identity change would flicker the graphs.
  property var diskRows: []
  function refreshDiskRows() {
    var all = root.orderedDisks()
    var mounts = [], labels = []
    for (var i = 0; i < all.length; i++) {
      if (!root.diskEnabled(all[i].mount)) continue
      mounts.push(all[i].mount)
      labels.push(all[i].label || all[i].mount)
    }
    // Keep the model identity (and the card canvases) when the disk set and
    // order are unchanged. Live values are read through diskRowFor(), so the
    // cached rows do not need refreshing every sample.
    var cur = root.diskRows
    if (cur.length === mounts.length) {
      var same = true
      for (var j = 0; j < mounts.length; j++) {
        if (cur[j].mount !== mounts[j] || cur[j].label !== labels[j]) {
          same = false
          break
        }
      }
      if (same) return
    }
    var rows = []
    for (var k = 0; k < mounts.length; k++) {
      for (var m = 0; m < all.length; m++) {
        if (all[m].mount === mounts[k]) { rows.push(all[m]); break }
      }
    }
    root.diskRows = rows
  }
  // Fresh row for a mount: metrics.disks is rebuilt each sample, so cached
  // model objects go stale for live fields (temp, rates).
  function diskRowFor(mount) {
    var all = root.metrics ? root.metrics.disks : []
    for (var i = 0; i < all.length; i++)
      if (all[i].mount === mount) return all[i]
    return null
  }
  // Disk-card visibility follows the Sensors tab too: a card disappears when
  // all three disk targets are hidden and its temp sensor is disabled (or
  // absent). The temp readout is fed by the synthetic disk:<mount>:temp
  // sensor (C2), so its Window-tab toggle and Sensors-tab checkbox hide it;
  // the NVMe hwmon sensor key the sampler publishes as temp_key keeps the
  // old behaviour that unticking it hides the readout as well.
  function diskTempVisible(mount) {
    var live = root.diskRowFor(mount)
    if (!live || live.temp_c === null || live.temp_c === undefined) return false
    if (live.temp_key && !root.sensorEnabled(live.temp_key)) return false
    return root.windowTargetVisible("disk:" + mount + ":temp")
  }
  function diskCardVisible(mount) {
    var base = "disk:" + mount
    // R10-3: unbinding every disk target ("no sensor") empties the card the
    // same way unticking does — a live temp readout still keeps it alive.
    return root.sectionTargetLive(base + ":used")
        || root.sectionTargetLive(base + ":read")
        || root.sectionTargetLive(base + ":write")
        || root.diskTempVisible(mount)
  }
  function anyDiskCardVisible() {
    var rows = root.diskRows || []
    for (var i = 0; i < rows.length; i++)
      if (root.diskCardVisible(rows[i].mount)) return true
    return false
  }
  function disksSectionVisible() {
    return root.windowSectionEnabled("Disks") && root.anyDiskCardVisible()
  }

  // Rebuild the whole history object so QML bindings on hist[...] re-evaluate.
  function applySample(text) {
    // R5-2: any line arriving proves the loop is alive — feed the watchdog.
    root.lastSampleAt = Date.now()
    // A run alive past a minute is healthy: reset the crash backoff (R4-O8).
    if (Date.now() - root.samplerStartedAt > 60000)
      root.samplerBackoffMs = 1000
    var doc = null
    try { doc = JSON.parse(text) } catch (e) { return }
    // R6-2: an error line proves the loop is alive (the watchdog stays fed)
    // but the metrics freeze — surfacing it after 3 consecutive errors beats
    // sitting on stale numbers silently. A healthy sample resets the counter
    // and clears errorText, so recovery is automatic. No restart on error
    // lines: R6-1 keeps the cadence and the loop's state preservation is
    // worth keeping.
    if (doc && doc.error !== undefined) {
      root.consecutiveErrors++
      if (root.consecutiveErrors >= 3)
        root.errorText = "Sampler error: " + doc.error
      return
    }
    root.consecutiveErrors = 0
    if (!doc || !doc.cpu || !doc.ram || !doc.gpu || !doc.vram ||
        !doc.disks || !doc.wifi || !doc.header) return
    // A healthy sample clears stale sampler error text (R5-2): once the loop
    // recovers, the red overlay must not linger.
    if (root.errorText !== "")
      root.errorText = ""
    metrics = doc
    root.noteCatalog(doc.sensors)
    root.noteRangesSensors()
    root.noteRangesGroups()
    root.noteCaseSensorOptions()
    latestSensors = doc.sensors || []
    // The process table is transient (live processes only — there is no
    // "minutes ago" proc view), so rebuilding ~500 hidden delegates every
    // closed tick is pure waste (R4-O2). onOpenedChanged refills it on open.
    // Graphs/history/alerts/peaks keep running while hidden (R4-G hard
    // requirement).
    if (root.opened) refreshProcRows()
    refreshDiskRows()
    root.checkAlerts()
    root.trackSessionPeaks()
    sampleSeq++
    root.pushLiveTooltip()
  }

  // ---- Threshold alerts (improvement #6) --------------------------------
  // Temperature alerts are driven by the Ranges tab: each source (CPU/GPU/
  // RAM/Extra Sensors) latches on the rising edge past the max of its bound
  // sensor's saved range, else its fixed per-kind default range max
  // (auto-range peaks excluded, #11), and fires one desktop notification;
  // the latch clears only when the value drops ALERT_HYSTERESIS below that
  // max. An unbound or disabled source never alerts. Disk % and RAM % keep
  // their own thresholds.
  // Latches are per-source so one hot sensor doesn't mask another's clear.
  property bool alertDisk: false
  property bool alertRam: false
  property var alertTempLatches: ({})
  readonly property bool alertTemp: {
    var l = root.alertTempLatches
    for (var k in l) if (l[k]) return true
    return false
  }
  // Percentage-of-range temp alarms: per-source latches, threshold = pct% of
  // each source's effective Ranges-tab max (saved or fixed default; early
  // warning below the 100% alert).
  property var alertTempPctLatches: ({})
  readonly property bool alertTempPctActive: {
    var l = root.alertTempPctLatches
    for (var k in l) if (l[k]) return true
    return false
  }
  // Fan alarms: per-fan inverted latches + the session memory of which fans
  // have actually been seen turning (reading > 0 at least once since the
  // panel started). Dead headers and zero-RPM-idle fans that never spin are
  // exempt, so a global lower bound doesn't false-alarm on them.
  property var alertFanLatches: ({})
  property var fanSpun: ({})
  readonly property bool alertFan: {
    var l = root.alertFanLatches
    for (var k in l) if (l[k]) return true
    return false
  }
  // Persistent cause list (rebuilt every sample by checkAlerts): one line per
  // latched source, so the dashboard banner and bar tooltips can name what
  // turned the bars red — the notify-send that first flags an alert is
  // transient and gone by the time the user looks at the bars.
  property var alertCauses: ({})
  readonly property string alertSummary: {
    var c = root.alertCauses, parts = []
    for (var k in c) parts.push(c[k])
    return parts.join("  ·  ")
  }
  readonly property bool alertAny: alertDisk || alertTemp || root.alertTempPctActive || alertRam || alertFan
  readonly property real alertHysteresis: 3
  // Fan bound hysteresis is wider than the temp one: a PWM-regulated fan can
  // hunt a few RPM around its target, and 3 RPM would chatter the alarm.
  readonly property real alertFanHysteresis: 50

  function alertLevel(value, threshold, latched) {
    if (threshold <= 0) return false
    if (value >= threshold) return true
    if (value < threshold - alertHysteresis) return false
    return latched
  }

  // Inverted (fan) variant: alarm when the value falls BELOW the threshold;
  // the latch clears once it climbs back above threshold + hysteresis.
  function alertLevelLow(value, threshold, latched) {
    if (threshold <= 0) return false
    if (value <= threshold) return true
    if (value > threshold + alertFanHysteresis) return false
    return latched
  }

  // "hwmon.nct6775.fan1" → "Nct6775 fan1" for notification text.
  function fanLabel(key) {
    var n = String(key).replace(/^hwmon\./, "").replace(/\./g, " ").replace(/_/g, " ")
    return n.charAt(0).toUpperCase() + n.slice(1)
  }
  // Reverse lookup: the dashboard target bound to this sensor (if any), so
  // alerts can name it the way the window does (user rename) instead of the
  // sensor-key-derived label.
  function targetForSensor(key) {
    var s = root.sensorByKey(key)
    var ts = root.windowTargets
    for (var i = 0; i < ts.length; i++) {
      var tid = ts[i].id
      if (!root.windowTargetVisible(tid)) continue
      if (root.boundKey(tid) !== key) continue
      // Don't name a fan alert after a temperature slot rebound to it (e.g.
      // extra-temp-2 -> gpu.fan2 showing up as "GPU2").
      var want = root.targetSensorKind(tid)
      if (s && want && s.kind !== want) continue
      return tid
    }
    // R8-3: Case-tab-only channels (Ridge fan rows) are not window targets —
    // check their bindings too so a stalled fan through one still gets a
    // proper name instead of the key-derived sensor-name fallback.
    var chans = ["gpu-fan-1", "gpu-fan-2", "exhaust-fan", "intake-fan", "cpu-fan"]
    for (var c = 0; c < chans.length; c++) {
      var wantChan = root.targetSensorKind(chans[c])
      if (root.windowBindings[chans[c]] === key
          && (!s || !wantChan || s.kind === wantChan)) return chans[c]
    }
    return ""
  }

  function checkAlerts() {
    if (!root.metrics) return
    var m = root.metrics
    // Persistent cause list, rebuilt every sample: every latched source below
    // also records a one-line cause here, so the dashboard banner and the bar
    // tooltips can name what turned the bars red. The notify-send that first
    // flags an alert is transient; this survives for as long as the latch holds.
    var causes = {}
    // Disk: worst used fraction across the disks whose used target is
    // visible/enabled, read from its bound sensor (fracOf returns null for
    // non-usage sensors, so a temp/fan rebound into a disk slot can't alert).
    var diskPct = 0, diskMount = ""
    var disks = m.disks || []
    for (var i = 0; i < disks.length; i++) {
      var dtarget = "disk:" + disks[i].mount + ":used"
      if (!root.windowTargetVisible(dtarget)) continue
      var dkey = root.boundKey(dtarget)
      var ds = dkey ? root.sensorByKey(dkey) : null
      var f = root.fracOf(ds)
      if (f === null) continue
      if (f * 100 > diskPct) { diskPct = f * 100; diskMount = disks[i].mount }
    }
    // Temperature: per-source thresholds from the Ranges tab. Each source is
    // checked against the max of its bound sensor's saved range, else its
    // fixed per-kind default range max — auto-range peaks are excluded (#11);
    // an unbound or disabled source never alerts (threshold 0 disables it in
    // alertLevel).
    var tsrc = [
      ["CPU", "cpu-temp", m.cpu ? m.cpu.temp_c : null],
      ["GPU", "gpu-temp", m.gpu ? m.gpu.temp_c : null],
      ["RAM", "ram-temp", m.ram ? m.ram.ram_temp_c : null],
    ]
    // The Extra Sensors slots alert off their bound sensors like any other
    // source — no raw sampler field backs them. All twelve generic slots are
    // listed; the kind guard below skips whatever is bound to a non-temp
    // sensor, so a fan or usage sensor in a slot never alerts as a temperature.
    for (var a = 1; a <= 12; a++)
      tsrc.push(["Extra " + a, "extra-sensor-" + a, null])
    var latches = {}
    var pctLatches = {}
    for (var t = 0; t < tsrc.length; t++) {
      var label = tsrc[t][0], target = tsrc[t][1], tv = tsrc[t][2]
      // A target hidden in the Window tab must not alert either (e.g. the
      // Extra Sensors temp slots turned off in favour of the fan slots).
      if (!root.windowTargetEnabled(target)) continue
      var key = root.boundKey(target)
      // Value from the BOUND sensor when there is one, so rebinding moves the
      // alert with the readout; the raw sampler field is the fallback.
      var bs = key ? root.sensorByKey(key) : null
      // Only temperature sensors belong in a temperature alert: a fan/power
      // sensor rebound to a temp target must not report RPM/W as °C against
      // its own kind's default range max (e.g. GPU fan 2's 2000 RPM showing as
      // "GPU2 temperature above 2000°C").
      if (bs && bs.kind !== "temp") continue
      if (bs && bs.value !== null && bs.value !== undefined) tv = bs.value
      // Alert text uses the dashboard's name for this source — the user's
      // rename when set, else the default/sysfs label — not the generic
      // channel label ("Extra 2" vs the window's "GPUrad"). The latch key
      // stays the generic label so renames don't reset latches.
      var dn = root.targetName(target)
      if (!dn) dn = label
      else dn = dn.charAt(0).toUpperCase() + dn.slice(1)
      // Threshold from the user's explicit saved max, else the bound sensor's
      // fixed per-kind default range max: an auto-range peak is a graph scale,
      // not an alarm limit — and it would re-fire on every new session high
      // (#11). Unbound/disabled (key or bs missing) → threshold 0 → never alerts.
      var r = key ? root.sensorRanges[key] : null
      var threshold = 0
      if (r && r.max !== undefined && r.max !== null)
        threshold = Number(r.max)
      else if (bs)
        threshold = root.defaultMaxForSensor(bs)
      var prev = !!root.alertTempLatches[label]
      var now = alertLevel(tv === null || tv === undefined ? -1 : tv, threshold, prev)
      latches[label] = now
      if (now) causes["t:" + label] = dn + " temperature above " + threshold + "°C"
      if (now && !prev)
        root.sendAlert(dn + " temperature above " + threshold + "°C",
          dn + " at " + Math.round(tv) + "°C")
      // Percentage-of-range alarm: fires at alertTempPct% of this source's
      // effective range max (saved or fixed default) — an early warning below
      // the 100% alert above. Unbound/disabled or 0% → threshold 0 → never
      // alerts. At 100% the
      // pct threshold equals the range max, so it's suppressed as a duplicate
      // of the alarm above (R5-6): one crossing, one notification.
      var pctThreshold = threshold * root.alertTempPct / 100
      var pctDup = threshold > 0 && root.alertTempPct === 100
      var pctPrev = !pctDup && !!root.alertTempPctLatches[label]
      var pctNow = pctDup ? false
        : alertLevel(tv === null || tv === undefined ? -1 : tv, pctThreshold, pctPrev)
      pctLatches[label] = pctNow
      if (pctNow)
        causes["tp:" + label] = dn + " temperature above "
          + root.alertTempPct + "% of range"
      if (pctNow && !pctPrev)
        root.sendAlert(dn + " temperature above " + root.alertTempPct + "% of range",
          dn + " at " + Math.round(tv) + "°C (limit " + Math.round(pctThreshold) + "°C)")
    }
    root.alertTempLatches = latches
    root.alertTempPctLatches = pctLatches
    // RAM: used vs total from the ram-used target's bound usage sensor.
    // Hidden/disabled sources never alert; a non-usage sensor has no frac.
    var ramPct = 0
    if (root.windowTargetVisible("ram-used")) {
      var rkey = root.boundKey("ram-used")
      var rs = rkey ? root.sensorByKey(rkey) : null
      var rf = root.fracOf(rs)
      if (rf !== null) ramPct = rf * 100
    }

    var diskNow = alertLevel(diskPct, root.alertDiskPct, root.alertDisk)
    if (diskNow) causes["disk"] = diskMount + " usage above " + root.alertDiskPct + "%"
    if (diskNow && !root.alertDisk)
      root.sendAlert("Disk usage above " + root.alertDiskPct + "%",
        diskMount + " at " + Math.round(diskPct) + "%")
    root.alertDisk = diskNow

    var ramNow = alertLevel(ramPct, root.alertRamPct, root.alertRam)
    if (ramNow)
      causes["ram"] = "RAM usage above " + root.alertRamPct + "% ("
        + Math.round(ramPct) + "% now)"
    if (ramNow && !root.alertRam)
      root.sendAlert("RAM usage above " + root.alertRamPct + "%",
        Math.round(ramPct) + "% of " + (m.ram ? m.ram.total_gib : "?") + " GiB used")
    root.alertRam = ramNow

    // Fan/pump alarm (settings): one global lower bound, INVERTED — a fan
    // alarms when it drops below it. Only fans actually seen turning (reading
    // > 0 at least once since the panel started) are checked: dead headers
    // and zero-RPM-idle fans that never spin stay silent, while a fan that
    // stalls after turning is caught. Per-fan latches so one stalled fan
    // doesn't mask another's clear; 0 disables.
    var fanLatches = {}
    var spun = root.fanSpun
    for (var fk in root.sensorMap) {
      if (!root.sensorEnabled(fk)) continue
      var fs = root.sensorMap[fk]
      if (!fs || fs.kind !== "fan") continue
      var fv = fs.value
      if (fv === null || fv === undefined) continue
      if (fv > 0) spun[fk] = true
      if (!spun[fk]) continue
      var fprev = !!root.alertFanLatches[fk]
      var fnow = alertLevelLow(fv, root.alertFanRpm, fprev)
      fanLatches[fk] = fnow
      if (fnow) {
        var ft = root.targetForSensor(fk)
        var fbody = ft ? root.targetName(ft) : root.fanLabel(fk)
        if (fbody) fbody = fbody.charAt(0).toUpperCase() + fbody.slice(1)
        causes["f:" + fk] = (fbody ? fbody + " " : "Fan ")
          + "below " + root.alertFanRpm + " RPM"
        if (!fprev)
          root.sendAlert("Fan below " + root.alertFanRpm + " RPM",
            fbody + " at " + Math.round(fv) + " RPM")
      }
    }
    root.alertFanLatches = fanLatches
    root.fanSpun = spun
    root.alertCauses = causes
  }

  // R2-12: alerts queue instead of overwriting — two sources crossing
  // threshold in one sample (e.g. temp + disk/RAM) used to drop the second
  // notification because the single Process had its command replaced.
  property var alertQueue: []
  // R3-3: a synchronous busy flag instead of reading alertProc.running back —
  // if the start is deferred, a second same-sample sendAlert could overwrite
  // the in-flight command. Set before the assignment, cleared on exit.
  property bool alertBusy: false
  // R5-5: when alertBusy was set — the hung-notify-send watchdog's clock.
  property real alertBusyAt: 0
  function sendAlert(title, body) {
    root.alertQueue = root.alertQueue.concat([[title, body]])
    // R5-5: cap the queue (keep the newest 20) so a hung notify-send can't
    // grow it without bound.
    if (root.alertQueue.length > 20)
      root.alertQueue = root.alertQueue.slice(root.alertQueue.length - 20)
    root.flushAlerts()
  }
  function flushAlerts() {
    if (root.alertBusy || root.alertQueue.length === 0) return
    var a = root.alertQueue[0]
    root.alertQueue = root.alertQueue.slice(1)
    root.alertBusy = true
    root.alertBusyAt = Date.now()
    alertProc.command = ["notify-send", "-u", "critical", "-a", "omasysinfo", a[0], a[1]]
    alertProc.running = true
  }
  Timer {
    // R5-5: a hung notify-send would keep alertBusy true forever and silence
    // all alerts; after 10 s kill the stuck process — alertProc's onExited
    // resets alertBusy and re-flushes the queue.
    interval: 2000
    repeat: true
    running: root.alertBusy
    onTriggered: {
      if (Date.now() - root.alertBusyAt > 10000)
        alertProc.running = false
    }
  }

  // Push one graph point per new sample (called by the graph timer). Each key
  // stores every graphStride(key)-th sample so its buffer covers the full
  // x-axis at one point per pixel column of its canvas.
  function pushGraphPoints() {
    if (sampleSeq === lastGraphSeq) return
    lastGraphSeq = sampleSeq
    var h = {}
    // Share references for keys this tick doesn't push: pushHist() slices
    // any array it mutates, so copying every untouched history each tick
    // was ~50k element copies per stride (R4-O1). The forced-repaint copy
    // in onPaintRevisionChanged keeps slicing — it must change identity.
    for (var k in hist) h[k] = hist[k]
    for (var i = 0; i < latestSensors.length; i++) {
      var key = latestSensors[i].key
      var st = root.graphStride(key)
      if (st <= 1 || sampleSeq % st === 0) {
        // RAM/VRAM graph the used/total percentage, not raw GiB, so the trace
        // matches the percent readout and the user's percent range.
        var gv = latestSensors[i].value
        if ((key === "ram.used" || key === "vram.used")
            && latestSensors[i].frac !== null && latestSensors[i].frac !== undefined)
          gv = latestSensors[i].frac * 100
        pushHist(h, key, gv)
      }
    }
    // Per-physical-core CPU graphs: values ride the cpu row, not the sensor
    // catalog, so they never appear in the settings sensor list.
    var cp = root.metrics ? root.metrics.cpu.core_pct : null
    if (cp) {
      for (var c = 0; c < cp.length; c++) {
        var ck = "cpu.core" + c
        var cst = root.graphStride(ck)
        if (cst <= 1 || sampleSeq % cst === 0)
          pushHist(h, ck, cp[c])
      }
    }
    // ram.temp is pushed by the latestSensors loop above (the sampler emits it
    // as a catalog sensor), so no separate push is needed here.
    hist = h
  }

  // Number of physical cores with a per-core reading (0 until the second tick).
  function coreCount() {
    return (root.metrics && root.metrics.cpu && root.metrics.cpu.core_pct)
      ? root.metrics.cpu.core_pct.length : 0
  }
  function coreVisible(i) {
    return root.windowSectionEnabled("CPU") && root.windowTargetVisible("cpu-usage")
      && root.coreCount() > i
  }

  function coreText(i) {
    var cp = root.metrics && root.metrics.cpu ? root.metrics.cpu.core_pct : null
    if (!cp || i >= cp.length || cp[i] === null) return ""
    return "C" + (i + 1) + ": " + Math.round(cp[i]) + "%"
  }

  function pushHist(h, key, v) {
    if (v === null || v === undefined || isNaN(v)) return
    var arr = h[key] ? h[key].slice() : []
    arr.push(v)
    var cap = root.graphPoints(key)
    while (arr.length > cap) arr.shift()
    h[key] = arr
  }

  // ---- Formatting --------------------------------------------------------
  function fmt(v, unit, digits) {
    if (v === null || v === undefined) return "—"
    return Number(v).toFixed(digits === undefined ? 0 : digits) + (unit || "")
  }
  // Human bytes-per-second for the process I/O column: 0, 3.4K, 1.2M, 8.9G.
  function fmtRate(bps) {
    var v = Number(bps) || 0
    if (v >= 1073741824) return (v / 1073741824).toFixed(1) + "G"
    if (v >= 1048576) return (v / 1048576).toFixed(1) + "M"
    if (v >= 1024) return (v / 1024).toFixed(1) + "K"
    return v.toFixed(0)
  }

  // ---- Graph rendering (one shared paint for all graphs) ----------------
  // One-way: baseline at the bottom. Two-way (canvas.negPts non-empty): axis
  // in the middle, pts above it, negPts below; each side auto-scales unless
  // canvas.maxValue is set.
  // Range hold: each direction remembers its highest peak and keeps the
  // scale at least that high until the shell (or machine) restarts, so a fan
  // that backs off still reads against the scale it spiked to. New highs
  // expand the range instantly; nothing ever shrinks it on its own. Peaks
  // are kept in a plain object on the root (keyed per graph), never as
  // properties on the canvas.
  function holdMax(arr, prev) {
    var m = 0
    for (var i = 0; i < arr.length; i++) if (arr[i] > m) m = arr[i]
    return Math.max(m, prev)
  }

  function paintGraph(canvas, key, extraKey, extraKey2, rngKey) {
    var ctx = canvas.getContext("2d")
    // Widths are recorded under the buffer keys (the ones pushGraphPoints
    // fills at), not this canvas's display key — otherwise the fill stride
    // and draw stride diverge and a full buffer no longer spans the box.
    var bw = ""
    if (key) { noteGraphWidth(key, canvas.width); bw = key }
    if (extraKey && extraKey !== key) { noteGraphWidth(extraKey, canvas.width); if (!bw) bw = extraKey }
    if (extraKey2 && extraKey2 !== key) { noteGraphWidth(extraKey2, canvas.width); if (!bw) bw = extraKey2 }
    if (!bw) bw = "g"
    ctx.clearRect(0, 0, canvas.width, canvas.height)
    // Graphs sit on a flat dark fill (#24283b) inside a thin box.
    ctx.fillStyle = canvas.bgFill || root.palGraphBg
    ctx.fillRect(0, 0, canvas.width, canvas.height)
    ctx.strokeStyle = Util.alpha(root.palRule, 1)
    ctx.lineWidth = 1
    ctx.strokeRect(0.5, 0.5, canvas.width - 1, canvas.height - 1)
    var pts = canvas.pts || []
    var negPts = canvas.negPts || []
    var w = canvas.width, h = canvas.height
    var twoWay = negPts.length > 0
    var axisY = twoWay ? Math.floor(h / 2) : h - 1
    // Storage stride for this key: each stored point stands for st raw samples.
    var st = root.graphStride(bw)

    function scaleMax(arr, fixed) {
      var m = (fixed && fixed > 0) ? fixed : 0
      for (var i = 0; i < arr.length; i++) if (arr[i] > m) m = arr[i]
      return m > 0 ? m * 1.15 : 0
    }
    // Full-manual scaling: a user-set {min,max} range for this sensor wins and
    // is plotted exactly (no auto-scale headroom/hold on top of it). With no
    // saved range, the fixed per-kind default range (defaultRangeOf) gives
    // the graph the same scale its readout/colour fade uses; canvas.maxValue
    // and peak+hold remain only as a last resort when no sensor key is known.
    // rngKey lets a canvas scale from another sensor's range while keeping its
    // own buffer key (per-core sparklines follow the main cpu-usage range).
    var rk = rngKey || key
    var rng = rk ? (root.rangeOf(rk) || root.defaultRangeOf(rk)) : null
    var posMax
    if (rng && rng.max > 0) posMax = rng.max
    else if (canvas.maxValue > 0) posMax = canvas.maxValue
    else posMax = scaleMax(pts, Math.max(canvas.maxValue || 0,
        (root.heldMax[key + "-pos"] = holdMax(pts, root.heldMax[key + "-pos"] || 0))))
    var negMax
    if (twoWay) {
      // Each direction uses its own sensor's effective range (saved, else
      // fixed default); the positive key's range is the fallback when no
      // extraKey was supplied.
      var negRng = extraKey ? (root.rangeOf(extraKey) || root.defaultRangeOf(extraKey)) : rng
      if (negRng && negRng.min < 0) negMax = Math.abs(negRng.min)
      else if (negRng && negRng.max > 0) negMax = negRng.max
      else negMax = scaleMax(negPts, (root.heldMax[key + "-neg"] = holdMax(negPts, root.heldMax[key + "-neg"] || 0)))
    } else negMax = 0
    // One-way graphs with a manual floor plot from min, not zero, so the trace
    // height agrees with fadeColor/thermometer (which span the full [min,max]).
    // Two-way graphs keep their zero axis, so posLo stays 0 there.
    var posLo = (!twoWay && rng && rng.min !== 0 && rng.min != null) ? rng.min : 0

    function series(arr, max, color, up, base, noFill, heat, lo) {
      if (arr.length < 2) return
      var span = up ? base - 1 : h - 1 - base
      // Long ranges hold far more points than pixels; draw at most two per
      // pixel (plus the newest point) so the paint cost stays flat.
      var stride = Math.max(1, Math.ceil(arr.length / (w * 2)))
      ctx.beginPath()
      var x0 = -1, x1 = -1
      // Each stored point stands for one st-sample interval ending at its own
      // time, so the oldest point's interval reaches one stride further back:
      // extend the series there (clamped at the left edge) so a full buffer
      // lines up exactly with the background box.
      var xLead = Math.max(0, w * (1 - arr.length * st / root.fullSamples))
      for (var k = 0; k < arr.length; k++) {
        if (k % stride !== 0 && k !== arr.length - 1) continue
        // Position by real age: each stored point stands for st raw samples,
        // so long ranges stay time-accurate at full per-pixel resolution.
        var x = w * (1 - (arr.length - 1 - k) * st / root.fullSamples)
        // With no range yet (max 0) every point sits on the axis, so a
        // zero reading still draws as a flat line from the first sample.
        // A manual floor (lo) shifts the scale so the trace position matches the
        // [min,max] range instead of scaling from zero.
        var f
        if (lo) {
          f = max > lo ? Math.min(1, Math.max(0, (arr[k] - lo) / (max - lo))) : 0
        } else {
          f = max > 0 ? Math.min(1, arr[k] / max) : 0
        }
        var y = up ? base - f * span : base + f * span
        if (k === 0) { x0 = Math.min(x, xLead); if (xLead < x) { ctx.moveTo(xLead, y); ctx.lineTo(x, y) } else ctx.moveTo(x, y) }
        else ctx.lineTo(x, y)
        x1 = x
      }
      // Redline heat: keep the series colour through the lower ~62% of its
      // span, then fade to palGraphHot in the top third, so a trace climbing
      // toward the scale max reads red. Positional (y-based), so it tracks the
      // plotted height; the fill stays flat to avoid a permanent red band.
      if (heat && root.graphRedline && span > 0) {
        var g = ctx.createLinearGradient(0, base, 0, up ? base - span : base + span)
        g.addColorStop(0, Util.alpha(color, 1))
        g.addColorStop(0.62, Util.alpha(color, 1))
        g.addColorStop(1, root.palGraphHot)
        ctx.strokeStyle = g
      } else {
        ctx.strokeStyle = Util.alpha(color, 1)
      }
      ctx.lineWidth = 1.5
      ctx.stroke()
      if (noFill) return
      ctx.lineTo(x1, base)
      ctx.lineTo(x0, base)
      ctx.closePath()
      ctx.fillStyle = Util.alpha(color, 0.13)
      ctx.fill()
    }

    // Both directions sit one line-width (1.5px) apart at the midline: the
    // lines touch but each stays visible when its side reads zero.
    var posBase = twoWay ? axisY - 0.75 : h - 1
    var negBase = twoWay ? axisY + 0.75 : h - 1
    var lineCol = canvas.lineColor
    var negCol = canvas.negLineColor || lineCol
    series(pts, posMax, lineCol, true, posBase, false, true, posLo)
    if (twoWay) series(negPts, negMax, negCol, false, negBase, false, true)
    // Optional overlay (e.g. power on a load graph): scaled to the overlay
    // sensor's effective range (saved, else fixed per-kind default), falling
    // back to canvas.overlayMax (default 0-100 °C). Drawn on top, no fill.
    var ov = canvas.overlayPts || []
    if (ov.length > 1) {
      // Manual range for the overlay too (e.g. CPU/GPU power on a load
      // graph): the overlay's own key drives its scale, falling back to the
      // canvas's fixed overlayMax/overlayColor when unset.
      var ovRng = extraKey ? (root.rangeOf(extraKey) || root.defaultRangeOf(extraKey)) : null
      var ovMax = (ovRng && ovRng.max > 0) ? ovRng.max : (canvas.overlayMax || 100)
      var ovLo = (!twoWay && ovRng && ovRng.min !== 0 && ovRng.min != null) ? ovRng.min : 0
      series(ov, ovMax, canvas.overlayColor || root.uiUrgent, true, posBase, true, false, ovLo)
    }
    // Second overlay (e.g. junction temp on the VRAM graph).
    var ov2 = canvas.overlay2Pts || []
    if (ov2.length > 1) {
      var ov2Rng = extraKey2 ? (root.rangeOf(extraKey2) || root.defaultRangeOf(extraKey2)) : null
      var ov2Max = (ov2Rng && ov2Rng.max > 0) ? ov2Rng.max : (canvas.overlay2Max || 100)
      var ov2Lo = (!twoWay && ov2Rng && ov2Rng.min !== 0 && ov2Rng.min != null) ? ov2Rng.min : 0
      series(ov2, ov2Max, canvas.overlay2Color || root.uiUrgent, true, posBase, true, false, ov2Lo)
    }
  }

  // ---- Sampling: persistent loop process (R4-O8) -------------------------
  // One long-lived `--loop` process emits one NDJSON line per tick; the
  // SplitParser delivers each line to applySample. State lives in the
  // sampler's memory — no state.json round-trip per tick. Replaces the old
  // per-tick Process+StdioCollector spawn (cheaper at any cadence). The loop
  // restarts when the cadence changes (open/close, rate edits) or after a
  // crash (exponential backoff, reset after a healthy run); it stops when
  // hidden AND hiddenSampleRate is 0 (pause-while-hidden).
  property bool samplerWanted: root.opened || root.hiddenSampleRate > 0
  property int samplerRateSec: root.opened
                               ? root.refreshRate
                               : Math.max(1, root.hiddenSampleRate)
  property int samplerRunningRate: 0
  property int samplerBackoffMs: 1000
  property bool samplerStopRequested: false
  property real samplerStartedAt: 0
  // R5-2: last line arrival — the staleness watchdog's heartbeat.
  property real lastSampleAt: 0
  // R6-2: consecutive error lines from the loop — after 3 the failure is
  // surfaced in errorText (a healthy sample resets it).
  property int consecutiveErrors: 0
  // R6-4: a watchdog SIGKILL is pending — the process may exit late (D-state
  // linger) with a non-zero code that onExited must not treat as a crash.
  property bool watchdogKillPending: false

  function samplerStart() {
    samplerStopRequested = false
    samplerStartedAt = Date.now()
    // R5-8: a start while already running at the wanted rate (e.g. a
    // right-click "now" landing in the restart gap, then the pending restart
    // timer firing) must be a no-op — otherwise the command is reassigned
    // and the running rate rewritten under the live process.
    if (samplerProc.running && samplerRunningRate === root.samplerRateSec)
      return
    // R5-2: arm the watchdog grace window for the first (cold) tick.
    root.lastSampleAt = Date.now()
    // R7-2: a fresh loop starts with a fresh error count — errors carried
    // over from the dead process must not surface the overlay on the new
    // process's first error line.
    root.consecutiveErrors = 0
    samplerRunningRate = root.samplerRateSec
    samplerProc.command = [root.cliPath, "--loop", String(root.samplerRateSec)]
    samplerProc.running = true
  }

  function samplerSync() {
    if (root.samplerWanted) {
      if (!samplerProc.running)
        root.samplerStart()
    } else if (samplerProc.running) {
      root.samplerStopRequested = true
      samplerProc.running = false
    }
  }

  // Right-click "refresh now" (R4-O8): ask the running loop for an immediate
  // state-preserving tick via its stdin. Starts the loop if it happens to be
  // between restarts; respects pause-while-hidden (hiddenSampleRate 0).
  function samplerRequestTick() {
    if (!root.samplerWanted)
      return
    if (!samplerProc.running) {
      root.samplerStart()
      return
    }
    samplerProc.write("now\n")
  }

  // The bar snapshots tooltipText when the pointer lands on a button, so a
  // hovered tooltip would otherwise freeze at the values from that moment.
  // The bar-plugin facade exposes no writable tooltip state, so re-run the
  // bar's showTooltip on every sample whose text changed — the warm path
  // re-shows it at once. Nothing is pushed during the first 600 ms of a
  // hover, so the bar's own 400 ms show delay is never restarted by a push.
  // If this visibly blinks the bubble on each update, the fallback is a
  // plugin-owned tooltip window (same PanelWindow scaffolding as the
  // dashboard's KeyboardPanel).
  function pushLiveTooltip() {
    if (!root.bar) return
    var target = root.hoveredBarSegment
    if (!target && iconButton.tooltipHovered) target = iconButton
    if (!target || !target.tooltipHovered) {
      root.lastTipText = ""
      return
    }
    if (Date.now() - root.tipHoverAt < 600) return
    var text = target.tooltipText
    if (text === root.lastTipText) return
    root.lastTipText = text
    root.bar.showTooltip(target, text)
  }

  onSamplerWantedChanged: root.samplerSync()
  onSamplerRateSecChanged: {
    // Cadence changed while running: restart the loop at the new rate (brief
    // gap so the old process exits fully first). No-op when not running
    // (samplerSync handles the start) or already at this rate. If the old
    // process hasn't exited by the time samplerRestartTimer fires, its
    // `running = true` is a no-op and the old cadence persists until that
    // process exits — onExited then treats it as a crash and restarts; the
    // contract is self-healing either way (R5-8).
    if (!samplerProc.running || samplerRunningRate === root.samplerRateSec)
      return
    root.samplerStopRequested = true
    samplerProc.running = false
    samplerRestartTimer.start()
  }

  Process {
    id: samplerProc
    stdinEnabled: true
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(data) {
        if (data && data.trim() !== "")
          root.applySample(data)
      }
    }
    onExited: function(exitCode) {
      // R6-4: a watchdog SIGKILL that landed late (the wedged process lingered
      // in D state, so the restart timer's start was a no-op while it still
      // counted as running) exits non-zero after the stall message was already
      // shown — keep the accurate message, skip the crash backoff, and restart
      // immediately instead.
      if (root.watchdogKillPending) {
        root.watchdogKillPending = false
        if (root.samplerWanted)
          root.samplerStart()
        return
      }
      if (root.samplerStopRequested)
        return
      if (exitCode !== 0)
        root.errorText = "Sampler failed (exit " + exitCode + ")"
      // Unexpected exit: restart with exponential backoff so a broken
      // sampler can't spawn-storm.
      if (root.samplerWanted) {
        samplerBackoffTimer.interval = root.samplerBackoffMs
        samplerBackoffTimer.start()
        root.samplerBackoffMs = Math.min(root.samplerBackoffMs * 2, 30000)
      }
    }
  }

  Timer {
    id: samplerRestartTimer
    interval: 60
    repeat: false
    onTriggered: { if (root.samplerWanted) root.samplerStart() }
  }

  Timer {
    id: samplerBackoffTimer
    repeat: false
    onTriggered: { if (root.samplerWanted) root.samplerStart() }
  }

  Timer {
    // R5-2: staleness watchdog. A hung (not crashed) loop keeps `running`
    // true but stops emitting lines — without this the whole dashboard
    // freezes silently. Threshold: 5x the cadence with a 15 s floor so a
    // slow cold first tick can't false-trigger. Only acts while the process
    // is running (crash/backoff paths handle the rest) and restarts through
    // the existing stop+restart path, which suppresses the crash errorText.
    interval: 5000
    repeat: true
    running: root.samplerWanted
    onTriggered: {
      if (!samplerProc.running)
        return
      if (Date.now() - root.lastSampleAt >
          Math.max(5 * root.samplerRateSec * 1000, 15000)) {
        root.errorText = "Sampler stalled — restarting"
        root.samplerStopRequested = true
        root.watchdogKillPending = true
        // SIGKILL, not running=false (that only SIGTERMs — a wedged loop in
        // D state or SIGSTOPped never acts on it; signal(9) kills even those,
        // per the Quickshell Process docs). running=false is a harmless
        // no-op once the process is dead.
        samplerProc.signal(9)
        samplerProc.running = false
        samplerRestartTimer.start()
      }
    }
  }

  // ---- Settings backup ---------------------------------------------------
  // A shell update can reset the inline shell.json entry (4.0.0.alpha did).
  // Every persistSettings() also writes settings.json under
  // $XDG_STATE_HOME/omasysinfo/ — never the plugin's config dir, which the
  // shell watches and would reload the whole plugin on any file change. On
  // load, if the live entry is missing keys the backup has, they are
  // written back.
  Process {
    id: settingsProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.onSettingsCmd(text)
    }
  }

  // Threshold-alert notifications (improvement #6): fire-and-forget
  // notify-send; the shell's notification daemon renders the toast. One at
  // a time — queued alerts flush on exit (R2-12).
  Process {
    id: alertProc
    onExited: {
      root.alertBusy = false
      root.flushAlerts()
    }
    // R6-10: Quickshell emits runningChanged but NOT exited when a process
    // fails to start (FailedToStart — e.g. notify-send missing); without this
    // net alertBusy would stay true forever and silence all alerts. On the
    // normal path exited fires before runningChanged (process.cpp onFinished),
    // so alertBusy is already false here and this is a no-op.
    onRunningChanged: {
      if (!alertProc.running && root.alertBusy) {
        root.alertBusy = false
        root.flushAlerts()
      }
    }
  }

  // Theme colours for the Appearance tab's "Follow Omarchy theme" mode
  // (docs/IMPROVEMENTS.md C8). appearanceTheme "" follows the current OS
  // theme (watched, so switching themes in Omarchy recolours the dashboard);
  // a theme name pins that theme's colors.toml regardless of the OS setting.
  FileView {
    path: root.appearanceTheme === ""
      ? (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
        + "/omarchy/current/theme/colors.toml"
      : ((root.omarchyThemePaths[root.appearanceTheme] || "")
         || ("/usr/share/omarchy/themes/" + root.appearanceTheme)) + "/colors.toml"
    watchChanges: true
    printErrors: false
    onLoaded: {
      var colors = ({})
      var lines = String(text() || "").split("\n")
      for (var i = 0; i < lines.length; i++) {
        var m = lines[i].match(/^\s*([A-Za-z0-9_-]+)\s*=\s*"?(#[0-9A-Fa-f]{3,8})"?\s*(?:#.*)?$/)
        if (m) colors[m[1]] = m[2]
      }
      root.omarchyThemeColors = colors
    }
    onLoadFailed: root.omarchyThemeColors = null
  }

  // Installed themes for the Appearance tab dropdown: every theme directory
  // with a colors.toml in the user theme dir and Omarchy's theme dir.
  Process {
    id: themeListProc
    command: ["sh", "-c",
      'for d in "$HOME/.config/omarchy/themes" /usr/share/omarchy/themes; do ' +
      '[ -d "$d" ] || continue; ' +
      'for t in "$d"/*; do ' +
      '[ -f "$t/colors.toml" ] || continue; ' +
      'printf "%s\\t%s\\n" "${t##*/}" "$t"; ' +
      'done; done']
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var lines = String(text || "").split("\n")
        var map = ({})
        var names = []
        for (var i = 0; i < lines.length; i++) {
          var parts = lines[i].split("\t")
          if (parts.length < 2) continue
          var n = parts[0].trim()
          var p = parts[1].trim()
          if (!n || !p || map[n] !== undefined) continue
          map[n] = p
          names.push(n)
        }
        names.sort()
        root.omarchyThemePaths = map
        root.omarchyThemes = names
      }
    }
  }

  property string settingsOp: ""
  // #18: a settings change that arrived while another settings command was in
  // flight — the retry Timer below flushes it once the pipeline is idle.
  property bool backupPending: false

  function saveSettingsBackup() {
    if (settingsProc.running) {
      // Don't drop it — retry once the in-flight command finishes (#18).
      root.backupPending = true
      return
    }
    if (!cliPath) return
    var entry = {}
    for (var k in root.settings) entry[k] = root.settings[k]
    settingsOp = "save"
    settingsProc.command = [cliPath, "settings-save", JSON.stringify(entry)]
    settingsProc.running = true
  }

  Timer {
    // #18: flush a backup save queued while settingsProc was busy.
    // Level-triggered: re-arms whenever another change lands mid-save.
    interval: 50
    repeat: true
    running: root.backupPending && !settingsProc.running
    onTriggered: {
      root.backupPending = false
      root.saveSettingsBackup()
    }
  }

  function restoreSettingsFromBackup() {
    if (settingsProc.running || !cliPath) return
    settingsOp = "load"
    settingsProc.command = [cliPath, "settings-load"]
    settingsProc.running = true
  }

  function onSettingsCmd(text) {
    var op = settingsOp
    settingsOp = ""
    if (op !== "load") return
    var doc = null
    try { doc = JSON.parse(text) } catch (e) { return }
    if (!doc || typeof doc !== "object" || Object.keys(doc).length === 0) return
    var cur = root.settings || {}
    var missing = false
    for (var k in doc) { if (!(k in cur)) { missing = true; break } }
    if (!missing) return
    // R3-1: restore ONLY the keys the live entry is missing — copying the
    // whole backup rolled every diverged live setting back to the backup's
    // value when a single key went missing.
    var restore = {}
    for (var k2 in doc) { if (!(k2 in cur)) restore[k2] = doc[k2] }
    root.persistSettings(restore)
  }

  // One-time slot-id migration: the Extra Sensors slots were ids
  // "aq-temp-*"/"aq-fan-*" when they defaulted to an Aquaero card; they are
  // generic "extra-*" slots now. Rewrite saved bindings, custom names and
  // disabled targets to the new ids so existing setups keep working.
  // Idempotent — a no-op once no aq-* keys remain. An existing extra-* key
  // always wins over a migrated aq-* one.
  function migrateSlotIds() {
    // Read root.settings directly: the derived windowBindings/windowNames
    // bindings can still be stale while this runs inside onSettingsChanged.
    var s = root.settings || {}
    var wb = s.windowBindings || {}, wn = s.windowNames || {}
    var dw = s.disabledWindowTargets || []
    var hasOld = false
    for (var k in wb) if (/^(aq-(temp|fan)-|extra-(temp|fan)-)/.test(k)) { hasOld = true; break }
    if (!hasOld)
      for (var k2 in wn) if (/^(aq-(temp|fan)-|extra-(temp|fan)-)/.test(k2)) { hasOld = true; break }
    if (!hasOld)
      for (var i = 0; i < dw.length; i++)
        if (/^(aq-(temp|fan)-|extra-(temp|fan)-)/.test(dw[i])) { hasOld = true; break }
    if (!hasOld) return
    // Stage 1: aq-temp-N / aq-fan-N -> extra-temp-N / extra-fan-N.
    var nb = {}, nn = {}, nd = []
    for (var k3 in wb) if (!/^aq-/.test(k3)) nb[k3] = wb[k3]
    for (var k4 in wn) if (!/^aq-/.test(k4)) nn[k4] = wn[k4]
    for (var j = 0; j < dw.length; j++)
      if (!/^aq-/.test(dw[j]) && nd.indexOf(dw[j]) < 0) nd.push(dw[j])
    for (var k5 in wb) if (/^aq-(temp|fan)-/.test(k5)) {
      var nk = k5.replace(/^aq-(temp|fan)-/, "extra-$1-")
      if (!(nk in nb)) nb[nk] = wb[k5]
    }
    for (var k6 in wn) if (/^aq-(temp|fan)-/.test(k6)) {
      var nk2 = k6.replace(/^aq-(temp|fan)-/, "extra-$1-")
      if (!(nk2 in nn)) nn[nk2] = wn[k6]
    }
    for (var j2 = 0; j2 < dw.length; j2++) {
      var nt = dw[j2].replace(/^aq-(temp|fan)-/, "extra-$1-")
      if (nd.indexOf(nt) < 0) nd.push(nt)
    }
    // Stage 2: the kind-coded extra pools become one generic pool —
    // extra-temp-N -> extra-sensor-N (row 1), extra-fan-N ->
    // extra-sensor-(N+6) (row 2): the same visual positions as before.
    nb = root.remapGenericSlots(nb)
    nn = root.remapGenericSlots(nn)
    var nd2 = []
    for (var j3 = 0; j3 < nd.length; j3++) {
      var nt2 = root.genericSlotId(nd[j3])
      if (nd2.indexOf(nt2) < 0) nd2.push(nt2)
    }
    root.persistSettings({ windowBindings: nb, windowNames: nn,
                           disabledWindowTargets: nd2 })
  }
  // One-time appearance-role migration: the old shared "Temp" override
  // coloured every temperature readout (CPU/RAM/GPU/VRAM/WiFi/extra) and was
  // also accidentally used by disk and process-list elements. Copy the old
  // pick onto the temperature roles only and drop the legacy key; the other
  // elements keep their own defaults.
  function migrateAppearanceOverrides() {
    var s = root.settings || {}
    var ov = s.appearanceOverrides
    if (!ov || typeof ov !== "object") return
    var hadTemp = "Temp" in ov
    var hadLoad = "LoadGraph" in ov
    if (!hadTemp && !hadLoad) return
    var out = {}
    for (var k in ov) if (k !== "Temp" && k !== "LoadGraph") out[k] = String(ov[k])
    if (hadLoad && !("CpuPct" in out)) out.CpuPct = String(ov.LoadGraph)
    if (hadTemp) {
      var v = ov.Temp
      var roles = ["CpuTemp", "RamTemp", "GpuTemp", "VramTemp", "ExtraTemp", "WifiTemp"]
      if (v) for (var i = 0; i < roles.length; i++)
        if (!(roles[i] in out)) out[roles[i]] = String(v)
    }
    root.persistSettings({ appearanceOverrides: out })
  }
  // Generic Extra Sensors slot id for an old kind-coded key; anything else
  // (including keys already generic) passes through unchanged.
  function genericSlotId(id) {
    var m = /^extra-temp-([0-9]+)$/.exec(id)
    if (m) return "extra-sensor-" + m[1]
    m = /^extra-fan-([0-9]+)$/.exec(id)
    if (m) return "extra-sensor-" + (parseInt(m[1], 10) + 6)
    return id
  }
  function remapGenericSlots(obj) {
    var out = {}
    for (var k in obj) {
      var nk = root.genericSlotId(k)
      if (!(nk in out)) out[nk] = obj[k]
    }
    return out
  }

  // The live shell.json entry arrives after Component.onCompleted (async),
  // so the migration also re-runs on every settings change — it is a no-op
  // unless aq-* slot keys are present.
  onSettingsChanged: {
    root.migrateSlotIds()
    root.migrateAppearanceOverrides()
  }

  Component.onCompleted: {
    root.restoreSettingsFromBackup()
    root.migrateSlotIds()
    root.migrateAppearanceOverrides()
    themeListProc.running = true
    root.samplerSync()
  }

  Timer {
    // Points are added at refreshRate while open, at hiddenSampleRate while
    // closed (matching the sample cadence); graphRange only sets how many of
    // them the x-axis keeps.
    interval: root.opened ? root.refreshRate * 1000 : root.hiddenSampleRate * 1000
    repeat: true
    triggeredOnStart: true
    running: root.opened || root.hiddenSampleRate > 0
    onTriggered: root.pushGraphPoints()
  }

  onOpenedChanged: {
    // The persistent loop process (R4-O8) is already streaming; opening just
    // needs the rate restart, which samplerRateSecChanged handles.
    if (opened) {
      errorText = ""
      // Refill the process table from the latest sample right now: procRows
      // is only rebuilt on ticks while open (R4-O2), so without this the
      // first open shows an empty table until the next sample lands — the
      // loop has been streaming procs since shell start, so the data is
      // already there (metrics.procs); only the rows were never built.
      refreshProcRows()
    }
    else {
      if (root.settingsOpen) root.closeSettings()
      // Stay-open mode: with yielding on, outside clicks never reach the
      // panel at all, so this only ever fires for programmatic closes (IPC).
      // Escape, bar-segment clicks and popout switches close deliberately.
      if (root.stayOpen && !root.closingIntentionally && !root.popoutSwitchClosing) {
        // Re-entrancy: flipping the controller back to open from inside this
        // handler leaves the `opened` binding stale, so defer one tick. The
        // window stays mapped during the gap (fade-out not yet visible).
        Qt.callLater(function() { root.open() })
      }
    }
  }

  implicitWidth: barRow.implicitWidth
  implicitHeight: barRow.implicitHeight

  // ---- Bar widgets -------------------------------------------------------
  // Value mode renders one segment per selected sensor at a fixed font size —
  // the digits never rescale, only the width grows. Icon mode keeps the plain
  // chip. Settings live in the dashboard header (cog), not the bar.
  Row {
    id: barRow
    spacing: 0

    BarIconButton {
      id: iconButton
      // Chip hidden in Value mode (the segments replace it); stays as a
      // fallback when nothing is selected so the bar never shows nothing.
      visible: root.barMode !== "Value" || root.activeBarSensors.length === 0
      bar: root.bar
      // nf-md-memory (U+F035B), a CPU chip
      text: "󰍛"
      // The icon's tooltip carries the summary: one "name: value" line per
      // active bar sensor — the only tooltip in Icon mode. The bar renders
      // tooltips as plain text (Bar.qml tooltipLabel), so renames show
      // literally.
      tooltipText: root.barTooltips
        ? "Omasysinfo — system monitor"
          + (root.metrics && root.activeBarSensors.length > 0
             ? root.activeBarSensors.map(function(k) {
                 return "\n" + root.sensorName(k) + ": " + root.sensorText(k)
               }).join("")
             : "")
          + (root.alertAny && root.alertSummary !== ""
             ? "\nAlert: " + root.alertSummary : "")
        : ""
      onTooltipHoveredChanged: {
        if (tooltipHovered) root.tipHoverAt = Date.now()
      }
      active: root.alertAny
      onPressed: function(b) {
        if (b === Qt.RightButton) root.samplerRequestTick()
        else {
          // A bar click is an intentional close, so stay-open mode must not
          // undo it (same guard the value-mode segments and Escape use).
          root.closingIntentionally = true
          root.toggle()
          Qt.callLater(function() { root.closingIntentionally = false })
        }
      }
    }

    Repeater {
      model: root.barMode === "Value" ? root.activeBarSensors : []
      delegate: WidgetButton {
        id: segment
        bar: root.bar
        keepSpace: true
        active: root.alertAny
        // Value in its gradual range colour; the static label keeps the theme
        // foreground (white) like the dashboard rows. WidgetButton renders
        // AutoText (local patch patches/WidgetButton-richtext-labels.patch),
        // so the label carries an explicit colour tag and the untagged value
        // inherits `foreground` below — including the alert active-blend.
        foreground: root.keyStatColor(modelData)
        // Sensor icon prefixes the value when the setting is on ("" when
        // off, so no stray space); the glyph inherits `foreground`, alert
        // blend included.
        text: root.metrics
          ? (root.sensorIcon(modelData) !== ""
              && (!root.barIconsPerCategory || root.isFirstOfIconCategory(modelData))
              ? root.sensorIcon(modelData) + " " : "")
            + (root.barLabels
              ? '<font color="' + root.hexColor(root.palLabel)
                + '">' + root.escXml(root.barName(modelData)) + ' </font>'
                + root.escXml(root.sensorDisplay(modelData))
              : root.sensorDisplay(modelData))
          : ""
        tooltipText: root.barTooltips
          ? root.sensorName(modelData) + (root.metrics
              ? ": " + root.sensorText(modelData)
              : "") + (root.alertAny && root.alertSummary !== ""
              ? "\nAlert: " + root.alertSummary : "")
          : ""
        onTooltipHoveredChanged: {
          if (tooltipHovered) {
            root.hoveredBarSegment = segment
            root.tipHoverAt = Date.now()
          } else if (root.hoveredBarSegment === segment) {
            root.hoveredBarSegment = null
          }
        }
        onPressed: function(b) {
          if (b === Qt.RightButton) root.samplerRequestTick()
          else {
            // A widget click is an intentional close, so stay-open mode
            // must not undo it.
            root.closingIntentionally = true
            root.toggle()
            Qt.callLater(function() { root.closingIntentionally = false })
          }
        }
      }
    }
  }

  // ---- Settings anchor ---------------------------------------------------
  // Must live in the BAR window: QsWindow.window resolves to null for items
  // inside a popup overlay, so an anchor in the dashboard panel can't be
  // mapped (the card would fall back to the screen's left edge).
  //
  // Positioned at the dashboard card's right edge + gap — i.e. just past the
  // cog — so the settings window opens next to the gear. The x is a live
  // binding on the widget's center (barRow.width / 2 + panel.contentWidth / 2):
  // the shell keeps the widget's *center* fixed while the bar resizes (the
  // slot shifts by half the delta), so this tracks the dashboard card's edge
  // exactly and the open window never slides when sensors are toggled.
  Item {
    id: settingsAnchor
    width: 0
    height: 0
    x: barRow.width / 2 + panel.contentWidth / 2 + settingsPopup.gap
       + settingsPopup.contentWidth / 2
  }

  // One-shot /bin/kill for the process table's t/K keys and right-click
  // menu; it exits in milliseconds, so one shared instance is enough.
  Process {
    id: killProc
    onExited: function(code) {
      if (code !== 0) root.procStatus = "Could not signal the process"
      root.procStatusTimer.restart()
    }
  }
  Timer {
    id: procStatusTimer
    interval: 3000
    onTriggered: root.procStatus = ""
  }

  // ---- Popup panel -------------------------------------------------------
  KeyboardPanel {
    id: panel
    anchorItem: barRow
    owner: root
    bar: root.bar
    // Stay-open mode: only the card takes clicks; everything else (desktop,
    // other apps, the rest of the bar) passes straight through. Uses the
    // shell's native `yielding` mode (KeyboardPanel, shell >= 4.0.0.alpha);
    // the old system-file clickThrough patch in patches/ is no longer needed.
    yielding: root.stayOpen
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(820))
    // Window size on both tabs: sized exactly to the visible content (the
    // process and Extra Sensors sections count only when shown) so the bottom
    // padding matches the top; the process list scrolls inside itself.
    contentHeight: panel.fittedContentHeight(root.tabBaseHeight)

    // Theme-coloured card backdrop: covers the shell KeyboardPanel's own
    // card surface (which uses the OS theme) so the dashboard uses the
    // selected appearance theme's background and border.
    Rectangle {
      id: panelBackdrop
      readonly property Item card: parent ? parent.parent : null
      readonly property var spec: card ? card.borderSpec : null
      readonly property int borderW: spec
        ? Math.max(1, Border.top(spec), Border.right(spec), Border.bottom(spec), Border.left(spec))
        : 1
      z: -1
      anchors.fill: parent
      anchors.leftMargin: card ? -card.contentLeftInset : 0
      anchors.rightMargin: card ? -card.contentRightInset : 0
      anchors.topMargin: card ? -card.contentTopInset : 0
      anchors.bottomMargin: card ? -card.contentBottomInset : 0
      radius: Style.cornerRadius
      color: root.uiBackground
      border.width: borderW
      border.color: root.uiBorder
    }

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      // Documented PanelKeyCatcher pattern: while the inline filter editor has
      // focus, forward ALL keys to it (text, j/k/x, Tab, Esc) instead of
      // driving the process actions.
      blocked: procTableSec.filterInput.activeFocus
      onCloseRequested: {
        // Escape is an intentional close, so stay-open mode must not undo it.
        root.closingIntentionally = true
        root.close()
        Qt.callLater(function() { root.closingIntentionally = false })
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onMoveRequested: function(dx, dy) {
        if (procTableSec.visible && dy !== 0) root.procMove(dy)
      }
      onDeleteRequested: {
        if (procTableSec.visible) root.procKillRow(root.procSelected, "TERM", "SIGTERM")
      }
      onTextKey: function(t, mods) {
        if (!procTableSec.visible) return
        if (t === "/") { root.procFilterActive = true; return }
        if (t === "t") root.procKillRow(root.procSelected, "TERM", "SIGTERM")
        else if (t === "K") root.procKillRow(root.procSelected, "KILL", "SIGKILL")
      }

      // Separator rule between the process table and the key legend below.
      Rectangle {
        id: procLegendSeparator
        visible: procLegend.visible
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: procLegend.top
        anchors.bottomMargin: 20
        height: 1
        color: root.palRule
      }

      // btop-style key legend: key/action chips pinned to the bottom of the
      // card — keys bold + muted, actions in the foreground color, chips
      // divided by accent bars, mirroring btop's bottom menu bar.
      Row {
        id: procLegend
        visible: root.mainTab === 1 || (root.procsInMain && root.mainTab === 0)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        leftPadding: Style.space(6)
        spacing: Style.space(5)
        Repeater {
          model: [
            { k: "↑↓/jk", a: "select" },
            { k: "t/x", a: "terminate" },
            { k: "K", a: "kill" },
            { k: "/", a: "filter" },
            { k: "right-click", a: "kill menu" },
            { k: "Tab", a: "switch tabs" },
            { k: "Esc", a: "close" }
          ]
          delegate: Row {
            spacing: Style.space(5)
            Text {
              visible: index > 0
              text: "│"
              color: root.uiAccent
              font.pixelSize: Style.font.bodySmall
            }
            Row {
              spacing: Style.space(3)
              Text {
                text: modelData.k
                color: root.uiMuted
                font.bold: true
                font.pixelSize: Style.font.bodySmall
              }
              Text {
                text: modelData.a
                color: root.uiForeground
                font.pixelSize: Style.font.bodySmall
              }
            }
          }
        }
      }

      // ---------- Top section: grey band with header + tabs ----------
      // The header and tab row sit on a slightly lighter band. The active
      // tab is punched through in the card background colour so it reads
      // as a cut-out that connects to the content below (the content
      // sections are transparent, so the card background shows through).
      Item {
        id: topSection
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: topColumn.height

        Rectangle {
          // Grey band behind the header and tabs — stretched past the card's
          // popup padding so it runs edge to edge (top/left/right).
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.leftMargin: -Style.spacing.popupPadding
          anchors.rightMargin: -Style.spacing.popupPadding
          anchors.topMargin: -Style.spacing.popupPadding
          height: parent.height + Style.spacing.popupPadding
          color: root.uiBand
        }

        Column {
          id: topColumn
          width: parent.width
          spacing: Style.space(14)

          // ---------- Header ----------
          Row {
            id: headerRow
            width: parent.width
            spacing: Style.space(10)

            Column {
              width: parent.width - stayToggle.implicitWidth - stayLabel.width - settingsButton.implicitWidth - Style.space(10) * 3
              spacing: Style.space(4)
              // Header: arch logo + title, version in a smaller size.
              Row {
                spacing: Style.space(4)
                Text {
                  // linux-archlinux (U+F303) logo glyph
                  textFormat: Text.PlainText
                  anchors.verticalCenter: parent.verticalCenter
                  text: ""
                  color: root.uiBrand
                  font.family: root.bar.fontFamily
                  // Size 18 for the logo, 20 for the title.
                  font.pixelSize: 18
                }
                Text {
                  id: omarchyTitle
                  textFormat: Text.PlainText
                  text: "OMARCHY"
                  color: root.uiBrand
                  font.family: root.bar.fontFamily
                  // Title at 20px.
                  font.pixelSize: 20
                  font.bold: true
                }
                Text {
                  textFormat: Text.PlainText
                  visible: root.metrics && root.metrics.header
                  // Subscript: sits on the title's baseline.
                  anchors.baseline: omarchyTitle.baseline
                  text: ((root.metrics && root.metrics.header) ? root.metrics.header.distro_version : "")
                  color: root.uiBrand
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
              }
              Text {
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: parent.width
                // The section toggle hides the whole line; the kernel/uptime
                // segments follow their Window-tab tickboxes, and the line
                // hides when both are off (it would just repeat the title).
                visible: root.windowSectionEnabled("System")
                  && (root.windowTargetVisible("sys-kernel")
                      || root.windowTargetVisible("sys-uptime"))
                text: root.sectionTitle("System")
                     + (root.windowTargetVisible("sys-kernel")
                        ? " - " + root.infoName("kernel", (root.metrics && root.metrics.header) ? root.metrics.header.kernel : "")
                        : "")
                     + ((root.windowTargetVisible("sys-uptime") && root.metrics && root.metrics.uptime)
                        ? " - up " + root.infoName("uptime", root.metrics.uptime) : "")
                color: root.uiForeground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }

            ToggleSwitch {
              id: stayToggle
              anchors.verticalCenter: parent.verticalCenter
              trackHeight: 11
              foreground: root.uiForeground
              accent: root.uiAccent
              checked: root.stayOpen
              onToggled: root.persistSettings({ stayOpen: !root.stayOpen })
            }
            Text {
              id: stayLabel
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              text: "Always show"
              color: root.uiForeground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Button {
              id: settingsButton
              anchors.verticalCenter: parent.verticalCenter
              // nf-md-cog (U+F0493), a gear
              iconText: "󰒓"
              fontFamily: root.bar.fontFamily
              foreground: root.uiForeground
              accent: root.uiAccent
              tooltipBackground: root.uiBackground
              tooltipForeground: root.uiForeground
              tooltipBorder: root.uiBorder
              tooltipText: "Omasysinfo settings"
              onClicked: if (root.settingsOpen) root.closeSettings()
                          else root.openSettings()
            }
          }

          // ---------- Main tabs ----------
          // Chrome-style tabs, same treatment as the settings popup: rounded
          // top, flat bottom. The active tab is punched through in the card
          // background colour so it reads as a cut-out in the grey band and
          // connects to the content below. The row stays alive while the
          // diagram tab exists,
          // even with procsInMain; each entry carries its stable tab id so
          // CASE keeps id 2 while PROCESSES (1) is merged into SYSTEM.
          Column {
            id: tabBar
            width: parent.width
            visible: !root.procsInMain || root.showCaseDiagram
            spacing: 0

            Row {
              id: tabRow
              spacing: Style.space(2)
              Repeater {
                model: {
                  var tabs = [{ tabId: 0, label: "SYSTEM" }]
                  if (!root.procsInMain) tabs.push({ tabId: 1, label: "PROCESSES" })
                  if (root.showCaseDiagram) tabs.push({ tabId: 2, label: "CASE" })
                  return tabs
                }
                delegate: Rectangle {
                  id: tab
                  readonly property bool active: modelData.tabId === root.mainTab
                  width: tabText.implicitWidth + Style.space(20)
                  height: Style.space(30)
                  topLeftRadius: Style.space(7)
                  topRightRadius: Style.space(7)
                  color: tab.active ? root.uiBackground : "transparent"
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.persistSettings({ mainTab: modelData.tabId })
                  }
                  Text {
                    id: tabText
                    anchors.centerIn: parent
                    text: modelData.label
                    // Inactive tabs: plain muted is hard to read on the grey
                    // band — blend halfway to foreground (user request).
                    color: tab.active ? root.palTabText : blendColor(root.palMuted, root.palTabText, 0.5)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: tab.active
                  }
                }
              }
            }

          }
        }
      }

      Flickable {
        id: flicker
        anchors.top: topSection.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        // Bottom inset clears the legend + separator strip (see procBottomStrip)
        // so the table never runs under the key legend.
        anchors.bottomMargin: root.procBottomStrip
        contentHeight: column.implicitHeight
        // The process table is wider than the window only on small screens;
        // normally it fits. Long cell text scrolls per-column instead (each
        // clipped column has its own mini scrollbar along the top).
        contentWidth: Math.max(width, (root.mainTab === 1 || (root.procsInMain && root.mainTab === 0)) ? root.procTableWidth : 0)
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Controls.ScrollBar.vertical: Controls.ScrollBar {
          policy: Controls.ScrollBar.AsNeeded
        }

        Column {
          id: column
          width: parent.width
          spacing: Style.space(14)

          // ---------- Error / waiting ----------
          Text {
            id: errorMeasure
            width: parent.width
            visible: root.errorText !== "" || (root.metrics === null && root.opened)
            text: root.errorText !== "" ? root.errorText : "Sampling…"
            color: root.errorText !== "" ? root.uiUrgent : root.uiMuted
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
            // R7-3: long exception messages wrap instead of clipping on
            // narrow panels.
            wrapMode: Text.WordWrap
          }

          // Persistent alert cause: stays while the latched alert holds, so
          // the red bars always name their cause (the notify-send that first
          // flagged the alert is transient).
          Text {
            id: alertBanner
            width: parent.width
            visible: root.alertAny && root.alertSummary !== ""
            text: "Alert: " + root.alertSummary
            // Sensor renames are user text: render them literally, never as
            // markup (R10-2 — a rename like "<b>x</b>" must not vanish).
            textFormat: Text.PlainText
            color: root.uiUrgent
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
            wrapMode: Text.WordWrap
          }


          // ---------- CPU + SYSTEM MEMORY (side by side) ----------
          Row {
            id: cpuRamRow
            visible: root.mainTab === 0 && (root.cpuSectionVisible() || root.ramSectionVisible())
            width: parent.width
            spacing: Style.space(14)

            // ---------- CPU ----------
            Rectangle {
              visible: root.mainTab === 0 && root.cpuSectionVisible()
              // Half width next to SYSTEM MEMORY; full width if it's disabled.
              width: (root.cpuSectionVisible() && root.ramSectionVisible()) ? (parent.width - Style.space(14)) / 2 : parent.width
              color: "transparent"
              implicitHeight: cpuSec.implicitHeight + Style.space(12)
              Column {
                id: cpuSec
                anchors.fill: parent
                anchors.margins: Style.space(6)
                spacing: Style.space(6)
              Row {
                width: parent.width
                spacing: Style.space(4)
                Text {
                  id: cpuIcon
                  textFormat: Text.PlainText
                  text: "󰘚"
                  color: root.palCpuIcon
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.subtitle
                }
                Text {
                  id: cpuTitle
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  width: Math.min(cpuTitle.implicitWidth, parent.width - cpuIcon.implicitWidth - Style.space(12))
                  text: root.sectionTitle("CPU")
                  color: root.palCpuTitle
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }
                // Section rule: a line from after the title to the right edge.
                Rectangle {
                  width: Math.max(0, parent.width - cpuIcon.implicitWidth - cpuTitle.width - Style.space(8))
                  height: 2
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.palRule
                }
              }
              // Summary line: model · cores/threads · freq/maxfreq · temp · power.
              Text {
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: parent.width
                visible: text !== ""
                text: root.cpuSummaryLine()
                color: root.palCpuSummary
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
              // Load + power above the left graph, temp above the right one —
              // each block sits directly over its graph.
              Column {
                width: parent.width
                spacing: root.textGraphGap
              Row {
                width: parent.width
                spacing: Style.space(8)
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    textFormat: Text.RichText
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.windowTargetVisible("cpu-usage")
                    text: '<font color="' + root.palLabel + '">' + root.targetLabel("cpu-usage") + '</font><font color="' + root.statColor("cpu-usage", root.palCpuPct) + '">' + root.padVal(root.targetText("cpu-usage")) + '</font>'
                    color: root.palCpuPct
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.RichText
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.windowTargetVisible("cpu-power")
                    text: '<font color="' + root.palLabel + '">' + root.targetLabel("cpu-power") + '</font><font color="' + root.statColor("cpu-power", root.palCpuPower) + '">' + root.padVal(root.targetText("cpu-power")) + '</font>'
                    color: root.palCpuPower
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  Text {
                    textFormat: Text.RichText
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.windowTargetVisible("cpu-temp")
                    text: '<font color="' + root.palLabel + '">Temp: </font><font color="' + root.statColor("cpu-temp", root.palCpuTemp) + '">' + root.padVal(root.targetText("cpu-temp")) + '</font>'
                    color: root.uiForeground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }
              Row {
                width: parent.width
                spacing: Style.space(8)
                Canvas {
                  id: gCpuUsage
                  visible: root.windowTargetVisible("cpu-usage")
                  width: (parent.width - Style.space(8)) / 2
                  height: root.sectionGraphH
                  renderStrategy: Canvas.Cooperative
                  property var pts: root.hist[root.boundKey("cpu-usage")] || []
                  property real maxValue: root.targetMax("cpu-usage")
                  property color lineColor: root.palCpuPct
                  // Power overlay: amber line on its own held-max scale.
                  property var overlayPts: root.windowTargetVisible("cpu-power")
                    ? (root.hist[root.boundKey("cpu-power")] || []) : []
                  property real overlayMax: root.targetMax("cpu-power")
                  property color overlayColor: root.palCpuPower
                  onPtsChanged: requestPaint()
                  onOverlayPtsChanged: requestPaint()
                  onPaint: root.paintGraph(gCpuUsage, root.boundKey("cpu-usage"), root.boundKey("cpu-power"))
                }
                Canvas {
                  id: gCpuTemp
                  visible: root.windowTargetVisible("cpu-temp")
                  width: (parent.width - Style.space(8)) / 2
                  height: root.sectionGraphH
                  renderStrategy: Canvas.Cooperative
                  property var pts: root.hist[root.boundKey("cpu-temp")] || []
                  property real maxValue: 100
                  property color lineColor: root.palCpuTemp
                  onPtsChanged: requestPaint()
                  onPaint: root.paintGraph(gCpuTemp, root.boundKey("cpu-temp"))
                }
              }
              // Per-physical-core load: one small sparkline per core (half graph
              // height); slots beyond the machine's core count stay hidden.
              Item {
                visible: coreVisible(0)
                width: parent.width
                implicitHeight: perCoreRow.implicitHeight + 6
                Row {
                  id: perCoreRow
                  y: 6
                  width: parent.width
                  spacing: Style.space(4)
                Column {
                  visible: coreVisible(0)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(0)
                    color: root.coreStatColor(0, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore0
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core0"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore0, "cpu.core0", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(1)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(1)
                    color: root.coreStatColor(1, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore1
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core1"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore1, "cpu.core1", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(2)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(2)
                    color: root.coreStatColor(2, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore2
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core2"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore2, "cpu.core2", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(3)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(3)
                    color: root.coreStatColor(3, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore3
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core3"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore3, "cpu.core3", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(4)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(4)
                    color: root.coreStatColor(4, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore4
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core4"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore4, "cpu.core4", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(5)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(5)
                    color: root.coreStatColor(5, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore5
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core5"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore5, "cpu.core5", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(6)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(6)
                    color: root.coreStatColor(6, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore6
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core6"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore6, "cpu.core6", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(7)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(7)
                    color: root.coreStatColor(7, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore7
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core7"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore7, "cpu.core7", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(8)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(8)
                    color: root.coreStatColor(8, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore8
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core8"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore8, "cpu.core8", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(9)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(9)
                    color: root.coreStatColor(9, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore9
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core9"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore9, "cpu.core9", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(10)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(10)
                    color: root.coreStatColor(10, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore10
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core10"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore10, "cpu.core10", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(11)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(11)
                    color: root.coreStatColor(11, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore11
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core11"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore11, "cpu.core11", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(12)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(12)
                    color: root.coreStatColor(12, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore12
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core12"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore12, "cpu.core12", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(13)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(13)
                    color: root.coreStatColor(13, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore13
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core13"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore13, "cpu.core13", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(14)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(14)
                    color: root.coreStatColor(14, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore14
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core14"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore14, "cpu.core14", null, null, root.boundKey("cpu-usage"))
                  }
                }
                Column {
                  visible: coreVisible(15)
                  width: root.coreCount() > 1 ? (parent.width - Style.space(4) * (root.coreCount() - 1)) / root.coreCount() : parent.width
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignLeft
                    textFormat: Text.PlainText
                    text: root.coreText(15)
                    color: root.coreStatColor(15, root.palCpuPct)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                  }
                  Canvas {
                    id: gCore15
                    width: parent.width
                    height: root.sectionGraphH / 2
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["cpu.core15"] || []
                    property real maxValue: 100
                    property color lineColor: root.palCpuPct
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore15, "cpu.core15", null, null, root.boundKey("cpu-usage"))
                  }
                }
              }
              }
            }
            }
            }

            // ---------- RAM ----------
            Rectangle {
              visible: root.mainTab === 0 && root.ramSectionVisible()
              // Half width next to CPU; full width if it's disabled.
              width: (root.cpuSectionVisible() && root.ramSectionVisible()) ? (parent.width - Style.space(14)) / 2 : parent.width
              color: "transparent"
              implicitHeight: ramSec.implicitHeight + Style.space(12)
              Column {
                id: ramSec
                anchors.fill: parent
                anchors.margins: Style.space(6)
                spacing: Style.space(6)
              Row {
                width: parent.width
                spacing: Style.space(4)
                Text {
                  id: ramIcon
                  textFormat: Text.PlainText
                  text: "󰍛"
                  color: root.palRamIcon
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.subtitle
                }
                Text {
                  id: ramTitle
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  width: Math.min(ramTitle.implicitWidth, parent.width - ramIcon.implicitWidth - Style.space(12))
                  text: root.sectionTitle("RAM")
                  color: root.palRamTitle
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }
                // Section rule: a line from after the title to the right edge.
                Rectangle {
                  width: Math.max(0, parent.width - ramIcon.implicitWidth - ramTitle.width - Style.space(8))
                  height: 2
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.palRule
                }
              }
              // RAM sub-row under the System Memory section: label + spec line,
              // then percent + graph in the same rhythm as the CPU column.
              Row {
                spacing: Style.space(8)
                  Text {
                    textFormat: Text.PlainText
                    text: "RAM"
                    color: root.levelColor(root.palRamUsed, root.targetFrac("ram-used"))
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    id: ramSpec
                    textFormat: Text.PlainText
                    // Follows the RAM spec tickbox in the Window tab.
                    visible: root.windowTargetVisible("ram-spec")
                    text: (root.metrics && root.metrics.ram)
                      ? root.infoName("ram-spec", root.metrics.ram.spec)
                      : "—"
                    color: root.palRamSpec
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }
                }
              // Usage and DIMM temp side by side; each graph carries its own label.
              Row {
                width: parent.width
                spacing: Style.space(8)
                Column {
                  width: root.ramSecondColVisible()
                    ? (parent.width - Style.space(8)) / 2 : parent.width
                  spacing: root.textGraphGap
                  Text {
                    visible: root.windowTargetVisible("ram-used")
                    width: parent.width
                    textFormat: Text.RichText
                    // R2-9: follows the bound target — percent via targetFrac,
                    // the used/total text from the bound sensor itself (the
                    // native ram.used sensor's text is "usedG/totalG"), so a
                    // rebound target no longer pairs its percent with the raw
                    // DIMM GiB figures.
                    text: (root.metrics && root.metrics.ram)
                      ? '<font color="' + root.palLabel + '">' + root.targetLabel("ram-used") + '</font><font color="' + root.statColor("ram-used", root.palRamUsed, true) + '">' + root.usedReadout("ram-used") + '</font>'
                      : "—"
                    color: root.uiForeground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  // RAM usage over time — same graph system as the CPU column.
                  Canvas {
                    id: gRamUsed
                    visible: root.windowTargetVisible("ram-used")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("ram-used")] || []
                    property real maxValue: root.targetMax("ram-used")
                    property color lineColor: root.palRamUsed
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gRamUsed, root.boundKey("ram-used"))
                  }
                }
                Column {
                  visible: root.ramTempPresent() && !root.showRamPsi()
                           && root.windowTargetVisible("ram-temp")
                  width: (parent.width - Style.space(8)) / 2
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    textFormat: Text.RichText
                    text: (root.metrics && root.metrics.ram)
                      ? '<font color="' + root.palLabel + '">Temp: </font><font color="' + root.statColor("ram-temp", root.palRamTemp) + '">' + root.padVal(root.targetText("ram-temp")) + '</font>'
                      : ""
                    color: root.uiForeground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  // DIMM temperature over time on a fixed 0-100 °C scale.
                  Canvas {
                    id: gRamTemp
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("ram-temp")] || []
                    property real maxValue: 100
                    property color lineColor: root.palRamTemp
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gRamTemp, root.boundKey("ram-temp"))
                  }
                }
                Column {
                  visible: root.showRamPsi() && root.windowTargetVisible("ram-psi")
                  width: (parent.width - Style.space(8)) / 2
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    textFormat: Text.RichText
                    text: (root.metrics && root.metrics.ram)
                      ? '<font color="' + root.palLabel + '">PSI: </font><font color="' + root.statColor("ram-psi", root.palRamPsi) + '">' + root.padVal(root.targetText("ram-psi")) + '</font>'
                      : ""
                    color: root.uiForeground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gRamPsi
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("ram-psi")] || []
                    property real maxValue: 0
                    property color lineColor: root.palRamPsi
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gRamPsi, root.boundKey("ram-psi"))
                  }
                }
              }
              // Swap bar (only shown when the machine has swap): same layout as the RAM bar.
              Column {
                visible: root.metrics && root.metrics.ram
                  && root.metrics.ram.swap_total_gib > 0
                width: parent.width
                spacing: 2
                Text {
                  textFormat: Text.PlainText
                  text: "SWAP"
                  color: root.levelColor(root.palSwapUsed, root.swapFrac())
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                }
                Row {
                  width: parent.width
                  height: Style.space(18)
                  spacing: Style.space(8)
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52
                    text: (root.metrics && root.metrics.ram) ? fmt(root.metrics.ram.swap_used_gib, "GiB", 1) : "—"
                    color: root.levelColor(root.palSwapUsed, root.swapFrac())
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  UsageBar {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - 104 - Style.space(16))
                    height: Style.space(6)
                    radius: Style.space(3)
                    value: root.swapFrac()
                    startColor: root.palSwapUsed
                    midColor: root.palUsageWarn
                    endColor: root.uiUrgent
                    trackColor: Style.hoverFillFor(root.uiForeground, root.uiAccent)
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52
                    horizontalAlignment: Text.AlignRight
                    text: (root.metrics && root.metrics.ram) ? fmt(root.metrics.ram.swap_total_gib, "GiB", 1) : "—"
                    color: root.uiForeground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }
            }
            }
          }


          // ---------- GPU + VRAM (side by side) ----------
          Row {
            id: gpuVramRow
            visible: root.mainTab === 0 && (root.gpuSectionVisible() || root.vramSectionVisible())
            width: parent.width
            spacing: Style.space(14)

            // ---------- GPU ----------
            Rectangle {
              visible: root.mainTab === 0 && root.gpuSectionVisible()
              // Half width next to VRAM; full width if it's disabled.
              width: (root.gpuSectionVisible() && root.vramSectionVisible()) ? (parent.width - Style.space(14)) / 2 : parent.width
              color: "transparent"
              implicitHeight: gpuSec.implicitHeight + Style.space(12)
              Column {
                id: gpuSec
                anchors.fill: parent
                anchors.margins: Style.space(6)
                spacing: Style.space(6)
                Row {
                  visible: root.windowSectionEnabled("GPU")
                  width: parent.width
                  spacing: Style.space(4)
                  Text {
                    textFormat: Text.PlainText
                    id: gpuIcon
                    text: "󰍹"
                    color: root.palGpuIcon
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    id: gpuTitle
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: Math.min(gpuTitle.implicitWidth, parent.width - gpuIcon.implicitWidth - Style.space(12))
                    text: root.sectionTitle("GPU")
                    color: root.palGpuTitle
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }
                  // Section rule: a line from after the title to the right edge.
                  Rectangle {
                    width: Math.max(0, parent.width - gpuIcon.implicitWidth - gpuTitle.width - Style.space(8))
                    height: 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.palRule
                  }
                }

                // Summary line: model · sclk/max_sclk · temp.
                Text {
                  visible: root.windowSectionEnabled("GPU") && text !== ""
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  width: parent.width
                  text: root.gpuSummaryLine()
                  color: root.palGpuSummary
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                }

                // Busy (left) and power (right) on one line above the graphs.
                Column {
                  width: parent.width
                  spacing: root.textGraphGap
                Row {
                  visible: root.windowSectionEnabled("GPU")
                  width: parent.width
                  spacing: Style.space(8)
                  Row {
                    width: (parent.width - Style.space(8)) / 2
                    spacing: Style.space(8)
                    Text {
                      textFormat: Text.RichText
                      anchors.verticalCenter: parent.verticalCenter
                      visible: root.windowTargetVisible("gpu-busy")
                      text: '<font color="' + root.palLabel + '">' + root.targetLabel("gpu-busy") + '</font><font color="' + root.statColor("gpu-busy", root.palGpuPct) + '">' + root.padVal(root.targetText("gpu-busy")) + '</font>'
                      color: root.palGpuPct
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.body
                    }
                    Text {
                      textFormat: Text.RichText
                      anchors.verticalCenter: parent.verticalCenter
                      visible: root.windowTargetVisible("gpu-power")
                      text: '<font color="' + root.palLabel + '">' + root.targetLabel("gpu-power") + '</font><font color="' + root.statColor("gpu-power", root.palGpuPower) + '">' + root.padVal(root.targetText("gpu-power")) + '</font>'
                      color: root.palGpuPower
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.body
                    }
                  }
                  Row {
                    width: (parent.width - Style.space(8)) / 2
                    Text {
                      textFormat: Text.RichText
                      anchors.verticalCenter: parent.verticalCenter
                      visible: root.windowTargetVisible("gpu-temp")
                      text: '<font color="' + root.palLabel + '">Temp: </font><font color="' + root.statColor("gpu-temp", root.palGpuTemp) + '">' + root.padVal(root.targetText("gpu-temp")) + '</font>'
                      color: root.uiForeground
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.body
                    }
                  }
                }
                Row {
                  visible: root.windowSectionEnabled("GPU")
                  width: parent.width
                  spacing: Style.space(8)
                  Canvas {
                    id: gGpuBusy
                    visible: root.windowTargetVisible("gpu-busy")
                    width: (parent.width - Style.space(8)) / 2
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("gpu-busy")] || []
                    property real maxValue: root.targetMax("gpu-busy")
                    property color lineColor: root.palGpuPct
                    // Power overlay: amber line on its own held-max scale.
                    property var overlayPts: root.windowTargetVisible("gpu-power")
                      ? (root.hist[root.boundKey("gpu-power")] || []) : []
                    property real overlayMax: root.targetMax("gpu-power")
                    property color overlayColor: root.palGpuPower
                    onPtsChanged: requestPaint()
                    onOverlayPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gGpuBusy, root.boundKey("gpu-busy"), root.boundKey("gpu-power"))
                  }
                  Canvas {
                    id: gGpuTemp
                    visible: root.windowTargetVisible("gpu-temp")
                    width: (parent.width - Style.space(8)) / 2
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("gpu-temp")] || []
                    property real maxValue: 100
                    property color lineColor: root.palGpuTemp
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gGpuTemp, root.boundKey("gpu-temp"))
                  }
                }
                }
              }
            }

            // ---------- VRAM ----------
            Rectangle {
              visible: root.mainTab === 0 && root.vramSectionVisible()
              // Half width next to GPU; full width if it's disabled.
              width: (root.gpuSectionVisible() && root.vramSectionVisible()) ? (parent.width - Style.space(14)) / 2 : parent.width
              color: "transparent"
              implicitHeight: vramSec.implicitHeight + Style.space(12)
              Column {
                id: vramSec
                anchors.fill: parent
                anchors.margins: Style.space(6)
                spacing: Style.space(6)
              // Title: icon + name + rule (same pattern as the other sections).
              Row {
                width: parent.width
                spacing: Style.space(4)
                Text {
                  textFormat: Text.PlainText
                  id: vramIcon
                  text: "󰍛"
                  color: root.palVramIcon
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                }
                Text {
                  id: vramTitle
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  width: Math.min(vramTitle.implicitWidth, parent.width - vramIcon.implicitWidth - Style.space(12))
                  text: root.sectionTitle("VRAM")
                  color: root.palVramTitle
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                }
                // Section rule: a line from after the title to the right edge.
                Rectangle {
                  width: Math.max(0, parent.width - vramIcon.implicitWidth - vramTitle.width - Style.space(8))
                  height: 2
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.palRule
                }
              }

              // Summary line: mclk/max_mclk · mem temp; each segment follows
              // its target (vram-mclk / vram-temp).
              Text {
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: parent.width
                visible: root.metrics && root.metrics.vram && text !== ""
                text: root.vramSummaryLine()
                color: root.palVramMclk
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }

              // Usage and temps side by side; each graph carries its own label.
              Row {
                width: parent.width
                spacing: Style.space(8)
                Column {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: root.textGraphGap
                  // Usage percentage above the graph (CPU/GPU pattern).
                  Text {
                    visible: root.windowSectionEnabled("VRAM") && root.windowTargetVisible("vram-used")
                    width: parent.width
                    y: -1
                    textFormat: Text.RichText
                    // R2-9: percent via targetFrac and used/total text from the
                    // bound sensor — no more raw-field percent disagreeing with
                    // the bound statColor/graph.
                    text: (root.metrics && root.metrics.vram && root.metrics.vram.total_gib)
                      ? '<font color="' + root.palLabel + '">' + root.targetLabel("vram-used") + '</font><font color="' + root.statColor("vram-used", root.palVramBar, true) + '">' + root.usedReadout("vram-used") + '</font>'
                      : "—"
                    color: root.palVramTotal
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  // Usage over time — same graph system as the CPU/GPU columns.
                  Canvas {
                    id: gVramUsed
                    visible: root.windowSectionEnabled("VRAM") && root.windowTargetVisible("vram-used")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("vram-used")] || []
                    property real maxValue: root.targetMax("vram-used")
                    property color lineColor: root.palVramBar
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gVramUsed, root.boundKey("vram-used"))
                  }
                }
                Column {
                  // The temp graph shows while either line has a live sensor;
                  // an unbound or unchecked target draws nothing and must not
                  // keep an empty box on the dashboard.
                  visible: root.windowSectionEnabled("VRAM")
                    && ((root.windowTargetVisible("vram-temp") && root.boundKey("vram-temp") !== "")
                        || (root.windowTargetVisible("vram-tj") && root.boundKey("vram-tj") !== ""))
                  width: (parent.width - Style.space(8)) / 2
                  spacing: root.textGraphGap
                  Text {
                    visible: root.vramTempLabel() !== ""
                    width: parent.width
                    textFormat: Text.RichText
                    text: root.vramTempLabel()
                    color: root.uiForeground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  // Mem temp (red) and junction (orange) on a fixed 0-100 °C scale.
                  Canvas {
                    id: gVramTemp
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.windowTargetVisible("vram-temp")
                      ? (root.hist[root.boundKey("vram-temp")] || []) : []
                    property real maxValue: 100
                    property color lineColor: root.palVramTemp
                    property var overlay2Pts: root.windowTargetVisible("vram-tj")
                      ? (root.hist[root.boundKey("vram-tj")] || []) : []
                    property color overlay2Color: root.palTjOrange
                    onPtsChanged: requestPaint()
                    onOverlay2PtsChanged: requestPaint()
                    onPaint: root.paintGraph(gVramTemp, root.boundKey("vram-temp"), "", root.boundKey("vram-tj"))
                  }
                }
              }
              }
            }
          }

          // ---------- PROCESSES (main tab 2) ----------
          // Extracted to ProcTable.qml (host = this root); the kill menu and
          // the filter field travel with it.
          ProcTable {
            id: procTableSec
            host: root
          }

          // ---------- CASE (build diagram) ----------
          // Third tab, shown only while "show case diagram" is on (Window
          // settings tab). The schematic lives in CaseDiagram.qml; every
          // part there carries an id so live sensor values can be bound to
          // it later.
          Rectangle {
            visible: root.mainTab === 2
            width: parent.width
            color: "transparent"
            implicitHeight: caseSec.implicitHeight + Style.space(12)
            Column {
              id: caseSec
              anchors.fill: parent
              anchors.margins: Style.space(6)
              spacing: Style.space(6)
              Row {
                width: parent.width
                spacing: Style.space(4)
                Text {
                  id: caseIcon
                  textFormat: Text.PlainText
                  text: ""
                  color: root.palCaseIcon
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.subtitle
                }
                Text {
                  id: caseTitle
                  textFormat: Text.PlainText
                  text: "CASE"
                  color: root.palCaseTitle
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }
                // Section rule: a line from after the title to the right edge.
                Rectangle {
                  width: Math.max(0, parent.width - caseIcon.implicitWidth - caseTitle.width - Style.space(8))
                  height: 2
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.palRule
                }
              }
              // Layout switch (settings Case tab): king95 = the original
              // water-cooled schematic, ridge = the Fractal Ridge air-cooled
              // variant. Both take the same host binding. Both stay
              // instantiated and only `visible` swaps: a Loader would
              // destroy the old diagram and create the new one on the spot,
              // and while the new component laid out the content-sized
              // window collapsed for a frame — the desktop flashed through.
              // Both diagrams share the same logical size (760x616), so the
              // window height never changes across the swap.
              Item {
                id: caseDiagrams
                width: parent.width
                implicitHeight: Math.max(caseKing.implicitHeight,
                                         caseRidge.implicitHeight)
                CaseDiagram {
                  id: caseKing
                  width: parent.width
                  host: root
                  visible: root.caseDiagramLayout !== "ridge"
                }
                CaseDiagramRidge {
                  id: caseRidge
                  width: parent.width
                  host: root
                  visible: root.caseDiagramLayout === "ridge"
                }
              }
            }
          }

          // ---------- Extra Sensors ----------
          Rectangle {
            visible: root.mainTab === 0 && root.extraSensorsVisible()
            width: parent.width
            color: "transparent"
            implicitHeight: extraSec.implicitHeight + Style.space(12)
            Column {
              id: extraSec
              anchors.fill: parent
              anchors.margins: Style.space(6)
              spacing: Style.space(8)
            Row {
              width: parent.width
              spacing: Style.space(4)
              Text {
                id: extraIcon
                textFormat: Text.PlainText
                text: "󰈐"
                color: root.palExtraIcon
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.subtitle
              }
              Text {
                id: extraTitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: Math.min(extraTitle.implicitWidth, parent.width - extraIcon.implicitWidth - Style.space(12))
                text: root.sectionTitle("Extra Sensors")
                color: root.palExtraTitle
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.subtitle
                font.bold: true
              }
              // Section rule: a line from after the title to the right edge.
              Rectangle {
                width: Math.max(0, parent.width - extraIcon.implicitWidth - extraTitle.width - Style.space(8))
                height: 2
                anchors.verticalCenter: parent.verticalCenter
                color: root.palRule
              }
            }

            // ---------- Extra Sensors: up to six generic slots per row (row 1 =
            // extra-sensor-1..6, row 2 = extra-sensor-7..12). Every slot is a
            // plain value + graph and renders whatever kind of sensor is bound
            // to it; each row sizes its columns so the visible ones sit side by
            // side across the full width.
            Column {
              width: parent.width
              spacing: Style.space(6)
              Row {
                width: parent.width
                spacing: Style.space(8)
                Repeater {
                  model: 6
                  delegate: Column {
                    readonly property string slotId: "extra-sensor-" + (index + 1)
                    visible: root.extraRowVisible(slotId)
                    width: root.extraColWidth(1, parent.width)
                    spacing: root.textGraphGap
                    Text {
                      textFormat: Text.RichText
                      visible: root.extraRowVisible(slotId)
                      text: root.extraRowText(slotId, root.extraSlotColor(slotId))
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.body
                    }
                    Canvas {
                      id: gExtraT
                      visible: root.extraRowVisible(slotId)
                      width: parent.width
                      height: root.sectionGraphH
                      renderStrategy: Canvas.Cooperative
                      property var pts: root.hist[root.boundKey(slotId)] || []
                      property real maxValue: 0
                      property color lineColor: root.extraSlotColor(slotId)
                      onPtsChanged: requestPaint()
                      onPaint: root.paintGraph(gExtraT, root.boundKey(slotId))
                    }
                  }
                }
              }
              Row {
                width: parent.width
                spacing: Style.space(8)
                Repeater {
                  model: 6
                  delegate: Column {
                    readonly property string slotId: "extra-sensor-" + (index + 7)
                    visible: root.extraRowVisible(slotId)
                    width: root.extraColWidth(2, parent.width)
                    spacing: root.textGraphGap
                    Text {
                      textFormat: Text.RichText
                      visible: root.extraRowVisible(slotId)
                      text: root.extraRowText(slotId, root.extraSlotColor(slotId))
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.body
                    }
                    Canvas {
                      id: gExtraF
                      visible: root.extraRowVisible(slotId)
                      width: parent.width
                      height: root.sectionGraphH
                      renderStrategy: Canvas.Cooperative
                      property var pts: root.hist[root.boundKey(slotId)] || []
                      property real maxValue: 0
                      property color lineColor: root.extraSlotColor(slotId)
                      onPtsChanged: requestPaint()
                      onPaint: root.paintGraph(gExtraF, root.boundKey(slotId))
                    }
                  }
                }
              }
            }
          }
          }

          // ---------- Disks ----------
          Rectangle {
            visible: root.mainTab === 0 && root.disksSectionVisible()
            width: parent.width
            color: "transparent"
            implicitHeight: disksSec.implicitHeight + Style.space(12)
            Column {
              id: disksSec
              anchors.fill: parent
              anchors.margins: Style.space(6)
              spacing: Style.space(8)
            Row {
              width: parent.width
              spacing: Style.space(4)
              Text {
                id: disksIcon
                textFormat: Text.PlainText
                text: "󰋊"
                color: root.palDiskIcon
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.subtitle
              }
              Text {
                id: disksTitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: Math.min(disksTitle.implicitWidth, parent.width - disksIcon.implicitWidth - Style.space(12))
                text: root.sectionTitle("Disks")
                color: root.palDiskTitle
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.subtitle
                font.bold: true
              }
              // Section rule: a line from after the title to the right edge.
              Rectangle {
                width: Math.max(0, parent.width - disksIcon.implicitWidth - disksTitle.width - Style.space(8))
                height: 2
                anchors.verticalCenter: parent.verticalCenter
                color: root.palRule
              }
            }

            GridLayout {
              width: parent.width
              columns: 2
              columnSpacing: Style.space(8)
              rowSpacing: Style.space(8)
              Repeater {
                model: root.diskRows
                delegate: Rectangle {
                  required property var modelData
                  readonly property string usedTarget: "disk:" + modelData.mount + ":used"
                  readonly property string readTarget: "disk:" + modelData.mount + ":read"
                  readonly property string writeTarget: "disk:" + modelData.mount + ":write"
                  property var live: root.diskRowFor(modelData.mount)
                  visible: root.diskCardVisible(modelData.mount)
                  width: (parent.width - Style.space(8)) / 2
                  implicitHeight: diskCardBody.implicitHeight + 2 * Style.space(6) + 2
                  radius: Style.space(6)
                  border.width: 1
                  border.color: root.palRule
                  color: Util.alpha(root.palDiskBg, 0.5)

                  // Bar + graph side by side; label and temp sit 4px above the bar.
                  Row {
                    id: diskCardBody
                    anchors.fill: parent
                    anchors.leftMargin: Style.space(6)
                    anchors.rightMargin: Style.space(6)
                    anchors.topMargin: Style.space(6)
                    anchors.bottomMargin: Style.space(6)
                    spacing: Style.space(8)
                    Item {
                      anchors.verticalCenter: parent.verticalCenter
                      width: (parent.width - Style.space(8)) / 2
                      height: root.graphH
                      Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        spacing: 4
                        Row {
                          anchors.left: parent.left
                          spacing: 0
                          // Fixed-width name + fstype columns so the % lines up across cards.
                          // Name sits in a bordered chip — same border method as the card itself,
                          // with a lighter fill + stronger border so it stands out from the card.
                          Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 64
                            height: Style.space(18)
                            radius: Style.space(3)
                            border.width: 1.5
                            border.color: root.uiChipBorder
                            color: root.uiChipFill
                            Text {
                              anchors.centerIn: parent
                              textFormat: Text.PlainText
                              width: 56
                              horizontalAlignment: Text.AlignHCenter
                              elide: Text.ElideRight
                              text: root.targetName(usedTarget) || modelData.label
                              color: root.palDiskTitle
                              font.family: root.bar.fontFamily
                              font.pixelSize: Style.font.body
                            }
                          }
                          // Gap between the chip border and the fstype column.
                          Item {
                            width: Style.space(8)
                            height: 1
                          }
                          Text {
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideRight
                            text: (live && live.fstype) ? live.fstype : ""
                            color: root.secondaryText
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                          Text {
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.windowTargetVisible(usedTarget)
                            // Zero-pad single-digit percentages so the temp after it lines up across cards.
                            text: root.usedChip(usedTarget)
                            color: root.diskStatColor(usedTarget)
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                          Text {
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            visible: root.diskTempVisible(modelData.mount)
                            // R2-13: guard the bindings too — visible: doesn't
                            // stop them evaluating, and a vanished mount makes
                            // `live` null mid-sample (TypeError per disk).
                            text: (live && live.temp_c !== null) ? " - " + live.temp_c + "°C" : ""
                            // C2: the synthetic disk:<mount>:temp sensor feeds
                            // this readout, so the Ranges row, colour picker
                            // and range fade work like any other target.
                            color: root.statColor("disk:" + modelData.mount + ":temp",
                                                  root.palDiskTemp)
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                        }
                        Row {
                          visible: root.windowTargetVisible(usedTarget)
                          width: parent.width
                          spacing: Style.space(4)
                          Text {
                            id: diskUsedAmt
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            width: diskUsedMeasure.implicitWidth
                            text: root.targetField(usedTarget, "used_amt")
                            color: root.diskStatColor(usedTarget)
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                          UsageBar {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(0, parent.width - diskUsedMeasure.implicitWidth - diskTotalAmt.implicitWidth - 2 * Style.space(4))
                            height: Style.space(6)
                            radius: Style.space(3)
                            value: root.targetFrac(usedTarget)
                            startColor: root.palDiskBar
                            midColor: root.palUsageWarn
                            endColor: root.uiUrgent
                            trackColor: Style.hoverFillFor(root.uiForeground, root.uiAccent)
                          }
                          Text {
                            id: diskTotalAmt
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.targetField(usedTarget, "total_amt")
                            color: root.palDiskTotal
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                        }
                      }
                    }
                    // read/write labels stacked to the left of the graph.
                    Row {
                      anchors.verticalCenter: parent.verticalCenter
                      width: (parent.width - Style.space(8)) / 2
                      spacing: Style.space(8)
                      Column {
                        id: diskIoTexts
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        Row {
                          visible: root.windowTargetVisible(readTarget)
                          spacing: Style.space(4)
                          // Fixed-width word column (sized to "write") so the values line up between lines.
                          Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            text: "read"
                            color: root.secondaryText
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                          Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.targetText(readTarget)
                            color: root.palDiskRead
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                        }
                        Row {
                          visible: root.windowTargetVisible(writeTarget)
                          spacing: Style.space(4)
                          Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 40
                            text: "write"
                            color: root.secondaryText
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                          Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.targetText(writeTarget)
                            color: root.palDiskWrite
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                        }
                      }
                      Canvas {
                        id: gDiskIo
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.windowTargetVisible(readTarget) || root.windowTargetVisible(writeTarget)
                        width: Math.max(0, parent.width - diskIoTexts.implicitWidth - Style.space(8))
                        height: diskIoTexts.height
                        renderStrategy: Canvas.Cooperative
                        // The visible series' key drives pts, range, colour and overlay together:
                        // hiding Read must not leave Write plotted with Read's scale/colour.
                        property string activeKey: root.windowTargetVisible(readTarget)
                          ? root.boundKey(readTarget) : root.boundKey(writeTarget)
                        property var pts: root.hist[root.activeKey] || []
                        property var negPts: (root.windowTargetVisible(readTarget) && root.windowTargetVisible(writeTarget))
                          ? (root.hist[root.boundKey(writeTarget)] || []) : []
                        property real maxValue: 0
                        property color lineColor: root.windowTargetVisible(readTarget) ? root.palDiskRead : root.palDiskWrite
                        property color negLineColor: root.palDiskWrite
                        onPtsChanged: requestPaint()
                        onNegPtsChanged: requestPaint()
                        onActiveKeyChanged: requestPaint()
                        onPaint: root.paintGraph(gDiskIo, root.activeKey, root.boundKey(writeTarget))
                      }
                    }
                  }
                }
              }
            }
          }
          }

          // ---------- WiFi + AI (side by side) ----------
          Row {
            width: parent.width
            spacing: Style.space(8)

          // ---------- WiFi ----------
          Rectangle {
            visible: root.mainTab === 0 && root.wifiSectionVisible()
            // Full width when the AI section is hidden (no server / disabled).
            width: (root.windowSectionEnabled("AI") && root.aiPresent()) ? (parent.width - Style.space(8)) / 2 : parent.width
            color: "transparent"
            implicitHeight: wifiSec.implicitHeight + Style.space(12)
            Column {
              id: wifiSec
              anchors.fill: parent
              anchors.margins: Style.space(6)
              spacing: 4
            Row {
              width: parent.width
              spacing: Style.space(4)
              Text {
                id: wifiIcon
                textFormat: Text.PlainText
                text: "󰖩"
                color: root.palWifiIcon
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.subtitle
              }
              Text {
                id: wifiTitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: Math.min(wifiTitle.implicitWidth, parent.width - wifiIcon.implicitWidth - Style.space(12))
                text: root.sectionTitle("WiFi")
                color: root.palWifiTitle
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.subtitle
                font.bold: true
              }
              // Section rule: a line from after the title to the right edge.
              Rectangle {
                width: Math.max(0, parent.width - wifiIcon.implicitWidth - wifiTitle.width - Style.space(8))
                height: 2
                anchors.verticalCenter: parent.verticalCenter
                color: root.palRule
              }
            }
            Row {
              width: parent.width
              spacing: Style.space(8)
              Text {
                id: wifiEssid
                // "ESSID - <temp°C> - IP" on one line; each segment follows
                // its Window-tab tickbox (wifi-temp for the temperature).
                // The temp takes its gradual range colour like every other
                // readout, so it fades toward hot as it nears the range top.
                textFormat: Text.RichText
                text: {
                  if (!(root.metrics && root.metrics.wifi)) return "—"
                  var segs = []
                  if (root.windowTargetVisible("wifi-essid"))
                    segs.push(root.escXml(root.infoName("wifi-essid", root.metrics.wifi.essid || "—")))
                  var t = root.targetText("wifi-temp")
                  if (root.windowTargetVisible("wifi-temp") && t !== "" && t !== "—")
                    segs.push('<font color="' + root.statColor("wifi-temp", root.palWifiTemp)
                              + '">' + root.escXml(t) + '</font>')
                  if (root.windowTargetVisible("wifi-ip") && root.metrics.wifi.ip)
                    segs.push(root.escXml(root.infoName("wifi-ip", root.metrics.wifi.ip)))
                  return segs.join(" - ")
                }
                // Hide when every segment is off; the no-wifi "—" stays.
                visible: text !== ""
                color: root.palWifiEssid
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
                font.bold: true
              }
              Item {
                width: Math.max(0, parent.width - wifiEssid.implicitWidth - wifiLinkPct.implicitWidth
                                - wifiBars.implicitWidth - Style.space(24))
                height: 1
              }
              // Signal-strength bars: six bars,
              // shortest first, growing up from a common baseline, lit in
              // proportion to link quality.
              Item {
                id: wifiBars
                width: 28   // 6 bars x 3px + 5 gaps x 2px
                height: 12
                implicitWidth: 28
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                  model: 6
                  Rectangle {
                    x: modelData * 5
                    width: 3
                    height: 2 + modelData * 2
                    anchors.bottom: parent.bottom
                    color: (root.metrics && root.metrics.wifi
                            && Math.ceil((Number(root.metrics.wifi.link_pct) || 0) * 6 / 100) > modelData)
                      ? root.palWifiBarLit : root.palWifiBarOff
                  }
                }
              }
              Text {
                id: wifiLinkPct
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: (root.metrics && root.metrics.wifi) ? fmt(root.metrics.wifi.link_pct, "%") : "—"
                color: root.palWifiLink
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }
            // btop-style: one two-way graph (download above the axis, upload
            // below) with a stats column on the right; the direction symbol is
            // repeated on every line so each block is unambiguous.
            Row {
              width: parent.width
              spacing: Style.space(8)
              Canvas {
                id: gWifiIo
                visible: root.windowTargetVisible("wifi-down") || root.windowTargetVisible("wifi-up")
                width: parent.width - 95 * 2 - Style.space(8) * 2 - 13
                height: parent.height
                anchors.verticalCenter: parent.verticalCenter
                renderStrategy: Canvas.Cooperative
                property string activeKey: root.windowTargetVisible("wifi-down")
                  ? root.boundKey("wifi-down") : root.boundKey("wifi-up")
                property color bgFill: root.palWifiGraphBg
                property var pts: root.hist[root.activeKey] || []
                property var negPts: (root.windowTargetVisible("wifi-down") && root.windowTargetVisible("wifi-up"))
                  ? (root.hist[root.boundKey("wifi-up")] || []) : []
                property real maxValue: 0
                property color lineColor: root.windowTargetVisible("wifi-down") ? root.palWifiDown : root.palWifiUp
                property color negLineColor: root.palWifiUp
                onPtsChanged: requestPaint()
                onNegPtsChanged: requestPaint()
                onActiveKeyChanged: requestPaint()
                onPaint: root.paintGraph(gWifiIo, root.activeKey, root.boundKey("wifi-up"))
              }
              // Stats as two side-by-side stacks (download | upload), so the
              // block is only three lines tall and the graph can shrink.
              Row {
                spacing: Style.space(8) + 13
                anchors.verticalCenter: parent.verticalCenter
                Column {
                  width: 95
                  // 4px = aiSec row pitch, so each stack line sits on the
                  // same horizontal line as the AI section's data rows.
                  spacing: 4
                  Text {
                    id: wifiDown
                    textFormat: Text.RichText
                    visible: root.windowTargetVisible("wifi-down")
                    // Arrow stays the theme foreground; only the moving rate
                    // takes the gradual range colour.
                    text: '<font color="' + root.hexColor(root.palLabel)
                          + '">↓ </font><font color="'
                          + root.statColor("wifi-down", root.palWifiDown) + '">'
                          + root.escXml(root.targetText("wifi-down")) + '</font>'
                    color: root.statColor("wifi-down", root.palWifiDown)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    visible: root.windowTargetVisible("wifi-down") && root.wifiTop("down") !== ""
                    text: "↓ Top:" + root.wifiTop("down")
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    visible: root.windowTargetVisible("wifi-down") && root.wifiTotal("down") !== ""
                    text: "↓ Total:" + root.wifiTotal("down")
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
                Column {
                  width: 95
                  // 4px = aiSec row pitch, so each stack line sits on the
                  // same horizontal line as the AI section's data rows.
                  spacing: 4
                  Text {
                    textFormat: Text.RichText
                    visible: root.windowTargetVisible("wifi-up")
                    // Arrow stays the theme foreground; only the moving rate
                    // takes the gradual range colour.
                    text: '<font color="' + root.hexColor(root.palLabel)
                          + '">↑ </font><font color="'
                          + root.statColor("wifi-up", root.palWifiUp) + '">'
                          + root.escXml(root.targetText("wifi-up")) + '</font>'
                    color: root.statColor("wifi-up", root.palWifiUp)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    visible: root.windowTargetVisible("wifi-up") && root.wifiTop("up") !== ""
                    text: "↑ Top:" + root.wifiTop("up")
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    visible: root.windowTargetVisible("wifi-up") && root.wifiTotal("up") !== ""
                    text: "↑ Total:" + root.wifiTotal("up")
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }
            }
          }
          }

          // ---------- AI (main tab 0) ----------
          // Local llama-server when one is running; otherwise the usage
          // records written by the built-in omarchy.agents plugin. Values
          // come from root.aiInfo / root.agentRows in the sampler.
          Rectangle {
            visible: root.mainTab === 0 && root.windowSectionEnabled("AI") && root.aiPresent()
            // Full width when the WiFi section is disabled.
            width: root.wifiSectionVisible() ? (parent.width - Style.space(8)) / 2 : parent.width
            color: "transparent"
            implicitHeight: aiSec.implicitHeight + Style.space(12)

            Column {
              id: aiSec
              anchors.fill: parent
              anchors.margins: Style.space(6)
              // Same margins/spacing as wifiSec so the header (icon + rule)
              // and data rows line up across the two half-width sections.
              spacing: 4

              Row {
                width: parent.width
                spacing: Style.space(4)
                OpticalGlyph {
                  id: aiIcon
                  // Rendered exactly like a bar button (BarIconButton draws
                  // its glyph this way) so it looks identical to the toolbar
                  // robot head (nf-md-robot_excited, U+F16A3).
                  width: Style.bar.iconCanvas
                  height: Style.bar.iconCanvas
                  implicitWidth: width
                  implicitHeight: height
                  // QML \u escapes take exactly 4 hex digits, so the code
                  // point must be written as the literal character (like the
                  // Agents app's source does), not as "\uf16a3".
                  text: "󱚣"
                  fontFamily: root.bar.fontFamily
                  fontSize: Style.bar.iconFont
                  paintedSize: Style.bar.iconSize
                  color: root.palAiIcon
                }
                Text {
                  id: aiTitle
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  width: Math.min(aiTitle.implicitWidth, parent.width - aiIcon.implicitWidth - Style.space(12))
                  text: root.sectionTitle("AI")
                  color: root.palAiTitle
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.subtitle
                  font.bold: true
                }
                Rectangle {
                  width: Math.max(0, parent.width - aiIcon.implicitWidth - aiTitle.width - Style.space(8))
                  height: 2
                  anchors.verticalCenter: parent.verticalCenter
                  color: root.palRule
                }
              }

              // Agent usage from the built-in omarchy.agents records, shown
              // when no local llama-server is running.
              Column {
                id: aiAgentsBody
                width: parent.width
                spacing: Style.space(4)
                visible: root.aiMode() === "agents"
                Repeater {
                  model: root.displayAgent
                  delegate: Column {
                    width: parent.width
                    spacing: Style.space(4)

                    Row {
                      width: parent.width
                      spacing: Style.space(4)
                      Text {
                        textFormat: Text.PlainText
                        width: Math.max(0, parent.width - aiTier.width - aiToday.width
                          - Style.space(8))
                        elide: Text.ElideRight
                        text: modelData.name
                        color: root.uiForeground
                        font.family: root.bar.fontFamily
                        font.pixelSize: Style.font.body
                        font.bold: true
                      }
                      Text {
                        id: aiTier
                        textFormat: Text.PlainText
                        text: modelData.tier
                        color: root.secondaryText
                        font.family: root.bar.fontFamily
                        font.pixelSize: Style.font.body
                      }
                      Text {
                        id: aiToday
                        textFormat: Text.PlainText
                        text: modelData.today_tokens > 0
                          ? root.fmtTokens(modelData.today_tokens) + " tok" : ""
                        color: root.secondaryText
                        font.family: root.bar.fontFamily
                        font.pixelSize: Style.font.body
                      }
                    }

                    Repeater {
                      model: modelData.limits
                      delegate: Row {
                        width: parent.width
                        spacing: Style.space(4)

                        Text {
                          textFormat: Text.PlainText
                          width: Style.space(120)
                          elide: Text.ElideRight
                          text: modelData.label
                          color: root.secondaryText
                          font.family: root.bar.fontFamily
                          font.pixelSize: Style.font.body
                        }
                        Rectangle {
                          width: Math.max(0, parent.width - Style.space(120)
                            - Style.space(34) - Style.space(58) - Style.space(12))
                          height: Style.space(6)
                          radius: Style.space(3)
                          anchors.verticalCenter: parent.verticalCenter
                          color: Style.hoverFillFor(root.uiForeground,
                                                    root.uiAccent)
                          Rectangle {
                            width: parent.width * Math.min(modelData.percent, 1)
                            height: parent.height
                            radius: parent.radius
                            color: root.levelColor(root.palAiBar, modelData.percent)
                          }
                        }
                        Text {
                          textFormat: Text.PlainText
                          width: Style.space(34)
                          horizontalAlignment: Text.AlignRight
                          text: Math.round(modelData.percent * 100) + "%"
                          color: root.palAiPct
                          font.family: root.bar.fontFamily
                          font.pixelSize: Style.font.body
                        }
                        Text {
                          textFormat: Text.PlainText
                          width: Style.space(58)
                          horizontalAlignment: Text.AlignRight
                          elide: Text.ElideRight
                          text: modelData.reset
                          color: root.secondaryText
                          font.family: root.bar.fontFamily
                          font.pixelSize: Style.font.body
                        }
                      }
                    }

                    Text {
                      textFormat: Text.PlainText
                      visible: !modelData.limits || modelData.limits.length === 0
                      width: parent.width
                      elide: Text.ElideRight
                      text: modelData.balance_remaining !== null
                        ? "Balance " + modelData.balance_remaining.toFixed(2)
                        : (modelData.status || "")
                      color: root.secondaryText
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.body
                    }
                  }
                }
              }

              // Model (left) + VRAM (right).
              Row {
                width: parent.width
                visible: root.aiMode() === "local"
                spacing: Style.space(8)
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    id: aiModelLabel
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Model"
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: parent.width - aiModelLabel.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.aiInfo ? root.aiInfo.model : "—"
                    color: root.palAiInfo
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                    font.bold: true
                  }
                }
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    id: aiVramLabel
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "VRAM"
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: parent.width - aiVramLabel.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: fmt(root.aiInfo ? root.aiInfo.vram_mib / 1024 : null, "GiB", 1)
                    color: root.palAiVram
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }

              // Gen (left) + Prompt (right).
              Row {
                width: parent.width
                visible: root.aiMode() === "local"
                spacing: Style.space(8)
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    id: aiGenLabel
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Gen"
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: parent.width - aiGenLabel.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.aiInfo && root.aiInfo.gen_tps !== null ? Math.round(root.aiInfo.gen_tps) + " tok/s" : "—"
                    color: root.palAiValue
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    id: aiPromptLabel
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Prompt"
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: parent.width - aiPromptLabel.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.aiInfo && root.aiInfo.prompt_tps !== null ? Math.round(root.aiInfo.prompt_tps) + " tok/s" : "—"
                    color: root.palAiValue
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }

              // Ctx (left) + Active (right).
              Row {
                width: parent.width
                visible: root.aiMode() === "local"
                spacing: Style.space(8)
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    id: aiCtxLabel
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Ctx"
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: parent.width - aiCtxLabel.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.aiInfo && root.aiInfo.ctx_total > 0 ? Math.round(root.aiInfo.ctx_used / 1024) + "k / " + Math.round(root.aiInfo.ctx_total / 1024) + "k (" + Math.round(100 * root.aiInfo.ctx_used / root.aiInfo.ctx_total) + "%)" : "—"
                    color: root.palAiInfo
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    id: aiActiveLabel
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Active"
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: parent.width - aiActiveLabel.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.aiInfo ? root.aiInfo.slots_active + " / " + root.aiInfo.slots_total : "—"
                    color: root.palAiInfo
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }

              // Build + quant (left) + driver + speculative method (right).
              Row {
                width: parent.width
                visible: root.aiMode() === "local"
                spacing: Style.space(8)
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    id: aiBuildLabel
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Build"
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: parent.width - aiBuildLabel.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.aiInfo && (root.aiInfo.build || root.aiInfo.quant) ? [root.aiInfo.build, root.aiInfo.quant].filter(s => s).join(" - ") : "—"
                    color: root.palAiInfo
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
                Row {
                  width: (parent.width - Style.space(8)) / 2
                  spacing: Style.space(8)
                  Text {
                    id: aiDriverLabel
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Driver"
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    width: parent.width - aiDriverLabel.implicitWidth - Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.aiInfo && root.aiInfo.driver ? root.aiInfo.driver + (root.aiInfo.spec ? " - " + root.aiInfo.spec + " spec" : "") : "—"
                    color: root.palAiInfo
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                }
              }
            }
          }
          }

        }
      }
    }
  }

  // ---- Settings popup (cog) ---------------------------------------------
  // Extracted to SettingsPopup.qml (improvement #9); host = this root.
  SettingsPopup {
    id: settingsPopup
    host: root
    anchorItem: settingsAnchor
  }

  // CODE-REVIEW #17: repaint every graph canvas when a setting (range/colour/
  // redline/rebinding/visibility) changes. Reassigning hist to a fresh object
  // re-evaluates every `pts: root.hist[...]` binding, so onPtsChanged fires and
  // each canvas calls requestPaint() — the same repaint path a new sample takes.
  onPaintRevisionChanged: {
    var h = {}
    for (var k in hist) h[k] = hist[k].slice()
    hist = h
  }
}
