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
  // CPU
  { id: "CpuTitle",    fallback: "#7aa2f7", label: "CPU section title", section: "CPU" },
  { id: "CpuIcon",     fallback: "#7aa2f7", label: "CPU section icon", section: "CPU" },
  { id: "CpuPct",      fallback: "#9ece6a", label: "CPU load value & graphs", section: "CPU" },
  { id: "CpuPower",    fallback: "#e0af68", label: "CPU power value & line", section: "CPU" },
  { id: "CpuSummary",  fallback: "#a9b1d6", label: "CPU summary line (model · clocks)", section: "CPU" },
  { id: "CpuTemp",     fallback: "#7dcfff", label: "CPU temperature", section: "CPU" },
  // RAM
  { id: "RamTitle",    fallback: "#bb9af7", label: "RAM section title", section: "RAM" },
  { id: "RamIcon",   fallback: "#bb9af7", label: "RAM section icon", section: "RAM" },
  { id: "RamUsed",     fallback: "#9ece6a", label: "RAM usage", section: "RAM" },
  { id: "RamTemp",     fallback: "#7dcfff", label: "RAM temperature", section: "RAM" },
  { id: "RamPsi",      fallback: "#e0af68", label: "RAM pressure (PSI)", section: "RAM" },
  { id: "SwapUsed",    fallback: "#9ece6a", label: "Swap usage", section: "RAM" },
  { id: "RamSpec",     fallback: "#a9b1d6", label: "RAM spec line", section: "RAM" },
  // GPU
  { id: "GpuTitle",    fallback: "#9ece6a", label: "GPU section title", section: "GPU" },
  { id: "GpuIcon",   fallback: "#9ece6a", label: "GPU section icon", section: "GPU" },
  { id: "GpuPct",      fallback: "#9ece6a", label: "GPU load value & graph", section: "GPU" },
  { id: "GpuPower",    fallback: "#e0af68", label: "GPU power value & line", section: "GPU" },
  { id: "GpuSummary",  fallback: "#a9b1d6", label: "GPU summary line (model · clocks)", section: "GPU" },
  { id: "GpuTemp",     fallback: "#7dcfff", label: "GPU temperature", section: "GPU" },
  // VRAM
  { id: "VramTitle",   fallback: "#9ece6a", label: "VRAM section title", section: "VRAM" },
  { id: "VramIcon",   fallback: "#9ece6a", label: "VRAM section icon", section: "VRAM" },
  { id: "VramBar",     fallback: "#9ece6a", label: "VRAM usage", section: "VRAM" },
  { id: "VramMclk",    fallback: "#a9b1d6", label: "VRAM memory clock", section: "VRAM" },
  { id: "VramTotal",   fallback: "#a9b1d6", label: "VRAM used/total readout", section: "VRAM" },
  { id: "VramTemp",    fallback: "#7dcfff", label: "VRAM memory temp", section: "VRAM" },
  { id: "TjOrange",    fallback: "#ff9e64", label: "VRAM junction temp", section: "VRAM" },
  // Extra Sensors
  { id: "ExtraTitle",  fallback: "#bb9af7", label: "Extra Sensors title", section: "Extra Sensors" },
  { id: "ExtraIcon",   fallback: "#bb9af7", label: "Extra Sensors icon", section: "Extra Sensors" },
  { id: "ExtraTemp",   fallback: "#7dcfff", label: "Extra temperature sensors", section: "Extra Sensors" },
  { id: "Fan",         fallback: "#9ece6a", label: "Fan sensors", section: "Extra Sensors" },
  // WiFi
  { id: "WifiTitle",   fallback: "#449dab", label: "WiFi section title", section: "WiFi" },
  { id: "WifiIcon",   fallback: "#449dab", label: "WiFi section icon", section: "WiFi" },
  { id: "WifiDown",    fallback: "#bb9af7", label: "WiFi download value & graph", section: "WiFi" },
  { id: "WifiUp",      fallback: "#449dab", label: "WiFi upload value & graph", section: "WiFi" },
  { id: "WifiTemp",    fallback: "#7dcfff", label: "WiFi temperature", section: "WiFi" },
  { id: "WifiEssid",   fallback: "#a9b1d6", label: "WiFi ESSID · IP line", section: "WiFi" },
  { id: "WifiLink",    fallback: "#a9b1d6", label: "WiFi link percentage", section: "WiFi" },
  { id: "WifiBarLit",  fallback: "#449dab", label: "WiFi link bars (lit)", section: "WiFi" },
  { id: "WifiBarOff",  fallback: "#414868", label: "WiFi link bars (off)", section: "WiFi" },
  { id: "WifiGraphBg", fallback: "#24283b", label: "WiFi graph background (overrides Graph background)", section: "WiFi" },
  // Disks
  { id: "DiskTitle",   fallback: "#a9b1d6", label: "Disk section title & names", section: "Disks" },
  { id: "DiskIcon",   fallback: "#a9b1d6", label: "Disk section icon", section: "Disks" },
  { id: "DiskBar",     fallback: "#9ece6a", label: "Disk used space", section: "Disks" },
  { id: "DiskBg",      fallback: "#24283b", label: "Disk card background", section: "Disks" },
  { id: "DiskTotal",   fallback: "#a9b1d6", label: "Disk totals (size readouts)", section: "Disks" },
  { id: "DiskTemp",    fallback: "#7dcfff", label: "Disk temperature", section: "Disks" },
  { id: "DiskRead",    fallback: "#7aa2f7", label: "Disk read value & graph", section: "Disks" },
  { id: "DiskWrite",   fallback: "#f7768e", label: "Disk write value & graph", section: "Disks" },
  // AI
  { id: "AiTitle",     fallback: "#e5c07b", label: "AI section title", section: "AI" },
  { id: "AiIcon",   fallback: "#e5c07b", label: "AI section icon", section: "AI" },
  { id: "AiValue",     fallback: "#e5c07b", label: "AI token speeds", section: "AI" },
  { id: "AiVram",      fallback: "#9ece6a", label: "AI VRAM value", section: "AI" },
  { id: "AiBar",       fallback: "#9ece6a", label: "AI usage bars", section: "AI" },
  { id: "AiPct",       fallback: "#a9b1d6", label: "AI usage percentage text", section: "AI" },
  { id: "AiInfo",      fallback: "#a9b1d6", label: "AI info values (model · ctx · slots · build · driver)", section: "AI" },
  // Processes
  { id: "ProcTitle",   fallback: "#bb9af7", label: "Processes section title", section: "Processes" },
  { id: "ProcIcon",   fallback: "#bb9af7", label: "Processes section icon", section: "Processes" },
  { id: "ProcHeader",  fallback: "#7dcfff", label: "Process list headers", section: "Processes" },
  { id: "ProcText",    fallback: "#a9b1d6", label: "Process list text", section: "Processes" },
  { id: "CaseIcon",    fallback: "#7aa2f7", label: "Case section icon", section: "Processes" },
  { id: "CaseTitle",   fallback: "#a9b1d6", label: "Case section title", section: "Processes" },
  // Shared
  { id: "Rule",        fallback: "#2f3549", label: "Section divider rules", section: "Shared" },
  { id: "Label",       fallback: "#a9b1d6", label: "Readout labels (the text before values)", section: "Shared" },
  { id: "GraphBg",     fallback: "#24283b", label: "Graph background", section: "Shared" },
  { id: "UsageWarn",   fallback: "#e0af68", label: "Usage warning (75%)", section: "Shared" },
  // Chrome: the card and controls around the content. Structural picks
  // (background/border/chips) do not follow the one-colour swatch.
  { id: "CardBg",      fallback: "#1a1b26", label: "Card background", section: "Chrome" },
  { id: "CardFg",      fallback: "#a9b1d6", label: "Card foreground (default text)", section: "Chrome" },
  { id: "Muted",       fallback: "#414868", label: "Muted text", section: "Chrome" },
  { id: "Accent",      fallback: "#7aa2f7", label: "Accent", section: "Chrome" },
  { id: "Urgent",      fallback: "#f7768e", label: "Alarm red (alerts, heat)", section: "Chrome" },
  { id: "Brand",       fallback: "#7aa2f7", label: "Logo & header brand", section: "Chrome" },
  { id: "Border",      fallback: "#7aa2f7", label: "Card border", section: "Chrome" },
  { id: "ChipFill",    fallback: "#3b4261", label: "Chip fill", section: "Chrome" },
  { id: "ChipBorder",  fallback: "#565f89", label: "Chip border", section: "Chrome" },
  { id: "TabText",     fallback: "#a9b1d6", label: "Dashboard tab text (active)", section: "Chrome" }
]
// Roles excluded from one-colour mode: backgrounds and borders would turn
// the card unreadable (text and surface the same colour).
var SINGLE_SKIP = {
  CardBg: true, Border: true, ChipFill: true,
  ChipBorder: true, GraphBg: true, DiskBg: true, WifiGraphBg: true
}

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
      case "CpuIcon":     derived = blue; break
      case "CpuPct":      derived = green; break
      case "CpuPower":    derived = yellow; break
      case "CpuTemp":     derived = cyan; break
      case "RamTitle":    derived = purple || blue; break
      case "RamIcon":   derived = purple || blue; break
      case "RamUsed":     derived = green; break
      case "RamTemp":     derived = cyan; break
      case "RamPsi":      derived = yellow; break
      case "SwapUsed":    derived = green; break
      case "GpuTitle":    derived = green; break
      case "GpuIcon":   derived = green; break
      case "GpuPct":      derived = green; break
      case "GpuPower":    derived = yellow; break
      case "GpuTemp":     derived = cyan; break
      case "VramTitle":   derived = green; break
      case "VramIcon":   derived = green; break
      case "VramBar":     derived = green; break
      case "VramMclk":    derived = fg; break
      case "VramTemp":    derived = cyan; break
      case "TjOrange":    derived = orange; break
      case "ExtraTitle":  derived = purple || blue; break
      case "ExtraIcon":   derived = purple || blue; break
      case "ExtraTemp":   derived = cyan; break
      case "Fan":         derived = green; break
      case "WifiTitle":   derived = cyan; break
      case "WifiIcon":   derived = cyan; break
      case "WifiDown":    derived = purple || blue; break
      case "WifiUp":      derived = cyan; break
      case "WifiTemp":    derived = cyan; break
      case "WifiBarLit":  derived = cyan; break
      case "WifiBarOff":  derived = mutedFg; break
      case "WifiGraphBg": derived = selection || bgLight; break
      case "DiskTitle":   derived = fg; break
      case "DiskIcon":   derived = fg; break
      case "DiskBar":     derived = green; break
      case "DiskBg":      derived = selection || bgLight; break
      case "DiskTemp":    derived = cyan; break
      case "DiskRead":    derived = blue; break
      case "DiskWrite":   derived = red; break
      case "AiTitle":     derived = yellow; break
      case "AiIcon":   derived = yellow; break
      case "AiValue":     derived = yellow; break
      case "AiVram":      derived = green; break
      case "AiBar":       derived = green; break
      case "ProcTitle":   derived = purple || blue; break
      case "ProcIcon":   derived = purple || blue; break
      case "ProcHeader":  derived = cyan; break
      case "ProcText":    derived = fg; break
      case "CaseIcon":    derived = blue; break
      case "Rule":        derived = mutedFg; break
      case "Label":       derived = fg; break
      case "GraphBg":     derived = selection || bgLight; break
      case "UsageWarn":   derived = yellow; break
      case "CpuSummary":  derived = fg; break
      case "GpuSummary":  derived = fg; break
      case "RamSpec":     derived = fg; break
      case "VramTotal":   derived = fg; break
      case "WifiEssid":   derived = fg; break
      case "WifiLink":    derived = fg; break
      case "DiskTotal":   derived = fg; break
      case "AiPct":       derived = fg; break
      case "AiInfo":      derived = fg; break
      case "CaseTitle":   derived = fg; break
      case "TabText":     derived = fg; break
      case "CardBg":      derived = c.background; break
      case "CardFg":      derived = fg; break
      case "Muted":       derived = c.muted || mutedFg; break
      case "Accent":      derived = blue; break
      case "Urgent":      derived = red; break
      case "Brand":       derived = c.splash_accent || blue; break
      case "Border":      derived = blue; break
      case "ChipFill":    derived = selection || bgLight; break
      case "ChipBorder":  derived = mutedFg; break
    }
    // Precedence: user override > theme-derived > plugin default.
    var v = (overrides && overrides[role.id]) || derived || role.fallback
    out[role.id] = String(v)
  }
  return out
}

