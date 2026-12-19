import "./utils" for Utils

class Kconfig {
  // klucz w sekcji -> symbol Kconfig (bool true => y, false => n)
  static hardeningMap {
    return {
      "kaslr": "RANDOMIZE_BASE",
      "randomize_memory": "RANDOMIZE_MEMORY",
      "stack_protector_strong": "STACKPROTECTOR_STRONG",
      "fortify_source": "FORTIFY_SOURCE",
      "randomize_kstack_offset": "RANDOMIZE_KSTACK_OFFSET_DEFAULT",
      "slab_freelist_hardened": "SLAB_FREELIST_HARDENED",
      "slab_freelist_random": "SLAB_FREELIST_RANDOM",
      "page_table_isolation": "MITIGATION_PAGE_TABLE_ISOLATION",
      "retpoline": "MITIGATION_RETPOLINE",
      "rethunk": "MITIGATION_RETHUNK",
      "srso": "MITIGATION_SRSO",
      "spectre_bhi": "MITIGATION_SPECTRE_BHI",
      "module_sig": "MODULE_SIG",
      "module_sig_force": "MODULE_SIG_FORCE",
      "bpf_jit_hardening": "BPF_JIT_ALWAYS_ON",
      "bpf_unpriv_default_off": "BPF_UNPRIV_DEFAULT_OFF",
      "debug_fs": "DEBUG_FS",
      "dev_mem": "DEVMEM",
      "strict_devmem": "STRICT_DEVMEM",
      "io_strict_devmem": "IO_STRICT_DEVMEM",
      "kexec": "KEXEC",
      "kexec_file": "KEXEC_FILE",
      "seccomp": "SECCOMP",
      "selinux": "SECURITY_SELINUX",
      "apparmor": "SECURITY_APPARMOR",
      "yama": "SECURITY_YAMA",
      "landlock": "SECURITY_LANDLOCK",
      "safesetid": "SECURITY_SAFESETID",
      "dmesg_restrict": "SECURITY_DMESG_RESTRICT",
      "audit": "AUDIT",
      "integrity_appraisal": "INTEGRITY",
      "hardened_usercopy": "HARDENED_USERCOPY",
      "strict_kernel_rwx": "STRICT_KERNEL_RWX",
      "strict_module_rwx": "STRICT_MODULE_RWX",
      "vmap_stack": "VMAP_STACK",
      "list_hardened": "LIST_HARDENED",
      "init_on_alloc": "INIT_ON_ALLOC_DEFAULT_ON",
      "init_on_free": "INIT_ON_FREE_DEFAULT_ON",
      "init_stack_zero": "INIT_STACK_ALL_ZERO",
      "zero_call_used_regs": "ZERO_CALL_USED_REGS",
      "kstack_erase": "KSTACK_ERASE",
      "sched_stack_end_check": "SCHED_STACK_END_CHECK",
      "bug_on_data_corruption": "BUG_ON_DATA_CORRUPTION",
      "random_kmalloc_caches": "KMALLOC_PARTITION_RANDOM",
      "shuffle_page_allocator": "SHUFFLE_PAGE_ALLOCATOR",
      "kfence": "KFENCE",
      "ubsan_bounds": "UBSAN_BOUNDS",
      "legacy_vsyscall_none": "LEGACY_VSYSCALL_NONE",
      "modify_ldt_syscall": "MODIFY_LDT_SYSCALL",
      "proc_kcore": "PROC_KCORE",
      "iommu_strict": "IOMMU_DEFAULT_DMA_STRICT",
      "iommu_default_on": "INTEL_IOMMU_DEFAULT_ON",
      "reset_attack_mitigation": "RESET_ATTACK_MITIGATION",
      "debug_wx": "DEBUG_WX"
    }
  }

  static xenMap {
    return {
      "enabled": "XEN",
      "dom0_support": "XEN_DOM0",
      "domu_support": "XEN_PVHVM_GUEST",
      "pv_support": "XEN_PV",
      "hvm_support": "XEN_PVH",
      "pci_passthrough": "XEN_PCIDEV_FRONTEND",
      "blkback": "XEN_BLKDEV_BACKEND",
      "netback": "XEN_NETDEV_BACKEND"
    }
  }

