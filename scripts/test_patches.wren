import "hkos" for Sys
import "./utils" for Utils
import "./hk_parser" for HK
import "./editions" for Editions
import "./source" for Source

class PatchTester {
  static parseArgs(argv) {
    var o = { "edition": "all", "version": null, "local": null, "verbose": false, "latest": false, "config": "config.hk" }
    for (a in argv) {
      if (a.startsWith("--edition=")) {
        o["edition"] = a[10..-1]
      } else if (a.startsWith("--version=")) {
        o["version"] = a[10..-1]
      } else if (a.startsWith("--local=")) {
        o["local"] = a[8..-1]
      } else if (a.startsWith("--config=")) {
        o["config"] = a[9..-1]
      } else if (a == "--latest") {
        o["latest"] = true
      } else if (a == "--verbose" || a == "-v") {
        o["verbose"] = true
      } else {
        Utils.warn("Nieznana opcja: " + a)
      }
    }
    return o
  }

  // Pliki dotykane przez patche (posortowane, bez /dev/null)
  static touchedFiles(patchesDir, applyOrder) {
    var set = {}
    for (name in applyOrder) {
      var content = Utils.readFile(patchesDir + "/" + name)
      if (content == null) continue
      for (line in content.split("\n")) {
        if (line.startsWith("+++ b/")) set[line[6..-1].trim()] = true
      }
    }
    return Utils.sortedKeys(set)
  }

  static fetchFiles(version, workDir, files, verbose) {
    var base = "https://raw.githubusercontent.com/torvalds/linux/v%(version)/"
    var q = Fn.new { |s| Utils.shellQuote(s) }
    Utils.log("Pobieranie %(files.count) plikow dla Linux %(version)...")
    var fetched = 0
    var failed = 0
    for (rel in files) {
      Utils.mkdirP(workDir + "/" + Utils.dirname(rel))
      var dest = workDir + "/" + rel
      var cmd = "curl -fs --max-time 30 -o %(q.call(dest)) %(q.call(base + rel)) 2>/dev/null"
      if (Utils.runOk(cmd, true) && Utils.fileExists(dest)) {
        fetched = fetched + 1
        if (verbose) Utils.ok("  OK: " + rel)
      } else {
        // plik moze byc nowy (tworzony przez patch) albo przeniesiony
        Utils.run("rm -f " + q.call(dest), true)
        failed = failed + 1
        Utils.info("  brak w upstreamie: %(rel) (ok, jesli tworzy go patch)")
      }
    }
    Utils.info("Pobrano %(fetched)/%(files.count) plikow (%(failed) niedostepnych).")
    return fetched > 0
  }

  static copyLocal(local, workDir, files) {
    Utils.log("Kopiowanie plikow z lokalnego drzewa: " + local)
    var copied = 0
    var q = Fn.new { |s| Utils.shellQuote(s) }
    for (rel in files) {
      var src = local + "/" + rel
      if (Utils.fileExists(src)) {
        Utils.mkdirP(workDir + "/" + Utils.dirname(rel))
        Utils.run("cp %(q.call(src)) %(q.call(workDir + "/" + rel))", true)
        copied = copied + 1
      }
    }
    Utils.info("Skopiowano %(copied) plikow z lokalnego drzewa.")
    return copied > 0
  }

  // Zwraca [wyniki, pass, fail]
  static testPatches(patchesDir, applyOrder, workDir, verbose) {
    var results = []
    var pass = 0
    var fail = 0
    var q = Fn.new { |s| Utils.shellQuote(s) }
    var i = 0
    for (name in applyOrder) {
      i = i + 1
      var path = patchesDir + "/" + name
      var tag = "[%(i)/%(applyOrder.count)]"
      if (!Utils.fileExists(path)) {
        Utils.warn("%(tag) BRAK PLIKU: %(name)")
        results.add({ "name": name, "status": "MISSING", "err": "" })
        fail = fail + 1
        continue
      }
      var dry = Utils.captureStatus("patch -p1 --dry-run -d %(q.call(workDir)) < %(q.call(path)) 2>&1")
      if (dry[0] == 0) {
        // aplikujemy naprawde, zeby kolejne patche mialy poprawny kontekst
        Utils.run("patch -p1 --no-backup-if-mismatch -d %(q.call(workDir)) < %(q.call(path)) > /dev/null 2>&1", true)
        var note = ""
        if (dry[1].contains("fuzz")) note = " (fuzz - odswiez kontekst patcha)"
        Utils.ok("%(tag) OK   %(name)%(note)")
        results.add({ "name": name, "status": "OK", "err": "" })
        pass = pass + 1
      } else {
        Utils.err("%(tag) FAIL %(name)")
        if (verbose) Utils.err("       " + dry[1].replace("\n", "\n       "))
        results.add({ "name": name, "status": "FAIL", "err": dry[1] })
        fail = fail + 1
      }
    }
    return [results, pass, fail]
  }

