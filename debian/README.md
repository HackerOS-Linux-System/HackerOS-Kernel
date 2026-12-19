# debian/

`build.wren` generuje docelowa strukture pakietow `.deb` dynamicznie w katalogu
`debian-build/<edycja>` (sciezka: `[paths].deb_workdir` w `config.hk`), na podstawie
szablonow w `scripts/deb_templates.wren` (`postinst`, `prerm`, `postrm`, `headersPostinst`)
oraz funkcji `generateControl_` w `scripts/deb_package.wren`.

Dla kazdej edycji powstaja dwa pakiety: `hackeros-kernel-<edycja>` i
`hackeros-kernel-headers-<edycja>`. Wszystkie edycje `Provides: hackeros-kernel` i
`Conflicts: hackeros-kernel`, wiec nie mozna zainstalowac dwoch naraz.
Edycja cybersecurity dodatkowo zastepuje stary pakiet `hackeros-kernel-redteam`.

Ten katalog sluzy jako miejsce na:

- `changelog.template` - szablon wpisu changeloga Debiana dla wydan (reczny, nieuzywany automatycznie)
- dokumentacje zasad pakietowania

Aby zmienic `postinst`/`prerm`/`control`, edytuj `scripts/deb_templates.wren` /
`scripts/deb_package.wren` - to jedyne zrodlo prawdy. Parametry per edycja (np.
`remove_old_kernel`) ustawia sie w `editions/<edycja>.hk` w sekcji `[package]`.
