import "./utils" for Utils

class Patches {
  static applyAll(cfg, kernelSrc) {
    var pc = cfg["patches"]
    var edition = cfg["_edition"]
    var marker = kernelSrc + "/.hackeros-patches-applied"

    if (Utils.fileExists(marker)) {
      var m = Utils.readFile(marker)
      if (m.contains("Edition: %(edition)\n")) {
        Utils.ok("Patche HackerOS (%(edition)) juz nalozone wczesniej (znaleziono marker), pomijam.")
        return
      }
      Utils.die("Drzewo zrodel zawiera patche innej edycji HackerOS:\n%(m)Usun %(kernelSrc)/ (lub uzyj --clean) i uruchom ponownie.")
    }

    if (pc == null || pc["apply_order"] == null) {
      Utils.warn("Brak listy patchy w konfiguracji - kontynuuje bez patchowania.")
      return
    }

    var dir = pc["dir"] == null ? "./patches" : pc["dir"]
    var failOnReject = pc["fail_on_reject"] == true
    var applied = 0
    var q = Utils.shellQuote(kernelSrc)

    for (name in pc["apply_order"]) {
      var path = dir + "/" + name
      var qp = Utils.shellQuote(path)

      if (!Utils.fileExists(path)) {
        var msg = "Brak pliku patcha: " + path
        if (failOnReject) Utils.die(msg)
        Utils.warn(msg + " - pomijam.")
        continue
      }

      Utils.info("Nakladanie patcha: " + name)

      // najpierw "dry run" zeby wykryc rejecty zanim cokolwiek zmodyfikujemy
      if (!Utils.runOk("patch -p1 --dry-run -d %(q) < %(qp) > /dev/null 2>&1", true)) {
        var msg = "Patch '%(name)' nie aplikuje sie czysto (konflikt/reject)."
        if (failOnReject) Utils.die(msg + " Przerywam build zgodnie z fail_on_reject=true.")
        Utils.warn(msg + " Pomijam (fail_on_reject=false).")
        continue
      }

      if (!Utils.runOk("patch -p1 --no-backup-if-mismatch -d %(q) < %(qp)")) {
        Utils.die("Nieoczekiwany blad podczas nakladania patcha: " + name)
      }

      applied = applied + 1
      Utils.ok("Nalozono: " + name)
    }

    var date = Utils.capture("date '+\%Y-\%m-\%d \%H:\%M:\%S'")
    Utils.writeFile(marker, "HackerOS Kernel patchset applied\nEdition: %(edition)\nDate: %(date)\nPatches applied: %(applied)\n")
    Utils.ok("Nalozono %(applied) patch(y) z patchsetu HackerOS (%(edition)).")
  }
}
