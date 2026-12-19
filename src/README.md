# src/

Miejsce docelowe dla zrodel jadra Linux pobieranych przez `build.wren` (`scripts/source.wren`).
Kazda edycja dostaje **wlasne** drzewo (patche roznia sie miedzy edycjami):

```
src/
  linux-7.3-cybersecurity/
  linux-7.3-gaming/
  linux-7.3-official/
  linux -> linux-7.3-<edycja>     <- symlink do edycji ostatnio budowanej
```

Katalog jest celowo pusty w repozytorium - zrodla (setki MB) sa sciagane z kernel.org.
Tarball trafia do `build/`. Tryb offline: polozyc `linux-7.3.tar.xz` (lub `.tar.gz`) w `build/`
albo rozpakowane zrodla jako `src/linux-7.3-<edycja>/` i uruchomic:

```
./hk-build --edition=gaming --no-download
```

`./hk-build --edition=<ed> --clean` usuwa drzewa i katalogi robocze danej edycji.
