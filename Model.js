.pragma library

function glyphCode(s3, s7) {
  return (s3 ? 3 : 0) + (s7 ? 7 : 0)
}

function modelTitle(model) {
  return String(model) === "s3" ? "YoloCam S3" : "YoloCam S7"
}

var MAX_EVENT = 8192
var MAX_LABEL = 120
var MAX_ERROR = 200

function helperPathFromUrl(url) {
  var s = String(url || "")
  if (s.indexOf("file://") === 0) s = s.substring(7)
  else if (s.indexOf("qs://") === 0) s = s.substring(5)
  return s
}

function clip(s, n) {
  s = String(s || "")
  if (s.length > n) return s.substring(0, n)
  return s
}

function plain(s, n) {
  s = clip(s, n === undefined || n === null ? MAX_LABEL : n)
  s = s.replace(/[<>]/g, "")
  // OSC/DCS/PM/APC first (OmaPlayer marketplace #4395), then CSI, then leftover ESC.
  s = s.replace(/\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)?/g, "")
  s = s.replace(/\x1b[PX^_][^\x07\x1b]*(?:\x07|\x1b\\)?/g, "")
  s = s.replace(/\x1b\[[0-9;?]*[ -/]*[@-~]/g, "")
  s = s.replace(/\x1b./g, "")
  var out = ""
  for (var i = 0; i < s.length; i++) {
    var c = s.charCodeAt(i)
    if (c < 32 || c === 127 || (c >= 0x80 && c <= 0x9f)) continue
    if (c === 0x061c || c === 0x200e || c === 0x200f || c === 0xfeff) continue
    if (c >= 0x200b && c <= 0x200d) continue
    if (c >= 0x202a && c <= 0x202e) continue
    if (c >= 0x2066 && c <= 0x2069) continue
    out += s.charAt(i)
  }
  return out
}

function parseLine(text) {
  var raw = String(text || "").trim()
  if (!raw) return null
  if (raw.length > MAX_EVENT) return { event: "error", error: "event too large" }
  try { return JSON.parse(raw) } catch (e) { return { event: "error", error: "helper output was not JSON" } }
}

function previewFileUrl(path, seq, allowedRoot) {
  path = String(path || "")
  if (path.charAt(0) !== "/") return ""
  if (path.indexOf("..") !== -1) return ""
  if (path.indexOf("%") !== -1) return ""
  if (path.indexOf("://") !== -1) return ""
  if (path.indexOf("?") !== -1 || path.indexOf("#") !== -1) return ""
  if (!/^\/[A-Za-z0-9_./-]+$/.test(path)) return ""
  if (path.indexOf("/tmp/") === 0 || path === "/tmp") return ""
  if (path.indexOf("/var/tmp/") === 0 || path.indexOf("/dev/shm/") === 0) return ""
  if (!/\/preview-[ab]\.jpg$/.test(path)) return ""
  if (path.indexOf("/camy/") === -1) return ""
  if (allowedRoot) {
    var root = String(allowedRoot).replace(/\/+$/, "")
    if (!root || root.charAt(0) !== "/" || path.indexOf(root + "/") !== 0) return ""
  }
  return "file://" + path + "?" + seq
}

function safeIp(s) {
  s = plain(s, 64)
  return /^\d{1,3}(\.\d{1,3}){3}$/.test(s) ? s : ""
}

function safeVideo(s) {
  s = plain(s, 64)
  return /^\/dev\/video[0-9]+$/.test(s) ? s : ""
}

function shutterLabel(us) {
  var n = Number(us)
  if (!(n > 0)) return "—"
  var denom = Math.round(1000000 / n)
  return "1/" + denom
}

function zoomMult(raw) {
  var n = Number(raw)
  if (!(n > 0)) return 1
  var m = 0.0625 * n - 2.125
  if (m < 1) return 1
  if (m > 4) return 4
  return m
}

function zoomRaw(mult) {
  var m = Number(mult)
  if (!(m > 0)) m = 1
  var raw = Math.round((m + 2.125) / 0.0625)
  if (raw < 50) return 50
  if (raw > 98) return 98
  return raw
}

function zoomLabel(raw) {
  return zoomMult(raw).toFixed(1) + "×"
}

function sameValue(a, b) {
  if (a === b) return true
  if (a === undefined || b === undefined || a === null || b === null) return false
  return String(a) === String(b)
}

function evLabel(raw) {
  var n = Number(raw)
  if (isNaN(n)) return "0"
  var ev = (n - 8) * 0.5
  return (ev > 0 ? "+" : "") + ev.toFixed(1)
}

function enumLabel(options, value) {
  var v = String(value)
  for (var i = 0; i < options.length; i++) {
    if (String(options[i].value) === v) return options[i].label
  }
  return v
}

function isoTip() {
  return "Sensor gain (higher is brighter and grainier)."
}

function shutterTip() {
  return "Shutter speed."
}

function zoomTip() {
  return "Optical zoom."
}

function focusModeTip(mode) {
  switch (Number(mode)) {
    case 1:
      return "Single autofocus, pick a point on the preview."
    case 3:
      return "Continuous autofocus. The lens keeps focusing in the area you set."
    case 4:
      return "Face — the camera finds a face and tracks it."
    case 2:
      return "Manual — you focus the lens; the camera does not autofocus."
    default:
      return "Focus mode."
  }
}