  static cybersecMap {
    return {
      "netfilter_full": "NETFILTER",
      "nf_tables": "NF_TABLES",
      "packet_socket": "PACKET",
      "usb_monitor": "USB_MON",
      "tcp_md5": "TCP_MD5SIG",
      "wireless_injection": "CFG80211_WEXT",
      "bluetooth_monitor": "BT_HCIBTUSB",
      "ebpf_tracing": "BPF_SYSCALL",
      "kprobes": "KPROBES",
      "ftrace": "FUNCTION_TRACER",
      "crypto_user_api": "CRYPTO_USER_API",
      "dm_crypt": "DM_CRYPT",
      "dm_verity": "DM_VERITY",
      "tpm_support": "TCG_TPM",
      "ima_evm": "IMA",
      "uprobes": "UPROBES",
      "audit_syscall": "AUDITSYSCALL",
      "kernel_lockdown_lsm": "SECURITY_LOCKDOWN_LSM",
      "nfnetlink_queue": "NETFILTER_NETLINK_QUEUE",
      "netfilter_log": "NETFILTER_NETLINK_LOG",
      "xdp_sockets": "XDP_SOCKETS",
      "wireguard": "WIREGUARD",
      "can_bus": "CAN",
      "ieee802154": "IEEE802154",
      "sdr_usb": "MEDIA_SDR_SUPPORT",
      "pstore": "PSTORE",
      "kgdb": "KGDB",
      "kdb": "KGDB_KDB"
    }
  }

  // [gaming] - przelaczniki wydajnosciowe edycji Gaming
  static gamingMap {
    return {
      "ntsync": "NTSYNC",
      "sched_ext": "SCHED_CLASS_EXT",
      "mglru": "LRU_GEN",
      "mglru_enabled": "LRU_GEN_ENABLED",
      "zram": "ZRAM",
      "zswap": "ZSWAP",
      "zswap_default_on": "ZSWAP_DEFAULT_ON",
      "bbr": "TCP_CONG_BBR",
      "cake": "NET_SCH_CAKE",
      "fq": "NET_SCH_FQ",
      "bfq": "IOSCHED_BFQ",
      "amd_pstate": "X86_AMD_PSTATE",
      "amd_3d_vcache": "AMD_3D_VCACHE",
      "userfaultfd": "USERFAULTFD",
      "ia32_emulation": "IA32_EMULATION",
      "binfmt_misc": "BINFMT_MISC",
      "uinput": "INPUT_UINPUT",
      "steam_controller": "HID_STEAM",
      "playstation_pad": "HID_PLAYSTATION",
      "nintendo_pad": "HID_NINTENDO",
      "xpad": "JOYSTICK_XPAD",
      "autogroup": "SCHED_AUTOGROUP",
      "preempt_dynamic": "PREEMPT_DYNAMIC",
      "hz_1000": "HZ_1000",
      "thp_madvise": "TRANSPARENT_HUGEPAGE_MADVISE"
    }
  }

  static boolValue_(b) { b ? "y" : "n" }

  static appendEntries_(lines, map, section) {
    if (!(section is Map)) return
    for (key in Utils.sortedKeys(map)) {
      var value = section[key]
      if (value == null) continue
      var name = "CONFIG_" + map[key]
      if (value is Bool) {
        lines.add(value ? "%(name)=y" : "# %(name) is not set")
      } else {
        lines.add("# %(name) -> wartosc niestandardowa: %(value)")
      }
    }
  }

  // Formatuje wartosc z [kconfig_extra]
  static formatValue_(v) {
    if (v is Bool) return v ? "y" : "n"
    if (v is Num) return v.toString
    var s = v.toString
    if (s == "y" || s == "n" || s == "m") return s
    if (s.startsWith("0x") || Utils.isDigits(s) || (s.startsWith("-") && Utils.isDigits(s[1..-1]))) return s
    return "\"" + s + "\""
  }

