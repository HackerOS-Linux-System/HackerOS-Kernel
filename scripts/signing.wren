import "./utils" for Utils

class Signing {
  // Generuje (jesli jeszcze nie istnieje) pare kluczy i zwraca [combined.pem, cert.crt]
  static ensureModuleSigningKey(cfg) {
    var sc = cfg["signing"]
    var keysDir = sc["keys_dir"] == null ? "./build/keys" : sc["keys_dir"]
    Utils.mkdirP(keysDir)

    var priv = keysDir + "/hackeros-signing-key.priv"
    var cert = keysDir + "/hackeros-signing-key.crt"
    var combined = keysDir + "/hackeros-signing-key.pem"

    if (Utils.fileExists(combined) && Utils.fileExists(priv)) {
      Utils.ok("Klucz podpisywania modulow juz istnieje: " + combined)
      return [combined, cert]
    }

    Utils.log("Generowanie nowej pary kluczy X.509 do podpisywania modulow jadra...")

    var cn = sc["key_cn"] == null ? "HackerOS Kernel Module Signing" : sc["key_cn"]
    var days = sc["key_days_valid"] == null ? "3650" : sc["key_days_valid"].toString
    var subj = "/CN=%(cn)/O=HackerOS Linux System/OU=%(cfg["metadata"]["codename"])-edition"
    var q = Fn.new { |s| Utils.shellQuote(s) }

    // klucz RSA 4096 + self-signed cert (przepis z docs.kernel.org/admin-guide/module-signing.html),
    // z -addext zamiast osobnego x509.genkey
    var cmd = "openssl req -new -nodes -utf8 -sha512 -days %(days) -batch -x509 " +
        "-subj %(q.call(subj)) " +
        "-addext 'basicConstraints=critical,CA:FALSE' " +
        "-addext 'keyUsage=digitalSignature' " +
        "-addext 'extendedKeyUsage=codeSigning' " +
        "-newkey rsa:4096 -keyout %(q.call(priv)) -out %(q.call(cert)) 2>&1"

    if (!Utils.runOk(cmd)) {
      Utils.die("Nie udalo sie wygenerowac klucza podpisywania modulow (openssl).")
    }

    // CONFIG_MODULE_SIG_KEY oczekuje jednego pliku: klucz prywatny + certyfikat
    var privContent = Utils.readFile(priv)
    var certContent = Utils.readFile(cert)
    if (privContent == null || certContent == null) {
      Utils.die("Wygenerowano klucz, ale nie udalo sie odczytac plikow do polaczenia w PEM.")
    }
    Utils.writeFile(combined, privContent + certContent)
    Utils.run("chmod 0600 %(q.call(priv)) %(q.call(combined))")
    Utils.run("chmod 0644 %(q.call(cert))")

    Utils.ok("Wygenerowano klucz podpisywania modulow: " + combined)
    Utils.info("Certyfikat publiczny (do dystrybucji/MOK enrollment): " + cert)
    return [combined, cert]
  }

  // Wstrzykuje CONFIG_MODULE_SIG_KEY do .config w drzewie zrodel (sciezka absolutna).
  static injectIntoKernelConfig(cfg, kernelSrc, combinedKeyPath) {
    var h = cfg["hardening"]
    if (!(h is Map && h["module_sig"] == true)) {
      Utils.info("hardening.module_sig=false - pomijam wstrzykiwanie CONFIG_MODULE_SIG_KEY.")
      return
    }

    var abs = Utils.capture("readlink -f " + Utils.shellQuote(combinedKeyPath))
    if (abs == "") abs = combinedKeyPath
    var configPath = kernelSrc + "/.config"

    if (!Utils.fileExists(configPath)) {
      Utils.warn(".config jeszcze nie istnieje w drzewie zrodel - CONFIG_MODULE_SIG_KEY zostanie ustawiony po merge_config.")
      return
    }

    // usuwamy istniejace wpisy (linia po linii) i dodajemy nasz
    var kept = []
    for (line in Utils.readFile(configPath).split("\n")) {
      if (line.startsWith("CONFIG_MODULE_SIG_KEY=") || line.startsWith("CONFIG_MODULE_SIG_KEY_TYPE_RSA=")) continue
      kept.add(line)
    }
    var content = kept.join("\n")
    if (!content.endsWith("\n")) content = content + "\n"
    content = content + "CONFIG_MODULE_SIG_KEY=\"%(abs)\"\nCONFIG_MODULE_SIG_KEY_TYPE_RSA=y\n"
    Utils.writeFile(configPath, content)
    Utils.ok("Wstrzykniety CONFIG_MODULE_SIG_KEY=" + abs)
  }

