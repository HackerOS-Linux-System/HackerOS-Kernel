import "./utils" for Utils

class RuntimeHardening {
  static section_(cfg) {
    var rh = cfg["runtime_hardening"]
    return rh is Map ? rh : {}
  }

  static edition_(cfg) { cfg["_edition"] }

  static sysctlFileName(cfg) {
    var rh = RuntimeHardening.section_(cfg)
    return rh["sysctl_file"] != null ? rh["sysctl_file"] : "99-hackeros-%(RuntimeHardening.edition_(cfg)).conf"
  }

  // Pojedynczy string do GRUB_CMDLINE_LINUX_DEFAULT (klucze posortowane - deterministyczny diff).
  static renderCmdlineParams(cfg) {
    var bp = RuntimeHardening.section_(cfg)["boot_params"]
    if (!(bp is Map)) return ""
    var parts = []
    for (key in Utils.sortedKeys(bp)) {
      var v = bp[key]
      if (v == true) {
        parts.add(key)
      } else if (v == false) {
        // flaga jawnie wylaczona - pomijamy
      } else {
        parts.add("%(key)=%(v)")
      }
    }
    return parts.join(" ")
  }

  // Zawartosc /etc/sysctl.d/<plik> albo null
  static renderSysctlConf(cfg) {
    var sc = RuntimeHardening.section_(cfg)["sysctl"]
    if (!(sc is Map) || sc.count == 0) return null
    var ed = RuntimeHardening.edition_(cfg)
    var file = RuntimeHardening.sysctlFileName(cfg)
    var lines = [
      "# =========================================================",
      "# /etc/sysctl.d/%(file)",
      "# Auto-generowany przez HackerOS Kernel build.wren",
      "# (scripts/runtime_hardening.wren na podstawie config.hk + editions/%(ed).hk)",
      "#",
      "# Wartosci domyslne dla HackerOS %(cfg["metadata"]["edition"]) Edition.",
      "# Mozesz je bezpiecznie nadpisac wlasnym plikiem w /etc/sysctl.d/",
      "# z wyzszym numerem (np. 99-local-overrides.conf).",
      "# =========================================================",
      ""
    ]
    for (key in Utils.sortedKeys(sc)) lines.add("%(key) = %(sc[key])")
    lines.add("")
    return lines.join("\n")
  }

  static renderModprobeBlacklist(cfg) {
    var list = RuntimeHardening.section_(cfg)["modprobe_blacklist"]
    if (!(list is List) || list.count == 0) return null
    var ed = RuntimeHardening.edition_(cfg)
    var lines = [
      "# HackerOS %(ed): moduly rzadko uzywane / zwiekszajace powierzchnie ataku.",
      "# Aby przywrocic modul, usun odpowiednia linie lub nadpisz plikiem w /etc/modprobe.d/.",
      ""
    ]
    for (m in list) lines.add("install %(m) /bin/false")
    lines.add("")
    return lines.join("\n")
  }

  static renderModulesLoad(cfg) {
    var list = RuntimeHardening.section_(cfg)["modules_load"]
    if (!(list is List) || list.count == 0) return null
    return "# HackerOS %(RuntimeHardening.edition_(cfg)): moduly ladowane przy starcie\n" + list.join("\n") + "\n"
  }

  static renderAuditRules(cfg) {
    var list = RuntimeHardening.section_(cfg)["audit_rules"]
    if (!(list is List) || list.count == 0) return null
    return "## HackerOS %(RuntimeHardening.edition_(cfg)): reguly auditd\n" + list.join("\n") + "\n"
  }

  static writeIf_(debRoot, relDir, fileName, content, what) {
    if (content == null) return
    Utils.mkdirP(debRoot + "/" + relDir)
    Utils.writeFile("%(debRoot)/%(relDir)/%(fileName)", content)
    Utils.ok("Wygenerowano /%(relDir)/%(fileName) (%(what))")
  }

  // Zapisuje artefakty do struktury pakietu. Zwraca [cmdlineFragment, sysctlContent].
  static writeToDebRoot(cfg, debRoot) {
    var ed = RuntimeHardening.edition_(cfg)
    var sysctl = RuntimeHardening.renderSysctlConf(cfg)
    RuntimeHardening.writeIf_(debRoot, "etc/sysctl.d", RuntimeHardening.sysctlFileName(cfg), sysctl, "sysctl")
    RuntimeHardening.writeIf_(debRoot, "etc/modprobe.d", "hackeros-%(ed)-blacklist.conf",
        RuntimeHardening.renderModprobeBlacklist(cfg), "modprobe blacklist")
    RuntimeHardening.writeIf_(debRoot, "etc/modules-load.d", "hackeros-%(ed).conf",
        RuntimeHardening.renderModulesLoad(cfg), "modules-load")
    RuntimeHardening.writeIf_(debRoot, "etc/audit/rules.d", "99-hackeros-%(ed).rules",
        RuntimeHardening.renderAuditRules(cfg), "auditd")

    // nazwa edycji dla narzedzi userspace (np. hackeros-update, instalator)
    Utils.mkdirP(debRoot + "/usr/share/hackeros-kernel")
    Utils.writeFile(debRoot + "/usr/share/hackeros-kernel/edition", ed + "\n")

    var cmdline = RuntimeHardening.renderCmdlineParams(cfg)
    if (cmdline != "") {
      Utils.writeFile(debRoot + "/usr/share/hackeros-kernel/cmdline-fragment.txt", cmdline + "\n")
      Utils.ok("Wygenerowano fragment GRUB_CMDLINE: " + cmdline)
    }
    return [cmdline, sysctl]
  }
}
