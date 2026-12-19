import "./utils" for Utils
import "./runtime_hardening" for RuntimeHardening
import "./signing" for Signing
import "./deb_templates" for DebTemplates

class DebPackage {
  static render_(tpl, vars) {
    var out = tpl
    for (k in vars.keys) out = out.replace("\%" + k + "\%", vars[k].toString)
    return out
  }

  static csv_(list) {
    if (list == null) return ""
    if (list is String) return list
    return list.join(", ")
  }

  static generateControl_(cfg, release, sizeKb, isHeaders) {
    var pkg = isHeaders ? cfg["headers_package"] : cfg["package"]
    var ver = cfg["versioning"]
    var meta = cfg["metadata"]
    var main = cfg["package"]

    var lines = [
      "Package: " + pkg["name"],
      "Version: " + ver["deb_version"],
      "Section: " + (pkg["section"] == null ? "kernel" : pkg["section"]),
      "Priority: " + (pkg["priority"] == null ? "optional" : pkg["priority"]),
      "Architecture: " + (main["architecture"] == null ? "amd64" : main["architecture"]),
      "Maintainer: " + meta["maintainer"],
      "Installed-Size: %(sizeKb)"
    ]

    if (pkg["depends"] is List && pkg["depends"].count > 0) lines.add("Depends: " + DebPackage.csv_(pkg["depends"]))
    if (pkg["recommends"] is List && pkg["recommends"].count > 0) lines.add("Recommends: " + DebPackage.csv_(pkg["recommends"]))

    if (!isHeaders) {
      if (main["conflicts"] is List && main["conflicts"].count > 0) lines.add("Conflicts: " + DebPackage.csv_(main["conflicts"]))
      if (main["replaces"] is List && main["replaces"].count > 0) lines.add("Replaces: " + DebPackage.csv_(main["replaces"]))
      if (main["provides"] is List && main["provides"].count > 0) lines.add("Provides: " + DebPackage.csv_(main["provides"]))
    } else {
      var prov = ["linux-headers-" + release]
      if (pkg["provides"] is List) for (p in pkg["provides"]) prov.add(p)
      lines.add("Provides: " + DebPackage.csv_(prov))
      if (pkg["conflicts"] is List && pkg["conflicts"].count > 0) lines.add("Conflicts: " + DebPackage.csv_(pkg["conflicts"]))
    }

    lines.add("Homepage: " + (meta["homepage"] == null ? "" : meta["homepage"]))

    var patchCount = cfg["patches"] is Map && cfg["patches"]["apply_order"] is List ? cfg["patches"]["apply_order"].count : 0
    var edition = meta["edition"]
    var desc = ""
    if (isHeaders) {
      desc = "Naglowki jadra HackerOS Kernel %(release) (%(edition))\n Naglowki jadra dla %(release).\n .\n Wymagane do budowania modulow out-of-tree (DKMS) dla HackerOS Kernel %(edition)."
    } else {
      var long = meta["long_description"] == null ? "" : meta["long_description"]
      desc = "%(meta["name"]) (%(edition))\n %(meta["description"])\n .\n %(long) Zawiera %(patchCount)-patchowy patchset HackerOS oraz runtime hardening (sysctl + GRUB_CMDLINE)."
    }
    lines.add("Description: " + desc)
    return lines.join("\n") + "\n"
  }

  static sizeKb_(dir) {
    var n = Num.fromString(Utils.capture("du -sk %(Utils.shellQuote(dir)) 2>/dev/null | cut -f1"))
    return n == null ? 0 : n
  }

