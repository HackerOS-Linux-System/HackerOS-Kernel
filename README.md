# HackerOS Kernel

Build system do kompilacji zmodyfikowanego jadra Linux dla **HackerOS**
(Debian-based, [HackerOS-Linux-System](https://github.com/HackerOS-Linux-System)).
Jadro jest budowane w **trzech edycjach**, z jednego repozytorium i jednego workflow:

| Edycja | Dla kogo | Pakiet `.deb` |
|--------|----------|---------------|
| **cybersecurity** | pentesting, red team, forensics, analiza malware; maksymalny hardening hosta + Xen dom0 | `hackeros-kernel-cybersecurity` |
| **gaming** | gry: PREEMPT + 1000 Hz, NTSYNC (Wine/Proton), sched_ext, BBR/CAKE, sterowniki GPU i pady | `hackeros-kernel-gaming` |
| **official** | codzienne uzycie, baza wiekszosci edycji HackerOS; zbalansowany hardening, hibernacja, Secure Boot | `hackeros-kernel-official` |

Wszystkie edycje bazuja na **Linux 7.3** i maja integracje z OSTree/immutable OS.
Edycje wzajemnie sie wykluczaja (`Conflicts`/`Provides: hackeros-kernel`), wiec na
jednym systemie jest zainstalowana dokladnie jedna.

Caly proces - zrodla z kernel.org, patchset, klucze podpisywania modulow, konfiguracja
(Kconfig + sysctl + boot params), kompilacja i pakowanie do `.deb` (jadro + naglowki) -
jest zautomatyzowany w skryptach **Wren** (`build.wren`, `scripts/*.wren`).

---

## Szybki start

```bash
sudo apt-get install build-essential bc flex bison libssl-dev libelf-dev \
    dpkg-dev fakeroot xz-utils libncurses-dev curl openssl dwarves ccache

./hk-build                         # menu: wybierz edycje (1/2/3)
./hk-build --edition=gaming        # od razu wybrana edycja
./hk-build --edition=official --jobs=8
./hk-build --list-editions
./hk-build --help
```

`hk-build` przy pierwszym uruchomieniu buduje maly host Wren (`tools/hkwren`, wymaga
tylko `gcc` + `make`; zrodla Wren sa w `third_party/wren`), a potem uruchamia `build.wren`.

Wynik w `dist/`:

```
dist/hackeros-kernel-<edycja>_7.3-hk3_amd64.deb
dist/hackeros-kernel-headers-<edycja>_7.3-hk3_amd64.deb
build/keys/<edycja>/hackeros-signing-key.crt     <- do MOK enrollment (Secure Boot)
```

```bash
sudo dpkg -i dist/hackeros-kernel-gaming_*.deb
sudo dpkg -i dist/hackeros-kernel-headers-gaming_*.deb   # opcjonalnie, dla DKMS
sudo reboot
```

Przydatne opcje: `--config-only` (tylko wygeneruj `.config` i raport pominietych opcji),
`--ci-fast` (smoke-build z tinyconfig - **nie** produkcyjny), `--no-sign`, `--no-headers`,
`--version=X.Y`, `--no-download`, `--clean`, `--keep-going`.

---

## Wybor edycji w GitHub Actions

*Actions -> HackerOS Kernel CI -> Run workflow*:

- **edition**: `all` / `cybersecurity` / `gaming` / `official`
- **build_mode**: `smoke` (szybki `.deb`), `full` (pelny produkcyjny), `patches-only`
- **kernel_version**: puste = `7.3`

Przy `push`/`pull_request` testowane sa wszystkie trzy edycje (selftest konfiguracji,
kompatybilnosc patchy z Linux 7.3 i z najnowszym stable, smoke-build `.deb`).
Kazda edycja ma osobny job i osobny artefakt.

---

## Struktura konfiguracji

```
config.hk                    wspolne wartosci domyslne (zrodlo, wersjonowanie, OSTree, podpisywanie)
editions/cybersecurity.hk    nadpisania edycji: patche, hardening, sysctl, boot params, kconfig_extra
editions/gaming.hk
editions/official.hk
config/base.config           wspolna baza Kconfig (wszystkie edycje)
config/editions/<ed>.config  fragment Kconfig edycji (cybersecurity: USB gadget, ftrace, LSM, Xen, hardening)
config/ci-tiny.config        baza dla --ci-fast
config/fragments/*.config    Twoje wlasne dodatki (scalane na koncu)
```

`config.hk` + `editions/<ed>.hk` sa scalane gleboko (listy sie zastepuja; klucz `nazwa+`
dopisuje do listy). Dodatkowe symbole Kconfig edycji wpisujesz w sekcji `[kconfig_extra]`
(`-> NTSYNC => m`), a po kazdym builde `logs/kconfig-dropped-<edycja>.txt` pokazuje opcje,
ktore **nie weszly** do finalnego `.config` (brak symbolu w tej wersji jadra / niespelnione
zaleznosci) - dzieki temu zmiany nazw symboli miedzy wersjami nie przechodza niezauwazone.

Kolejnosc scalania: `x86_64_defconfig` -> `base.config` -> `config/editions/<ed>.config`
-> fragment generowany z `.hk` -> `config/fragments/*.config` -> `make olddefconfig`.

---

## Co rozni edycje

| | cybersecurity | gaming | official |
|-|---------------|--------|----------|
| Patche | 37 (cybersec + red team + OSTree + 0036 + 0039) | 9 (branding, OSTree, 0013, 0037, 0038) | 9 (branding, 0002, 0013, 0015, OSTree) |
| Lockdown | `confidentiality` | dostepny, niewymuszany | dostepny, niewymuszany |
| Preempt / HZ | domyslne | PREEMPT + 1000 Hz | PREEMPT_DYNAMIC + 250 Hz |
| Sterowniki GPU/pady | podstawowe | AMDGPU/i915/Xe/Nouveau, Steam/PS/Nintendo/Xbox | AMDGPU/i915/Xe/Nouveau |
| Specjalne | Xen dom0/domU, USB gadget HID, kprobes/uprobes, audit, CAN/NFC/SDR/802.15.4, forensics FS | NTSYNC, sched_ext, MGLRU, zram/zswap, BBR+FQ, CAKE, BFQ | zswap, MGLRU, hibernacja, BBR/CAKE jako moduly |
| `vm.max_map_count` | domyslne | 2147483642 (+ patch 0037) | 1048576 |
| `split_lock_mitigate` | domyslne | 0 (patch 0038) | domyslne |
| `kptr_restrict` | 2 (+ patch 0039) | 1 | 1 |
| Usuwanie starych jader w postinst | tak | **nie** | **nie** |
| Boot params | `mitigations=auto,nosmt`, `init_on_free=1`, `usbcore.authorized_default=2`, IOMMU, ... | `transparent_hugepage=madvise`, `preempt=full`, `amd_pstate=active` | `init_on_alloc=1`, `slab_nomerge`, ... |

Edycje **gaming** i **official** nie wlaczaja patchy red team ani `lockdown=confidentiality`
(psuloby sterowniki zewnetrzne, hibernacje i narzedzia debugujace). Opcja
`mitigations=` w edycji gaming domyslnie zostawia mitygacje wlaczone; mozesz zmienic na
`off` w `editions/gaming.hk` ([runtime_hardening] -> boot_params), kosztem bezpieczenstwa.

---

## Trzy warstwy (jak dotychczas)

1. **Kconfig** (`scripts/kconfig.wren`): flagi `[hardening]`, `[xen]`, `[cybersecurity_subsystems]`,
   `[gaming]`, `[kconfig_extra]` -> `CONFIG_*`. Nazwy symboli sa zgodne z Linux 7.3
   (`MITIGATION_RETPOLINE`, `MITIGATION_PAGE_TABLE_ISOLATION`, `KSTACK_ERASE`,
   `KMALLOC_PARTITION_RANDOM`, `USB_CONFIGFS_*`, ...).
2. **Runtime** (`scripts/runtime_hardening.wren`): `/etc/sysctl.d/99-hackeros-<ed>.conf`,
   fragment `GRUB_CMDLINE_LINUX_DEFAULT`, `/etc/modprobe.d/` (blacklist),
   `/etc/modules-load.d/`, reguly auditd.
3. **Patchset** (`patches/`): realne zmiany kodu C weryfikowane na zrodlach Linux 7.3
   (aplikowanie + kompilacja zmienionych plikow).

### Podpisywanie modulow

`scripts/signing.wren` generuje trwala pare kluczy X.509 RSA 4096 (osobna dla kazdej edycji),
wstrzykuje `CONFIG_MODULE_SIG_KEY` i dodaje klucz + `hackeros-sign-module.sh` do pakietu
(`/usr/share/hackeros-kernel/signing-key/`, klucz prywatny `0600`), aby DKMS/moduly
out-of-tree mogly byc podpisane tym samym kluczem. **Uwaga:** klucz prywatny jest wewnatrz
`.deb`, wiec nie publikuj `.deb` z buildow, ktorym chcesz zaufac jako zrodlu podpisu
modulow - albo ustaw `signing.install_key_for_dkms => false`.

---

## Testy

```bash
bin/hkwren scripts/selftest.wren                      # spojnosc konfiguracji (bez sieci)
./hk-test-patches --edition=all --version=7.3         # patche vs. Linux 7.3 z GitHub
./hk-test-patches --edition=gaming --latest           # vs. najnowszy stable z kernel.org
./hk-test-patches --edition=all --local=./src/linux   # vs. lokalne drzewo (offline)
```

## Aktualizacja do nowej wersji jadra

Obecnie: **Linux 7.3** (stabilny od 2026-10-18; 7.4 jest w fazie RC). Gdy wyjdzie nowa seria:

1. `./hk-test-patches --edition=all --version=<X.Y> --verbose` - napraw patche, ktore sie nie aplikuja,
2. zmien `base_version` / `min_version` w `config.hk`,
3. `./hk-build --edition=<ed> --config-only` i przejrzyj `logs/kconfig-dropped-<ed>.txt`,
4. dopiero wtedy pelny build.

## Wymagania

Do builda: `gcc`, `make`, `bc`, `flex`, `bison`, `libssl-dev`, `libelf-dev`, `dpkg-dev`,
`xz-utils`, `curl`, `openssl`; zalecane `dwarves` (pahole - bez niego wylaczone sa BTF i
sched_ext) oraz `gcc-<ver>-plugin-dev` (dla `KSTACK_ERASE`). Do instalacji `.deb`: Debian
Testing/Stable lub HackerOS, `amd64`, `grub2`.

## Znane ograniczenia

- Pakiet `-headers` zawiera `.config`, `Module.symvers`, naglowki UAPI i `sign-file`, ale nie
  pelne drzewo budowy modulow (Makefile/scripts/include) - pelne wsparcie DKMS wymaga rozszerzenia
  `Compile.installHeadersToDestdir`.
- Czesc patchy (np. 0004, 0005, 0006, 0008, 0035) to znaczniki/stale dokumentujace funkcje,
  bez zmiany zachowania jadra; funkcjonalne zmiany to m.in. 0009, 0010, 0013, 0015, 0037-0039.
- Pelna kompilacja produkcyjna wymaga zwykle 1-3 h na runnerze 4-vCPU.

## Licencja

Patche i build system: MPL-2.0 (patrz `LICENSE`). Jadro Linux: GPL-2.0. `third_party/wren`: MIT.