  // Generuje fragment .config na podstawie konfiguracji. Zwraca sciezke pliku.
  static generateFragment(cfg, fragmentsDir) {
    Utils.mkdirP(fragmentsDir)
    var edition = cfg["_edition"]
    var fragPath = fragmentsDir + "/hackeros-" + edition + ".config"
    var meta = cfg["metadata"]

    var lines = [
      "# =========================================================",
      "# Auto-generowany fragment .config - HackerOS Kernel",
      "# Edycja: %(edition)   Branch: %(meta["branch"])",
      "# Wygenerowano przez kconfig.wren na podstawie config.hk + editions/%(edition).hk",
      "# =========================================================",
      "",
      "# --- Hardening ---"
    ]

    var hard = cfg["hardening"]
    Kconfig.appendEntries_(lines, Kconfig.hardeningMap, hard)

    if (hard is Map && hard["lockdown_mode"] != null) {
      var mode = hard["lockdown_mode"]
      if (mode != "none") {
        lines.add("CONFIG_SECURITY_LOCKDOWN_LSM=y")
        if (mode == "confidentiality") {
          lines.add("CONFIG_SECURITY_LOCKDOWN_LSM_EARLY=y")
          lines.add("CONFIG_LOCK_DOWN_KERNEL_FORCE_CONFIDENTIALITY=y")
        } else if (mode == "integrity") {
          lines.add("CONFIG_SECURITY_LOCKDOWN_LSM_EARLY=y")
          lines.add("CONFIG_LOCK_DOWN_KERNEL_FORCE_INTEGRITY=y")
        }
      }
    }

    lines.add("")
    lines.add("# --- Xen ---")
    Kconfig.appendEntries_(lines, Kconfig.xenMap, cfg["xen"])

    lines.add("")
    lines.add("# --- Podsystemy cybersecurity (pentest/forensics/monitoring) ---")
    Kconfig.appendEntries_(lines, Kconfig.cybersecMap, cfg["cybersecurity_subsystems"])

    lines.add("")
    lines.add("# --- Gaming ---")
    Kconfig.appendEntries_(lines, Kconfig.gamingMap, cfg["gaming"])

    lines.add("")
    lines.add("# --- Symbole edycji HackerOS (patch 0036) ---")
    lines.add("CONFIG_HACKEROS_KERNEL=y")
    lines.add(edition == "cybersecurity" ? "CONFIG_HACKEROS_CYBERSECURITY=y" : "# CONFIG_HACKEROS_CYBERSECURITY is not set")
    lines.add(edition == "gaming" ? "CONFIG_HACKEROS_GAMING=y" : "# CONFIG_HACKEROS_GAMING is not set")
    lines.add(edition == "official" ? "CONFIG_HACKEROS_OFFICIAL=y" : "# CONFIG_HACKEROS_OFFICIAL is not set")

    lines.add("")
    lines.add("# --- Red Team ---")
    var rt = cfg["redteam"]
    if (rt is Map && rt["enabled"] == true) {
      lines.add("CONFIG_HACKEROS_REDTEAM=y")
      lines.add("CONFIG_PACKET=y")
    }

    lines.add("")
    lines.add("# --- OSTree / immutable OS ---")
    var os = cfg["ostree"]
    if (os is Map && os["enabled"] == true) {
      lines.add("CONFIG_HACKEROS_OSTREE=y")
      if (os["dm_verity_ostree"] == true) {
        lines.add("CONFIG_DM_VERITY=y")
        lines.add("CONFIG_DM_VERITY_VERIFY_ROOTHASH_SIG=y")
      }
      if (os["composefs_support"] == true) {
        lines.add("CONFIG_OVERLAY_FS=y")
        lines.add("CONFIG_OVERLAY_FS_INDEX=y")
        lines.add("CONFIG_OVERLAY_FS_METACOPY=y")
        lines.add("CONFIG_OVERLAY_FS_REDIRECT_DIR=y")
        lines.add("CONFIG_EROFS_FS=y")
        lines.add("CONFIG_FS_VERITY=y")
      }
      if (os["ima_verification"] == true) {
        lines.add("CONFIG_IMA=y")
        lines.add("CONFIG_IMA_APPRAISE=y")
      }
    } else {
      lines.add("# CONFIG_HACKEROS_OSTREE is not set")
    }

    var extra = cfg["kconfig_extra"]
    if (extra is Map && extra.count > 0) {
      lines.add("")
      lines.add("# --- [kconfig_extra] edycji %(edition) ---")
      for (k in Utils.sortedKeys(extra)) {
        var name = k.startsWith("CONFIG_") ? k : "CONFIG_" + k
        var v = extra[k]
        if (v == false || v == "n") {
          lines.add("# %(name) is not set")
        } else {
          lines.add("%(name)=%(Kconfig.formatValue_(v))")
        }
      }
    }

    lines.add("")
    lines.add("# --- Branding HackerOS ---")
    var ver = cfg["versioning"]
    if (ver is Map && ver["uname_suffix"] != null) {
      lines.add("CONFIG_LOCALVERSION=\"%(ver["uname_suffix"])\"")
    }

    Utils.writeFile(fragPath, lines.join("\n") + "\n")
    Utils.ok("Wygenerowano fragment konfiguracji: " + fragPath)
    return fragPath
  }


