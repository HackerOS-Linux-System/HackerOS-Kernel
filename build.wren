import "hkos" for Sys
import "./scripts/utils" for Utils
import "./scripts/hk_parser" for HK
import "./scripts/editions" for Editions
import "./scripts/source" for Source
import "./scripts/patches" for Patches
import "./scripts/kconfig" for Kconfig
import "./scripts/compile" for Compile
import "./scripts/deb_package" for DebPackage

class Build {
  static totalSteps { 8 }

  static parseArgs(argv) {
    var o = {
      "edition": null, "version": null, "no_download": false, "skip_patches": false,
      "jobs": null, "config_path": "config.hk", "help": false, "keep_going": false,
      "no_sign": false, "no_headers": false, "ci_fast": false, "config_only": false,
      "clean": false, "list": false
    }
    for (a in argv) {
      if (a == "--help" || a == "-h") {
        o["help"] = true
      } else if (a == "--list-editions") {
        o["list"] = true
      } else if (a == "--no-download") {
        o["no_download"] = true
      } else if (a == "--skip-patches") {
        o["skip_patches"] = true
      } else if (a == "--keep-going") {
        o["keep_going"] = true
      } else if (a == "--no-sign") {
        o["no_sign"] = true
      } else if (a == "--no-headers") {
        o["no_headers"] = true
      } else if (a == "--ci-fast") {
        o["ci_fast"] = true
      } else if (a == "--config-only") {
        o["config_only"] = true
      } else if (a == "--clean") {
        o["clean"] = true
      } else if (a.startsWith("--edition=")) {
        o["edition"] = a[10..-1]
      } else if (a.startsWith("--version=")) {
        o["version"] = a[10..-1]
      } else if (a.startsWith("--jobs=")) {
        o["jobs"] = a[7..-1]
      } else if (a.startsWith("--config=")) {
        o["config_path"] = a[9..-1]
      } else {
        Utils.warn("Nieznana opcja: " + a)
      }
    }
    return o
  }

  static printHelp() {
    System.print("""HackerOS Kernel build.wren - build system jadra HackerOS (Cybersecurity / Gaming / Official)

Uzycie:
  ./hk-build [opcje]            (hk-build buduje host Wren przy pierwszym uruchomieniu)
  hkwren build.wren [opcje]     (reczne uruchomienie)

Opcje:
  --edition=NAZWA    cybersecurity | gaming | official. Bez opcji: zmienna HK_EDITION,
                     a w terminalu interaktywne menu.
  --list-editions    Wypisuje dostepne edycje i konczy.
  --version=X.Y      Wymusza konkretna wersje jadra (>= min_version z config.hk, obecnie 7.3)
  --no-download      Nie sciaga zrodel (src/linux-<wersja>-<edycja> musi istniec)
  --skip-patches     Pomija patchset (tryb debug/porownawczy)
  --jobs=N           Liczba watkow kompilacji (domyslnie: auto/nproc)
  --config=PATH      Inny plik bazowy .hk niz config.hk (edycje: <katalog>/editions/)
  --keep-going       Kontynuuje mimo bledow niekrytycznych
  --no-sign          Pomija generowanie kluczy i podpisywanie modulow
  --no-headers       Nie buduje odrebnego pakietu naglowkow
  --config-only      Zatrzymuje sie po wygenerowaniu .config (bez kompilacji) - walidacja
  --clean            Usuwa zrodla/build/DEB workdir wybranej edycji i konczy
  --ci-fast          Preset szybkiego smoke-buildu: config/ci-tiny.config zamiast pelnej
                     konfiguracji, bez Xen/signing/headers. NIE jest to konfiguracja produkcyjna.
  --help, -h         Ta pomoc

Przyklady:
  ./hk-build --edition=gaming
  ./hk-build --edition=cybersecurity --jobs=16 --no-headers
  ./hk-build --edition=official --ci-fast
  ./hk-build --edition=gaming --config-only
""")
  }

  static requiredTools { ["make", "gcc", "bc", "flex", "bison", "dpkg-deb", "patch", "tar", "find", "openssl"] }

