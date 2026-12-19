import "./utils" for Utils
import "./signing" for Signing

class Compile {
  static resolveJobs_(build) {
    var j = build["jobs"]
    if (j == null || j == "auto") return Utils.nproc
    if (j is Num) return j
    var n = Num.fromString(j.toString)
    return n == null ? Utils.nproc : n
  }

  // Krok 1: generuje klucze podpisywania (jesli signing.sign_modules=true)
  // i wstrzykuje CONFIG_MODULE_SIG_KEY do .config. Zwraca [combined, cert] albo [null, null].
  static prepareSigning(cfg, kernelSrc) {
    var s = cfg["signing"]
    if (!(s is Map && s["sign_modules"] == true)) {
      Utils.info("Podpisywanie modulow wylaczone (signing.sign_modules=false).")
      return [null, null]
    }
    var h = cfg["hardening"]
    if (!(h is Map && h["module_sig"] == true)) {
      Utils.warn("signing.sign_modules=true ale hardening.module_sig=false - wlaczam module_sig aby podpisywanie mialo sens.")
    }
    var r = Signing.ensureModuleSigningKey(cfg)
    Signing.injectIntoKernelConfig(cfg, kernelSrc, r[0])
    return r
  }

  // Krok 2: kompilacja jadra i modulow.
  static buildKernel(cfg, kernelSrc) {
    var build = cfg["build"]
    var jobs = Compile.resolveJobs_(build)

    Utils.mkdirP(build["log_dir"])
    var logFile = build["log_dir"] + "/compile-%(cfg["_edition"]).log"

    Utils.log("Kompilacja jadra HackerOS (edycja: %(cfg["_edition"]), branch: %(cfg["metadata"]["branch"])), -j%(jobs) ...")
    Utils.warn("To moze potrwac od kilkunastu minut do kilku godzin.")

    var cc = build["compiler"] == null ? "gcc" : build["compiler"]
    var ccArg = ""
    if (build["use_ccache"] == true) {
      if (Utils.runOk("command -v ccache > /dev/null 2>&1", true)) {
        // CC musi isc jako argument make - Makefile jadra nadpisuje zmienna srodowiskowa
        ccArg = " CC=" + Utils.shellQuote("ccache " + cc)
        Utils.info("ccache wykryty - przyspiesza kompilacje.")
      } else {
        Utils.warn("use_ccache=true, ale ccache niedostepny - kontynuuje bez niego.")
      }
    } else if (cc != "gcc") {
      ccArg = " CC=" + Utils.shellQuote(cc)
    }

    var absLog = Utils.abspath(logFile)
    var script = "cd %(Utils.shellQuote(kernelSrc)) && make -j%(jobs)%(ccArg) bzImage modules 2>&1 | tee %(Utils.shellQuote(absLog))"
    var code = Utils.run(Utils.bash(script), true)
    if (code != 0) {
      Utils.die("Kompilacja jadra nie powiodla sie (exit %(code)). Log: %(logFile)")
    }
    Utils.ok("Kompilacja jadra zakonczona sukcesem.")
  }

  // Krok 3: instalacja do DESTDIR (obraz + moduly). Zwraca kernel_release.
  static installToDestdir(cfg, kernelSrc, destdir) {
    var build = cfg["build"]
    var jobs = Compile.resolveJobs_(build)
    var qs = Utils.shellQuote(kernelSrc)
    var qd = Utils.shellQuote(destdir)

    var release = Utils.capture("cd %(qs) && make -s kernelrelease 2>/dev/null")
    if (release == "") Utils.die("Nie udalo sie odczytac kernelrelease.")
    Utils.info("kernel-release: " + release)

    Utils.mkdirP(destdir + "/boot")
    Utils.mkdirP(destdir + "/lib/modules")

    Utils.log("Instalacja modulow do DESTDIR...")
    Utils.runOrDie("cd %(qs) && make -j%(jobs) INSTALL_MOD_PATH=%(qd) modules_install",
        "make modules_install nie powiodlo sie.")

    if (build["strip_modules"] == true) {
      Utils.info("Strip modulow (.ko)...")
      Utils.run("find %(Utils.shellQuote(destdir + "/lib/modules/" + release)) -name '*.ko' -exec strip --strip-debug {} + 2>/dev/null", true)
    }

    var q = Fn.new { |s| Utils.shellQuote(s) }
    Utils.runOrDie("cp %(q.call(kernelSrc + "/arch/x86/boot/bzImage")) %(q.call(destdir + "/boot/vmlinuz-" + release))",
        "Nie udalo sie skopiowac bzImage.")
    Utils.run("cp %(q.call(kernelSrc + "/System.map")) %(q.call(destdir + "/boot/System.map-" + release))")
    Utils.run("cp %(q.call(kernelSrc + "/.config")) %(q.call(destdir + "/boot/config-" + release))")

    Utils.ok("Instalacja do DESTDIR zakonczona. kernel-release=" + release)
    return release
  }

  // Krok 4: instalacja naglowkow do odrebnego HEADERS_DESTDIR (dla pakietu -headers / DKMS).
  static installHeadersToDestdir(cfg, kernelSrc, headersDestdir, release) {
    var hp = cfg["headers_package"]
    if (!(hp is Map && hp["enabled"] == true)) {
      Utils.info("Pakiet naglowkow wylaczony (headers_package.enabled=false).")
      return false
    }
    var jobs = Compile.resolveJobs_(cfg["build"])
    var q = Fn.new { |s| Utils.shellQuote(s) }

    Utils.mkdirP(headersDestdir)
    var hdr = "%(headersDestdir)/usr/src/linux-headers-%(release)"
    Utils.mkdirP(hdr)

    Utils.log("Instalacja naglowkow jadra do %(hdr) ...")
    Utils.runOrDie("cd %(q.call(kernelSrc)) && make -j%(jobs) INSTALL_HDR_PATH=%(q.call(headersDestdir + "/usr")) headers_install",
        "make headers_install nie powiodlo sie.")

    // .config i Module.symvers (potrzebne do budowy modulow out-of-tree)
    Utils.run("cp %(q.call(kernelSrc + "/.config")) %(q.call(hdr + "/"))")
    Utils.run("cp %(q.call(kernelSrc + "/Module.symvers")) %(q.call(hdr + "/")) 2>/dev/null || true")

    // sign-file (do podpisywania modulow z DKMS)
    var signSrc = kernelSrc + "/scripts/sign-file"
    var signDest = hdr + "/scripts"
    Utils.mkdirP(signDest)
    if (Utils.fileExists(signSrc)) {
      Utils.run("cp %(q.call(signSrc)) %(q.call(signDest + "/"))")
      Utils.run("chmod 0755 %(q.call(signDest + "/sign-file"))")
    }

    // /usr/src/linux-headers-<release>/build -> siebie (konwencja Debiana)
    Utils.run("ln -sfn %(q.call(hdr)) %(q.call(hdr + "/build"))")

    Utils.ok("Naglowki zainstalowane w " + hdr)
    return true
  }
}