  // Czyta plik .config / fragment do mapy: NAZWA -> wartosc ("n" dla "is not set")
  static readConfigMap_(path) {
    var m = {}
    var content = Utils.readFile(path)
    if (content == null) return m
    for (raw in content.split("\n")) {
      var line = raw.trim()
      if (line.startsWith("# CONFIG_") && line.endsWith(" is not set")) {
        var name = line[9...(line.bytes.count - 11)]
        m[name] = "n"
      } else if (line.startsWith("CONFIG_")) {
        var eq = line.indexOf("=")
        if (eq > 7) m[line[7...eq]] = line[(eq + 1)..-1]
      }
    }
    return m
  }

  // Po 'make olddefconfig' porownuje zadane wartosci z finalnym .config. Symbole nieistniejace
  // w tej wersji jadra lub z niespelnionymi zaleznosciami sa zgloszone (log + ostrzezenie),
  // zeby literowki/zmiany nazw miedzy wersjami jadra nie przechodzily niezauwazone.
  static verify(cfg, kernelSrc, fragments) {
    var final = Kconfig.readConfigMap_(kernelSrc + "/.config")
    var edition = cfg["_edition"]
    var dropped = []
    var seen = {}
    for (f in fragments) {
      var req = Kconfig.readConfigMap_(f)
      for (name in Utils.sortedKeys(req)) {
        if (seen[name] != null) continue
        seen[name] = true
        if (name == "LOCALVERSION" || name == "MODULE_SIG_KEY") continue
        var want = req[name]
        var got = final[name] == null ? "(brak symbolu)" : final[name]
        if (want == "n" && final[name] == null) continue
        if (got != want) dropped.add("CONFIG_%(name): zadane=%(want) wynik=%(got)  [%(Utils.basename(f))]")
      }
    }
    var logDir = cfg["build"]["log_dir"]
    Utils.mkdirP(logDir)
    var logPath = "%(logDir)/kconfig-dropped-%(edition).txt"
    Utils.writeFile(logPath, dropped.join("\n") + (dropped.count > 0 ? "\n" : ""))
    if (dropped.count > 0) {
      Utils.warn("%(dropped.count) zadanych opcji Kconfig nie trafilo do finalnego .config (brak symbolu / niespelnione zaleznosci). Lista: %(logPath)")
    } else {
      Utils.ok("Wszystkie zadane opcje Kconfig znalazly sie w finalnym .config.")
    }
    return dropped
  }

