import "hkos" for Sys

class HK {
  // -------------------------------------------------------------------
  // helpery tekstowe
  // -------------------------------------------------------------------

  static len_(s) { s.bytes.count }

  // s[from..-1] odporne na from >= dlugosc
  static tail_(s, from) {
    if (from >= HK.len_(s)) return ""
    return s[from..-1]
  }

  static head_(s, n) {
    if (n <= 0) return ""
    return s[0...n]
  }

  static isWordChar_(c) {
    var b = c.bytes[0]
    return (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) ||
           b == 95 || b == 45 || b == 46
  }

  // -------------------------------------------------------------------
  // wartosci
  // -------------------------------------------------------------------

  static unescape_(s) {
    var out = ""
    var i = 0
    var n = HK.len_(s)
    while (i < n) {
      var c = s[i]
      if (c == "\\" && i + 1 < n) {
        var d = s[i + 1]
        if (d == "n") {
          out = out + "\n"
        } else if (d == "t") {
          out = out + "\t"
        } else if (d == "r") {
          out = out + "\r"
        } else if (d == "\"") {
          out = out + "\""
        } else if (d == "\\") {
          out = out + "\\"
        } else {
          out = out + c + d
        }
        i = i + 2
      } else {
        out = out + c
        i = i + 1
      }
    }
    return out
  }

  static isInt_(raw) {
    var s = raw.startsWith("-") ? HK.tail_(raw, 1) : raw
    if (s.count == 0) return false
    for (b in s.bytes) if (b < 48 || b > 57) return false
    return true
  }

  // string / number / bool.  "X.Y" i "X.Y.Z" zawsze zostaja stringami (wersje jadra!).
  static parseScalar_(rawIn) {
    var raw = rawIn.trim()
    if (raw == "") return ""
    if (HK.len_(raw) >= 2 && raw.startsWith("\"") && raw.endsWith("\"")) {
      return HK.unescape_(raw[1...(HK.len_(raw) - 1)])
    }
    var lower = raw.bytes.map { |b| (b >= 65 && b <= 90) ? String.fromByte(b + 32) : String.fromByte(b) }.join("")
    if (lower == "true") return true
    if (lower == "false") return false
    if (HK.isInt_(raw)) return Num.fromString(raw)
    return raw
  }

  // Zwraca [wartosc, nowyIndeks]
  static parseValue_(valueStr, lines, idx) {
    var v = valueStr.trim()
    var newIdx = idx

    if (v.startsWith("[") && !v.endsWith("]")) {
      // tablica wieloliniowa
      var buffer = [v]
      var cur = idx
      while (cur + 1 < lines.count) {
        cur = cur + 1
        var l = lines[cur]
        var t = l.trim()
        if (t.startsWith("!")) continue
        buffer.add(t)
        if (t.endsWith("]")) break
      }
      v = buffer.join(" ")
      newIdx = cur
    }

    if (v.startsWith("[") && v.endsWith("]")) {
      var inner = v[1...(HK.len_(v) - 1)]
      var items = []
      var curItem = ""
      var inQuotes = false
      var i = 0
      var n = HK.len_(inner)
      while (i < n) {
        var c = inner[i]
        if (c == "\\" && inQuotes && i + 1 < n) {
          curItem = curItem + c + inner[i + 1]
          i = i + 2
          continue
        }
        if (c == "\"") {
          inQuotes = !inQuotes
          curItem = curItem + c
        } else if (c == "," && !inQuotes) {
          items.add(HK.parseScalar_(curItem))
          curItem = ""
        } else {
          curItem = curItem + c
        }
        i = i + 1
      }
      if (curItem.trim() != "") items.add(HK.parseScalar_(curItem))
      return [items, newIdx]
    }

    return [HK.parseScalar_(v), newIdx]
  }

  static setNested_(map, path, value) {
    var node = map
    for (i in 0...(path.count - 1)) {
      var k = path[i]
      if (!(node[k] is Map)) node[k] = {}
      node = node[k]
    }
    node[path[-1]] = value
  }

  static splitDots_(keyIn) {
    var key = keyIn.trim()
    if (HK.len_(key) >= 2 && key.startsWith("\"") && key.endsWith("\"")) {
      return [key[1...(HK.len_(key) - 1)]]
    }
    var parts = []
    for (p in key.split(".")) if (p != "") parts.add(p)
    return parts
  }

  static fullPath_(depthStack, depth, keyParts) {
    var full = []
    for (d in 1...depth) {
      var ps = depthStack[d]
      if (ps != null) for (p in ps) full.add(p)
    }
    for (p in keyParts) full.add(p)
    return full
  }

  // -------------------------------------------------------------------
  // parsowanie
  // -------------------------------------------------------------------

