// Appearance system — role list, Omarchy-theme derivation, and UI groups.
//
// A "role" is one of the plugin's `pal*` colour slots (Panel.qml). The
// appearance setting stores user overrides keyed by role id; the base
// palette is either the plugin default (Tokyo Night) or derived from the
// active Omarchy theme's colors.toml (passed in as a named-colour object:
// { accent, background, lighter_background, darker_background, foreground,
//   dark_foreground, selection, red, yellow, orange, green, cyan, blue,
//   magenta, ... } — whatever keys that theme defines).
//
// Pure JS: no QML imports (QuickShell rejects them in script imports).

// Every role, with its plugin-default hex and a human label. The order is
// the display order in the Appearance tab's "Custom colours" section.
var ROLES = [
  { id: "CpuTitle",    fallback: "#7aa2f7", label: "CPU section title" },
  { id: "CpuPct",      fallback: "#9ece6a", label: "CPU load value" },
  { id: "CpuPower",    fallback: "#e0af68", label: "CPU power value" },
  { id: "RamTitle",    fallback: "#bb9af7", label: "RAM section title" },
  { id: "GpuTitle",    fallback: "#9ece6a", label: "GPU section title" },
  { id: "GpuPct",      fallback: "#9ece6a", label: "GPU load value" },
  { id: "GpuPower",    fallback: "#e0af68", label: "GPU power value" },
  { id: "VramTitle",   fallback: "#9ece6a", label: "VRAM section title" },
  { id: "VramBar",     fallback: "#9ece6a", label: "VRAM usage bar" },
  { id: "TjOrange",    fallback: "#ff9e64", label: "VRAM junction value" },
  { id: "LoadGraph",   fallback: "#9ece6a", label: "Load graphs (CPU/RAM/VRAM)" },
  { id: "GraphHot",    fallback: "#f7768e", label: "Graph redline (hot end)" },
  { id: "ExtraTitle",  fallback: "#bb9af7", label: "Extra Sensors title" },
  { id: "Temp",        fallback: "#7dcfff", label: "Temperature values" },
  { id: "Fan",         fallback: "#9ece6a", label: "Fan values" },
  { id: "DiskTitle",   fallback: "#a9b1d6", label: "Disk section title" },
  { id: "DiskBar",     fallback: "#e0af68", label: "Disk usage bar" },
  { id: "DiskRead",    fallback: "#7aa2f7", label: "Disk read graph" },
  { id: "DiskWrite",   fallback: "#f7768e", label: "Disk write graph" },
  { id: "WifiTitle",   fallback: "#449dab", label: "WiFi section title" },
  { id: "WifiDown",    fallback: "#bb9af7", label: "WiFi download value" },
  { id: "WifiUp",      fallback: "#449dab", label: "WiFi upload value" },
  { id: "WifiBarLit",  fallback: "#449dab", label: "WiFi link bars (lit)" },
  { id: "WifiBarOff",  fallback: "#414868", label: "WiFi link bars (off)" },
  { id: "AiTitle",     fallback: "#e5c07b", label: "AI section title" },
  { id: "AiValue",     fallback: "#e5c07b", label: "AI values" },
  { id: "Rule",        fallback: "#2f3549", label: "Section divider rules" },
  { id: "GraphBg",     fallback: "#24283b", label: "Graph background" },
  { id: "WifiGraphBg", fallback: "#1f2f33", label: "WiFi graph background" }
]

// UI grouping for the custom-colours section.
var ROLE_GROUPS = [
  { name: "Section titles", ids: ["CpuTitle", "RamTitle", "GpuTitle",
      "VramTitle", "ExtraTitle", "DiskTitle", "WifiTitle", "AiTitle"] },
  { name: "Values", ids: ["CpuPct", "CpuPower", "GpuPct", "GpuPower",
      "Temp", "Fan", "TjOrange", "AiValue"] },
  { name: "Graphs", ids: ["LoadGraph", "GraphHot", "GraphBg", "WifiGraphBg",
      "DiskRead", "DiskWrite", "VramBar", "DiskBar"] },
  { name: "WiFi", ids: ["WifiDown", "WifiUp", "WifiBarLit", "WifiBarOff"] },
  { name: "Other", ids: ["Rule"] }
]

function roleById(id) {
  for (var i = 0; i < ROLES.length; i++)
    if (ROLES[i].id === id) return ROLES[i]
  return null
}

function roleLabel(id) {
  var r = roleById(id)
  return r ? r.label : id
}

function roleFallback(id) {
  var r = roleById(id)
  return r ? r.fallback : "#000000"
}