// White / grey: a full monochrome base palette — white titles, light-grey
// values and graph lines, dark-grey graph backgrounds. Independent of any
// Omarchy theme; selected by appearanceMode === "grey" (via the Appearance
// tab's Theme dropdown). Per-role overrides still apply on top.
var GREYSCALE = {
  CpuTitle: "#ffffff", CpuPct: "#d0d0d0", CpuPower: "#c8c8c8",
  CpuIcon: "#ffffff", CpuTemp: "#c8c8c8",
  RamTitle: "#ffffff", RamUsed: "#c0c0c0", RamTemp: "#c8c8c8",
  RamIcon: "#ffffff",
  RamPsi: "#c8c8c8", SwapUsed: "#c0c0c0",
  GpuTitle: "#ffffff", GpuPct: "#d0d0d0", GpuPower: "#c8c8c8",
  GpuIcon: "#ffffff",
  GpuTemp: "#c8c8c8",
  VramTitle: "#ffffff", VramBar: "#c0c0c0", VramMclk: "#d0d0d0", VramTemp: "#c8c8c8",
  VramIcon: "#ffffff",
  TjOrange: "#b0b0b0",
  ExtraTitle: "#ffffff", ExtraTemp: "#c8c8c8", Fan: "#d0d0d0",
  ExtraIcon: "#ffffff",
  WifiTitle: "#ffffff", WifiDown: "#d0d0d0", WifiUp: "#c0c0c0",
  WifiIcon: "#ffffff",
  WifiTemp: "#c8c8c8", WifiBarLit: "#ffffff", WifiBarOff: "#4a4a4a",
  WifiGraphBg: "#303030", DiskBg: "#303030",
  DiskTitle: "#ffffff", DiskBar: "#c0c0c0", DiskTemp: "#c8c8c8",
  DiskIcon: "#ffffff",
  DiskRead: "#d0d0d0", DiskWrite: "#a0a0a0",
  AiTitle: "#ffffff", AiValue: "#e0e0e0", AiVram: "#c0c0c0",
  AiIcon: "#ffffff",
  AiBar: "#c0c0c0",
  ProcTitle: "#ffffff", ProcHeader: "#c8c8c8",
  ProcText: "#d0d0d0", CaseIcon: "#ffffff",
  ProcIcon: "#ffffff",
  Label: "#d0d0d0", Rule: "#555555", GraphBg: "#303030",
  UsageWarn: "#a0a0a0",
  CpuSummary: "#d0d0d0", GpuSummary: "#d0d0d0", RamSpec: "#d0d0d0",
  VramTotal: "#d0d0d0", WifiEssid: "#d0d0d0", WifiLink: "#d0d0d0",
  DiskTotal: "#d0d0d0", AiPct: "#d0d0d0", AiInfo: "#d0d0d0",
  CaseTitle: "#d0d0d0", TabText: "#d0d0d0",
  CardBg: "#1e1e1e", CardFg: "#f2f2f2", Muted: "#a6a6a6",
  Accent: "#e0e0e0", Urgent: "#ffffff", Brand: "#e0e0e0",
  Border: "#6a6a6a", ChipFill: "#404040", ChipBorder: "#6a6a6a"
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

// --- review2 A2: settings-scoped minimum-contrast guard ---
// The dashboard honours the user's role picks as-is; the settings surfaces
// must stay operable even if a pick lands almost on the card background.
// settingsSafeColor() below is what the settings tabs bind instead of the
// raw ui* roles. Raw override values stay stored, so the Appearance tab's
// swatches still show the pick.

// WCAG 2.x relative luminance. Accepts a QML colour ({r,g,b} in 0..1) or a
// "#rrggbb" string; components may be 0..1 or 0..255.
function _srgbChannel(v) {
  var x = v > 1 ? v / 255 : v
  return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4)
}

