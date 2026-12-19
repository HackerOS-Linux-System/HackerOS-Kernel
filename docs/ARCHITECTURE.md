# HackerOS Kernel - Architektura

## Przeglad

HackerOS Kernel to build system zmodyfikowanego jadra Linux 7.3 w trzech edycjach
(**cybersecurity**, **gaming**, **official**) dla dystrybucji HackerOS. Jadro jest czescia
immutable OS stack opartego na OSTree/debian-ostree.

```
hk-build --> tools/hkwren (host Wren) --> build.wren
                                           |
   config.hk + editions/<ed>.hk --> scripts/editions.wren (scalanie, interpolacja ${...})
                                           |
   [1] konfiguracja  [2] zaleznosci  [3] source.wren (kernel.org -> src/linux-X.Y-<ed>)
   [4] patches.wren (apply_order edycji)   [5] kconfig.wren (.config + weryfikacja)
   [6] compile.wren (make + modules_install)   [7] deb_package.wren (2x .deb)   [8] raport
```

## Moduly (scripts/)

| Plik | Rola |
|------|------|
| `utils.wren` | logowanie, shell (`run`, `capture`, `bash` z pipefail), pliki, wersje jadra |
| `hk_parser.wren` | parser formatu `.hk`, `HK.merge`, interpolacja `${sekcja.klucz}` |
| `editions.wren` | lista edycji, menu interaktywne, ladowanie `config.hk` + `editions/<ed>.hk` |
| `source.wren` | pobieranie/rozpakowanie zrodel (osobne drzewo na edycje), sha256, auto_latest |
| `patches.wren` | nakladanie patchy wg `[patches].apply_order` (dry-run + marker edycji) |
| `kconfig.wren` | mapy flag -> `CONFIG_*`, scalanie fragmentow, `olddefconfig`, **weryfikacja** |
| `signing.wren` | klucze X.509 modulow per edycja, wstrzykniecie do `.config`, helper DKMS |
| `runtime_hardening.wren` | sysctl.d, boot params, modprobe, modules-load, auditd |
| `compile.wren` | `make bzImage modules`, `modules_install`, `headers_install` |
| `deb_package.wren`, `deb_templates.wren` | pakiety `.deb` i skrypty maintainera |
| `test_patches.wren` | test kompatybilnosci patchy (lista plikow wyciagana z patchy) |
| `selftest.wren` | testy spojnosci konfiguracji wszystkich edycji |

Host `tools/hkwren/hkwren.c` osadza VM Wren 0.4.0 (`third_party/wren`) i dodaje modul `hkos`
z klasa `Sys` (uruchamianie komend, odczyt/zapis plikow, zmienne srodowiska, argumenty),
bo Wren CLI nie potrafi uruchamiac procesow.

## Patchset

Patche sa dobierane per edycja w `editions/<ed>.hk` (`[patches].apply_order`):

- **0001** branding (`CONFIG_HACKEROS_KERNEL`), **0036** symbole edycji
  (`HACKEROS_OSTREE`, `HACKEROS_CYBERSECURITY`, `HACKEROS_GAMING`, `HACKEROS_OFFICIAL` w
  `init/Kconfig.hackeros`) - wspolne dla wszystkich.
- **0002-0016** cybersecurity foundation; **0017-0030** red team (tylko cybersecurity);
- **0031-0034** OSTree/immutable (wszystkie edycje); **0035** marker pelnego buildu red team;
- **0037** `vm.max_map_count` = INT_MAX-5 domyslnie, **0038** `split_lock_mitigate` = 0 (gaming);
- **0039** `kptr_restrict` = 2 domyslnie (cybersecurity).

Patche 0031-0034 uzywaja `CONFIG_HACKEROS_OSTREE`; symbol ten byl wczesniej uzywany, ale
nigdzie niezdefiniowany (kod byl po cichu wylaczany) - 0036 go definiuje. Po wlaczeniu wyszedl
blad w 0032 (komentarz konczacy sie `*/` w srodku), ktory poprawiono.

## Wersja jadra

`config.hk` -> `[source]`: `base_version => "7.3"`, `auto_latest => false`,
`min_version => 7.3`. Wersja jest kontrolowana recznie; procedura aktualizacji w `README.md`.