  // Kopiuje klucz + certyfikat + skrypt pomocniczy do struktury pakietu .deb, aby po
  // instalacji administrator (lub DKMS) mogl podpisywac moduly out-of-tree tym samym kluczem.
  // Trafia do /usr/share/hackeros-kernel/signing-key/ (klucz prywatny 0600, root).
  static installForDkms(cfg, debRoot, combinedKeyPath, certPath) {
    var sc = cfg["signing"]
    var h = cfg["hardening"]
    if (sc["install_key_for_dkms"] != true) return
    if (!(h is Map && h["module_sig"] == true)) return

    var destDir = debRoot + "/usr/share/hackeros-kernel/signing-key"
    Utils.mkdirP(destDir)
    var q = Fn.new { |s| Utils.shellQuote(s) }

    Utils.run("cp %(q.call(combinedKeyPath)) %(q.call(destDir + "/module-signing.pem"))")
    Utils.run("cp %(q.call(certPath)) %(q.call(destDir + "/module-signing.crt"))")

    var headersPkg = cfg["headers_package"]["name"]
    var helper = """#!/bin/sh
# Podpisuje modul jadra (.ko) kluczem HackerOS Kernel Module Signing.
# Uzycie: hackeros-sign-module.sh /sciezka/do/modulu.ko
set -e

KEY="/usr/share/hackeros-kernel/signing-key/module-signing.pem"
MODULE="$1"

if [ -z "${MODULE}" ]; then
    echo "Uzycie: $0 <plik.ko>" >&2
    exit 1
fi

if [ ! -r "${KEY}" ]; then
    echo "hackeros-sign-module: brak klucza podpisywania w ${KEY}" >&2
    exit 1
fi

SIGN_FILE="/usr/src/linux-headers-$(uname -r)/scripts/sign-file"
if [ ! -x "${SIGN_FILE}" ]; then
    # fallback - czesc dystrybucji trzyma sign-file w innym katalogu
    SIGN_FILE="$(find /usr/src -maxdepth 3 -name sign-file -type f 2>/dev/null | head -n1)"
fi

if [ -z "${SIGN_FILE}" ] || [ ! -x "${SIGN_FILE}" ]; then
    echo "hackeros-sign-module: nie znaleziono scripts/sign-file w naglowkach jadra" >&2
    echo "Zainstaluj pakiet @HEADERS_PKG@." >&2
    exit 1
fi

"${SIGN_FILE}" sha512 "${KEY}" "${KEY}" "${MODULE}"
echo "hackeros-sign-module: podpisano ${MODULE}"
""".replace("@HEADERS_PKG@", headersPkg)

    var helperPath = debRoot + "/usr/share/hackeros-kernel/hackeros-sign-module.sh"
    Utils.writeFile(helperPath, helper)
    Utils.run("chmod 0755 %(q.call(helperPath))")

    // klucz prywatny - tylko root
    Utils.run("chmod 0600 %(q.call(destDir + "/module-signing.pem"))")
    Utils.run("chmod 0644 %(q.call(destDir + "/module-signing.crt"))")

    Utils.ok("Klucz podpisywania i skrypt hackeros-sign-module.sh dodane do pakietu (dla DKMS/out-of-tree).")
  }
}