  static printReport(edition, results, pass, fail, version) {
    var bar = "=" * 65
    System.print("")
    System.print(bar)
    System.print(" HackerOS Kernel Patch Compatibility Report - edycja: %(edition)")
    System.print(" Testowana wersja Linux: %(version)")
    System.print(bar)
    System.print(" Wynik: %(pass)/%(pass + fail) OK, %(fail) FAIL")
    System.print("-" * 65)
    for (r in results) {
      var mark = r["status"] == "OK" ? "[OK  ]" : (r["status"] == "MISSING" ? "[MISS]" : "[FAIL]")
      System.print(" %(mark) %(r["name"])")
    }
    System.print(bar)
    if (fail > 0) {
      System.print(" AKCJA WYMAGANA: zaktualizuj nieaplikowalne patche!")
      System.print(" Wskazowka: linijki kontekstu przesunely sie miedzy wersjami jadra.")
    } else {
      System.print(" Wszystkie patche edycji %(edition) kompatybilne z Linux %(version)!")
    }
    System.print(bar)
    System.print("")
  }

  static main() {
    var opts = PatchTester.parseArgs(Sys.args())
    var scriptPath = Sys.script()
    var root = Utils.dirname(Utils.dirname(scriptPath))
    root = Utils.capture("readlink -f " + Utils.shellQuote(root))
    var cfgPath = opts["config"]
    if (!cfgPath.startsWith("/")) cfgPath = Utils.fileExists(Utils.abspath(cfgPath)) ? Utils.abspath(cfgPath) : root + "/" + cfgPath
    if (opts["local"] != null) opts["local"] = Utils.capture("readlink -f " + Utils.shellQuote(opts["local"]))
    Sys.chdir(root)

    var editions = opts["edition"] == "all" ? Editions.names : [opts["edition"]]
    var totalFail = 0

    for (ed in editions) {
      var cfg = Editions.load(cfgPath, ed)
      var patchesDir = cfg["patches"]["dir"]
      var order = cfg["patches"]["apply_order"]

      var version = opts["version"]
      if (version == null && opts["latest"]) {
        version = Source.detectLatestStable(cfg["source"]["min_version"].toString, "curl")
      }
      if (version == null) version = cfg["source"]["base_version"].toString

      var files = PatchTester.touchedFiles(patchesDir, order)
      var work = "/tmp/hackeros_patch_test_%(ed)_%(Sys.time())"
      Utils.mkdirP(work)

      var ok = opts["local"] != null ?
          PatchTester.copyLocal(opts["local"], work, files) :
          PatchTester.fetchFiles(version, work, files, opts["verbose"])
      if (!ok) Utils.die("Nie udalo sie przygotowac plikow do testow. Sprawdz polaczenie sieciowe.")

      System.print("")
      Utils.log("Edycja %(ed): testowanie %(order.count) patchy na Linux %(version) ...")
      var r = PatchTester.testPatches(patchesDir, order, work, opts["verbose"])
      Utils.rmRf(work)
      PatchTester.printReport(ed, r[0], r[1], r[2], version)
      totalFail = totalFail + r[2]
    }

    Sys.exit(totalFail > 0 ? 1 : 0)
  }
}

var F = Fiber.new { PatchTester.main() }
F.try()
if (F.error != null) {
  Utils.err("test_patches: nieoczekiwany blad: " + F.error.toString)
  Sys.exit(1)
}
