// 色の読み取りと形式の変換。色は 0〜1 の r, g, b, a で持つ。

function clamp(value, low, high) { return Math.max(low, Math.min(high, value)) }

function number(text, whole) {
  return /%$/.test(text) ? parseFloat(text) / 100 * whole : parseFloat(text)
}

function parse(text) {
  var value = String(text || "").trim().toLowerCase()
  if (value.length > 64) return null
  var hex = /^#([0-9a-f]{3,4}|[0-9a-f]{6}|[0-9a-f]{8})$/.exec(value)
  if (hex) {
    var digits = hex[1].length <= 4 ? hex[1].replace(/./g, "$&$&") : hex[1]
    var parts = digits.match(/../g).map(function(pair) { return parseInt(pair, 16) / 255 })
    return { r: parts[0], g: parts[1], b: parts[2], a: parts.length > 3 ? parts[3] : 1 }
  }
  var call = /^(rgb|hsl|oklch)a?\(([^()]+)\)$/.exec(value)
  if (!call) return null
  var args = call[2].trim().split(/[\s,\/]+/)
  if (args.length < 3 || args.length > 4) return null
  if (!args.every(function(arg) { return /^[+-]?(\d+\.?\d*|\.\d+)(%|deg)?$/.test(arg) })) return null
  var alpha = args.length > 3 ? clamp(number(args[3], 1), 0, 1) : 1
  if (call[1] === "rgb")
    return { r: clamp(number(args[0], 255) / 255, 0, 1), g: clamp(number(args[1], 255) / 255, 0, 1), b: clamp(number(args[2], 255) / 255, 0, 1), a: alpha }
  if (call[1] === "hsl")
    return fromHsl(parseFloat(args[0]), clamp(parseFloat(args[1]) / 100, 0, 1), clamp(parseFloat(args[2]) / 100, 0, 1), alpha)
  return fromOklch(clamp(number(args[0], 1), 0, 1), Math.max(0, number(args[1], 0.4)), parseFloat(args[2]), alpha)
}

function toHsl(c) {
  var max = Math.max(c.r, c.g, c.b), min = Math.min(c.r, c.g, c.b)
  var light = (max + min) / 2, delta = max - min
  if (delta < 1e-9) return { h: 0, s: 0, l: light }
  var hue = max === c.r ? (c.g - c.b) / delta + (c.g < c.b ? 6 : 0)
    : max === c.g ? (c.b - c.r) / delta + 2 : (c.r - c.g) / delta + 4
  return { h: hue * 60, s: delta / (1 - Math.abs(2 * light - 1)), l: light }
}

function fromHsl(h, s, l, a) {
  var hue = ((h % 360) + 360) % 360
  function channel(n) {
    var k = (n + hue / 30) % 12
    return l - s * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1))
  }
  return { r: channel(0), g: channel(8), b: channel(4), a: a === undefined ? 1 : a }
}

function linear(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
function gamma(v) { return v <= 0.0031308 ? v * 12.92 : 1.055 * Math.pow(v, 1 / 2.4) - 0.055 }

function toOklch(c) {
  var r = linear(c.r), g = linear(c.g), b = linear(c.b)
  var l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
  var m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
  var s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
  var A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
  var B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
  var chroma = Math.sqrt(A * A + B * B)
  var hue = chroma < 1e-4 ? 0 : (Math.atan2(B, A) * 180 / Math.PI + 360) % 360
  return { l: 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s, c: chroma, h: hue }
}

function fromOklch(L, C, H, a) {
  var A = C * Math.cos(H * Math.PI / 180), B = C * Math.sin(H * Math.PI / 180)
  var l = Math.pow(L + 0.3963377774 * A + 0.2158037573 * B, 3)
  var m = Math.pow(L - 0.1055613458 * A - 0.0638541728 * B, 3)
  var s = Math.pow(L - 0.0894841775 * A - 1.291485548 * B, 3)
  function out(v) { return clamp(gamma(v), 0, 1) }
  return {
    r: out(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
    g: out(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
    b: out(-0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s),
    a: a === undefined ? 1 : a
  }
}

function round(value, digits) { return String(+value.toFixed(digits)) }

function format(c, name) {
  var alpha = c.a < 1 ? " / " + round(c.a, 2) : ""
  var bytes = [c.r, c.g, c.b].map(function(v) { return Math.round(v * 255) })
  if (name === "RGB") return "rgb(" + bytes.join(" ") + alpha + ")"
  if (name === "HSL") {
    var hsl = toHsl(c)
    return "hsl(" + round(hsl.h, 0) + " " + round(hsl.s * 100, 0) + "% " + round(hsl.l * 100, 0) + "%" + alpha + ")"
  }
  if (name === "OKLCH") {
    var ok = toOklch(c)
    return "oklch(" + round(ok.l * 100, 1) + "% " + round(ok.c, 3) + " " + round(ok.h, 1) + alpha + ")"
  }
  if (c.a < 1) bytes.push(Math.round(c.a * 255))
  return "#" + bytes.map(function(v) { return ("0" + v.toString(16)).slice(-2) }).join("")
}

if (typeof module !== "undefined")
  module.exports = { parse: parse, format: format, toHsl: toHsl, fromHsl: fromHsl }
