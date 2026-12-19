import "hkos" for Sys
import "./utils" for Utils
import "./hk_parser" for HK
import "./editions" for Editions
import "./runtime_hardening" for RuntimeHardening

class SelfTest {
  static failures { __failures == null ? 0 : __failures }

  static check(cond, msg) {
    if (cond) {
      Utils.ok(msg)
    } else {
      Utils.err("FAIL: " + msg)
      __failures = SelfTest.failures + 1
    }
  }

  static main() {
    var root = Utils.capture("readlink -f " + Utils.shellQuote(Utils.dirname(Sys.script()) + "/.."))
    Sys.chdir(root)
    var pkgNames = {}
    var codenames = {}

    // parser: podstawowe wlasciwosci
    var p = HK.parse("[a]\n-> x => 1\n-> y => \"7.3\"\n-> z => [1, \"b\", true]\n-> m\n--> k => v\n-> list => [\n  \"p\",\n  \"q\"\n  ]\n")
    SelfTest.check(p["a"]["x"] == 1 && p["a"]["y"] == "7.3", "parser: liczby i stringi wersji")
    SelfTest.check(p["a"]["z"].count == 3 && p["a"]["z"][2] == true, "parser: tablice")
    SelfTest.check(p["a"]["m"]["k"] == "v", "parser: mapy zagniezdzone")
    SelfTest.check(p["a"]["list"].count == 2, "parser: tablice wieloliniowe")
    var mg = HK.merge({"s": {"l": [1], "k": 1}}, {"s": {"l+": [2], "k": 2}})
    SelfTest.check(mg["s"]["l"].count == 2 && mg["s"]["k"] == 2, "merge: dopisywanie list i nadpisywanie")

    for (ed in Editions.names) {
      System.print("")
      Utils.log("Edycja: " + ed)
      var cfg = Editions.load("config.hk", ed)
      var order = cfg["patches"]["apply_order"]

      SelfTest.check(cfg["metadata"]["codename"] == ed, "%(ed): metadata.codename")
      SelfTest.check(Utils.versionAtLeast(cfg["source"]["base_version"].toString, cfg["source"]["min_version"].toString), "%(ed): base_version >= min_version")
      SelfTest.check(cfg["source"]["base_version"].toString == "7.3", "%(ed): base_version = 7.3")
      SelfTest.check(order.count > 0, "%(ed): apply_order niepusty (%(order.count))")
      SelfTest.check(order[0] == "0001-hackeros-branding.patch", "%(ed): 0001 jako pierwszy")
      SelfTest.check(Utils.contains(order, "0036-hackeros-edition-kconfig.patch"), "%(ed): patch 0036 (symbole edycji)")

      var seen = {}
      var dup = false
      var missing = []
      for (name in order) {
        if (seen[name] != null) dup = true
        seen[name] = true
        if (!Utils.fileExists("patches/" + name)) missing.add(name)
      }
      SelfTest.check(!dup, "%(ed): brak duplikatow w apply_order")
      SelfTest.check(missing.count == 0, "%(ed): wszystkie pliki patchy istnieja" + (missing.count > 0 ? " (brak: " + missing.join(", ") + ")" : ""))

      var pkg = cfg["package"]["name"]
      SelfTest.check(pkgNames[pkg] == null, "%(ed): unikalna nazwa pakietu (%(pkg))")
      pkgNames[pkg] = true
      SelfTest.check(pkg == "hackeros-kernel-" + ed, "%(ed): nazwa pakietu zgodna z konwencja")
      SelfTest.check(Utils.contains(cfg["package"]["provides"], "hackeros-kernel"), "%(ed): provides hackeros-kernel")
      SelfTest.check(Utils.contains(cfg["package"]["conflicts"], "hackeros-kernel"), "%(ed): conflicts hackeros-kernel (edycje wykluczaja sie)")
      SelfTest.check(cfg["headers_package"]["name"] == "hackeros-kernel-headers-" + ed, "%(ed): nazwa pakietu naglowkow")
      SelfTest.check(Utils.fileExists(cfg["build"]["base_config"]), "%(ed): base_config istnieje")
      SelfTest.check(Utils.fileExists(cfg["build"]["edition_config"]), "%(ed): edition_config istnieje")
      SelfTest.check(cfg["paths"]["output_deb"].contains(pkg), "%(ed): interpolacja output_deb")
      SelfTest.check(!cfg["paths"]["output_deb"].contains("${"), "%(ed): brak nierozwiazanych ${...}")
      SelfTest.check(cfg["versioning"]["uname_suffix"] == "-hackeros-" + ed, "%(ed): uname_suffix")

      var sysctl = RuntimeHardening.renderSysctlConf(cfg)
      SelfTest.check(sysctl != null && sysctl.contains("kernel.kptr_restrict"), "%(ed): sysctl.d wygenerowany")
      SelfTest.check(RuntimeHardening.renderCmdlineParams(cfg).count > 0, "%(ed): boot params")
      SelfTest.check(codenames[cfg["runtime_hardening"]["sysctl_file"]] == null, "%(ed): unikalny plik sysctl")
      codenames[cfg["runtime_hardening"]["sysctl_file"]] = true

      if (ed == "cybersecurity") {
        SelfTest.check(order.count == 37, "cybersecurity: 37 patchy")
        SelfTest.check(cfg["redteam"]["enabled"] == true, "cybersecurity: redteam wlaczony")
        SelfTest.check(Utils.contains(order, "0017-redteam-branding-redteam-edition.patch"), "cybersecurity: patch 0017")
      } else {
        SelfTest.check(cfg["redteam"] == null, "%(ed): brak sekcji [redteam]")
        SelfTest.check(!Utils.contains(order, "0017-redteam-branding-redteam-edition.patch"), "%(ed): bez patchy red team")
      }
      if (ed == "gaming") {
        SelfTest.check(Utils.contains(order, "0037-gaming-max-map-count-default.patch"), "gaming: patch max_map_count")
        SelfTest.check(cfg["runtime_hardening"]["sysctl"]["vm.max_map_count"] == 2147483642, "gaming: vm.max_map_count")
      }
    }

    System.print("")
    if (SelfTest.failures > 0) {
      Utils.err("Selftest: %(SelfTest.failures) bledow")
      Sys.exit(1)
    }
    Utils.ok("Selftest: wszystko OK")
  }
}

var F = Fiber.new { SelfTest.main() }
F.try()
if (F.error != null) {
  Utils.err("selftest: wyjatek: " + F.error.toString)
  Sys.exit(1)
}
