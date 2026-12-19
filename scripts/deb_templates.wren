class DebTemplates {
  static postinst {
    return """#!/bin/sh
# postinst: %PACKAGE_NAME% (HackerOS Kernel - %EDITION%)
set -e

KERNEL_RELEASE="%KERNEL_RELEASE%"

echo "=================================================================="
echo " HackerOS Kernel (%EDITION%) - postinst"
echo " Wersja: ${KERNEL_RELEASE}"
echo "=================================================================="

# --- 0. ROLLBACK BACKUP: zachowaj biezacy wpis GRUB zanim cokolwiek zmienimy ---
if [ "%POSTINST_GRUB_UPDATE%" = "true" ] && [ -f /boot/grub/grub.cfg ]; then
    BACKUP_DIR="/var/lib/hackeros-kernel"
    mkdir -p "${BACKUP_DIR}"
    BACKUP_FILE="${BACKUP_DIR}/grub.cfg.pre-$(date +%Y%m%d%H%M%S)"
    cp /boot/grub/grub.cfg "${BACKUP_FILE}" 2>/dev/null || true
    echo "[hackeros-kernel] Backup grub.cfg -> ${BACKUP_FILE}"
    # Zachowujemy takze liste zainstalowanych jader przed usuniecia
    dpkg -l 'linux-image-*' 2>/dev/null > "${BACKUP_DIR}/kernels-before-install.txt" || true
fi

# --- 1. Sysctl hardening (runtime_hardening) ---
if [ -f /etc/sysctl.d/%SYSCTL_FILE% ]; then
    echo "[hackeros-kernel] Ladowanie ustawien sysctl %EDITION%..."
    sysctl -p /etc/sysctl.d/%SYSCTL_FILE% 2>/dev/null || \
        echo "[hackeros-kernel] Ostrzezenie: sysctl -p nie powiodlo sie (ok przy pierwszym starcie)."
fi

# --- 2. GRUB_CMDLINE hardening: dopisujemy nasze boot params ---
if [ -f /usr/share/hackeros-kernel/cmdline-fragment.txt ] && [ -f /etc/default/grub ]; then
    HACKEROS_PARAMS="$(cat /usr/share/hackeros-kernel/cmdline-fragment.txt | tr -d '\n')"
    if [ -n "${HACKEROS_PARAMS}" ]; then
        if ! grep -q "hackeros_cmdline_applied" /etc/default/grub 2>/dev/null; then
            echo "[hackeros-kernel] Dodawanie parametrow startowych jadra do GRUB..."
            # Robimy backup /etc/default/grub przed modyfikacja
            cp /etc/default/grub /etc/default/grub.pre-hackeros 2>/dev/null || true
            sed -i "s|^GRUB_CMDLINE_LINUX_DEFAULT=\"\(.*\)\"|GRUB_CMDLINE_LINUX_DEFAULT=\"\1 ${HACKEROS_PARAMS}\"|" \
                /etc/default/grub || true
            echo "# hackeros_cmdline_applied" >> /etc/default/grub
            echo "[hackeros-kernel] Parametry dodane: ${HACKEROS_PARAMS}"
        else
            echo "[hackeros-kernel] Parametry startowe juz zaaplikowane, pomijam."
        fi
    fi
fi

# --- 3. Usuwanie starych jader Debiana ---
if [ "%REMOVE_OLD_KERNEL%" = "true" ]; then
    echo "[hackeros-kernel] Usuwanie istniejacych jader Debiana..."
    CURRENT_RUNNING="$(uname -r 2>/dev/null || true)"
    for pkg in $(dpkg -l 2>/dev/null | awk '/^ii[ \t]+linux-image-[0-9]/{print $2}'); do
        if [ "${pkg}" = "linux-image-${KERNEL_RELEASE}" ]; then
            continue
        fi
        echo "[hackeros-kernel] Usuwam: ${pkg}"
        DEBIAN_FRONTEND=noninteractive apt-get -y remove --purge "${pkg}" 2>/dev/null || \
            echo "[hackeros-kernel] Ostrzezenie: nie udalo sie usunac ${pkg}."
    done
    for meta in linux-image-amd64 linux-image-generic; do
        if dpkg -l "${meta}" 2>/dev/null | grep -q '^ii'; then
            DEBIAN_FRONTEND=noninteractive apt-get -y remove --purge "${meta}" 2>/dev/null || true
        fi
    done
fi

# --- 4. initramfs ---
echo "[hackeros-kernel] Generowanie initramfs dla ${KERNEL_RELEASE}..."
if command -v update-initramfs >/dev/null 2>&1; then
    update-initramfs -c -k "${KERNEL_RELEASE}" 2>/dev/null || \
    update-initramfs -u -k "${KERNEL_RELEASE}" || \
        echo "[hackeros-kernel] Ostrzezenie: update-initramfs nie powiodlo sie."
fi

# --- 5. GRUB update i ustawienie jako domyslne ---
if [ "%POSTINST_GRUB_UPDATE%" = "true" ]; then
    echo "[hackeros-kernel] Aktualizacja GRUB..."
    if command -v update-grub >/dev/null 2>&1; then
        update-grub || echo "[hackeros-kernel] Ostrzezenie: update-grub nie powiodlo sie."
    elif command -v grub-mkconfig >/dev/null 2>&1; then
        grub-mkconfig -o /boot/grub/grub.cfg || true
    fi

    if [ "%SET_DEFAULT%" = "true" ] && [ -f /boot/grub/grub.cfg ]; then
        ENTRY_TITLE="$(awk -F\' '/menuentry .*%KERNEL_RELEASE%/{print $2; exit}' \
            /boot/grub/grub.cfg 2>/dev/null || true)"
        if [ -n "${ENTRY_TITLE}" ] && command -v grub-set-default >/dev/null 2>&1; then
            grub-set-default "${ENTRY_TITLE}" || true
            update-grub 2>/dev/null || true
            echo "[hackeros-kernel] HackerOS Kernel ustawiony jako domyslny w GRUB."
        else
            echo "[hackeros-kernel] Nie udalo sie automatycznie ustawic domyslnego wpisu GRUB."
            echo "[hackeros-kernel] Ustaw recznie GRUB_DEFAULT w /etc/default/grub."
        fi
    fi
fi

# --- 6. Xen dom0 info ---
if dpkg -l 2>/dev/null | grep -qi 'xen-hypervisor'; then
    echo "[hackeros-kernel] Wykryto Xen Hypervisor - jadro skompilowane z CONFIG_XEN_DOM0=y."
fi

# --- 7. MOK enrollment info (jesli moduly sa podpisane) ---
if [ -f /usr/share/hackeros-kernel/signing-key/module-signing.crt ]; then
    echo "[hackeros-kernel] UWAGA: jadro wymaga podpisanych modulow."
    echo "[hackeros-kernel] Klucz publiczny do UEFI Secure Boot MOK enrollment:"
    echo "[hackeros-kernel]   /usr/share/hackeros-kernel/signing-key/module-signing.crt"
    echo "[hackeros-kernel] Aby zaladowac moduly out-of-tree, uzyj:"
    echo "[hackeros-kernel]   /usr/share/hackeros-kernel/hackeros-sign-module.sh <plik.ko>"
fi

echo "=================================================================="
echo " HackerOS Kernel ${KERNEL_RELEASE} zainstalowany pomyslnie."
echo " Zrestartuj system, aby uruchomic nowe jadro."
echo " Backup grub.cfg: /var/lib/hackeros-kernel/grub.cfg.pre-*"
echo "=================================================================="
exit 0
"""
  }

  static prerm {
    return """#!/bin/sh
# prerm: %PACKAGE_NAME%
set -e

KERNEL_RELEASE="%KERNEL_RELEASE%"
RUNNING="$(uname -r 2>/dev/null || true)"

if [ "${RUNNING}" = "${KERNEL_RELEASE}" ]; then
    echo "[hackeros-kernel] UWAGA: usuwasz aktualnie uruchomione jadro ${KERNEL_RELEASE}."
    echo "[hackeros-kernel] Upewnij sie, ze masz inne jadro przed restartem."
    echo "[hackeros-kernel] Backup grub.cfg dostepny w /var/lib/hackeros-kernel/"
fi
exit 0
"""
  }

  static postrm {
    return """#!/bin/sh
# postrm: %PACKAGE_NAME%
set -e

KERNEL_RELEASE="%KERNEL_RELEASE%"

case "$1" in
    remove|purge)
        rm -f "/boot/vmlinuz-${KERNEL_RELEASE}"
        rm -f "/boot/System.map-${KERNEL_RELEASE}"
        rm -f "/boot/config-${KERNEL_RELEASE}"
        rm -f "/boot/initrd.img-${KERNEL_RELEASE}"
        rm -rf "/lib/modules/${KERNEL_RELEASE}"
        # Cofamy zmiany sysctl
        rm -f /etc/sysctl.d/%SYSCTL_FILE%
        # Cofamy zmiany GRUB_CMDLINE jesli nasz marker istnieje
        if grep -q "hackeros_cmdline_applied" /etc/default/grub 2>/dev/null; then
            if [ -f /etc/default/grub.pre-hackeros ]; then
                cp /etc/default/grub.pre-hackeros /etc/default/grub
                echo "[hackeros-kernel] Przywrocono /etc/default/grub z backupu."
            else
                sed -i '/# hackeros_cmdline_applied/d' /etc/default/grub 2>/dev/null || true
            fi
        fi
        if command -v update-grub >/dev/null 2>&1; then
            update-grub 2>/dev/null || true
        fi
        ;;
esac
exit 0
"""
  }

  static headersPostinst {
    return """#!/bin/sh
# postinst: %HEADERS_PACKAGE_NAME%
set -e

KERNEL_RELEASE="%KERNEL_RELEASE%"
HDR_DIR="/usr/src/linux-headers-${KERNEL_RELEASE}"

if [ -d "${HDR_DIR}" ]; then
    echo "[hackeros-headers] Naglowki jadra ${KERNEL_RELEASE} zainstalowane w ${HDR_DIR}"
    # Tworzymy symlink /lib/modules/<ver>/build -> naglowki (wymagane przez DKMS)
    mkdir -p "/lib/modules/${KERNEL_RELEASE}"
    ln -sfn "${HDR_DIR}" "/lib/modules/${KERNEL_RELEASE}/build" || true
    echo "[hackeros-headers] Symlink: /lib/modules/${KERNEL_RELEASE}/build -> ${HDR_DIR}"
fi

# Konfiguracja DKMS (jesli zainstalowany)
if command -v dkms >/dev/null 2>&1; then
    echo "[hackeros-headers] Wykryto DKMS - moduly out-of-tree beda automatycznie"
    echo "[hackeros-headers] przebudowane dla jadra ${KERNEL_RELEASE}."
fi

echo "[hackeros-headers] Do podpisywania modulow out-of-tree uzywaj:"
echo "[hackeros-headers]   /usr/share/hackeros-kernel/hackeros-sign-module.sh <plik.ko>"
exit 0
"""
  }
}