  static checkDependencies(opts) {
    Utils.log("Sprawdzanie wymaganych narzedzi...")
    var missing = []
    for (tool in Build.requiredTools) {
      if (tool == "openssl" && (opts["no_sign"] || opts["ci_fast"])) continue
      if (!Utils.runOk("command -v %(tool) > /dev/null 2>&1", true)) missing.add(tool)
    }
    if (missing.count > 0) {
      Utils.err("Brakujace narzedzia: " + missing.join(", "))
      Utils.err("  sudo apt-get install build-essential bc flex bison libssl-dev libelf-dev dpkg-dev fakeroot xz-utils openssl dwarves")
      Sys.exit(1)
    }
    if (!opts["ci_fast"] && !Utils.runOk("command -v pahole > /dev/null 2>&1", true)) {
      Utils.warn("Brak 'pahole' (pakiet dwarves): DEBUG_INFO_BTF i sched_ext zostana wylaczone przez Kconfig.")
    }
    Utils.ok("Wszystkie wymagane narzedzia sa dostepne.")
  }

  static softError(opts, msg) {
    if (opts["keep_going"]) {
      Utils.warn(msg + " (--keep-going: kontynuuje mimo to)")
    } else {
      Utils.die(msg)
    }
  }

  // Uruchamia funkcje w osobnym Fiberze; zwraca [ok, wynikLubBlad]
  static attempt(fn) {
    var f = Fiber.new { fn.call() }
    var r = f.try()
    if (f.error != null) return [false, f.error]
    return [true, r]
  }

  static realpath_(p) {
    var r = Utils.capture("readlink -f " + Utils.shellQuote(p) + " 2>/dev/null")
    return r == "" ? Utils.abspath(p) : r
  }

