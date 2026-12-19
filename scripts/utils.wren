import "hkos" for Sys

class Utils {
  // -------------------------------------------------------------------
  // Logging
  // -------------------------------------------------------------------

  static useColor {
    if (__useColor == null) {
      var term = Sys.getenv("TERM")
      __useColor = term != null && term != "" && term != "dumb"
    }
    return __useColor
  }

  static paint(color, text) {
    if (!Utils.useColor) return text
    var codes = {
      "red": "\x1b[31m", "green": "\x1b[32m", "yellow": "\x1b[33m",
      "blue": "\x1b[34m", "cyan": "\x1b[36m", "bold": "\x1b[1m"
    }
    return codes[color] + text + "\x1b[0m"
  }

  static log(msg)  { System.print(Utils.paint("cyan", "[hk-build] ") + msg) }
  static info(msg) { System.print(Utils.paint("blue", "[info]  ") + msg) }
  static ok(msg)   { System.print(Utils.paint("green", "[ok]    ") + msg) }
  static warn(msg) { System.print(Utils.paint("yellow", "[warn]  ") + msg) }
  static err(msg)  { System.print(Utils.paint("red", "[error] ") + msg) }

  static step(n, total, msg) {
    System.print(Utils.paint("bold", "\n[%(n)/%(total)] ") + msg)
  }

  static die(msg) {
    Utils.err(msg)
    Sys.exit(1)
  }

  // -------------------------------------------------------------------
  // Shell helpers
  // -------------------------------------------------------------------

  // Cytuje string dla /bin/sh: kazdy ' zamieniany jest na '\'' (single-quote escaping).
  static shellQuote(s) {
    return "'" + s.toString.replace("'", "'\\''") + "'"
  }

  static abspath(path) {
    if (path.startsWith("/")) return path
    return Sys.cwd() + "/" + path
  }

  // Wykonuje komende w shellu. Zwraca kod wyjscia (0 = sukces).
  static run(cmd, quiet) {
    if (!quiet) Utils.info("$ " + cmd)
    return Sys.runRaw(cmd)
  }
  static run(cmd) { Utils.run(cmd, false) }

  // true gdy komenda zakonczyla sie kodem 0
  static runOk(cmd, quiet) { Utils.run(cmd, quiet) == 0 }
  static runOk(cmd) { Utils.run(cmd, false) == 0 }

  // Jak run(), ale zabija caly build jesli komenda sie nie powiedzie
  static runOrDie(cmd, errMsg) {
    var code = Utils.run(cmd, false)
    if (code != 0) {
      var m = errMsg == null ? "Komenda nie powiodla sie: " + cmd : errMsg
      Utils.die(m + " (kod wyjscia: %(code))")
    }
    return code
  }
  static runOrDie(cmd) { Utils.runOrDie(cmd, null) }

  // Uruchamia komende przez bash z pipefail (potrzebne przy `... | tee log`).
  static bash(script) {
    return "bash -o pipefail -c " + Utils.shellQuote(script)
  }

  // Wykonuje komende i zwraca stdout bez koncowych bialych znakow (null gdy blad uruchomienia)
  static capture(cmd) {
    var r = Sys.captureRaw(cmd)
    return r[1].trimEnd()
  }

  // Jak capture, ale zwraca tez kod wyjscia: [kod, stdout]
  static captureStatus(cmd) {
    var r = Sys.captureRaw(cmd)
    return [r[0], r[1].trimEnd()]
  }

  // -------------------------------------------------------------------
  // Filesystem helpers
  // -------------------------------------------------------------------

  static fileExists(path) { Sys.exists(path) && !Sys.isDir(path) }
  static dirExists(path) { Sys.isDir(path) }

  static mkdirP(path) {
    return Utils.runOrDie("mkdir -p " + Utils.shellQuote(path),
        "Nie udalo sie utworzyc katalogu: " + path)
  }

  static rmRf(path) {
    // ochronka przed przypadkowym rm -rf / lub rm -rf ~
    if (path == "" || path == "/" || path == "~") {
      Utils.die("Odmowa wykonania rm_rf na niebezpiecznej sciezce: '%(path)'")
    }
    return Utils.run("rm -rf -- " + Utils.shellQuote(path))
  }

  static basename(path) {
    var i = path.indexOf("/")
    var last = path
    while (i != -1) {
      last = last[i + 1..-1]
      i = last.indexOf("/")
    }
    return last
  }

  static dirname(path) {
    var parts = path.split("/")
    if (parts.count <= 1) return "."
    var d = parts[0..-2].join("/")
    return d == "" ? "/" : d
  }

  static readFile(path) { Sys.readFile(path) }

  static writeFile(path, content) {
    if (!Sys.writeFile(path, content)) Utils.die("Nie mozna zapisac pliku '%(path)'")
  }

  static appendFile(path, content) {
    if (!Sys.appendFile(path, content)) Utils.die("Nie mozna dopisac do pliku '%(path)'")
  }

  // -------------------------------------------------------------------
  // Kolekcje (Map w Wren nie gwarantuje kolejnosci - sortujemy klucze)
  // -------------------------------------------------------------------

  // Leksykograficzne porownanie bajtowe (String w Wren nie ma operatora <)
  static strLess(a, b) {
    var x = a.bytes
    var y = b.bytes
    var n = x.count < y.count ? x.count : y.count
    for (i in 0...n) {
      if (x[i] != y[i]) return x[i] < y[i]
    }
    return x.count < y.count
  }

  static sortedKeys(map) {
    var keys = map.keys.toList
    keys.sort { |a, b| Utils.strLess(a, b) }
    return keys
  }

  static contains(list, item) {
    for (x in list) if (x == item) return true
    return false
  }

  static startsWithAny(s, prefixes) {
    for (p in prefixes) if (s.startsWith(p)) return true
    return false
  }

  static lower(s) {
    return s.bytes.map { |b| (b >= 65 && b <= 90) ? String.fromByte(b + 32) : String.fromByte(b) }.join("")
  }

  static padRight(s, n) {
    var out = s
    while (out.count < n) out = out + " "
    return out
  }

  // -------------------------------------------------------------------
  // Detekcja systemu
  // -------------------------------------------------------------------

  static nproc {
    var n = Num.fromString(Utils.capture("nproc 2>/dev/null"))
    return n == null ? 4 : n
  }

  // -------------------------------------------------------------------
  // Parsowanie / porownywanie wersji jadra (np. "7.3", "7.3.1", "6.18.5")
  // -------------------------------------------------------------------

  static isDigits(s) {
    if (s.count == 0) return false
    for (c in s.bytes) if (c < 48 || c > 57) return false
    return true
  }

  // Zwraca {"major":, "minor":, "patch":, "raw":} lub null
  static parseKernelVersion(v) {
    var s = v.toString
    var p = s.split(".")
    if (p.count < 2 || p.count > 3) return null
    for (x in p) if (!Utils.isDigits(x)) return null
    return {
      "major": Num.fromString(p[0]),
      "minor": Num.fromString(p[1]),
      "patch": p.count == 3 ? Num.fromString(p[2]) : 0,
      "raw": s
    }
  }

  // -1, 0, 1
  static compareVersions(a, b) {
    var va = Utils.parseKernelVersion(a)
    var vb = Utils.parseKernelVersion(b)
    if (va == null || vb == null) return 0
    for (k in ["major", "minor", "patch"]) {
      if (va[k] != vb[k]) return va[k] < vb[k] ? -1 : 1
    }
    return 0
  }

  static versionAtLeast(v, minV) { Utils.compareVersions(v, minV) >= 0 }
}