// Role entries belonging to one ROLE_GROUPS group, in display order.
function rolesInGroup(group) {
  var out = []
  for (var i = 0; i < group.ids.length; i++) {
    var r = roleById(group.ids[i])
    if (r) out.push(r)
  }
  return out
}

// Derive a full role → hex palette from an Omarchy theme's colors.toml
// named-colour object. Missing theme keys fall back to the plugin default
// for that role, so an incomplete theme can never blank the UI.
function derivePalette(colors, overrides) {
  var c = colors || {}
  var blue = c.accent || c.blue || c.color4
  var green = c.green || c.color2
  var yellow = c.yellow || c.color3
  var red = c.red || c.color1
  var cyan = c.cyan || c.color6
  var orange = c.orange
  var purple = c.magenta || c.color5
  var fg = c.foreground
  var mutedFg = c.dark_foreground
  var bgLight = c.lighter_background
  var selection = c.selection
  var out = {}
  for (var i = 0; i < ROLES.length; i++) {
    var role = ROLES[i]
    var derived = null
    switch (role.id) {
      case "CpuTitle":    derived = blue; break
      case "CpuPct":      derived = green; break
      case "CpuPower":    derived = yellow; break
      case "RamTitle":    derived = purple || blue; break
      case "GpuTitle":    derived = green; break
      case "GpuPct":      derived = green; break
      case "GpuPower":    derived = yellow; break
      case "VramTitle":   derived = green; break
      case "VramBar":     derived = green; break
      case "TjOrange":    derived = orange; break
      case "LoadGraph":   derived = green; break
      case "GraphHot":    derived = red; break
      case "ExtraTitle":  derived = purple || blue; break
      case "Temp":        derived = cyan; break
      case "Fan":         derived = green; break
      case "DiskTitle":   derived = fg; break
      case "DiskBar":     derived = yellow; break
      case "DiskRead":    derived = blue; break
      case "DiskWrite":   derived = red; break
      case "WifiTitle":   derived = cyan; break
      case "WifiDown":    derived = purple || blue; break
      case "WifiUp":      derived = cyan; break
      case "WifiBarLit":  derived = cyan; break
      case "WifiBarOff":  derived = mutedFg; break
      case "AiTitle":     derived = yellow; break
      case "AiValue":     derived = yellow; break
      case "Rule":        derived = mutedFg; break
      case "GraphBg":     derived = selection || bgLight; break
      case "WifiGraphBg": derived = selection || bgLight; break
    }
    // Precedence: user override > theme-derived > plugin default.
    var v = (overrides && overrides[role.id]) || derived || role.fallback
    out[role.id] = String(v)
  }
  return out
}

// White / grey: a full monochrome scheme — white titles, light-grey values
// and graph lines, dark-grey graph backgrounds. Independent of any Omarchy
// theme; selected by appearanceMode === "grey", which forces these colours
// over per-role overrides and per-sensor colours.
var GREYSCALE = {
  CpuTitle: "#ffffff", CpuPct: "#d0d0d0", CpuPower: "#c8c8c8",
  RamTitle: "#ffffff", GpuTitle: "#ffffff", GpuPct: "#d0d0d0",
  GpuPower: "#c8c8c8", VramTitle: "#ffffff", VramBar: "#c0c0c0",
  TjOrange: "#b0b0b0", LoadGraph: "#c0c0c0", GraphHot: "#808080",
  ExtraTitle: "#ffffff", Temp: "#c8c8c8", Fan: "#d0d0d0",
  DiskTitle: "#ffffff", DiskBar: "#c0c0c0", DiskRead: "#d0d0d0",
  DiskWrite: "#a0a0a0", WifiTitle: "#ffffff", WifiDown: "#d0d0d0",
  WifiUp: "#c0c0c0", WifiBarLit: "#ffffff", WifiBarOff: "#4a4a4a",
  AiTitle: "#ffffff", AiValue: "#e0e0e0", Rule: "#555555",
  GraphBg: "#303030", WifiGraphBg: "#2e2e2e"
}

function greyPalette() {
  var out = {}
  for (var i = 0; i < ROLES.length; i++)
    out[ROLES[i].id] = GREYSCALE[ROLES[i].id] || ROLES[i].fallback
  return out
}

// Human label for a theme folder ("tokyo-night" -> "Tokyo Night"), matching
// Omarchy's own theme picker.
function themeLabel(name) {
  return String(name || "").replace(/-/g, " ").replace(/\b\w/g, function(ch) {
    return ch.toUpperCase()
  })
}