  // Glowny pakiet jadra. Zwraca sciezke wynikowego .deb
  static build(cfg, destdir, release, keyPath, certPath) {
    var debRoot = cfg["paths"]["deb_workdir"]
    var debianDir = debRoot + "/DEBIAN"
    var q = Fn.new { |s| Utils.shellQuote(s) }
    var main = cfg["package"]

    Utils.log("Przygotowanie pakietu .deb: " + main["name"])
    Utils.rmRf(debRoot)
    Utils.mkdirP(debianDir)

    Utils.runOrDie("cp -a %(q.call(destdir))/. %(q.call(debRoot))/")
    Utils.run("rm -rf " + q.call(debianDir))
    Utils.mkdirP(debianDir)

    // artefakty runtime: sysctl.d, modprobe.d, modules-load.d, audit rules, cmdline fragment
    RuntimeHardening.writeToDebRoot(cfg, debRoot)

    if (keyPath != null && certPath != null) Signing.installForDkms(cfg, debRoot, keyPath, certPath)

    var sizeKb = DebPackage.sizeKb_(debRoot)
    Utils.writeFile(debianDir + "/control", DebPackage.generateControl_(cfg, release, sizeKb, false))

    var vars = {
      "PACKAGE_NAME": main["name"],
      "KERNEL_RELEASE": release,
      "REMOVE_OLD_KERNEL": main["remove_old_kernel"] == true,
      "POSTINST_GRUB_UPDATE": main["postinst_grub_update"] == true,
      "SET_DEFAULT": main["set_default"] == true,
      "EDITION": cfg["metadata"]["edition"],
      "SYSCTL_FILE": RuntimeHardening.sysctlFileName(cfg)
    }
    Utils.writeFile(debianDir + "/postinst", DebPackage.render_(DebTemplates.postinst, vars))
    Utils.writeFile(debianDir + "/prerm", DebPackage.render_(DebTemplates.prerm, vars))
    Utils.writeFile(debianDir + "/postrm", DebPackage.render_(DebTemplates.postrm, vars))

    Utils.run("find %(q.call(debRoot)) -not -path %(q.call(debianDir + "/*")) -not -name '*.sh' -type f -exec chmod 0644 {} +")
    Utils.run("find %(q.call(debRoot)) -type d -exec chmod 0755 {} +")
    Utils.run("chmod 0755 %(q.call(debianDir + "/postinst")) %(q.call(debianDir + "/prerm")) %(q.call(debianDir + "/postrm"))")

    // helper do podpisywania jest .sh (0755 ustawiony wyzej przy tworzeniu); klucz prywatny 0600
    var signPem = debRoot + "/usr/share/hackeros-kernel/signing-key/module-signing.pem"
    if (Utils.fileExists(signPem)) Utils.run("chmod 0600 " + q.call(signPem))

    Utils.mkdirP(cfg["build"]["output"])
    var out = cfg["paths"]["output_deb"]
    Utils.log("Pakowanie .deb -> " + out)
    Utils.runOrDie("dpkg-deb --root-owner-group --build %(q.call(debRoot)) %(q.call(out))")
    Utils.ok("Pakiet jadra: " + out)

    var s = cfg["signing"]
    if (s["sign_package"] == true && s["gpg_key_id"] != null && s["gpg_key_id"] != "") {
      Utils.run("dpkg-sig -k %(q.call(s["gpg_key_id"])) --sign builder %(q.call(out))")
    }
    return out
  }

  // Odrebny pakiet naglowkow. Zwraca sciezke .deb albo null.
  static buildHeaders(cfg, headersDestdir, release) {
    var hp = cfg["headers_package"]
    if (!(hp is Map && hp["enabled"] == true)) {
      Utils.info("Pakiet naglowkow wylaczony w konfiguracji.")
      return null
    }
    var q = Fn.new { |s| Utils.shellQuote(s) }
    var paths = cfg["paths"]
    var debRoot = paths["headers_deb_workdir"] == null ? paths["deb_workdir"] + "-headers" : paths["headers_deb_workdir"]
    var debianDir = debRoot + "/DEBIAN"

    Utils.log("Przygotowanie pakietu naglowkow: " + hp["name"])
    Utils.rmRf(debRoot)
    Utils.mkdirP(debianDir)

    Utils.runOrDie("cp -a %(q.call(headersDestdir))/. %(q.call(debRoot))/")
    Utils.run("rm -rf " + q.call(debianDir))
    Utils.mkdirP(debianDir)

    Utils.writeFile(debianDir + "/control", DebPackage.generateControl_(cfg, release, DebPackage.sizeKb_(debRoot), true))
    var vars = { "HEADERS_PACKAGE_NAME": hp["name"], "KERNEL_RELEASE": release }
    Utils.writeFile(debianDir + "/postinst", DebPackage.render_(DebTemplates.headersPostinst, vars))
    Utils.run("chmod 0755 " + q.call(debianDir + "/postinst"))

    Utils.mkdirP(cfg["build"]["output"])
    var out = paths["output_headers_deb"]
    Utils.log("Pakowanie headers .deb -> " + out)
    Utils.runOrDie("dpkg-deb --root-owner-group --build %(q.call(debRoot)) %(q.call(out))")
    Utils.ok("Pakiet naglowkow: " + out)
    return out
  }
}
