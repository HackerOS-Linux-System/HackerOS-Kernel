import "./utils" for Utils

class Source {
  static detectDownloader_() {
    if (Utils.runOk("command -v curl > /dev/null 2>&1", true)) return "curl"
    if (Utils.runOk("command -v wget > /dev/null 2>&1", true)) return "wget"
    return null
  }

  static download_(url, dest, tool) {
    var u = Utils.shellQuote(url)
    var d = Utils.shellQuote(dest)
    if (tool == "curl") return Utils.run("curl -fL --retry 3 -o %(d) %(u)") == 0
    return Utils.run("wget --tries=3 -O %(d) %(u)") == 0
  }

  static fetchText_(url, tool) {
    var u = Utils.shellQuote(url)
    var r = tool == "curl" ? Utils.captureStatus("curl -fsL %(u)") : Utils.captureStatus("wget -qO- %(u)")
    return r[0] == 0 ? r[1] : null
  }

  // Wyciaga wartosc stringa JSON po kluczu w podanym fragmencie, np. "version": "7.3.4"
  static jsonString_(segment, key) {
    var marker = "\"%(key)\""
    var at = segment.indexOf(marker)
    if (at < 0) return null
    var rest = segment[(at + marker.bytes.count)..-1]
    var colon = rest.indexOf(":")
    if (colon < 0) return null
    rest = rest[(colon + 1)..-1].trim()
    if (!rest.startsWith("\"")) return null
    rest = rest[1..-1]
    var end = rest.indexOf("\"")
    if (end < 0) return null
    return end == 0 ? "" : rest[0...end]
  }

  // Najnowsza stabilna wersja z kernel.org (releases.json) albo null.
  // Struktura: lista obiektow z kluczami alfabetycznie ("moniker" przed "version").
  static detectLatestStable(minVersion, tool) {
    Utils.info("Sprawdzanie najnowszej stabilnej wersji jadra na kernel.org...")
    var json = Source.fetchText_("https://www.kernel.org/releases.json", tool)
    if (json == null) {
      Utils.warn("Nie udalo sie pobrac releases.json - uzyje wersji bazowej z config.hk.")
      return null
    }

    var best = null
    var segments = json.split("\"moniker\"")
    for (i in 1...segments.count) {
      var seg = segments[i]
      var colon = seg.indexOf(":")
      if (colon < 0) continue
      var moniker = seg[(colon + 1)..-1].trim()
      if (!moniker.startsWith("\"stable\"")) continue
      var version = Source.jsonString_(seg, "version")
      if (version == null) continue
      if (version.startsWith("v")) version = version[1..-1]
      if (Utils.parseKernelVersion(version) == null) continue
      if (best == null || Utils.compareVersions(version, best) > 0) best = version
    }

    if (best != null && minVersion != null && Utils.compareVersions(best, minVersion) < 0) {
      Utils.warn("Wykryta wersja %(best) jest starsza niz min_version %(minVersion) - ignoruje.")
      return null
    }
    return best
  }