  // Zwraca zagniezdzona mape sekcji.
  static parse(content) {
    var result = {}
    var currentSection = null
    var depthStack = {}
    var lines = content.split("\n")

    var i = 0
    while (i < lines.count) {
      var line = lines[i].trim()

      if (line == "" || line.startsWith("!")) {
        i = i + 1
        continue
      }

      // sekcja [nazwa]
      if (line.startsWith("[") && line.endsWith("]") && HK.len_(line) > 2) {
        var name = line[1...(HK.len_(line) - 1)]
        var valid = true
        for (c in name) if (!HK.isWordChar_(c)) valid = false
        if (valid) {
          currentSection = {}
          result[name] = currentSection
          depthStack = {}
          i = i + 1
          continue
        }
      }

      if (currentSection == null) {
        i = i + 1
        continue
      }

      // "-> key => value" lub "-> mapname"
      var gt = line.indexOf(">")
      if (line.startsWith("-") && gt > 0) {
        var dashes = HK.head_(line, gt)
        var allDashes = true
        for (b in dashes.bytes) if (b != 45) allDashes = false
        if (allDashes) {
          var depth = gt
          var rest = HK.tail_(line, gt + 1).trim()

          var eq = rest.indexOf("=")
          var hasKey = eq > 0 && eq + 1 < HK.len_(rest) && rest[eq + 1] == ">"

          if (hasKey) {
            var key = HK.head_(rest, eq).trim()
            var val = HK.tail_(rest, eq + 2)
            var pv = HK.parseValue_(val, lines, i)
            i = pv[1]
            var keyParts = HK.splitDots_(key)
            if (depth == 1) {
              depthStack = {1: keyParts}
              HK.setNested_(currentSection, keyParts, pv[0])
            } else {
              var full = HK.fullPath_(depthStack, depth, keyParts)
              depthStack[depth] = keyParts
              HK.setNested_(currentSection, full, pv[0])
            }
          } else {
            var keyParts = HK.splitDots_(rest)
            if (depth == 1) {
              depthStack = {1: keyParts}
              HK.setNested_(currentSection, keyParts, {})
            } else {
              var full = HK.fullPath_(depthStack, depth, keyParts)
              depthStack[depth] = keyParts
              HK.setNested_(currentSection, full, {})
            }
          }
        }
      }

      i = i + 1
    }

    return result
  }

  static loadFile(path) {
    var content = Sys.readFile(path)
    if (content == null) Fiber.abort("hk_parser: nie mozna otworzyc pliku '%(path)'")
    return HK.parse(content)
  }

  // -------------------------------------------------------------------
  // dostep po sciezce / scalanie
  // -------------------------------------------------------------------

  // "sekcja.klucz.podklucz", z obsluga indeksu klucz[0]. Zwraca null gdy brak.
  static getByPath(config, path) {
    var node = config
    for (p in HK.splitDots_(path)) {
      var b = p.indexOf("[")
      if (b > 0 && p.endsWith("]")) {
        var base = HK.head_(p, b)
        var idx = Num.fromString(p[(b + 1)...(HK.len_(p) - 1)])
        if (!(node is Map)) return null
        node = node[base]
        if (!(node is List) || idx == null || idx >= node.count) return null
        node = node[idx]
      } else {
        if (!(node is Map)) return null
        node = node[p]
      }
      if (node == null) return null
    }
    return node
  }

  static get(config, path, default_) {
    var v = HK.getByPath(config, path)
    return v == null ? default_ : v
  }
  static get(config, path) { HK.getByPath(config, path) }

  static clone(v) {
    if (v is Map) {
      var m = {}
      for (k in v.keys) m[k] = HK.clone(v[k])
      return m
    }
    if (v is List) return v.map { |x| HK.clone(x) }.toList
    return v
  }

  // Glebokie scalanie: wartosci z overlay nadpisuja base; mapy scalane rekurencyjnie;
  // klucz konczacy sie na "+" dopisuje elementy do listy z base.
  static merge(base, overlay) {
    var out = HK.clone(base)
    HK.mergeInto_(out, overlay)
    return out
  }

  static mergeInto_(target, overlay) {
    for (k in overlay.keys) {
      var v = overlay[k]
      if (k.endsWith("+") && k.count > 1) {
        var real = HK.head_(k, HK.len_(k) - 1)
        var cur = target[real]
        if (cur is List && v is List) {
          for (x in v) cur.add(HK.clone(x))
        } else {
          target[real] = HK.clone(v)
        }
      } else if (v is Map && target[k] is Map) {
        HK.mergeInto_(target[k], v)
      } else {
        target[k] = HK.clone(v)
      }
    }
  }

  // -------------------------------------------------------------------
  // interpolacja ${...}
  // -------------------------------------------------------------------

  static resolveString_(config, s, depth) {
    if (depth > 10) {
      Fiber.abort("hk_parser: mozliwy cykl interpolacji (zbyt glebokie zagniezdzenie) w: %(s)")
    }
    var out = ""
    var i = 0
    var n = HK.len_(s)
    var count = 0
    while (i < n) {
      if (s[i] == "$" && i + 1 < n && s[i + 1] == "{") {
        var end = HK.tail_(s, i + 2).indexOf("}")
        if (end >= 0) {
          var ref = s[(i + 2)...(i + 2 + end)]
          count = count + 1
          if (ref.startsWith("env:")) {
            var v = Sys.getenv(HK.tail_(ref, 4))
            out = out + (v == null ? "" : v)
          } else {
            var val = HK.getByPath(config, ref)
            if (val == null) Fiber.abort("hk_parser: nieprawidlowa referencja interpolacji '%(ref)'")
            if (val is List || val is Map) {
              Fiber.abort("hk_parser: nie mozna interpolowac tablicy/mapy: '%(ref)'")
            }
            out = out + val.toString
          }
          i = i + 2 + end + 1
          continue
        }
      }
      out = out + s[i]
      i = i + 1
    }
    if (count > 0 && out.contains("${")) return HK.resolveString_(config, out, depth + 1)
    return out
  }

  // Rozwiazuje ${...} w calej konfiguracji (rekurencyjnie, in-place)
  static resolveInterpolations(config) {
    HK.walk_(config, config)
    return config
  }

  static walk_(config, node) {
    if (node is Map) {
      for (k in node.keys.toList) {
        var v = node[k]
        if (v is String && v.contains("${")) {
          node[k] = HK.resolveString_(config, v, 0)
        } else if (v is Map || v is List) {
          HK.walk_(config, v)
        }
      }
    } else if (node is List) {
      for (i in 0...node.count) {
        var v = node[i]
        if (v is String && v.contains("${")) {
          node[i] = HK.resolveString_(config, v, 0)
        } else if (v is Map || v is List) {
          HK.walk_(config, v)
        }
      }
    }
  }
}
