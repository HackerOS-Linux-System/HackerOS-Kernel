# config/fragments/

Ten katalog moze zawierac dodatkowe fragmenty `.config` (pliki `*.config`), ktore
`build.wren` automatycznie scali **na koncu** (po `config/base.config`,
`config/editions/<edycja>.config` i fragmencie generowanym z `.hk`) - dla WSZYSTKICH edycji.
Wiec mozesz tu nadpisac wybrane opcje dla swojego sprzetu (np. konkretny sterownik WiFi).

Przykladowy fragment (`my-wifi-card.config`):

```
CONFIG_RT2800USB=y
```

Fragment generowany z `.hk` trafia do `build/fragments/` (nie tutaj), wiec nie miesza sie
miedzy edycjami. Pliki z tego katalogu nie sa wersjonowane w `config.hk`; to opcjonalny
mechanizm rozszerzania konfiguracji bez modyfikacji `config/base.config`.
Kolejnosc: alfabetyczna. W trybie `--ci-fast` fragmenty z tego katalogu sa pomijane.