function _rgb(color) {
  if (color && typeof color === "object" && typeof color.r === "number")
    return color
  var m = /^#?([0-9a-f]{6})$/i.exec(String(color || "").trim())
  if (!m) return { r: 0, g: 0, b: 0 }
  var n = parseInt(m[1], 16)
  return { r: ((n >> 16) & 255) / 255, g: ((n >> 8) & 255) / 255, b: (n & 255) / 255 }
}

function relativeLuminance(color) {
  var c = _rgb(color)
  return 0.2126 * _srgbChannel(c.r) + 0.7152 * _srgbChannel(c.g) + 0.0722 * _srgbChannel(c.b)
}

// WCAG contrast ratio between two colours, 1..21.
function contrastRatio(a, b) {
  var la = relativeLuminance(a), lb = relativeLuminance(b)
  var hi = Math.max(la, lb), lo = Math.min(la, lb)
  return (hi + 0.05) / (lo + 0.05)
}

// Below this ratio a role is treated as unreadable on the settings surfaces.
var MIN_SETTINGS_CONTRAST = 2.0

// Fallback chain: effective colour -> un-overridden chrome value -> black or
// white chosen by the background's luminance (covers a background override
// that no chrome value can survive). Returns the effective value unchanged
// when it already passes, so normal picks are untouched.
function settingsSafeColor(effective, chromeBase, background) {
  if (contrastRatio(effective, background) >= MIN_SETTINGS_CONTRAST)
    return effective
  if (contrastRatio(chromeBase, background) >= MIN_SETTINGS_CONTRAST)
    return chromeBase
  return relativeLuminance(background) > 0.1791 ? "#000000" : "#ffffff"
}
