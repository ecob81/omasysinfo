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

// Every role, with its plugin-default hex, a human label and the dashboard
// section it belongs to ("Shared" = used across sections).
var ROLES = [
  { id: "CpuTitle",    fallback: "#7aa2f7", label: "CPU section title", section: "CPU" },
  { id: "CpuPct",      fallback: "#9ece6a", label: "CPU load value", section: "CPU" },
  { id: "CpuPower",    fallback: "#e0af68", label: "CPU power value", section: "CPU" },
  { id: "RamTitle",    fallback: "#bb9af7", label: "RAM section title", section: "RAM" },
  { id: "GpuTitle",    fallback: "#9ece6a", label: "GPU section title", section: "GPU" },
  { id: "GpuPct",      fallback: "#9ece6a", label: "GPU load value", section: "GPU" },
  { id: "GpuPower",    fallback: "#e0af68", label: "GPU power value", section: "GPU" },
  { id: "VramTitle",   fallback: "#9ece6a", label: "VRAM section title", section: "VRAM" },
  { id: "VramBar",     fallback: "#9ece6a", label: "VRAM usage bar", section: "VRAM" },
  { id: "TjOrange",    fallback: "#ff9e64", label: "VRAM junction value", section: "VRAM" },
  { id: "LoadGraph",   fallback: "#9ece6a", label: "Load graphs (CPU/RAM/VRAM)", section: "Shared" },
  { id: "GraphHot",    fallback: "#f7768e", label: "Graph redline (hot end)", section: "Shared" },
  { id: "ExtraTitle",  fallback: "#bb9af7", label: "Extra Sensors title", section: "Extra Sensors" },
  { id: "Temp",        fallback: "#7dcfff", label: "Temperature values", section: "Shared" },
  { id: "Fan",         fallback: "#9ece6a", label: "Fan values", section: "Shared" },
  { id: "DiskTitle",   fallback: "#a9b1d6", label: "Disk section title", section: "Disks" },
  { id: "DiskBar",     fallback: "#e0af68", label: "Disk usage bar", section: "Disks" },
  { id: "DiskRead",    fallback: "#7aa2f7", label: "Disk read graph", section: "Disks" },
  { id: "DiskWrite",   fallback: "#f7768e", label: "Disk write graph", section: "Disks" },
  { id: "WifiTitle",   fallback: "#449dab", label: "WiFi section title", section: "WiFi" },
  { id: "WifiDown",    fallback: "#bb9af7", label: "WiFi download value", section: "WiFi" },
  { id: "WifiUp",      fallback: "#449dab", label: "WiFi upload value", section: "WiFi" },
  { id: "WifiBarLit",  fallback: "#449dab", label: "WiFi link bars (lit)", section: "WiFi" },
  { id: "WifiBarOff",  fallback: "#414868", label: "WiFi link bars (off)", section: "WiFi" },
  { id: "AiTitle",     fallback: "#e5c07b", label: "AI section title", section: "AI" },
  { id: "AiValue",     fallback: "#e5c07b", label: "AI values", section: "AI" },
  { id: "Rule",        fallback: "#2f3549", label: "Section divider rules", section: "Shared" },
  { id: "GraphBg",     fallback: "#24283b", label: "Graph background", section: "Shared" },
  { id: "WifiGraphBg", fallback: "#1f2f33", label: "WiFi graph background", section: "WiFi" }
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

// Chrome colours that are not per-role graph/readout colours: card
// background, readable text tones, controls, border and the header logo.
// Resolved the same way as the role palette: plugin default (Tokyo Night),
// Omarchy theme colors.toml, or white/grey monochrome.
var PLUGIN_CHROME = {
  background: "#1a1b26", foreground: "#a9b1d6", muted: "#414868",
  accent: "#7aa2f7", urgent: "#f7768e", brand: "#7aa2f7",
  border: "#7aa2f7", chipFill: "#3b4261", chipBorder: "#565f89"
}

var GREY_CHROME = {
  background: "#1e1e1e", foreground: "#f2f2f2", muted: "#a6a6a6",
  accent: "#e0e0e0", urgent: "#ffffff", brand: "#e0e0e0",
  border: "#6a6a6a", chipFill: "#404040", chipBorder: "#6a6a6a"
}

function copyChrome(src) {
  var out = {}
  for (var k in src) out[k] = src[k]
  return out
}

// Logo colour follows the theme's splash accent (the same colour the
// official Omarchy startup logo uses), falling back to the general accent.
function themeChrome(colors) {
  var c = colors || {}
  return {
    background: c.background || PLUGIN_CHROME.background,
    foreground: c.foreground || PLUGIN_CHROME.foreground,
    muted: c.muted || c.dark_foreground || PLUGIN_CHROME.muted,
    accent: c.accent || PLUGIN_CHROME.accent,
    urgent: c.red || PLUGIN_CHROME.urgent,
    brand: c.splash_accent || c.accent || PLUGIN_CHROME.brand,
    border: c.accent || PLUGIN_CHROME.border,
    chipFill: c.selection || c.lighter_background || PLUGIN_CHROME.chipFill,
    chipBorder: c.dark_foreground || c.muted || PLUGIN_CHROME.chipBorder
  }
}

function resolveChrome(mode, colors) {
  if (mode === "grey") return copyChrome(GREY_CHROME)
  if (mode === "omarchy" && colors) return themeChrome(colors)
  return copyChrome(PLUGIN_CHROME)
}

// Human label for a theme folder ("tokyo-night" -> "Tokyo Night"), matching
// Omarchy's own theme picker.
function themeLabel(name) {
  return String(name || "").replace(/-/g, " ").replace(/\b\w/g, function(ch) {
    return ch.toUpperCase()
  })
}