  // Zapewnia obecnosc zrodel jadra w katalogu docelowym.
  // paths: {"src_dir", "kernel_src", "build_dir"}; edition: nazwa edycji.
  // Zwraca wersje faktycznie uzyta do builda.
  static ensureKernelSource(cfg, paths, edition) {
    var sc = cfg["source"]
    var baseVersion = sc["base_version"].toString
    var resolved = baseVersion

    var tool = Source.detectDownloader_()

    if (sc["auto_latest"] == true) {
      if (tool == null) Utils.die("Brak curl i wget - zainstaluj jedno z nich.")
      var latest = Source.detectLatestStable(sc["min_version"].toString, tool)
      if (latest != null) {
        Utils.ok("Najnowsza wykryta wersja stabilna: " + latest)
        resolved = latest
      } else {
        Utils.warn("Pozostaje przy wersji bazowej z config.hk: " + baseVersion)
      }
    }

    var minV = sc["min_version"].toString
    if (!Utils.versionAtLeast(resolved, minV)) {
      Utils.die("Wersja jadra %(resolved) jest nizsza niz wymagane minimum %(minV). Ten build wspiera Linux %(minV) i nowsze.")
    }

    Utils.mkdirP(paths["src_dir"])

    var dirName = "linux-%(resolved)-%(edition)"
    var dirPath = paths["src_dir"] + "/" + dirName

    if (Utils.dirExists(dirPath) && Utils.fileExists(dirPath + "/Makefile")) {
      Utils.ok("Zrodla jadra %(resolved) (%(edition)) juz obecne, pomijam pobieranie.")
    } else {
      var major = resolved.split(".")[0]
      var tarball = "linux-%(resolved).tar.xz"
      var tarballPath = paths["build_dir"] + "/" + tarball
      var mirror = sc["mirror"] == null ? "https://cdn.kernel.org/pub/linux/kernel/v%(major).x/" : sc["mirror"]
      if (!mirror.endsWith("/")) mirror = mirror + "/"
      var url = mirror + tarball

      Utils.mkdirP(paths["build_dir"])

      var tarFlag = "-xJf"
      var gzPath = paths["build_dir"] + "/linux-%(resolved).tar.gz"
      if (Utils.fileExists(tarballPath)) {
        Utils.info("Tarball juz pobrany lokalnie: " + tarballPath)
      } else if (Utils.fileExists(gzPath)) {
        // tryb offline: lokalny linux-X.Y.tar.gz w build/ (bez weryfikacji sha256 .xz)
        Utils.info("Uzywam lokalnego tarballa: " + gzPath)
        tarballPath = gzPath
        tarball = "linux-%(resolved).tar.gz"
        tarFlag = "-xzf"
      } else {
        if (tool == null) Utils.die("Brak curl i wget - zainstaluj jedno z nich, aby sciagnac zrodla jadra.")
        Utils.log("Pobieranie zrodel jadra Linux %(resolved) ...")
        if (!Source.download_(url, tarballPath, tool)) {
          Utils.die("Nie udalo sie pobrac zrodel jadra z: " + url)
        }
        Utils.ok("Pobrano: " + tarballPath)
      }

      if (sc["sha_check"] == true && tool != null && tarFlag == "-xJf") {
        Source.verifyChecksum(tarballPath, mirror, resolved, tool)
      }

      Utils.log("Rozpakowywanie %(tarball) (moze potrwac kilka minut)...")
      var tmp = paths["src_dir"] + "/.extract-" + edition
      Utils.rmRf(tmp)
      Utils.mkdirP(tmp)
      Utils.runOrDie("tar %(tarFlag) %(Utils.shellQuote(tarballPath)) -C %(Utils.shellQuote(tmp))",
          "Nie udalo sie rozpakowac archiwum jadra.")
      Utils.rmRf(dirPath)
      Utils.runOrDie("mv %(Utils.shellQuote(tmp + "/linux-" + resolved)) %(Utils.shellQuote(dirPath))",
          "Nie udalo sie przeniesc rozpakowanych zrodel.")
      Utils.rmRf(tmp)
      Utils.ok("Rozpakowano do " + dirPath)
    }

    // symlink src/linux -> src/linux-X.Y-edycja
    Utils.run("rm -f " + Utils.shellQuote(paths["kernel_src"]))
    Utils.runOrDie("ln -s %(Utils.shellQuote(dirName)) %(Utils.shellQuote(paths["kernel_src"]))",
        "Nie udalo sie utworzyc symlinku do zrodel jadra.")

    return resolved
  }

  // Weryfikuje sume sha256 tarballa wzgledem sha256sums.asc z kernel.org.
  static verifyChecksum(tarballPath, mirror, version, tool) {
    Utils.info("Weryfikacja sumy kontrolnej sha256...")
    var sums = Source.fetchText_(mirror + "sha256sums.asc", tool)
    if (sums == null) {
      Utils.warn("Nie udalo sie pobrac sha256sums.asc - pomijam weryfikacje (kontynuuje).")
      return
    }

    var fname = "linux-%(version).tar.xz"
    var expected = null
    for (line in sums.split("\n")) {
      var tok = line.trim().split(" ")
      var parts = []
      for (t in tok) if (t != "") parts.add(t)
      if (parts.count == 2 && parts[1] == fname) expected = parts[0]
    }

    if (expected == null) {
      Utils.warn("Brak wpisu checksum dla %(fname) - pomijam weryfikacje.")
      return
    }

    var actual = Utils.capture("sha256sum %(Utils.shellQuote(tarballPath)) | awk '{print $1}'")
    if (Utils.lower(actual) != Utils.lower(expected)) {
      Utils.die("Niezgodnosc sumy kontrolnej dla %(fname)!\n  oczekiwano: %(expected)\n  otrzymano:  %(actual)\nArchiwum moze byc uszkodzone lub naruszone - przerywam build.")
    }
    Utils.ok("Suma kontrolna zgodna.")
  }
}
