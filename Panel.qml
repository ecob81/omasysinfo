import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import Quickshell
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
// panel graphs alive. The panel keeps one ring buffer per metric holding a
// fixed 60 points (or every sample when the range is shorter) and draws each
// graph with one shared
// Canvas paint function.
//
// IPC:
//   omarchy-shell omasysinfo open|close|toggle
//
// Settings (inline in shell.json, see manifest barWidget.schema):
//   barMode     "Value" | "Icon" — live sensor values or plain icon in the bar
//   barSensors  ordered list of sensorOptions — which metrics the bar shows
//               (Value mode); edited via the cog settings popup in the
//               dashboard header
//   barLabels   bool — show each value's short description ("CPUTemp 51°")
//   stayOpen    bool — keep the dashboard visible while working elsewhere;
//               outside clicks pass through (shell's native KeyboardPanel
//               `yielding` mode, shell >= 4.0.0.alpha); Escape or switching
//               to another bar panel still closes it
//   refreshRate int 1-10 s — how often system values are read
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
  readonly property string barMode: setting("barMode", "Icon")
  // Show the short description in front of each bar value ("CPUTemp 51°").
  readonly property bool barLabels: setting("barLabels", true)
  // Keep the dashboard visible while working elsewhere. In the shell's
  // native KeyboardPanel `yielding` mode, outside clicks pass straight
  // through the panel (only the card takes input). Escape, clicking the bar
  // segment, or switching to another bar panel still closes it.
  readonly property bool stayOpen: setting("stayOpen", false)
  // Main window tabs: 0 = system dashboard, 1 = process list. With
  // procsInMain the list lives in the main window, so there is one tab only.
  readonly property bool procsInMain: setting("procsInMain", false)
  readonly property string aiAgent: setting("aiAgent", "")
  readonly property bool ramSidePsi: setting("ramSidePsi", false)
  readonly property int mainTab: root.procsInMain ? 0 : Math.min(1, Math.max(0, setting("mainTab", 0)))
  // How often system values are read (text), and how much time the graph
  // x-axis covers. See the Other settings tab.
  readonly property int refreshRate: root.rateClamped(setting("refreshRate", 2))
  readonly property int graphRange: root.rangeClamped(setting("graphRange", 1))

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
  function noteCatalog(sensors) {
    if (!sensors || sensors.length === 0) return
    var keys = []
    for (var i = 0; i < sensors.length; i++) keys.push(sensors[i].key)
    keys.sort()
    var sig = keys.join(",")
    if (root.sensorCatalogSig !== sig) {
      root.sensorCatalogSig = sig
      root.sensorCatalog = sensors
    }
  }
  readonly property var defaultBindings: (metrics && metrics.defaults) ? metrics.defaults : ({})

  function sensorByKey(key) {
    if (!key) return null
    for (var i = 0; i < root.sensorList.length; i++)
      if (root.sensorList[i].key === key) return root.sensorList[i]
    return null
  }
  function sensorDisplay(key) { var s = root.sensorByKey(key); return s ? s.display : "—" }
  function sensorText(key) { var s = root.sensorByKey(key); return s ? s.text : "—" }
  function sensorName(key) { var s = root.sensorByKey(key); return s ? s.name : "" }
  function sensorShort(key) { var s = root.sensorByKey(key); return s ? s.short : "" }
  function sensorFrac(key) { var s = root.sensorByKey(key); return s && s.frac !== null ? s.frac : 0 }
  function sensorMax(key) { var s = root.sensorByKey(key); return s && s.max > 0 ? s.max : 0 }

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
  readonly property var enabledSensorOptions: {
    var out = []
    for (var i = 0; i < root.enabledSensors.length; i++)
      out.push({ value: root.enabledSensors[i].key, label: root.enabledSensors[i].name })
    return out
  }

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

  function defaultKeyFor(target) {
    var d = root.defaultBindings[target]
    return d ? String(d.key) : ""
  }
  function defaultNameFor(target) {
    var d = root.defaultBindings[target]
    return d ? String(d.name) : ""
  }
  function boundKey(target) {
    var key = root.windowBindings[target]
    if (key && root.sensorByKey(key)) return key
    var def = root.defaultKeyFor(target)
    if (def && root.sensorByKey(def)) return def
    return ""
  }
  function targetName(target) {
    var name = root.windowNames[target]
    return name !== undefined ? name : root.defaultNameFor(target)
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
  // Aquaero rows keep the reference widget's split: sensor name in body white,
  // value in its colour.
  function aqRowText(id, valueColor) {
    return '<font color="' + Commons.Color.foreground + '">' + root.targetLabel(id)
         + '</font><font color="' + valueColor + '">' + root.targetText(id) + '</font>'
  }
  // The Extra Sensors (Aquaero) section only makes sense when an Aquaero card
  // is actually reporting; without the hardware it would be rows of dashes,
  // so hide it on machines that lack the card.
  function aquaeroPresent() {
    var a = root.metrics ? root.metrics.aquaero : null
    if (a) {
      var lists = [a.temps, a.fans]
      for (var l = 0; l < lists.length; l++) {
        var arr = lists[l] || []
        for (var i = 0; i < arr.length; i++)
          if (arr[i] !== null && arr[i] !== undefined) return true
      }
    }
    // Also show the section when its rows are bound to other sensors
    // (motherboard headers, GPU fan) even without an Aquaero card.
    var ids = ["aq-temp-1", "aq-temp-2", "aq-temp-3", "aq-temp-4",
               "aq-fan-1", "aq-fan-2", "aq-fan-3", "aq-fan-4"]
    for (var j = 0; j < ids.length; j++)
      if (root.boundKey(ids[j]) !== "") return true
    return false
  }
  // Extra Sensors rows only make sense when the slot has a sensor bound;
  // unbound slots would otherwise render as dashes.
  function aqRowVisible(id) {
    return root.windowTargetEnabled(id) && root.boundKey(id) !== ""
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
    // An explicit agent choice shows that agent, even with a local server up.
    if (root.aiAgent !== "" && root.agentsPresent()) return "agents"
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
    if (root.windowTargetEnabled("cpu-model"))
      parts.push(root.targetName("cpu-model") || "—")
    if (root.metrics && root.metrics.cpu) {
      parts.push(root.metrics.cpu.cores + "C/" + root.metrics.cpu.threads + "T")
      parts.push(fmt(root.metrics.cpu.freq_ghz, "GHz", 2) + "/" + fmt(root.metrics.cpu.max_freq_ghz, "GHz", 2))
    }
    return parts.join(" · ")
  }
  // One-line GPU summary: model · sclk/max_sclk. Temp lives above the graphs
  // now, so it's no longer duplicated here.
  function gpuSummaryLine() {
    var parts = []
    if (root.windowTargetEnabled("gpu-model"))
      parts.push(root.targetName("gpu-model") || "—")
    if (root.metrics && root.metrics.gpu)
      parts.push(fmt(root.metrics.gpu.sclk_mhz, "MHz") + "/" + fmt(root.metrics.gpu.max_sclk_mhz, "MHz"))
    return parts.join(" · ")
  }
  // One-line VRAM summary: mclk/max_mclk · total. Temps live above the temp
  // graph now, so they're no longer duplicated here.
  function vramSummaryLine() {
    var parts = []
    if (root.metrics && root.metrics.vram) {
      if (root.windowTargetEnabled("vram-mclk"))
        parts.push(fmt(root.metrics.vram.mclk_mhz, "MHz") + "/" + fmt(root.metrics.vram.max_mclk_mhz, "MHz"))
      if (root.windowTargetEnabled("vram-used"))
        parts.push(fmt(root.metrics.vram.total_gib, "GiB", 1))
    }
    return parts.length ? parts.join(" · ") : "—"
  }
  // Label for the VRAM temp graph: mem temp and/or junction, whichever of the
  // two targets is on. Names in white, values in their line colours.
  function vramTempLabel() {
    var fg = Commons.Color.foreground
    var parts = []
    if (root.windowTargetEnabled("vram-temp")) {
      var t = root.targetText("vram-temp")
      if (t !== "" && t !== "—")
        parts.push('<font color="' + fg + '">Temp: </font><font color="' + Commons.Color.urgent + '">' + root.padVal(t) + '</font>')
    }
    if (root.windowTargetEnabled("vram-tj")) {
      var tj = root.targetText("vram-tj")
      if (tj !== "" && tj !== "—")
        parts.push('<font color="' + fg + '">Tj: </font><font color="' + root.palTjOrange + '">' + root.padVal(tj) + '</font>')
    }
    return parts.length ? parts.join(" · ") : ""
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
    if (!key || key === root.defaultKeyFor(target)) delete m[target]
    else m[target] = key
    root.persistSettings({ windowBindings: m })
  }
  function setName(target, name) {
    var m = objectFrom(root.windowNames)
    var clean = String(name || "").trim()
    if (!clean || clean === root.defaultNameFor(target)) delete m[target]
    else m[target] = clean
    root.persistSettings({ windowNames: m })
  }
  // Section titles in the main window. Only overrides are stored, so a
  // section that is never renamed keeps its built-in title.
  readonly property var sectionNames: objectFrom(setting("windowSectionNames", ({})))
  // Built-in display titles; most are just the section name itself.
  readonly property var defaultSectionTitles: ({ "Disks": "DISKS", "Extra Sensors": "EXTRA SENSORS", "RAM": "SYSTEM MEMORY", "WiFi": "WIFI", "AI": "LOCAL AI" })
  function sectionTitle(name) {
    if (name === "AI" && !root.sectionNames[name])
      return root.aiMode() === "local" ? "LOCAL AI" : "AI AGENTS"
    return root.sectionNames[name] || (root.defaultSectionTitles[name] || name)
  }
  function setSectionName(name, text) {
    var m = objectFrom(root.sectionNames)
    var clean = String(text || "").trim()
    if (!clean || clean === root.sectionTitle(name)) delete m[name]
    else m[name] = clean
    root.persistSettings({ windowSectionNames: m })
  }

  // Targets offered in the Window tab. Disk targets are appended from the
  // sampler's current disk list.
  readonly property var windowTargets: {
    var out = [
      { section: "CPU", id: "cpu-model", desc: "model · text" },
      { section: "CPU", id: "cpu-usage", desc: "usage · graph + text" },
      { section: "CPU", id: "cpu-temp", desc: "temperature · text" },
      { section: "CPU", id: "cpu-power", desc: "power · graph + text" },
      { section: "RAM", id: "ram-used", desc: "used · text + graph" },
      { section: "GPU", id: "gpu-model", desc: "model · text" },
      { section: "GPU", id: "gpu-busy", desc: "busy · graph + text" },
      { section: "GPU", id: "gpu-temp", desc: "temperature · text" },
      { section: "GPU", id: "gpu-power", desc: "power · graph + text" },
      { section: "GPU", id: "aq-fan-4", desc: "fan · text + graph" },
      { section: "VRAM", id: "vram-mclk", desc: "memory clock · text" },
      { section: "VRAM", id: "vram-temp", desc: "temperature · text" },
      { section: "VRAM", id: "vram-tj", desc: "junction temp · text + graph" },
      { section: "VRAM", id: "vram-used", desc: "used · text + graph" },
      { section: "Extra Sensors", id: "aq-temp-1", desc: "text + graph" },
      { section: "Extra Sensors", id: "aq-temp-2", desc: "text + graph" },
      { section: "Extra Sensors", id: "aq-temp-3", desc: "text + graph" },
      { section: "Extra Sensors", id: "aq-temp-4", desc: "text + graph" },
      { section: "Extra Sensors", id: "aq-fan-1", desc: "text + graph" },
      { section: "Extra Sensors", id: "aq-fan-2", desc: "text + graph" },
      { section: "Extra Sensors", id: "aq-fan-3", desc: "text + graph" },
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
    var v = root.barSensors.slice()
    var i = v.indexOf(key)
    if (i < 0) return
    var j = i + delta
    if (j < 0 || j >= v.length) return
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

  // Usage-zone colour shared by the RAM/VRAM/disk bars and their used-space
  // text: green below 75%, orange 75-90%, red from 90%.
  function levelColor(frac) {
    return frac >= 0.9 ? Commons.Color.urgent
      : (frac >= 0.75 ? palDiskBar : palVramBar)
  }

  // Swap usage fraction (0 when the machine has no swap).
  function swapFrac() {
    return (metrics && metrics.ram && metrics.ram.swap_total_gib > 0)
      ? metrics.ram.swap_used_gib / metrics.ram.swap_total_gib : 0
  }
  function ramTempPresent() {
    var r = root.metrics ? root.metrics.ram : null
    return !!(r && r.ram_temp_c !== null && r.ram_temp_c !== undefined)
  }
  function ramPsiPresent() {
    var r = root.metrics ? root.metrics.ram : null
    return !!(r && r.psi_some !== null && r.psi_some !== undefined)
  }
  function showRamPsi() {
    if (!root.ramPsiPresent()) return false
    if (!root.ramTempPresent()) return true
    return root.ramSidePsi
  }

  // ---- Process list (PROCESSES tab) --------------------------------------
  // Sort key for the table header; clicking a column toggles direction.
  readonly property var aiInfo: (root.metrics && root.metrics.ai) ? root.metrics.ai : null
  // Height of the system tab's content: header + tab buttons + all six
  // sections (each with its 12px bottom margin), plus the 14px column gap
  // after each visible child. Each part's implicitHeight stays valid even
  // while hidden; the process and Aquaero sections are only counted when
  // they are actually shown, so the window never reserves space for a
  // hidden section.
  readonly property real tabBaseHeight: {
    var h = headerRow.implicitHeight + Style.space(14)
          + tabRow.implicitHeight + Style.space(14)
          + Math.max(cpuSec.implicitHeight, ramSec.implicitHeight) + Style.space(12) + Style.space(14)
          + Math.max(gpuSec.implicitHeight, vramSec.implicitHeight) + Style.space(12) + Style.space(14)
    if (root.procsInMain) h += procSec.implicitHeight + Style.space(14)
    if (root.aquaeroPresent()) h += extraSec.implicitHeight + Style.space(12) + Style.space(14)
    h += disksSec.implicitHeight + Style.space(12) + Style.space(14)
    // WiFi and AI sit side by side: the row takes the taller of the visible
    // ones, and only exists when at least one is shown.
    var wifiVis = root.windowSectionEnabled("WiFi")
    var aiVis = root.windowSectionEnabled("AI") && root.aiPresent()
    if (wifiVis || aiVis) {
      var rowH = (wifiVis && aiVis) ? Math.max(wifiSec.implicitHeight, aiSec.implicitHeight)
                 : (aiVis ? aiSec.implicitHeight : wifiSec.implicitHeight)
      h += rowH + Style.space(12)
    }
    return h
  }

  property string procSortKey: "cpu_pct"
  property bool procSortDesc: true
  function procSort() {
    if (!root.metrics || !root.metrics.procs) return []
    var rows = root.metrics.procs.slice()
    var key = root.procSortKey, desc = root.procSortDesc
    rows.sort(function(a, b) {
      var x = (a[key] === undefined || a[key] === null) ? -1 : a[key]
      var y = (b[key] === undefined || b[key] === null) ? -1 : b[key]
      return desc ? (y > x ? 1 : (y < x ? -1 : 0)) : (x > y ? 1 : (x < y ? -1 : 0))
    })
    return rows.slice(0, 100)
  }
  function procHeaderClick(key) {
    if (root.procSortKey === key) root.procSortDesc = !root.procSortDesc
    else { root.procSortKey = key; root.procSortDesc = true }
    refreshProcRows()
  }
  // Rows for the process table: sorted once per sample (or per sort click)
  // and shared by every column Repeater. One stable array means the row
  // delegates are only rebuilt when the data actually changes, instead of
  // eight sorts + eight fresh arrays per tick.
  property var procRows: []
  function refreshProcRows() {
    root.procRows = root.procSort()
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
  // Tab cycles the two main tabs (the key catcher's tabRequested target).
  function switchPanel(direction) {
    if (root.procsInMain) return
    root.persistSettings({ mainTab: root.mainTab === 0 ? 1 : 0 })
  }
  // Fallback table width for small screens (the outer flicker scrolls
  // horizontally when the window is narrower than this). At normal size the
  // table is flexible instead: fixed columns PID 36, Program 175, User 48,
  // CPU 50, Mem 48, GPU 42, VRAM 40 plus seven 12px gaps, and Command takes
  // the rest so the table ends exactly 4px short of the section's right edge.
  readonly property real procTableWidth: 743
  // Capped height of the process list when embedded in the main window
  // (procsInMain); the table scrolls inside it (procScroll).
  readonly property real procListHeight: 300
  property var metrics: null                     // latest CLI JSON document
  property var hist: ({})                        // key -> number[] ring buffer
  property var heldMax: ({})                     // key -> remembered graph peak (range hold)

  // Palette is hardcoded so the plugin renders identically on any machine
  // (portability requirement — no external config parsing).
  readonly property color palCpuTitle:   "#7aa2f7"
  readonly property color palCpuPct:     "#9ece6a"
  readonly property color palCpuPower:   "#e0af68"
  readonly property color palRamTitle:   "#bb9af7"
  readonly property color palGpuTitle:   "#9ece6a"
  readonly property color palGpuPct:     "#9ece6a"
  readonly property color palGpuPower:   "#e0af68"
  readonly property color palVramTitle:  "#9ece6a"
  readonly property color palVramBar:    "#9ece6a"
  // Junction-temp overlay line on the VRAM graph (Tokyo Night orange).
  readonly property color palTjOrange:   "#ff9e64"
  // Line colour for load graphs (CPU, per-core, RAM); GPU/VRAM use their green tokens.
  readonly property color palLoadGraph:  "#9ece6a"
  readonly property color palAqTitle:    "#bb9af7"
  readonly property color palAqTemp:     "#7dcfff"
  readonly property color palAqFan:      "#9ece6a"
  readonly property color palDiskTitle:  "#a9b1d6"
  readonly property color palDiskBar:    "#e0af68"
  // Between Commons.Color.muted (#707880, too dark on the tinted card) and foreground.
  readonly property color secondaryText:   "#8e95ab"
  readonly property color palDiskRead:   "#7aa2f7"
  readonly property color palDiskWrite:  "#f7768e"
  readonly property color palWifiTitle:  "#449dab"
  readonly property color palWifiDown:   "#bb9af7"  // same purple as RAM text
  readonly property color palWifiUp:     "#449dab"
  readonly property color palWifiBarLit: "#449dab"
  readonly property color palWifiBarOff: "#414868"
  readonly property color palAiTitle:    "#e5c07b"
  readonly property color palAiValue:    "#e5c07b"
  readonly property color palRule:       "#2f3549"
  readonly property color palGraphBg:    "#24283b"
  readonly property color palWifiGraphBg: "#1f2f33"
  property string errorText: ""
  // Samples and graph points run on independent timers: every completed
  // sample bumps sampleSeq, the graph timer pushes to hist only when a new
  // sample is available (so the graph never advances faster than the data).
  property int sampleSeq: 0
  property int lastGraphSeq: -1
  property var latestSensors: []

  // Settings popup (cog in the bar) — separate from the dashboard panel.
  property bool settingsOpen: false
  function openSettings() { settingsOpen = true }
  function closeSettings() { settingsOpen = false }

  readonly property real graphH: Style.space(30)
  // Section graphs (CPU/GPU/VRAM/AQUAERO) are taller so the CPU graphs reach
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

  function sampleNow() {
    if (sampleProc.running) return
    errorText = ""
    sampleProc.command = [cliPath]
    sampleProc.running = true
  }

  // Rebuild the whole history object so QML bindings on hist[...] re-evaluate.
  function applySample(text) {
    var doc = null
    try { doc = JSON.parse(text) } catch (e) { return }
    if (!doc || !doc.cpu || !doc.ram || !doc.gpu || !doc.vram ||
        !doc.disks || !doc.aquaero || !doc.wifi || !doc.header) return
    metrics = doc
    root.noteCatalog(doc.sensors)
    latestSensors = doc.sensors || []
    refreshProcRows()
    refreshDiskRows()
    sampleSeq++
  }

  // Push one graph point per new sample (called by the graph timer). Each key
  // stores every graphStride(key)-th sample so its buffer covers the full
  // x-axis at one point per pixel column of its canvas.
  function pushGraphPoints() {
    if (sampleSeq === lastGraphSeq) return
    lastGraphSeq = sampleSeq
    var h = {}
    for (var k in hist) h[k] = hist[k].slice()
    for (var i = 0; i < latestSensors.length; i++) {
      var key = latestSensors[i].key
      var st = root.graphStride(key)
      if (st <= 1 || sampleSeq % st === 0)
        pushHist(h, key, latestSensors[i].value)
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
    // RAM DIMM temperature: rides the ram row (not a catalog sensor).
    var rt = root.metrics && root.metrics.ram ? root.metrics.ram.ram_temp_c : null
    if (rt !== null && rt !== undefined) {
      var rst = root.graphStride("ram.temp")
      if (rst <= 1 || sampleSeq % rst === 0)
        pushHist(h, "ram.temp", rt)
    }
    hist = h
  }

  // Number of physical cores with a per-core reading (0 until the second tick).
  function coreCount() {
    return (root.metrics && root.metrics.cpu && root.metrics.cpu.core_pct)
      ? root.metrics.cpu.core_pct.length : 0
  }
  function coreVisible(i) {
    return root.windowSectionEnabled("CPU") && root.windowTargetEnabled("cpu-usage")
      && root.coreCount() > i
  }

  function coreFrac(i) {
    var cp = root.metrics && root.metrics.cpu ? root.metrics.cpu.core_pct : null
    return (cp && i < cp.length && cp[i] !== null) ? cp[i] / 100 : 0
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

  function paintGraph(canvas, key, extraKey, extraKey2) {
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
    // fixedScale: plot the main series on exactly 0-maxValue (no headroom, no
    // hold) so it lines up with the fixed 0-100 °C overlay scale.
    var posMax = canvas.fixedScale && canvas.maxValue > 0
      ? canvas.maxValue
      : scaleMax(pts, Math.max(canvas.maxValue || 0,
          (root.heldMax[key + "-pos"] = holdMax(pts, root.heldMax[key + "-pos"] || 0))))
    var negMax = twoWay
      ? scaleMax(negPts, (root.heldMax[key + "-neg"] = holdMax(negPts, root.heldMax[key + "-neg"] || 0)))
      : 0

    function series(arr, max, color, up, base, noFill) {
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
        var f = max > 0 ? Math.min(1, arr[k] / max) : 0
        var y = up ? base - f * span : base + f * span
        if (k === 0) { x0 = Math.min(x, xLead); if (xLead < x) { ctx.moveTo(xLead, y); ctx.lineTo(x, y) } else ctx.moveTo(x, y) }
        else ctx.lineTo(x, y)
        x1 = x
      }
      ctx.strokeStyle = Util.alpha(color, 1)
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
    series(pts, posMax, canvas.lineColor, true, posBase)
    if (twoWay) series(negPts, negMax, canvas.negLineColor || canvas.lineColor, false, negBase)
    // Optional overlay (e.g. power on a load graph): scaled to canvas.overlayMax,
    // which defaults to the fixed 0-100 °C axis so temperature reads the same on
    // every graph even when the main series is in GiB rather than percent.
    // Drawn on top, no fill.
    var ov = canvas.overlayPts || []
    if (ov.length > 1) series(ov, canvas.overlayMax || 100, canvas.overlayColor || Commons.Color.urgent, true, posBase, true)
    // Second overlay (e.g. junction temp on the VRAM graph).
    var ov2 = canvas.overlay2Pts || []
    if (ov2.length > 1) series(ov2, canvas.overlay2Max || 100, canvas.overlay2Color || Commons.Color.urgent, true, posBase, true)
  }

  // ---- Sampling ----------------------------------------------------------
  Process {
    id: sampleProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applySample(text)
    }
    onExited: function(exitCode) {
      if (exitCode !== 0) root.errorText = "Sampler failed (exit " + exitCode + ")"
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

  property string settingsOp: ""

  function saveSettingsBackup() {
    if (settingsProc.running || !cliPath) return
    var entry = {}
    for (var k in root.settings) entry[k] = root.settings[k]
    settingsOp = "save"
    settingsProc.command = [cliPath, "settings-save", JSON.stringify(entry)]
    settingsProc.running = true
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
    var restore = {}
    for (var k2 in doc) restore[k2] = doc[k2]
    root.persistSettings(restore)
  }

  Component.onCompleted: root.restoreSettingsFromBackup()

  Timer {
    interval: root.refreshRate * 1000
    repeat: true
    triggeredOnStart: true
    // Keep sampling while the panel is open (graphs) or the bar shows a live
    // value; otherwise idle so icon mode costs nothing.
    running: root.opened || root.barMode === "Value"
    onTriggered: root.sampleNow()
  }

  Timer {
    // Points are added at the main refresh rate; graphRange only sets how
    // many of them the x-axis keeps.
    interval: root.refreshRate * 1000
    repeat: true
    triggeredOnStart: true
    running: root.opened || root.barMode === "Value"
    onTriggered: root.pushGraphPoints()
  }

  onOpenedChanged: {
    if (opened) { errorText = ""; sampleNow() }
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
      visible: root.barMode !== "Value" || root.activeBarSensors.length === 0
      bar: root.bar
      // nf-md-memory (U+F035B), a CPU chip
      text: "󰍛"
      tooltipText: "Omasysinfo — system monitor"
      onPressed: function(b) {
        if (b === Qt.RightButton) root.sampleNow()
        else root.toggle()
      }
    }

    Repeater {
      model: root.barMode === "Value" ? root.activeBarSensors : []
      delegate: WidgetButton {
        id: segment
        bar: root.bar
        keepSpace: true
        text: root.metrics
          ? (root.barLabels ? root.barName(modelData) + " " : "")
            + root.sensorDisplay(modelData)
          : ""
        tooltipText: root.sensorName(modelData) + (root.metrics
          ? ": " + root.sensorText(modelData)
          : "")
        onPressed: function(b) {
          if (b === Qt.RightButton) root.sampleNow()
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
    x: barRow.width / 2 + panel.contentWidth / 2 + settingsPanel.gap
       + settingsPanel.contentWidth / 2
  }

  // One-shot /bin/kill for the process table's t/K keys and right-click
  // menu; it exits in milliseconds, so one shared instance is enough.
  Process {
    id: killProc
    onExited: function(code) {
      if (code !== 0) root.procStatus = "Could not signal the process"
      else root.procStatusTimer.restart()
    }
  }
  Timer {
    id: procStatusTimer
    interval: 3000
    onTriggered: root.procStatus = ""
  }
  Controls.Menu {
    id: procMenu
    x: 0; y: 0
    Controls.MenuItem {
      text: "Terminate (t)"
      onTriggered: root.procKillRow(root.procSelected, "TERM", "SIGTERM")
    }
    Controls.MenuItem {
      text: "Kill (K)"
      onTriggered: root.procKillRow(root.procSelected, "KILL", "SIGKILL")
    }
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
    // process and Aquaero sections count only when shown) so the bottom
    // padding matches the top; the process list scrolls inside itself.
    contentHeight: panel.fittedContentHeight(root.tabBaseHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onCloseRequested: {
        // Escape is an intentional close, so stay-open mode must not undo it.
        root.closingIntentionally = true
        root.close()
        Qt.callLater(function() { root.closingIntentionally = false })
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onMoveRequested: function(dx, dy) {
        if (procSec.visible && dy !== 0) root.procMove(dy)
      }
      onDeleteRequested: {
        if (procSec.visible) root.procKillRow(root.procSelected, "TERM", "SIGTERM")
      }
      onTextKey: function(t, mods) {
        if (!procSec.visible) return
        if (t === "t") root.procKillRow(root.procSelected, "TERM", "SIGTERM")
        else if (t === "K") root.procKillRow(root.procSelected, "KILL", "SIGKILL")
      }

      Flickable {
        id: flicker
        anchors.fill: parent
        contentHeight: column.implicitHeight
        // The process table is wider than the window only on small screens;
        // normally it fits. Long cell text scrolls per-column instead (each
        // clipped column has its own mini scrollbar along the top).
        contentWidth: Math.max(width, (root.mainTab === 1 || root.procsInMain) ? root.procTableWidth : 0)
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
            width: parent.width
            visible: root.errorText !== "" || (root.metrics === null && root.opened)
            text: root.errorText !== "" ? root.errorText : "Sampling…"
            color: root.errorText !== "" ? Commons.Color.urgent : Commons.Color.muted
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
          }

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
                  color: "#f07746"
                  font.family: root.bar.fontFamily
                  // Size 18 for the logo, 20 for the title.
                  font.pixelSize: 18
                }
                Text {
                  id: omarchyTitle
                  textFormat: Text.PlainText
                  text: "OMARCHY"
                  color: "#f07746"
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
                  color: "#f07746"
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
              }
              Text {
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: parent.width
                text: "Arch Linux · " + ((root.metrics && root.metrics.header) ? root.metrics.header.kernel : "")
                     + ((root.metrics && root.metrics.uptime) ? " · up " + root.metrics.uptime : "")
                color: Commons.Color.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }

            ToggleSwitch {
              id: stayToggle
              anchors.verticalCenter: parent.verticalCenter
              trackHeight: 11
              checked: root.stayOpen
              onToggled: root.persistSettings({ stayOpen: !root.stayOpen })
            }
            Text {
              id: stayLabel
              textFormat: Text.PlainText
              anchors.verticalCenter: parent.verticalCenter
              text: "Always show"
              color: Commons.Color.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Button {
              id: settingsButton
              anchors.verticalCenter: parent.verticalCenter
              // nf-md-cog (U+F0493), a gear
              iconText: "󰒓"
              fontFamily: root.bar.fontFamily
              tooltipText: "Omasysinfo settings"
              onClicked: if (root.settingsOpen) root.closeSettings()
                          else root.openSettings()
            }
          }

          // ---------- Main tabs ----------
          Row {
            id: tabRow
            visible: !root.procsInMain
            spacing: Style.space(8)
            Repeater {
              model: ["SYSTEM", "PROCESSES"]
              delegate: Button {
                text: modelData
                selected: index === root.mainTab
                onClicked: root.persistSettings({ mainTab: index })
              }
            }
          }

          // ---------- CPU + SYSTEM MEMORY (side by side) ----------
          Row {
            id: cpuRamRow
            visible: root.mainTab === 0 && (root.windowSectionEnabled("CPU") || root.windowSectionEnabled("RAM"))
            width: parent.width
            spacing: Style.space(14)

            // ---------- CPU ----------
            Rectangle {
              visible: root.mainTab === 0 && root.windowSectionEnabled("CPU")
              // Half width next to SYSTEM MEMORY; full width if it's disabled.
              width: (root.windowSectionEnabled("CPU") && root.windowSectionEnabled("RAM")) ? (parent.width - Style.space(14)) / 2 : parent.width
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
                  color: Commons.Color.accent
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
                text: root.cpuSummaryLine()
                color: Commons.Color.foreground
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
                    visible: root.windowTargetEnabled("cpu-usage")
                    text: '<font color="' + Commons.Color.foreground + '">' + root.targetLabel("cpu-usage") + '</font><font color="' + root.palCpuPct + '">' + root.padVal(root.targetText("cpu-usage")) + '</font>'
                    color: root.palCpuPct
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.RichText
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.windowTargetEnabled("cpu-power")
                    text: '<font color="' + Commons.Color.foreground + '">' + root.targetLabel("cpu-power") + '</font><font color="' + root.palCpuPower + '">' + root.padVal(root.targetText("cpu-power")) + '</font>'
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
                    visible: root.windowTargetEnabled("cpu-temp")
                    text: '<font color="' + Commons.Color.foreground + '">Temp: </font><font color="' + Commons.Color.urgent + '">' + root.padVal(root.targetText("cpu-temp")) + '</font>'
                    color: Commons.Color.foreground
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
                  visible: root.windowTargetEnabled("cpu-usage")
                  width: (parent.width - Style.space(8)) / 2
                  height: root.sectionGraphH
                  renderStrategy: Canvas.Cooperative
                  property var pts: root.hist[root.boundKey("cpu-usage")] || []
                  property real maxValue: root.targetMax("cpu-usage")
                  property color lineColor: root.palLoadGraph
                  // Power overlay: amber line on its own held-max scale.
                  property var overlayPts: root.windowTargetEnabled("cpu-power")
                    ? (root.hist[root.boundKey("cpu-power")] || []) : []
                  property real overlayMax: root.targetMax("cpu-power")
                  property color overlayColor: root.palCpuPower
                  onPtsChanged: requestPaint()
                  onOverlayPtsChanged: requestPaint()
                  onPaint: root.paintGraph(gCpuUsage, root.boundKey("cpu-usage"), root.boundKey("cpu-power"))
                }
                Canvas {
                  id: gCpuTemp
                  visible: root.windowTargetEnabled("cpu-temp")
                  width: (parent.width - Style.space(8)) / 2
                  height: root.sectionGraphH
                  renderStrategy: Canvas.Cooperative
                  property var pts: root.hist[root.boundKey("cpu-temp")] || []
                  property real maxValue: 100
                  property bool fixedScale: true
                  property color lineColor: Commons.Color.urgent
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
                    color: root.levelColor(root.coreFrac(0))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore0, "cpu.core0")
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
                    color: root.levelColor(root.coreFrac(1))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore1, "cpu.core1")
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
                    color: root.levelColor(root.coreFrac(2))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore2, "cpu.core2")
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
                    color: root.levelColor(root.coreFrac(3))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore3, "cpu.core3")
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
                    color: root.levelColor(root.coreFrac(4))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore4, "cpu.core4")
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
                    color: root.levelColor(root.coreFrac(5))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore5, "cpu.core5")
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
                    color: root.levelColor(root.coreFrac(6))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore6, "cpu.core6")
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
                    color: root.levelColor(root.coreFrac(7))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore7, "cpu.core7")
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
                    color: root.levelColor(root.coreFrac(8))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore8, "cpu.core8")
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
                    color: root.levelColor(root.coreFrac(9))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore9, "cpu.core9")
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
                    color: root.levelColor(root.coreFrac(10))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore10, "cpu.core10")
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
                    color: root.levelColor(root.coreFrac(11))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore11, "cpu.core11")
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
                    color: root.levelColor(root.coreFrac(12))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore12, "cpu.core12")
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
                    color: root.levelColor(root.coreFrac(13))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore13, "cpu.core13")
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
                    color: root.levelColor(root.coreFrac(14))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore14, "cpu.core14")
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
                    color: root.levelColor(root.coreFrac(15))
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
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gCore15, "cpu.core15")
                  }
                }
              }
              }
            }
            }
            }

            // ---------- RAM ----------
            Rectangle {
              visible: root.mainTab === 0 && root.windowSectionEnabled("RAM")
              // Half width next to CPU; full width if it's disabled.
              width: (root.windowSectionEnabled("CPU") && root.windowSectionEnabled("RAM")) ? (parent.width - Style.space(14)) / 2 : parent.width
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
                  color: root.palRamTitle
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
                    color: root.levelColor(root.targetFrac("ram-used"))
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    id: ramSpec
                    textFormat: Text.PlainText
                    text: (root.metrics && root.metrics.ram)
                      ? root.metrics.ram.spec
                      : "—"
                    color: Commons.Color.foreground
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
                  width: (root.ramTempPresent() || root.ramPsiPresent())
                    ? (parent.width - Style.space(8)) / 2 : parent.width
                  spacing: root.textGraphGap
                  Text {
                    visible: root.windowTargetEnabled("ram-used")
                    width: parent.width
                    textFormat: Text.RichText
                    text: (root.metrics && root.metrics.ram)
                      ? '<font color="' + Commons.Color.foreground + '">' + root.targetLabel("ram-used") + '</font><font color="' + root.levelColor(root.targetFrac("ram-used")) + '">' + root.padVal(Math.round(root.targetFrac("ram-used") * 100) + "%") + '</font>'
                      : "—"
                    color: Commons.Color.foreground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  // RAM usage over time — same graph system as the CPU column.
                  Canvas {
                    id: gRamUsed
                    visible: root.windowTargetEnabled("ram-used")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("ram-used")] || []
                    property real maxValue: root.targetMax("ram-used")
                    property color lineColor: root.palLoadGraph
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gRamUsed, root.boundKey("ram-used"))
                  }
                }
                Column {
                  visible: root.ramTempPresent() && !root.showRamPsi()
                  width: (parent.width - Style.space(8)) / 2
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    textFormat: Text.RichText
                    text: (root.metrics && root.metrics.ram)
                      ? '<font color="' + Commons.Color.foreground + '">Temp: </font><font color="' + Commons.Color.urgent + '">' + root.padVal(root.metrics.ram.ram_temp_c + "°C") + '</font>'
                      : ""
                    color: Commons.Color.foreground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  // DIMM temperature over time on a fixed 0-100 °C scale.
                  Canvas {
                    id: gRamTemp
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["ram.temp"] || []
                    property real maxValue: 100
                    property bool fixedScale: true
                    property color lineColor: Commons.Color.urgent
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gRamTemp, "ram.temp")
                  }
                }
                Column {
                  visible: root.showRamPsi()
                  width: (parent.width - Style.space(8)) / 2
                  spacing: root.textGraphGap
                  Text {
                    width: parent.width
                    textFormat: Text.RichText
                    text: (root.metrics && root.metrics.ram)
                      ? '<font color="' + Commons.Color.foreground + '">PSI: </font><font color="' + root.palCpuPower + '">' + root.padVal(Number(root.metrics.ram.psi_some).toFixed(1) + "%") + '</font>'
                      : ""
                    color: Commons.Color.foreground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gRamPsi
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist["ram.psi"] || []
                    property real maxValue: 0
                    property color lineColor: root.palCpuPower
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gRamPsi, "ram.psi")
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
                  color: root.levelColor(root.swapFrac())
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
                    color: root.levelColor(root.swapFrac())
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  UsageBar {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(0, parent.width - 104 - Style.space(16))
                    height: Style.space(6)
                    radius: Style.space(3)
                    value: root.swapFrac()
                    startColor: root.palVramBar
                    midColor: root.palDiskBar
                    endColor: Commons.Color.urgent
                    trackColor: Style.hoverFillFor(Commons.Color.foreground, Commons.Color.accent)
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52
                    horizontalAlignment: Text.AlignRight
                    text: (root.metrics && root.metrics.ram) ? fmt(root.metrics.ram.swap_total_gib, "GiB", 1) : "—"
                    color: Commons.Color.foreground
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
            visible: root.mainTab === 0 && (root.windowSectionEnabled("GPU") || root.windowSectionEnabled("VRAM"))
            width: parent.width
            spacing: Style.space(14)

            // ---------- GPU ----------
            Rectangle {
              visible: root.mainTab === 0 && root.windowSectionEnabled("GPU")
              // Half width next to VRAM; full width if it's disabled.
              width: (root.windowSectionEnabled("GPU") && root.windowSectionEnabled("VRAM")) ? (parent.width - Style.space(14)) / 2 : parent.width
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
                    color: root.palGpuTitle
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
                  visible: root.windowSectionEnabled("GPU")
                  textFormat: Text.PlainText
                  elide: Text.ElideRight
                  width: parent.width
                  text: root.gpuSummaryLine()
                  color: Commons.Color.foreground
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
                      visible: root.windowTargetEnabled("gpu-busy")
                      text: '<font color="' + Commons.Color.foreground + '">' + root.targetLabel("gpu-busy") + '</font><font color="' + root.palGpuPct + '">' + root.padVal(root.targetText("gpu-busy")) + '</font>'
                      color: root.palGpuPct
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.body
                    }
                    Text {
                      textFormat: Text.RichText
                      anchors.verticalCenter: parent.verticalCenter
                      visible: root.windowTargetEnabled("gpu-power")
                      text: '<font color="' + Commons.Color.foreground + '">' + root.targetLabel("gpu-power") + '</font><font color="' + root.palGpuPower + '">' + root.padVal(root.targetText("gpu-power")) + '</font>'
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
                      visible: root.windowTargetEnabled("gpu-temp")
                      text: '<font color="' + Commons.Color.foreground + '">Temp: </font><font color="' + Commons.Color.urgent + '">' + root.padVal(root.targetText("gpu-temp")) + '</font>'
                      color: Commons.Color.foreground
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
                    visible: root.windowTargetEnabled("gpu-busy")
                    width: (parent.width - Style.space(8)) / 2
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("gpu-busy")] || []
                    property real maxValue: root.targetMax("gpu-busy")
                    property color lineColor: root.palGpuPct
                    // Power overlay: amber line on its own held-max scale.
                    property var overlayPts: root.windowTargetEnabled("gpu-power")
                      ? (root.hist[root.boundKey("gpu-power")] || []) : []
                    property real overlayMax: root.targetMax("gpu-power")
                    property color overlayColor: root.palGpuPower
                    onPtsChanged: requestPaint()
                    onOverlayPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gGpuBusy, root.boundKey("gpu-busy"), root.boundKey("gpu-power"))
                  }
                  Canvas {
                    id: gGpuTemp
                    visible: root.windowTargetEnabled("gpu-temp")
                    width: (parent.width - Style.space(8)) / 2
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("gpu-temp")] || []
                    property real maxValue: 100
                    property bool fixedScale: true
                    property color lineColor: Commons.Color.urgent
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gGpuTemp, root.boundKey("gpu-temp"))
                  }
                }
                }
              }
            }

            // ---------- VRAM ----------
            Rectangle {
              visible: root.mainTab === 0 && root.windowSectionEnabled("VRAM")
              // Half width next to GPU; full width if it's disabled.
              width: (root.windowSectionEnabled("GPU") && root.windowSectionEnabled("VRAM")) ? (parent.width - Style.space(14)) / 2 : parent.width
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
                  color: root.palVramTitle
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
                visible: root.metrics && root.metrics.vram
                text: root.vramSummaryLine()
                color: Commons.Color.foreground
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
                    visible: root.windowSectionEnabled("VRAM") && root.windowTargetEnabled("vram-used")
                    width: parent.width
                    y: -1
                    textFormat: Text.RichText
                    text: (root.metrics && root.metrics.vram && root.metrics.vram.total_gib)
                      ? '<font color="' + Commons.Color.foreground + '">' + root.targetLabel("vram-used") + '</font><font color="' + root.levelColor(root.targetFrac("vram-used")) + '">' + root.padVal(Math.round(root.metrics.vram.used_gib / root.metrics.vram.total_gib * 100) + "%") + '</font>'
                      : "—"
                    color: Commons.Color.foreground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  // Usage over time — same graph system as the CPU/GPU columns.
                  Canvas {
                    id: gVramUsed
                    visible: root.windowSectionEnabled("VRAM") && root.windowTargetEnabled("vram-used")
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
                  visible: root.windowSectionEnabled("VRAM")
                    && (root.windowTargetEnabled("vram-temp") || root.windowTargetEnabled("vram-tj"))
                  width: (parent.width - Style.space(8)) / 2
                  spacing: root.textGraphGap
                  Text {
                    visible: root.vramTempLabel() !== ""
                    width: parent.width
                    textFormat: Text.RichText
                    text: root.vramTempLabel()
                    color: Commons.Color.foreground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  // Mem temp (red) and junction (orange) on a fixed 0-100 °C scale.
                  Canvas {
                    id: gVramTemp
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.windowTargetEnabled("vram-temp")
                      ? (root.hist[root.boundKey("vram-temp")] || []) : []
                    property real maxValue: 100
                    property bool fixedScale: true
                    property color lineColor: Commons.Color.urgent
                    property var overlay2Pts: root.windowTargetEnabled("vram-tj")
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
          // Column widths mirror the reference proc panel; the table is wider
          // than the window, so flicker scrolls it horizontally.
          Rectangle {
            id: procSec
            visible: root.mainTab === 1 || root.procsInMain
            width: parent.width
            color: "transparent"
            implicitHeight: procSecCol.implicitHeight + Style.space(12)
            Column {
              id: procSecCol
              anchors.fill: parent
              anchors.margins: Style.space(6)
              spacing: Style.space(6)

            Row {
              spacing: Style.space(4)
              Text {
                id: procTitleText
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "PROCESSES"
                color: root.palAqTitle
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.subtitle
                font.bold: true
              }
              // Transient kill feedback ("Sending SIGTERM to 1234…"), shown
              // for a few seconds after t/K/Delete or the right-click menu.
              Text {
                id: procStatusText
                textFormat: Text.PlainText
                visible: root.procStatus !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.procStatus
                color: Commons.Color.muted
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
              }
              // Section rule: a line from after the title to the right edge.
              Rectangle {
                width: Math.max(0, parent.width - procTitleText.implicitWidth
                       - (procStatusText.visible ? procStatusText.implicitWidth + Style.space(4) : 0)
                       - Style.space(8))
                height: 2
                anchors.verticalCenter: parent.verticalCenter
                color: root.palRule
              }
            }

            // The table is column-based: every column is one block (header on
            // top, all rows below), so Program/Command/User can each scroll
            // horizontally as a whole — click-drag anywhere in the column or
            // use its mini scrollbar along the top. In the main window the
            // list is capped at procListHeight and scrolls inside this box,
            // keeping the sections below it reachable without page scrolling.
            Flickable {
              id: procScroll
              // 4px of breathing room on each side of the table; the Command
              // column is flexible so the right gap stays exactly 4px.
              x: Style.space(4)
              width: parent.width - Style.space(8)
              height: root.procsInMain
                ? Math.min(root.procListHeight, procTable.implicitHeight)
                : procTable.implicitHeight
              contentHeight: procTable.implicitHeight
              clip: true
              boundsBehavior: Flickable.StopAtBounds
              Controls.ScrollBar.vertical: Controls.ScrollBar {
                policy: Controls.ScrollBar.AsNeeded
              }

              Row {
                id: procTable
                spacing: Style.space(12)
                width: parent.width

              // ---- PID ----
              Column {
                width: 36
                spacing: Style.space(8)
                Text {
                  id: pidHeader
                  textFormat: Text.PlainText
                  width: parent.width
                  text: "PID" + (root.procSortKey === "pid"
                        ? (root.procSortDesc ? " ▾" : " ▴") : "")
                  color: root.palAqTemp
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.procHeaderClick("pid")
                  }
                }
                Column {
                  width: parent.width
                  spacing: Style.space(6)
                  Repeater {
                    model: root.procRows
                    delegate: Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      height: Style.space(16)
                      text: modelData.pid
                      color: Commons.Color.foreground
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }
              }

              // ---- Program (scrolls as a column) ----
              Column {
                width: 175
                spacing: Style.space(8)
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  text: "Program" + (root.procSortKey === "name"
                        ? (root.procSortDesc ? " ▾" : " ▴") : "")
                  color: root.palAqTemp
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.procHeaderClick("name")
                  }
                }
                Item {
                  width: parent.width
                  height: progCol.implicitHeight
                  // Hover detector: sits below the Flickable (z-order) so it
                  // never blocks column dragging; QML hover tracking is not
                  // exclusive, so it still sees the pointer over the Flickable.
                  MouseArea {
                    id: progHover
                    y: -8
                    width: parent.width
                    height: parent.height + 8
                    hoverEnabled: true
                  }
                  Flickable {
                    id: progScroll
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    interactive: contentWidth > width
                    contentWidth: progCol.implicitWidth

                    Column {
                      id: progCol
                      spacing: Style.space(6)
                      Repeater {
                        model: root.procRows
                        delegate: Text {
                          textFormat: Text.PlainText
                          height: Style.space(16)
                          text: modelData.name
                          color: Commons.Color.foreground
                          font.family: root.bar.fontFamily
                          font.pixelSize: Style.font.bodySmall
                        }
                      }
                    }
                  }

                  // Mini scrollbar along the top of the column, shown while
                  // hovering the column (or dragging the handle). Sibling of
                  // the Flickable — children would scroll with the content.
                  Item {
                    id: progBar
                    x: 0
                    // Sits in the 8px gap between the header and the first row,
                    // so it never covers text.
                    y: -8
                    width: parent.width
                    height: 8
                    visible: (progHover.containsMouse || progBarMa.pressed)
                             && progScroll.contentWidth > progScroll.width
                    Rectangle {
                      anchors.fill: parent
                      radius: 4
                      color: "#3b4261"
                    }
                    Rectangle {
                      id: progHandle
                      width: Math.max(24, parent.width * progScroll.width / progScroll.contentWidth)
                      height: parent.height
                      radius: 4
                      x: (parent.width - width) * (progScroll.contentX
                           / Math.max(1, progScroll.contentWidth - progScroll.width))
                      color: "#565f89"
                    }
                    MouseArea {
                      id: progBarMa
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      property real grabX: 0
                      property real grabPos: 0
                      onPressed: {
                        // Clicking the track jumps the handle to the cursor.
                        var span = progBar.width - progHandle.width
                        if (mouse.x < progHandle.x || mouse.x > progHandle.x + progHandle.width) {
                          var frac = span > 0 ? (mouse.x - progHandle.width / 2) / span : 0
                          progScroll.contentX = Math.min(
                            progScroll.contentWidth - progScroll.width,
                            Math.max(0, frac * (progScroll.contentWidth - progScroll.width)))
                        }
                        grabX = mouse.x
                        grabPos = progScroll.contentX
                      }
                      onPositionChanged: if (pressed) {
                        var span = progBar.width - progHandle.width
                        if (span > 0)
                          progScroll.contentX = Math.min(
                            progScroll.contentWidth - progScroll.width,
                            Math.max(0, grabPos + (mouse.x - grabX)
                              * (progScroll.contentWidth - progScroll.width) / span))
                      }
                    }
                  }
                }
              }

              // ---- Command (flexible: absorbs the leftover width so the
              //      table always ends exactly 4px short of the right edge;
              //      523 = the other seven columns (439) + seven 12px gaps) ----
              Column {
                width: parent.width - 523
                spacing: Style.space(8)
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  text: "Command" + (root.procSortKey === "command"
                        ? (root.procSortDesc ? " ▾" : " ▴") : "")
                  color: root.palAqTemp
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.procHeaderClick("command")
                  }
                }
                Item {
                  width: parent.width
                  height: cmdCol.implicitHeight
                  // Hover detector below the Flickable (see Program column).
                  MouseArea {
                    id: cmdHover
                    y: -8
                    width: parent.width
                    height: parent.height + 8
                    hoverEnabled: true
                  }
                  Flickable {
                    id: cmdScroll
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    interactive: contentWidth > width
                    contentWidth: cmdCol.implicitWidth

                    Column {
                      id: cmdCol
                      spacing: Style.space(6)
                      Repeater {
                        model: root.procRows
                        delegate: Text {
                          textFormat: Text.PlainText
                          height: Style.space(16)
                          text: modelData.command
                          color: Commons.Color.foreground
                          font.family: root.bar.fontFamily
                          font.pixelSize: Style.font.bodySmall
                        }
                      }
                    }
                  }

                  // Mini scrollbar along the top of the column, shown while
                  // hovering the column (or dragging the handle). Sibling of
                  // the Flickable — children would scroll with the content.
                  Item {
                    id: cmdBar
                    x: 0
                    // Sits in the 8px gap between the header and the first row,
                    // so it never covers text.
                    y: -8
                    width: parent.width
                    height: 8
                    visible: (cmdHover.containsMouse || cmdBarMa.pressed)
                             && cmdScroll.contentWidth > cmdScroll.width
                    Rectangle {
                      anchors.fill: parent
                      radius: 4
                      color: "#3b4261"
                    }
                    Rectangle {
                      id: cmdHandle
                      width: Math.max(24, parent.width * cmdScroll.width / cmdScroll.contentWidth)
                      height: parent.height
                      radius: 4
                      x: (parent.width - width) * (cmdScroll.contentX
                           / Math.max(1, cmdScroll.contentWidth - cmdScroll.width))
                      color: "#565f89"
                    }
                    MouseArea {
                      id: cmdBarMa
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      property real grabX: 0
                      property real grabPos: 0
                      onPressed: {
                        // Clicking the track jumps the handle to the cursor.
                        var span = cmdBar.width - cmdHandle.width
                        if (mouse.x < cmdHandle.x || mouse.x > cmdHandle.x + cmdHandle.width) {
                          var frac = span > 0 ? (mouse.x - cmdHandle.width / 2) / span : 0
                          cmdScroll.contentX = Math.min(
                            cmdScroll.contentWidth - cmdScroll.width,
                            Math.max(0, frac * (cmdScroll.contentWidth - cmdScroll.width)))
                        }
                        grabX = mouse.x
                        grabPos = cmdScroll.contentX
                      }
                      onPositionChanged: if (pressed) {
                        var span = cmdBar.width - cmdHandle.width
                        if (span > 0)
                          cmdScroll.contentX = Math.min(
                            cmdScroll.contentWidth - cmdScroll.width,
                            Math.max(0, grabPos + (mouse.x - grabX)
                              * (cmdScroll.contentWidth - cmdScroll.width) / span))
                      }
                    }
                  }
                }
              }


              // ---- User (scrolls as a column) ----
              Column {
                width: 48
                spacing: Style.space(8)
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  text: "User" + (root.procSortKey === "user"
                        ? (root.procSortDesc ? " ▾" : " ▴") : "")
                  color: root.palAqTemp
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.procHeaderClick("user")
                  }
                }
                Item {
                  width: parent.width
                  height: userCol.implicitHeight
                  // Hover detector below the Flickable (see Program column).
                  MouseArea {
                    id: userHover
                    y: -8
                    width: parent.width
                    height: parent.height + 8
                    hoverEnabled: true
                  }
                  Flickable {
                    id: userScroll
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    flickableDirection: Flickable.HorizontalFlick
                    interactive: contentWidth > width
                    contentWidth: userCol.implicitWidth

                    Column {
                      id: userCol
                      spacing: Style.space(6)
                      Repeater {
                        model: root.procRows
                        delegate: Text {
                          textFormat: Text.PlainText
                          height: Style.space(16)
                          text: modelData.user
                          color: Commons.Color.foreground
                          font.family: root.bar.fontFamily
                          font.pixelSize: Style.font.bodySmall
                        }
                      }
                    }
                  }

                  // Mini scrollbar along the top of the column, shown while
                  // hovering the column (or dragging the handle). Sibling of
                  // the Flickable — children would scroll with the content.
                  Item {
                    id: userBar
                    x: 0
                    // Sits in the 8px gap between the header and the first row,
                    // so it never covers text.
                    y: -8
                    width: parent.width
                    height: 8
                    visible: (userHover.containsMouse || userBarMa.pressed)
                             && userScroll.contentWidth > userScroll.width
                    Rectangle {
                      anchors.fill: parent
                      radius: 4
                      color: "#3b4261"
                    }
                    Rectangle {
                      id: userHandle
                      width: Math.max(24, parent.width * userScroll.width / userScroll.contentWidth)
                      height: parent.height
                      radius: 4
                      x: (parent.width - width) * (userScroll.contentX
                           / Math.max(1, userScroll.contentWidth - userScroll.width))
                      color: "#565f89"
                    }
                    MouseArea {
                      id: userBarMa
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      property real grabX: 0
                      property real grabPos: 0
                      onPressed: {
                        // Clicking the track jumps the handle to the cursor.
                        var span = userBar.width - userHandle.width
                        if (mouse.x < userHandle.x || mouse.x > userHandle.x + userHandle.width) {
                          var frac = span > 0 ? (mouse.x - userHandle.width / 2) / span : 0
                          userScroll.contentX = Math.min(
                            userScroll.contentWidth - userScroll.width,
                            Math.max(0, frac * (userScroll.contentWidth - userScroll.width)))
                        }
                        grabX = mouse.x
                        grabPos = userScroll.contentX
                      }
                      onPositionChanged: if (pressed) {
                        var span = userBar.width - userHandle.width
                        if (span > 0)
                          userScroll.contentX = Math.min(
                            userScroll.contentWidth - userScroll.width,
                            Math.max(0, grabPos + (mouse.x - grabX)
                              * (userScroll.contentWidth - userScroll.width) / span))
                      }
                    }
                  }
                }
              }

              // ---- CPU (left-aligned so it sits close to the User column;
              //      the other numeric columns stay right-aligned against
              //      each other) ----
              Column {
                width: 50
                spacing: Style.space(8)
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  text: "CPU" + (root.procSortKey === "cpu_pct"
                        ? (root.procSortDesc ? " ▾" : " ▴") : "")
                  color: root.palAqTemp
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.procHeaderClick("cpu_pct")
                  }
                }
                Column {
                  width: parent.width
                  spacing: Style.space(6)
                  Repeater {
                    model: root.procRows
                    delegate: Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      height: Style.space(16)
                      text: modelData.cpu_pct.toFixed(1) + "%"
                      color: Commons.Color.foreground
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }
              }
              // ---- Mem ----
              Column {
                width: 48
                spacing: Style.space(8)
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  horizontalAlignment: Text.AlignRight
                  text: "Mem" + (root.procSortKey === "mem_mib"
                        ? (root.procSortDesc ? " ▾" : " ▴") : "")
                  color: root.palAqTemp
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.procHeaderClick("mem_mib")
                  }
                }
                Column {
                  width: parent.width
                  spacing: Style.space(6)
                  Repeater {
                    model: root.procRows
                    delegate: Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      height: Style.space(16)
                      horizontalAlignment: Text.AlignRight
                      text: modelData.mem_mib.toFixed(1)
                      color: Commons.Color.foreground
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }
              }

              // ---- GPU ----
              Column {
                width: 42
                spacing: Style.space(8)
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  horizontalAlignment: Text.AlignRight
                  text: "GPU" + (root.procSortKey === "gpu_pct"
                        ? (root.procSortDesc ? " ▾" : " ▴") : "")
                  color: root.palAqTemp
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.procHeaderClick("gpu_pct")
                  }
                }
                Column {
                  width: parent.width
                  spacing: Style.space(6)
                  Repeater {
                    model: root.procRows
                    delegate: Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      height: Style.space(16)
                      horizontalAlignment: Text.AlignRight
                      text: modelData.gpu_pct === null ? "—"
                        : modelData.gpu_pct.toFixed(1) + "%"
                      color: Commons.Color.foreground
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }
              }

              // ---- VRAM ----
              Column {
                width: 40
                spacing: Style.space(8)
                Text {
                  textFormat: Text.PlainText
                  width: parent.width
                  horizontalAlignment: Text.AlignRight
                  text: "VRAM" + (root.procSortKey === "vram_mib"
                        ? (root.procSortDesc ? " ▾" : " ▴") : "")
                  color: root.palAqTemp
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                  font.bold: true
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.procHeaderClick("vram_mib")
                  }
                }
                Column {
                  width: parent.width
                  spacing: Style.space(6)
                  Repeater {
                    model: root.procRows
                    delegate: Text {
                      textFormat: Text.PlainText
                      width: parent.width
                      height: Style.space(16)
                      horizontalAlignment: Text.AlignRight
                      text: modelData.vram_mib.toFixed(0)
                      color: Commons.Color.foreground
                      font.family: root.bar.fontFamily
                      font.pixelSize: Style.font.bodySmall
                    }
                  }
                }
              }

              }

            // Selection band behind the active row. The table is
            // column-based, so one full-width band beats eight per-cell
            // backgrounds; the geometry is exact by construction (header
            // height + 8px gap, then 16px rows at 6px pitch). Sibling of the
            // table Row inside the Flickable — anchored children break a Row's
            // layout ("Row will not function"), which blanked the whole table.
            Rectangle {
              id: procSelHi
              z: -1
              anchors.left: procTable.left
              anchors.right: procTable.right
              height: Style.space(16)
              visible: root.procSelected >= 0 && root.procRows.length > 0
              y: pidHeader.implicitHeight + Style.space(8)
                 + root.procSelected * (Style.space(16) + Style.space(6))
              radius: 3
              color: "#2e7aa2f7"
            }

            // Right-click a row for the kill menu. Left-button events are
            // passed through so column flicks and header clicks work.
            MouseArea {
              id: procMouse
              anchors.fill: procTable
              z: 1
              onPressed: {
                if (mouse.button !== Qt.RightButton) { event.accepted = false; return }
                var rowTop = pidHeader.implicitHeight + Style.space(8)
                var i = Math.floor((mouse.y - rowTop) / (Style.space(16) + Style.space(6)))
                if (i >= 0 && i < root.procRows.length) {
                  root.procSelected = i
                  root.procSelectedPid = root.procRows[i].pid
                  var p = procMouse.mapToItem(root, mouse.x, mouse.y)
                  procMenu.x = p.x
                  procMenu.y = p.y + 4
                  procMenu.popup()
                }
              }
            }
            }
          }
          }

          // ---------- Extra Sensors ----------
          Rectangle {
            visible: root.mainTab === 0 && root.windowSectionEnabled("Extra Sensors")
                     && root.aquaeroPresent()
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
                color: root.palAqTitle
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.subtitle
              }
              Text {
                id: extraTitle
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: Math.min(extraTitle.implicitWidth, parent.width - extraIcon.implicitWidth - Style.space(12))
                text: root.sectionTitle("Extra Sensors")
                color: root.palAqTitle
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

            // Temps along the top row, fans/pumps along the bottom row.
            Column {
              width: parent.width
              spacing: Style.space(6)
              Row {
                width: parent.width
                spacing: Style.space(8)
                Column {
                  width: (parent.width - Style.space(8) * 3) / 4
                  spacing: root.textGraphGap
                  Text {
                    textFormat: Text.RichText
                    visible: root.aqRowVisible("aq-temp-1")
                    text: root.aqRowText("aq-temp-1", root.palAqTemp)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gAqT1
                    visible: root.aqRowVisible("aq-temp-1")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("aq-temp-1")] || []
                    property real maxValue: 0
                    property color lineColor: root.palAqTemp
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gAqT1, root.boundKey("aq-temp-1"))
                  }
                }

                Column {
                  width: (parent.width - Style.space(8) * 3) / 4
                  spacing: root.textGraphGap
                  Text {
                    textFormat: Text.RichText
                    visible: root.aqRowVisible("aq-temp-2")
                    text: root.aqRowText("aq-temp-2", root.palAqTemp)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gAqT2
                    visible: root.aqRowVisible("aq-temp-2")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("aq-temp-2")] || []
                    property real maxValue: 0
                    property color lineColor: root.palAqTemp
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gAqT2, root.boundKey("aq-temp-2"))
                  }
                }

                Column {
                  width: (parent.width - Style.space(8) * 3) / 4
                  spacing: root.textGraphGap
                  Text {
                    textFormat: Text.RichText
                    visible: root.aqRowVisible("aq-temp-3")
                    text: root.aqRowText("aq-temp-3", root.palAqTemp)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gAqT3
                    visible: root.aqRowVisible("aq-temp-3")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("aq-temp-3")] || []
                    property real maxValue: 0
                    property color lineColor: root.palAqTemp
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gAqT3, root.boundKey("aq-temp-3"))
                  }
                }

                Column {
                  width: (parent.width - Style.space(8) * 3) / 4
                  spacing: root.textGraphGap
                  Text {
                    textFormat: Text.RichText
                    visible: root.aqRowVisible("aq-temp-4")
                    text: root.aqRowText("aq-temp-4", root.palAqTemp)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gAqT4
                    visible: root.aqRowVisible("aq-temp-4")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("aq-temp-4")] || []
                    property real maxValue: 0
                    property color lineColor: root.palAqTemp
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gAqT4, root.boundKey("aq-temp-4"))
                  }
                }
              }

              Row {
                width: parent.width
                spacing: Style.space(8)
                Column {
                  width: (parent.width - Style.space(8) * 3) / 4
                  spacing: root.textGraphGap
                  Text {
                    textFormat: Text.RichText
                    visible: root.aqRowVisible("aq-fan-1")
                    text: root.aqRowText("aq-fan-1", root.palAqFan)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gAqF1
                    visible: root.aqRowVisible("aq-fan-1")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("aq-fan-1")] || []
                    property real maxValue: 0
                    property color lineColor: root.palAqFan
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gAqF1, root.boundKey("aq-fan-1"))
                  }
                }

                Column {
                  width: (parent.width - Style.space(8) * 3) / 4
                  spacing: root.textGraphGap
                  Text {
                    textFormat: Text.RichText
                    visible: root.aqRowVisible("aq-fan-2")
                    text: root.aqRowText("aq-fan-2", root.palAqFan)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gAqF2
                    visible: root.aqRowVisible("aq-fan-2")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("aq-fan-2")] || []
                    property real maxValue: 0
                    property color lineColor: root.palAqFan
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gAqF2, root.boundKey("aq-fan-2"))
                  }
                }

                Column {
                  width: (parent.width - Style.space(8) * 3) / 4
                  spacing: root.textGraphGap
                  Text {
                    textFormat: Text.RichText
                    visible: root.aqRowVisible("aq-fan-3")
                    text: root.aqRowText("aq-fan-3", root.palAqFan)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gAqF3
                    visible: root.aqRowVisible("aq-fan-3")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("aq-fan-3")] || []
                    property real maxValue: 0
                    property color lineColor: root.palAqFan
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gAqF3, root.boundKey("aq-fan-3"))
                  }
                }

                Column {
                  width: (parent.width - Style.space(8) * 3) / 4
                  spacing: root.textGraphGap
                  Text {
                    textFormat: Text.RichText
                    visible: root.aqRowVisible("aq-fan-4")
                    text: root.aqRowText("aq-fan-4", root.palAqFan)
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Canvas {
                    id: gAqF4
                    visible: root.aqRowVisible("aq-fan-4")
                    width: parent.width
                    height: root.sectionGraphH
                    renderStrategy: Canvas.Cooperative
                    property var pts: root.hist[root.boundKey("aq-fan-4")] || []
                    property real maxValue: 0
                    property color lineColor: root.palAqFan
                    onPtsChanged: requestPaint()
                    onPaint: root.paintGraph(gAqF4, root.boundKey("aq-fan-4"))
                  }
                }
              }
            }
          }
          }

          // ---------- Disks ----------
          Rectangle {
            visible: root.mainTab === 0 && root.windowSectionEnabled("Disks")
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
                color: root.palDiskTitle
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
                  width: (parent.width - Style.space(8)) / 2
                  implicitHeight: diskCardBody.implicitHeight + 2 * Style.space(6) + 2
                  radius: Style.space(6)
                  border.width: 1
                  border.color: root.palRule
                  color: Util.alpha("#24283b", 0.5)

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
                            border.color: "#565f89"
                            color: "#3b4261"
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
                            // Zero-pad single-digit percentages so the temp after it lines up across cards.
                            text: (Math.round(root.targetFrac(usedTarget) * 100) < 10 ? "0" : "") + Math.round(root.targetFrac(usedTarget) * 100) + "%"
                            color: root.levelColor(root.targetFrac(usedTarget))
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                          Text {
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            visible: live && live.temp_c !== null
                            text: " · " + live.temp_c + "°C"
                            color: Commons.Color.foreground
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.body
                          }
                        }
                        Row {
                          visible: root.windowTargetEnabled(usedTarget)
                          width: parent.width
                          spacing: Style.space(4)
                          Text {
                            id: diskUsedAmt
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            width: diskUsedMeasure.implicitWidth
                            text: root.targetField(usedTarget, "used_amt")
                            color: root.levelColor(root.targetFrac(usedTarget))
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                          UsageBar {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.max(0, parent.width - diskUsedMeasure.implicitWidth - diskTotalAmt.implicitWidth - 2 * Style.space(4))
                            height: Style.space(6)
                            radius: Style.space(3)
                            value: root.targetFrac(usedTarget)
                            startColor: root.palVramBar
                            midColor: root.palDiskBar
                            endColor: Commons.Color.urgent
                            trackColor: Style.hoverFillFor(Commons.Color.foreground, Commons.Color.accent)
                          }
                          Text {
                            id: diskTotalAmt
                            textFormat: Text.PlainText
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.targetField(usedTarget, "total_amt")
                            color: Commons.Color.foreground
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
                          visible: root.windowTargetEnabled(readTarget)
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
                          visible: root.windowTargetEnabled(writeTarget)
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
                        visible: root.windowTargetEnabled(readTarget) || root.windowTargetEnabled(writeTarget)
                        width: Math.max(0, parent.width - diskIoTexts.implicitWidth - Style.space(8))
                        height: diskIoTexts.height
                        renderStrategy: Canvas.Cooperative
                        property var pts: root.windowTargetEnabled(readTarget)
                          ? (root.hist[root.boundKey(readTarget)] || [])
                          : (root.windowTargetEnabled(writeTarget) ? (root.hist[root.boundKey(writeTarget)] || []) : [])
                        property var negPts: (root.windowTargetEnabled(readTarget) && root.windowTargetEnabled(writeTarget))
                          ? (root.hist[root.boundKey(writeTarget)] || []) : []
                        property real maxValue: 0
                        property color lineColor: root.palDiskRead
                        property color negLineColor: root.palDiskWrite
                        onPtsChanged: requestPaint()
                        onNegPtsChanged: requestPaint()
                        onPaint: root.paintGraph(gDiskIo, root.boundKey(readTarget), root.boundKey(writeTarget))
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
            visible: root.mainTab === 0 && root.windowSectionEnabled("WiFi")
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
                color: root.palWifiTitle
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
                textFormat: Text.PlainText
                // "ESSID · <temp°C> · <ip>" on one line; the temperature
                // segment follows the wifi-temp target like every other value.
                text: (root.metrics && root.metrics.wifi)
                    ? ((root.metrics.wifi.essid || "—")
                       + (root.windowTargetEnabled("wifi-temp")
                          && root.targetText("wifi-temp") !== ""
                          && root.targetText("wifi-temp") !== "—"
                          ? " · " + root.targetText("wifi-temp") : "")
                       + (root.metrics.wifi.ip ? " · " + root.metrics.wifi.ip : ""))
                    : "—"
                color: Commons.Color.foreground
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
                color: Commons.Color.foreground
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
                visible: root.windowTargetEnabled("wifi-down") || root.windowTargetEnabled("wifi-up")
                width: parent.width - 95 * 2 - Style.space(8) * 2 - 13
                height: parent.height
                anchors.verticalCenter: parent.verticalCenter
                renderStrategy: Canvas.Cooperative
                property var pts: root.windowTargetEnabled("wifi-down")
                  ? (root.hist[root.boundKey("wifi-down")] || [])
                  : (root.windowTargetEnabled("wifi-up") ? (root.hist[root.boundKey("wifi-up")] || []) : [])
                property var negPts: (root.windowTargetEnabled("wifi-down") && root.windowTargetEnabled("wifi-up"))
                  ? (root.hist[root.boundKey("wifi-up")] || []) : []
                property real maxValue: 0
                property color lineColor: root.palWifiDown
                property color negLineColor: root.palWifiUp
                onPtsChanged: requestPaint()
                onNegPtsChanged: requestPaint()
                onPaint: root.paintGraph(gWifiIo, root.boundKey("wifi-down"), root.boundKey("wifi-up"))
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
                    textFormat: Text.PlainText
                    visible: root.windowTargetEnabled("wifi-down")
                    text: "↓ " + root.targetText("wifi-down")
                    color: root.palWifiDown
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    visible: root.windowTargetEnabled("wifi-down") && root.wifiTop("down") !== ""
                    text: "↓ Top:" + root.wifiTop("down")
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    visible: root.windowTargetEnabled("wifi-down") && root.wifiTotal("down") !== ""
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
                    textFormat: Text.PlainText
                    visible: root.windowTargetEnabled("wifi-up")
                    text: "↑ " + root.targetText("wifi-up")
                    color: root.palWifiUp
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    visible: root.windowTargetEnabled("wifi-up") && root.wifiTop("up") !== ""
                    text: "↑ Top:" + root.wifiTop("up")
                    color: root.secondaryText
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.body
                  }
                  Text {
                    textFormat: Text.PlainText
                    visible: root.windowTargetEnabled("wifi-up") && root.wifiTotal("up") !== ""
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
            width: root.windowSectionEnabled("WiFi") ? (parent.width - Style.space(8)) / 2 : parent.width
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
                  color: root.palAiTitle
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
                        color: Commons.Color.foreground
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
                            - Style.space(34) - Style.space(44) - Style.space(12))
                          height: Style.space(6)
                          radius: Style.space(3)
                          anchors.verticalCenter: parent.verticalCenter
                          color: Style.hoverFillFor(Commons.Color.foreground,
                                                    Commons.Color.accent)
                          Rectangle {
                            width: parent.width * Math.min(modelData.percent, 1)
                            height: parent.height
                            radius: parent.radius
                            color: root.levelColor(modelData.percent)
                          }
                        }
                        Text {
                          textFormat: Text.PlainText
                          width: Style.space(34)
                          horizontalAlignment: Text.AlignRight
                          text: Math.round(modelData.percent * 100) + "%"
                          color: Commons.Color.foreground
                          font.family: root.bar.fontFamily
                          font.pixelSize: Style.font.body
                        }
                        Text {
                          textFormat: Text.PlainText
                          width: Style.space(44)
                          horizontalAlignment: Text.AlignRight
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
                    color: Commons.Color.foreground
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
                    color: root.palVramBar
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
                    color: Commons.Color.foreground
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
                    color: Commons.Color.foreground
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
                    text: root.aiInfo && (root.aiInfo.build || root.aiInfo.quant) ? [root.aiInfo.build, root.aiInfo.quant].filter(s => s).join(" · ") : "—"
                    color: Commons.Color.foreground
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
                    text: root.aiInfo && root.aiInfo.driver ? root.aiInfo.driver + (root.aiInfo.spec ? " · " + root.aiInfo.spec + " spec" : "") : "—"
                    color: Commons.Color.foreground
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
  // Three tabs: raw sensor discovery, dashboard bindings, bar selection.
  KeyboardPanel {
    id: settingsPanel
    anchorItem: settingsAnchor
    owner: root
    bar: root.bar
    open: root.settingsOpen
    focusTarget: settingsKeyCatcher
    contentWidth: settingsPanel.fittedContentWidth(Style.space(620))
    contentHeight: settingsPanel.fittedContentHeight(settingsFlicker.contentHeight)

    property var settingsTabs: [
      { id: "sensors", label: "Sensors" },
      { id: "window", label: "Window" },
      { id: "bar", label: "Bar" },
      { id: "other", label: "Other" }
    ]
    property int settingsTabIndex: 0

    PanelKeyCatcher {
      id: settingsKeyCatcher
      anchors.fill: parent
      onCloseRequested: root.closeSettings()

      Flickable {
        id: settingsFlicker
        anchors.fill: parent
        contentHeight: settingsColumn.implicitHeight + Style.space(8)
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
          id: settingsColumn
          width: parent.width
          spacing: Style.space(8)

          // Tab bar.
          Row {
            spacing: Style.space(6)
            Repeater {
              model: settingsPanel.settingsTabs
              delegate: Button {
                text: modelData.label
                selected: index === settingsPanel.settingsTabIndex
                onClicked: settingsPanel.settingsTabIndex = index
              }
            }
          }

          // ---------- Tab 1: raw sensors ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 0

            Text {
              textFormat: Text.PlainText
              text: "SENSORS"
              color: Commons.Color.accent
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Everything found on this machine. Unchecked sensors are hidden from the Window and Bar tabs."
              color: Commons.Color.muted
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              width: parent.width
              spacing: Style.space(16)
              Repeater {
                model: root.sensorColumnSplit
                delegate: Column {
                  width: (parent.width - Style.space(16)) / 2
                  spacing: Style.space(0)
                  Repeater {
                    model: modelData
                    delegate: Column {
                      width: parent.width
                      spacing: Style.space(2)
                      Item {
                        visible: index > 0
                        width: parent.width
                        height: index > 0 ? Style.space(26) : 0
                        Rectangle {
                          y: Style.space(13)
                          width: parent.width - Style.space(10)
                          height: Style.space(2)
                          anchors.horizontalCenter: parent.horizontalCenter
                          color: Commons.Color.muted
                          opacity: 0.4
                        }
                      }
                Row {
                  width: parent.width
                  height: Style.space(20)
                  spacing: Style.space(8)
                  Rectangle {
                    id: categoryCheck
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(14)
                    height: Style.space(14)
                    radius: Style.space(3)
                    color: root.categoryAllEnabled(modelData.name) ? Commons.Color.accent : "transparent"
                    border.width: 1.5
                    border.color: root.categoryAllEnabled(modelData.name) ? Commons.Color.accent : Commons.Color.muted
                    MouseArea {
                      anchors.fill: parent
                      onClicked: root.toggleCategory(modelData.name)
                    }
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.name
                    color: Commons.Color.muted
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                  }
                }
                Repeater {
                  model: modelData.sensors
                  delegate: Item {
                    width: parent.width
                    height: Style.space(20)
                    property bool enabledState: root.sensorEnabled(modelData.key)

                    Row {
                      anchors.fill: parent
                      spacing: Style.space(8)
                      Rectangle {
                        id: rawCheck
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(14)
                        height: Style.space(14)
                        radius: Style.space(3)
                        color: enabledState ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: enabledState ? Commons.Color.accent : Commons.Color.muted
                        MouseArea {
                          anchors.fill: parent
                          onClicked: root.toggleSensorEnabled(modelData.key)
                        }
                      }
                      Text {
                        width: Math.max(0, parent.width - rawCheck.width
                          - rawValue.width - Style.space(16))
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: modelData.name
                        elide: Text.ElideRight
                        color: Commons.Color.foreground
                        font.family: root.bar.fontFamily
                        font.pixelSize: Style.font.body
                      }
                      Text {
                        id: rawValue
                        width: Style.space(86)
                        horizontalAlignment: Text.AlignRight
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: root.sensorDisplay(modelData.key)
                        color: Commons.Color.muted
                        font.family: root.bar.fontFamily
                        font.pixelSize: Style.font.bodySmall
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

          // ---------- Tab 2: dashboard bindings and names ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 1

            Text {
              textFormat: Text.PlainText
              text: "MAIN WINDOW"
              color: Commons.Color.accent
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Pick which sensor feeds each dashboard text and graph, and the name shown beside it."
              color: Commons.Color.muted
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
            Row {
              visible: root.ramTempPresent() && root.ramPsiPresent()
              width: parent.width
              spacing: Style.space(8)

              Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Style.space(14)
                height: Style.space(14)
                radius: Style.space(3)
                color: root.ramSidePsi ? Commons.Color.accent : "transparent"
                border.width: 1.5
                border.color: root.ramSidePsi ? Commons.Color.accent : Commons.Color.muted
                MouseArea {
                  anchors.fill: parent
                  onClicked: root.persistSettings({ ramSidePsi: !root.ramSidePsi })
                }
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Use memory pressure graph instead of RAM temperature"
                color: Commons.Color.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }
            Row {
              width: parent.width
              spacing: Style.space(16)
              Repeater {
                model: root.windowColumnSplit
                delegate: Column {
                  width: (parent.width - Style.space(16)) / 2
                  spacing: Style.space(0)
                  Repeater {
                    model: modelData
                    delegate: Column {
                      width: parent.width
                      spacing: Style.space(2)
                      Item {
                        visible: index > 0
                        width: parent.width
                        height: index > 0 ? Style.space(30) : 0
                        Rectangle {
                          y: Style.space(15)
                          width: parent.width - Style.space(10)
                          height: Style.space(2)
                          anchors.horizontalCenter: parent.horizontalCenter
                          color: Commons.Color.muted
                          opacity: 0.4
                        }
                      }
                Row {
                  width: parent.width
                  height: Style.space(20)
                  spacing: Style.space(8)
                  Rectangle {
                    id: sectionCheck
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(14)
                    height: Style.space(14)
                    radius: Style.space(3)
                    color: root.windowSectionEnabled(modelData.name) ? Commons.Color.accent : "transparent"
                    border.width: 1.5
                    border.color: root.windowSectionEnabled(modelData.name) ? Commons.Color.accent : Commons.Color.muted
                    MouseArea {
                      anchors.fill: parent
                      onClicked: root.toggleWindowSection(modelData.name)
                    }
                  }
                  Text {
                    textFormat: Text.PlainText
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - sectionCheck.width - sectionNameField.width
                      - Style.space(8) * 2
                    elide: Text.ElideRight
                    text: modelData.name
                    color: Commons.Color.muted
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.bodySmall
                    font.bold: true
                  }
                  TextField {
                    id: sectionNameField
                    anchors.verticalCenter: parent.verticalCenter
                    width: Style.space(130)
                    verticalPadding: Style.space(2)
                    text: root.sectionNames[modelData.name] || ""
                    placeholderText: root.sectionTitle(modelData.name)
                    onEditingFinished: root.setSectionName(modelData.name, text)
                  }
                }
                Repeater {
                  model: modelData.targets
                  delegate: Column {
                    width: parent.width
                    spacing: Style.space(2)

                    // Per-disk on/off row, shown above each disk's first target.
                    Row {
                      id: diskRow
                      visible: modelData.mount !== undefined && modelData.id.endsWith(":used")
                      width: parent.width
                      height: Style.space(20)
                      spacing: Style.space(8)
                      readonly property int diskIndex: {
                        if (modelData.mount === undefined) return -1
                        var d = root.orderedDisks()
                        for (var i = 0; i < d.length; i++)
                          if (d[i].mount === modelData.mount) return i
                        return -1
                      }
                      readonly property int diskTotal: root.orderedDisks().length
                      Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(14)
                        height: Style.space(14)
                        radius: Style.space(3)
                        color: root.diskEnabled(modelData.mount) ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: root.diskEnabled(modelData.mount) ? Commons.Color.accent : Commons.Color.muted
                        MouseArea {
                          anchors.fill: parent
                          onClicked: root.toggleDisk(modelData.mount)
                        }
                      }
                      Text {
                        textFormat: Text.PlainText
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        width: Math.max(0, parent.width - Style.space(14) - diskArrows.width
                          - Style.space(8) * 2)
                        text: modelData.label + "  (" + modelData.mount + ")"
                        color: Commons.Color.foreground
                        font.family: root.bar.fontFamily
                        font.pixelSize: Style.font.body
                      }
                      Row {
                        id: diskArrows
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Style.space(4)

                        Item {
                          width: Style.space(18)
                          height: Style.space(18)
                          Rectangle {
                            anchors.fill: parent
                            radius: Style.space(3)
                            border.width: 1
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2193"
                            color: diskRow.diskIndex < diskRow.diskTotal - 1
                              ? Commons.Color.foreground : Commons.Color.muted
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                          MouseArea {
                            anchors.fill: parent
                            enabled: diskRow.diskIndex >= 0 && diskRow.diskIndex < diskRow.diskTotal - 1
                            onClicked: root.moveDisk(modelData.mount, 1)
                          }
                        }
                        Item {
                          width: Style.space(18)
                          height: Style.space(18)
                          Rectangle {
                            anchors.fill: parent
                            radius: Style.space(3)
                            border.width: 1
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2191"
                            color: diskRow.diskIndex > 0 ? Commons.Color.foreground : Commons.Color.muted
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                          MouseArea {
                            anchors.fill: parent
                            enabled: diskRow.diskIndex > 0
                            onClicked: root.moveDisk(modelData.mount, -1)
                          }
                        }
                      }
                    }

                    Column {
                      width: parent.width
                      spacing: Style.space(2)
                      visible: modelData.mount === undefined || root.diskEnabled(modelData.mount)

                    Row {
                      width: parent.width
                      height: Style.space(20)
                      spacing: Style.space(8)
                      Rectangle {
                        id: targetCheck
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(14)
                        height: Style.space(14)
                        radius: Style.space(3)
                        color: root.windowTargetEnabled(modelData.id) ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: root.windowTargetEnabled(modelData.id) ? Commons.Color.accent : Commons.Color.muted
                        MouseArea {
                          anchors.fill: parent
                          onClicked: root.toggleWindowTarget(modelData.id)
                        }
                      }
                      Text {
                        visible: root.textOnlyTarget(modelData.id)
                        width: parent.width - windowName.width - targetCheck.width - Style.space(8) * 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: "text only"
                        color: Commons.Color.muted
                        font.family: root.bar.fontFamily
                        font.pixelSize: Style.font.body
                        elide: Text.ElideRight
                      }
                      FlatDropdown {
                        visible: !root.textOnlyTarget(modelData.id)
                        width: parent.width - windowName.width - targetCheck.width - Style.space(8) * 2
                        rowHeight: Style.space(20)
                        showLabel: false
                        placeholderText: "select sensor"
                        options: root.enabledSensorOptions
                        value: root.boundKey(modelData.id)
                        onChanged: function(v) { root.setBinding(modelData.id, v) }
                      }
                      TextField {
                        id: windowName
                        width: Style.space(130)
                        verticalPadding: Style.space(2)
                        text: root.windowNames[modelData.id] || ""
                        placeholderText: root.defaultNameFor(modelData.id)
                          || root.sensorName(root.boundKey(modelData.id))
                          || modelData.desc
                        onEditingFinished: root.setName(modelData.id, text)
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
          }

          // ---------- Tab 3: bar sensors and names ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 2

            Text {
              textFormat: Text.PlainText
              text: "BAR"
              color: Commons.Color.accent
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
            Row {
              spacing: Style.space(10)
              ToggleSwitch {
                trackHeight: 11
                checked: root.barMode === "Value"
                onToggled: root.persistSettings({ barMode: root.barMode === "Value" ? "Icon" : "Value" })
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Live values in bar"
                color: Commons.Color.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }
            Row {
              spacing: Style.space(10)
              ToggleSwitch {
                trackHeight: 11
                checked: root.barLabels
                onToggled: root.persistSettings({ barLabels: !root.barLabels })
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Show sensor labels"
                color: Commons.Color.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }
            Row {
              width: parent.width
              spacing: Style.space(16)
              Repeater {
                model: root.barColumnSplit
                delegate: Column {
                  width: (parent.width - Style.space(16)) / 2
                  spacing: Style.space(0)
                  Repeater {
                    model: modelData
                    delegate: Column {
                      width: parent.width
                      spacing: Style.space(2)
                      Item {
                        visible: index > 0
                        width: parent.width
                        height: index > 0 ? Style.space(28) : 0
                        Rectangle {
                          y: Style.space(15)
                          width: parent.width - Style.space(10)
                          height: Style.space(2)
                          anchors.horizontalCenter: parent.horizontalCenter
                          color: Commons.Color.muted
                          opacity: 0.4
                        }
                      }
                Text {
                  textFormat: Text.PlainText
                  height: Style.space(14)
                  verticalAlignment: Text.AlignVCenter
                  text: modelData.name
                  color: Commons.Color.muted
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: true
                }
                Repeater {
                  model: modelData.sensors
                  delegate: Item {
                    width: parent.width
                    height: Style.space(20)
                    property bool isChecked: root.barSensors.indexOf(modelData.key) >= 0
                    property int rowIndex: root.barSensors.indexOf(modelData.key)

                    Row {
                      anchors.fill: parent
                      spacing: Style.space(8)

                      Rectangle {
                        id: barCheck
                        anchors.verticalCenter: parent.verticalCenter
                        width: Style.space(14)
                        height: Style.space(14)
                        radius: Style.space(3)
                        color: isChecked ? Commons.Color.accent : "transparent"
                        border.width: 1.5
                        border.color: isChecked ? Commons.Color.accent : Commons.Color.muted
                        MouseArea {
                          anchors.fill: parent
                          onClicked: root.toggleBarSensor(modelData.key)
                        }
                      }
                      Row {
                        id: barArrows
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Style.space(4)
                        opacity: isChecked ? 1 : 0

                        Item {
                          width: Style.space(18)
                          height: Style.space(18)
                          Rectangle {
                            anchors.fill: parent
                            radius: Style.space(3)
                            border.width: 1
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2193"
                            color: rowIndex < root.barSensors.length - 1
                              ? Commons.Color.foreground : Commons.Color.muted
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                          MouseArea {
                            anchors.fill: parent
                            enabled: isChecked && rowIndex < root.barSensors.length - 1
                            onClicked: root.moveBarSensor(modelData.key, 1)
                          }
                        }
                        Item {
                          width: Style.space(18)
                          height: Style.space(18)
                          Rectangle {
                            anchors.fill: parent
                            radius: Style.space(3)
                            border.width: 1
                            border.color: Commons.Color.muted
                            color: "transparent"
                          }
                          Text {
                            anchors.centerIn: parent
                            text: "\u2191"
                            color: rowIndex > 0 ? Commons.Color.foreground : Commons.Color.muted
                            font.family: root.bar.fontFamily
                            font.pixelSize: Style.font.bodySmall
                          }
                          MouseArea {
                            anchors.fill: parent
                            enabled: isChecked && rowIndex > 0
                            onClicked: root.moveBarSensor(modelData.key, -1)
                          }
                        }
                      }
                      Text {
                        width: Math.max(0, parent.width - barCheck.width - barArrows.width
                          - barNameField.width - Style.space(8) * 3)
                        anchors.verticalCenter: parent.verticalCenter
                        textFormat: Text.PlainText
                        text: modelData.name
                        elide: Text.ElideRight
                        color: Commons.Color.foreground
                        font.family: root.bar.fontFamily
                        font.pixelSize: Style.font.body
                      }
                      TextField {
                        id: barNameField
                        width: Style.space(96)
                        verticalPadding: Style.space(2)
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.barNames[modelData.key] || ""
                        placeholderText: modelData.short
                        onEditingFinished: root.setBarName(modelData.key, text)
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
          // ---------- Tab 4: other settings ----------
          Column {
            width: parent.width
            spacing: Style.space(6)
            visible: settingsPanel.settingsTabIndex === 3

            Text {
              textFormat: Text.PlainText
              text: "OTHER"
              color: Commons.Color.accent
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }

            Row {
              spacing: Style.space(10)
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "AI agent"
                color: Commons.Color.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
              Dropdown {
                width: Style.space(230)
                showLabel: false
                options: root.aiAgentOptions()
                value: root.aiAgent
                onChanged: function(v) { root.persistSettings({ aiAgent: v }) }
              }
            }
            Text {
              width: parent.width
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: "Only one agent is shown in the AI section. Choosing an agent shows it instead of a local llama-server; Auto uses the local server when one is running, else the first available agent."
              color: Commons.Color.muted
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            NumberField {
              label: "Refresh rate (seconds)"
              value: root.refreshRate
              from: 1
              to: 10
              stepSize: 1
              fontFamily: root.bar.fontFamily
              onModified: root.persistSettings({ refreshRate: value })
            }
            Text {
              textFormat: Text.PlainText
              text: "How often system values are read."
              color: Commons.Color.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            NumberField {
              label: "Graph range (minutes)"
              value: root.graphRange
              from: 1
              to: 30
              stepSize: 1
              fontFamily: root.bar.fontFamily
              onModified: root.persistSettings({ graphRange: value })
            }
            Text {
              textFormat: Text.PlainText
              text: "How much time the graph x-axis covers."
              color: Commons.Color.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              spacing: Style.space(10)
              ToggleSwitch {
                trackHeight: 11
                checked: root.procsInMain
                onToggled: root.persistSettings({ procsInMain: !root.procsInMain })
              }
              Text {
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                text: "Process list in main window"
                color: Commons.Color.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
              }
            }
            Text {
              textFormat: Text.PlainText
              text: "Shows the processes below the GPU/VRAM section instead of on a separate tab."
              color: Commons.Color.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }
    }
  }
}