function focusModeLabel(mode) {
  return enumLabel([
    { value: 1, label: "AF-S" },
    { value: 2, label: "Manual" },
    { value: 3, label: "AF-C" },
    { value: 4, label: "Face" }
  ], mode)
}

var TABS = [
  { id: "video", label: "Video" },
  { id: "image", label: "Image" },
  { id: "focus", label: "Focus" },
  { id: "zoom", label: "Zoom" },
  { id: "exposure", label: "Exposure" },
  { id: "wb", label: "WB" },
  { id: "audio", label: "Audio" },
  { id: "status", label: "Status" }
]

// Nerd Font Material glyphs (CaskaydiaMono), one per card title so a
// row is identifiable without reading it.
var CARD_ICONS = {
  "Orientation": "󰑵",
  "Frame rate": "󰥔",
  "Vertical flip": "󰈉",
  "HDMI color": "󰸌",
  "HDMI format": "󰡁",
  "HDMI output": "󰡁",
  "Resolution": "󰨇",
  "Sharpness": "󰉗",
  "Contrast": "󰐩",
  "Saturation": "󰕣",
  "Brightness": "󰃠",
  "Dynamic range": "󰃡",
  "Hue": "󰒞",
  "Gamma": "󰕚",
  "Vignette": "󰝥",
  "AF area": "󰒉",
  "Focus mode": "󰽎",
  "Focus speed": "󰓅",
  "Manual focus": "󰈐",
  "Lens correction": "󰋫",
  "Zoom": "󰍉",
  "Exposure": "󰄄",
  "EV": "󰃝",
  "Anti-flicker": "󰥜",
  "ISO": "󰌳",
  "Shutter": "󱎫",
  "Aperture": "󰄊",
  "HDR": "󰵏",
  "Lock": "󰌾",
  "White balance": "󰖨",
  "WB": "󰔏",
  "Tone": "󰕹",
  "Picker": "󰈋",
  "Red offset": "󰌁",
  "Blue offset": "󰌁",
  "WB lock": "󰌾",
  "Volume": "󰕾",
  "Delay (ms)": "󰔛",
  "Input": "󰍬",
  "Auto gain": "󰓃",
  "Noise cancellation": "󰗅",
  "Model": "󰄀",
  "Firmware": "󰚥",
  "Serial": "󰓹",
  "Control": "󰛳",
  "UVC": "󰕓",
  "Lens": "󰋫"
}

function cardIcon(title) {
  return CARD_ICONS[String(title || "")] || "󰘮"
}

function tabOptions() {
  return TABS.map(function(t) { return { value: t.id, label: t.label } })
}

function eventForSelected(ev, selectedModel) {
  if (!ev || ev.model === undefined || ev.model === null || ev.model === "") return true
  return String(ev.model) === String(selectedModel || "s7")
}

function afSize(mode, box) {
  mode = Number(mode)
  box = Number(box)
  if (mode === 1) return box === 1 ? 0.07 : (box === 2 ? 0.045 : 0.10)
  if (mode === 3) return box === 1 ? 0.72 : (box === 2 ? 0.50 : 0.92)
  return 0
}

function boxAt(cx, cy, size) {
  size = Math.max(0.03, Math.min(1, Number(size)))
  var x = Math.max(0, Math.min(1 - size, Number(cx) - size / 2))
  var y = Math.max(0, Math.min(1 - size, Number(cy) - size / 2))
  return { x: x, y: y, w: size, h: size }
}

function clampRect(r) {
  if (!r) return { x: 0, y: 0, w: 0.2, h: 0.2 }
  var x = Number(r.x), y = Number(r.y), w = Math.abs(Number(r.w)), h = Math.abs(Number(r.h))
  if (!(w > 0) || !(h > 0) || !isFinite(x) || !isFinite(y)) return { x: 0, y: 0, w: 0.2, h: 0.2 }
  if (x < 0) { w += x; x = 0 }
  if (y < 0) { h += y; y = 0 }
  w = Math.max(0.03, Math.min(1 - x, w))
  h = Math.max(0.03, Math.min(1 - y, h))
  if (x + w > 1) x = Math.max(0, 1 - w)
  if (y + h > 1) y = Math.max(0, 1 - h)
  return { x: x, y: y, w: w, h: h }
}

function afRegion(mode, box) {
  var size = afSize(mode, box)
  if (!(size > 0)) return null
  return boxAt(0.5, 0.5, size)
}

function previewNorm(frameW, frameH, mx, my) {
  var ar = 16 / 9
  var fw = Math.max(1, Number(frameW) - 2)
  var fh = Math.max(1, Number(frameH) - 2)
  var boxW, boxH, ox, oy
  if (fw / fh > ar) {
    boxH = fh
    boxW = fh * ar
    ox = (fw - boxW) / 2 + 1
    oy = 1
  } else {
    boxW = fw
    boxH = fw / ar
    ox = 1
    oy = (fh - boxH) / 2 + 1
  }
  var nx = (Number(mx) - ox) / boxW
  var ny = (Number(my) - oy) / boxH
  var inside = nx >= 0 && nx <= 1 && ny >= 0 && ny <= 1
  return { x: nx, y: ny, inside: inside }
}