  // Scala base_config + config edycji + fragment wygenerowany (+ dodatkowe z
  // fragments_dir) w finalny .config wewnatrz drzewa zrodel jadra, a nastepnie
  // odpala 'make olddefconfig'.
  //
  // PRODUKCJA:  x86_64_defconfig -> base_config -> config/editions/<ed>.config -> fragment
  // CI-FAST:    tinyconfig        -> ci-tiny.config -> fragment (bez config edycji)
  static mergeAndFinalize(cfg, kernelSrc, generatedFragment) {
    var build = cfg["build"]
    var baseConfig = build["base_config"]
    var edition = cfg["_edition"]
    var isTiny = baseConfig.contains("ci-tiny")

    if (isTiny) {
      Utils.log("Tryb CI-FAST: tinyconfig jako punkt startowy...")
      Utils.runOrDie("make -C %(Utils.shellQuote(kernelSrc)) tinyconfig",
          "Nie udalo sie wygenerowac tinyconfig.")
    } else {
      Utils.log("Pelny build (%(edition)): x86_64_defconfig jako punkt startowy...")
      Utils.runOrDie("make -C %(Utils.shellQuote(kernelSrc)) x86_64_defconfig",
          "Nie udalo sie wygenerowac x86_64_defconfig.")
    }

    var fragments = []
    if (Utils.fileExists(baseConfig)) {
      fragments.add(baseConfig)
    } else {
      Utils.warn("Brak base_config (%(baseConfig)) - pomijam ten fragment.")
    }

    // config specyficzny dla edycji (tylko pelny build)
    var edConfig = build["edition_config"]
    if (!isTiny && edConfig != null) {
      if (Utils.fileExists(edConfig)) {
        fragments.add(edConfig)
      } else {
        Utils.warn("Brak configu edycji (%(edConfig)) - pomijam.")
      }
    }

    fragments.add(generatedFragment)

    var fragDir = build["fragments_dir"]
    if (!isTiny && fragDir != null && Utils.dirExists(fragDir)) {
      var listing = Utils.capture("find %(Utils.shellQuote(fragDir)) -maxdepth 1 -name '*.config' -type f 2>/dev/null | sort")
      for (line in listing.split("\n")) {
        if (line != "" && line != generatedFragment) fragments.add(line)
      }
    }

    // merge_config.sh jest wolany po 'cd kernel_src', wiec sciezki musza byc absolutne
    var absFragments = fragments.map { |f|
      var abs = Utils.capture("readlink -f %(Utils.shellQuote(f)) 2>/dev/null")
      return abs != "" ? abs : f
    }.toList

    var mergeScript = kernelSrc + "/scripts/kconfig/merge_config.sh"
    if (Utils.fileExists(mergeScript)) {
      var quoted = absFragments.map { |f| Utils.shellQuote(f) }.join(" ")
      var logDir = build["log_dir"]
      Utils.mkdirP(logDir)
      var mergeLog = Utils.abspath(logDir) + "/kconfig-merge-%(edition).log"
      // merge_config.sh wypisuje ostrzezenia o symbolach, ktorych nie ma w finalnym .config
      Utils.runOrDie(Utils.bash("cd %(Utils.shellQuote(kernelSrc)) && ./scripts/kconfig/merge_config.sh -m .config %(quoted) 2>&1 | tee %(Utils.shellQuote(mergeLog))"),
          "Nie udalo sie scalic fragmentow .config (merge_config.sh).")
    } else {
      Utils.warn("merge_config.sh nie znaleziony - uzywam prostego appendu fragmentow.")
      for (fp in absFragments) {
        var content = Utils.readFile(fp)
        if (content != null) Utils.appendFile(kernelSrc + "/.config", "\n" + content + "\n")
      }
    }

    Utils.log("Uruchamiam 'make olddefconfig' aby dopelnic zaleznosci konfiguracji...")
    Utils.runOrDie("make -C %(Utils.shellQuote(kernelSrc)) olddefconfig",
        "make olddefconfig nie powiodlo sie.")

    Kconfig.verify(cfg, kernelSrc, absFragments)
    Utils.ok("Finalna konfiguracja .config gotowa.")
  }
}
