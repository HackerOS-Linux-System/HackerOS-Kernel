import "hkos" for Sys
import "./utils" for Utils
import "./hk_parser" for HK

class Editions {
  static names { ["cybersecurity", "gaming", "official"] }

  static summary(name) {
    if (name == "cybersecurity") return "Pentesting, red team, forensics, maksymalny hardening (Xen dom0, WiFi/BT/USB, eBPF, audit)"
    if (name == "gaming") return "Gry: preempt + 1000 Hz, NTSYNC/Proton, sched_ext, BBR/CAKE, sterowniki GPU i pady, zram/zswap"
    if (name == "official") return "Codzienne uzycie: zbalansowany hardening, pelne wsparcie sprzetu, hibernacja, Secure Boot (domyslna dla wiekszosci edycji)"
    return ""
  }

  static isValid(name) { Utils.contains(Editions.names, name) }

  static printList() {
    System.print("Dostepne edycje HackerOS Kernel:")
    for (n in Editions.names) System.print("  %(Utils.padRight(n, 14)) %(Editions.summary(n))")
  }

  // Interaktywne menu (tylko gdy stdin/stdout to terminal). Zwraca nazwe edycji.
  static chooseInteractive() {
    System.print("")
    System.print(Utils.paint("bold", "Wybierz edycje HackerOS Kernel:"))
    var i = 1
    for (n in Editions.names) {
      System.print("  %(i)) %(Utils.padRight(n, 14)) %(Editions.summary(n))")
      i = i + 1
    }
    while (true) {
      System.write("Wybor [1-%(Editions.names.count)] lub nazwa: ")
      var line = Sys.readLine()
      if (line == null) Utils.die("Brak wyboru edycji (koniec wejscia).")
      line = line.trim()
      var n = Num.fromString(line)
      if (n != null && n >= 1 && n <= Editions.names.count && n == n.floor) return Editions.names[n - 1]
      if (Editions.isValid(line)) return line
      System.print("Nieprawidlowy wybor: '%(line)'")
    }
  }

  // Wczytuje config.hk + editions/<edycja>.hk, scala, rozwiazuje interpolacje.
  // Zwraca cfg z dodatkowym kluczem "_edition".
  static load(basePath, edition) {
    if (!Editions.isValid(edition)) {
      Utils.die("Nieznana edycja '%(edition)'. Dostepne: %(Editions.names.join(", "))")
    }
    if (!Utils.fileExists(basePath)) Utils.die("Nie znaleziono pliku konfiguracyjnego: " + basePath)

    var baseDir = Utils.dirname(basePath)
    var edPath = baseDir + "/editions/" + edition + ".hk"
    if (!Utils.fileExists(edPath)) Utils.die("Brak pliku edycji: " + edPath)

    var cfg = HK.merge(HK.loadFile(basePath), HK.loadFile(edPath))
    cfg["_edition"] = edition
    HK.resolveInterpolations(cfg)
    return cfg
  }
}