  static main() {
    var opts = Build.parseArgs(Sys.args())
    if (opts["help"]) {
      Build.printHelp()
      return
    }
    if (opts["list"]) {
      Editions.printList()
      return
    }

    // katalog projektu = katalog tego skryptu; sciezke --config zamrazamy przed chdir
    var root = Utils.dirname(Build.realpath_(Sys.script()))
    if (!Utils.fileExists(Utils.abspath(opts["config_path"])) && Utils.fileExists(root + "/" + opts["config_path"])) {
      opts["config_path"] = root + "/" + opts["config_path"]
    } else {
      opts["config_path"] = Utils.abspath(opts["config_path"])
    }
    if (!Sys.chdir(root)) Utils.die("Nie mozna przejsc do katalogu projektu: " + root)

    // wybor edycji: --edition > HK_EDITION > menu interaktywne
    var edition = opts["edition"]
    if (edition == null) {
      var env = Sys.getenv("HK_EDITION")
      if (env != null && env != "") edition = env
    }
    if (edition == null) {
      if (Sys.isTTY()) {
        edition = Editions.chooseInteractive()
      } else {
        Editions.printList()
        Utils.die("Nie wybrano edycji. Uzyj --edition=<nazwa> (lub zmiennej HK_EDITION).")
      }
    }
    if (!Editions.isValid(edition)) {
      Editions.printList()
      Utils.die("Nieznana edycja '%(edition)'.")
    }

    Utils.log("HackerOS Kernel build.wren v3 - start (edycja: %(edition))")

    // [1/8] Konfiguracja --------------------------------------------------
    Utils.step(1, Build.totalSteps, "Wczytywanie konfiguracji: %(opts["config_path"]) + editions/%(edition).hk")
    var cfg = Editions.load(opts["config_path"], edition)

    if (opts["clean"]) {
      Build.clean(cfg, edition)
      return
    }

    if (opts["version"] != null) {
      cfg["source"]["base_version"] = opts["version"]
      cfg["source"]["auto_latest"] = false
      Utils.info("Wersja wymuszona: " + opts["version"])
      // deb_version zalezy od base_version - przelicz interpolacje na nowo
      cfg["versioning"]["deb_version"] = opts["version"] + "-" + cfg["versioning"]["abi_tag"]
      cfg["paths"]["output_deb"] = "%(cfg["build"]["output"])/%(cfg["package"]["name"])_%(cfg["versioning"]["deb_version"])_%(cfg["package"]["architecture"]).deb"
      cfg["paths"]["output_headers_deb"] = "%(cfg["build"]["output"])/%(cfg["headers_package"]["name"])_%(cfg["versioning"]["deb_version"])_%(cfg["package"]["architecture"]).deb"
    }
    if (opts["jobs"] != null) cfg["build"]["jobs"] = opts["jobs"]
    if (opts["no_sign"]) cfg["signing"]["sign_modules"] = false
    if (opts["no_headers"]) cfg["headers_package"]["enabled"] = false

    if (opts["ci_fast"]) {
      Utils.warn("--ci-fast: preset smoke-buildu CI aktywny.")
      Utils.warn("To NIE jest konfiguracja produkcyjna HackerOS Kernel!")
      cfg["build"]["base_config"] = "config/ci-tiny.config"
      cfg["signing"]["sign_modules"] = false
      cfg["headers_package"]["enabled"] = false
      // Xen i dodatkowe symbole wymagaja zaleznosci, ktorych tinyconfig nie ma
      cfg["xen"] = { "enabled": false }
      cfg["kconfig_extra"] = {}
      cfg["hardening"]["module_sig"] = false
      cfg["hardening"]["module_sig_force"] = false
    }

    var patchCount = cfg["patches"]["apply_order"].count
    Utils.ok("Konfiguracja: %(cfg["metadata"]["name"]) - %(cfg["metadata"]["edition"]) (branch: %(cfg["metadata"]["branch"]))")
    Utils.info("Wersja jadra: Linux %(cfg["source"]["base_version"])")
    Utils.info("Patchy w patchsecie: %(patchCount)")
    Utils.info("Pakiet: %(cfg["package"]["name"])")
    Utils.info("Podpisywanie modulow: " + (cfg["signing"]["sign_modules"] == true ? "TAK" : "NIE"))
    Utils.info("Pakiet naglowkow: " + (cfg["headers_package"]["enabled"] == true ? "TAK" : "NIE"))
    if (opts["ci_fast"]) Utils.info("Tryb: CI-FAST SMOKE BUILD (config/ci-tiny.config, Xen wylaczony)")

    // [2/8] Zaleznosci ---------------------------------------------------
    Utils.step(2, Build.totalSteps, "Walidacja zaleznosci systemowych")
    Build.checkDependencies(opts)

    // [3/8] Zrodla jadra -------------------------------------------------
    Utils.step(3, Build.totalSteps, "Przygotowanie zrodel jadra Linux")
    var paths = {
      "src_dir": cfg["paths"]["src_dir"],
      "kernel_src": cfg["paths"]["kernel_src"],
      "build_dir": cfg["build"]["build_dir"]
    }
    var kernelVersion = null
    if (opts["no_download"]) {
      var dir = "%(paths["src_dir"])/linux-%(cfg["source"]["base_version"])-%(edition)"
      if (!Utils.dirExists(dir)) Utils.die("--no-download podane, ale %(dir) nie istnieje.")
      Utils.run("rm -f " + Utils.shellQuote(paths["kernel_src"]))
      Utils.runOrDie("ln -s %(Utils.shellQuote("linux-%(cfg["source"]["base_version"])-%(edition)")) %(Utils.shellQuote(paths["kernel_src"]))")
      kernelVersion = cfg["source"]["base_version"].toString
      Utils.ok("Uzycie lokalnych zrodel: " + dir)
    } else {
      kernelVersion = Source.ensureKernelSource(cfg, paths, edition)
    }
    Utils.ok("Zrodla Linux %(kernelVersion) gotowe.")

    // [4/8] Patche -------------------------------------------------------
    Utils.step(4, Build.totalSteps, "Nakladanie patchsetu HackerOS %(cfg["metadata"]["edition"]) (%(patchCount) patchy)")
    if (opts["skip_patches"]) {
      Utils.warn("--skip-patches: pomijam patchset (build nieoficjalny).")
    } else {
      var r = Build.attempt { Patches.applyAll(cfg, paths["kernel_src"]) }
      if (!r[0]) Build.softError(opts, "Nakladanie patchy nie powiodlo sie: %(r[1])")
    }

    // [5/8] Konfiguracja .config -----------------------------------------
    Utils.step(5, Build.totalSteps, "Generowanie konfiguracji jadra (.config)")
    var rc = Build.attempt {
      var frag = Kconfig.generateFragment(cfg, cfg["build"]["generated_dir"])
      Kconfig.mergeAndFinalize(cfg, paths["kernel_src"], frag)
    }
    if (!rc[0]) Build.softError(opts, "Generowanie .config nie powiodlo sie: %(rc[1])")

    var keyPath = null
    var certPath = null
    if (cfg["signing"]["sign_modules"] == true) {
      var sr = Build.attempt { Compile.prepareSigning(cfg, paths["kernel_src"]) }
      if (sr[0]) {
        keyPath = sr[1][0]
        certPath = sr[1][1]
      } else {
        Build.softError(opts, "Przygotowanie kluczy podpisywania nie powiodlo sie: %(sr[1])")
      }
    }

    if (opts["config_only"]) {
      Utils.ok("--config-only: .config gotowy w %(paths["kernel_src"])/.config (kompilacja pominieta).")
      return
    }

    // [6/8] Kompilacja ---------------------------------------------------
    Utils.step(6, Build.totalSteps, "Kompilacja jadra i modulow")
    Compile.buildKernel(cfg, paths["kernel_src"])

    var destdir = cfg["paths"]["deb_workdir"] + "-destdir"
    Utils.rmRf(destdir)
    Utils.mkdirP(destdir)
    var release = Compile.installToDestdir(cfg, paths["kernel_src"], destdir)

    var headersDestdir = cfg["paths"]["deb_workdir"] + "-headers-destdir"
    var headersBuilt = false
    if (cfg["headers_package"]["enabled"] == true) {
      Utils.rmRf(headersDestdir)
      Utils.mkdirP(headersDestdir)
      var hr = Build.attempt { Compile.installHeadersToDestdir(cfg, paths["kernel_src"], headersDestdir, release) }
      if (hr[0]) {
        headersBuilt = hr[1]
      } else {
        Build.softError(opts, "Instalacja naglowkow nie powiodla sie: %(hr[1])")
      }
    }

    // [7/8] Pakowanie .deb -----------------------------------------------
    Utils.step(7, Build.totalSteps, "Budowanie pakietow .deb")
    var outDeb = DebPackage.build(cfg, destdir, release, keyPath, certPath)
    var outHeaders = null
    if (headersBuilt) {
      var hp = Build.attempt { DebPackage.buildHeaders(cfg, headersDestdir, release) }
      if (hp[0]) {
        outHeaders = hp[1]
      } else {
        Build.softError(opts, "Pakowanie naglowkow nie powiodlo sie: %(hp[1])")
      }
    }

    Utils.rmRf(destdir)
    if (headersBuilt) Utils.rmRf(headersDestdir)

    // [8/8] Podsumowanie -------------------------------------------------
    Utils.step(8, Build.totalSteps, "Build zakonczony")
    System.print("")
    Utils.ok("====================================================")
    Utils.ok(" HackerOS Kernel - build zakonczony pomyslnie")
    Utils.ok(" Edycja:       %(cfg["metadata"]["edition"])")
    Utils.ok(" Linux:        %(kernelVersion)")
    Utils.ok(" Release:      %(release)")
    Utils.ok(" Patchy:       %(patchCount)")
    Utils.ok(" Pakiet .deb:  %(outDeb)")
    if (outHeaders != null) Utils.ok(" Headers .deb: %(outHeaders)")
    if (keyPath != null) Utils.ok(" Klucz MOK:    %(cfg["signing"]["keys_dir"])/hackeros-signing-key.crt")
    Utils.ok("====================================================")
    System.print("")
    System.print("Instalacja:")
    System.print("  sudo dpkg -i " + outDeb)
    if (outHeaders != null) System.print("  sudo dpkg -i " + outHeaders)
    if (keyPath != null) {
      System.print("")
      System.print("Jesli uzywasz UEFI Secure Boot, zarejestruj klucz MOK:")
      System.print("  sudo mokutil --import %(cfg["signing"]["keys_dir"])/hackeros-signing-key.crt")
    }
    System.print("")
  }

  static clean(cfg, edition) {
    Utils.log("Czyszczenie artefaktow edycji %(edition)...")
    var q = Fn.new { |s| Utils.shellQuote(s) }
    Utils.run("rm -rf %(q.call(cfg["paths"]["src_dir"]))/linux-*-%(edition)")
    Utils.run("rm -f %(q.call(cfg["paths"]["kernel_src"]))")
    Utils.rmRf(cfg["paths"]["deb_workdir"])
    Utils.rmRf(cfg["paths"]["deb_workdir"] + "-destdir")
    Utils.rmRf(cfg["paths"]["headers_deb_workdir"])
    Utils.rmRf(cfg["paths"]["deb_workdir"] + "-headers-destdir")
    Utils.ok("Wyczyszczono. (Tarball w %(cfg["build"]["build_dir"])/ i klucze podpisywania zostaja.)")
  }
}

var BuildFiber = Fiber.new {
  Build.main()
}
BuildFiber.try()
if (BuildFiber.error != null) {
  Utils.err("Build przerwany: " + BuildFiber.error.toString)
  Sys.exit(1)
}
