.pragma library
// Text to Nix values and back, for OptionForm.qml. Nothing here reads or
// changes a property, so tst_js.qml tests it without a form.

// nixpkgs documentation is hard-wrapped prose -- real newlines at about
// seventy columns, meant for a terminal. PlainText honours them, so the
// text would wrap at the author's width rather than this card's. Single
// breaks become spaces and blank lines stay as paragraph breaks, which
// is what the source meant rather than what it contains.
function reflow(s) {
  return String(s || "")
    .replace(/\r/g, "")
    .replace(/\{[a-z]+\}`([^`]*)`/g, "$1")
    .split("\n")
    .map(function (line) {
      var m = /^\s*:::\s*\{\.(\w+)\}\s*$/.exec(line)
      if (m) return m[1].charAt(0).toUpperCase() + m[1].slice(1) + ":"
      return /^\s*:::\s*$/.test(line) ? "" : line
    })
    .join("\n")
    .split(/\n[ \t]*\n/)
    .map(function (p) { return p.replace(/\n[ \t]*/g, " ").trim() })
    .filter(function (p) { return p.length > 0 })
    .join("\n\n")
}

function quoteString(s) {
  return "\"" + s.replace(/\\/g, "\\\\").replace(/"/g, "\\\"")
    .replace(/\n/g, "\\n").replace(/\t/g, "\\t").replace(/\r/g, "\\r")
    .replace(/\$\{/g, "\\${") + "\""
}

function decodeString(s) {
  if (!/^"(?:[^"\\$]|\$(?!\{)|\\(?:["\\nrt]|\$\{))*"$/.test(s)) return null
  return s.slice(1, -1).replace(/\\(\$\{|["\\nrt])/g, function (_, escape) {
    return escape === "n" ? "\n" : escape === "r" ? "\r" : escape === "t" ? "\t" : escape
  })
}

function parseList(value, item) {
  var outer = /^\[\s*([\s\S]*?)\s*\]$/.exec(value.trim())
  if (!outer) return null
  var body = outer[1], out = [], end = 0
  var token = /"(?:[^"\\$]|\$(?!\{)|\\(?:["\\nrt]|\$\{))*"|-?(?:0|[1-9][0-9]*)/g
  var match
  while ((match = token.exec(body)) !== null) {
    if (body.slice(end, match.index).trim()) return null
    var word = match[0]
    if (item === "string") {
      var decoded = decodeString(word)
      if (decoded === null || decoded.indexOf("\n") >= 0) return null
      out.push(decoded)
    } else if (item === "integer" && /^-?(0|[1-9][0-9]*)$/.test(word)) out.push(word)
    else return null
    end = token.lastIndex
  }
  return body.slice(end).trim() ? null : out
}

// Whether one item per line gives these items back. A blank line is
// dropped, and a lone "[ ]" means the empty list, so neither does (#117).
function linesHold(items) {
  return items.every(function (item) { return item.trim().length > 0 })
    && !(items.length === 1 && items[0].trim() === "[ ]")
}

function decimalLess(a, b) {
  a = String(a); b = String(b)
  if (a === "-0") a = "0"
  if (b === "-0") b = "0"
  if (a.charAt(0) === "-" && b.charAt(0) !== "-") return true
  if (a.charAt(0) !== "-" && b.charAt(0) === "-") return false
  if (a.charAt(0) === "-") {
    a = a.slice(1); b = b.slice(1)
    return a.length !== b.length ? a.length > b.length : a > b
  }
  return a.length !== b.length ? a.length < b.length : a < b
}

function stepDecimal(value, direction) {
  if (!/^-?(0|[1-9][0-9]*)$/.test(value)) return value
  var negative = value.charAt(0) === "-"
  var digits = negative ? value.slice(1) : value
  var add = negative ? direction < 0 : direction > 0
  if (digits === "0" && !add) return direction < 0 ? "-1" : "1"
  var carry = 1, out = ""
  for (var i = digits.length - 1; i >= 0; i--) {
    var n = digits.charCodeAt(i) - 48 + (add ? carry : -carry)
    if (n === 10) { n = 0; carry = 1 }
    else if (n === -1) { n = 9; carry = 1 }
    else carry = 0
    out = String.fromCharCode(48 + n) + out
  }
  if (add && carry) out = "1" + out
  out = out.replace(/^0+(?=\d)/, "")
  return (negative && out !== "0" ? "-" : "") + out
}
