# NVIDIA open-драйвер 620.73.04 — последняя стабильная версия в nixpkgs
# (26.11 и 27.05), хэши взяты из их метаданных nvidia-x11.
#
# Для kernel 7.x (7.2/7.3) вся совместимость уже в upstream-исходниках
# (of_get_named_gpio-compat, переименования drm_atomic_* в 7.2,
# folio/devmem и пр.) — сторонние патчи больше не нужны.
# В отличие от 590.x, driver 620.x не использует awk-хак для PAHOLE,
# который ломался на gen-btf.sh из kernel 7.3.
#
# ВАЖНО: модуль ядра имеет смысл только для ТОГО ядра, под которое собран.
# По умолчанию берётся linuxPackages репозитория (nixpkgs-unstable).
# Для системного ядра передавай его наборы пакетов:
#
#   pkgs.callPackage ./package.nix {
#     kernelPackagesOverride = config.boot.kernelPackages;
#   }
{ linuxPackages
, kernelPackagesOverride ? null
}:

let
  kernelPkgs =
    if kernelPackagesOverride != null then
      kernelPackagesOverride
    else
      linuxPackages;
in
kernelPkgs.nvidiaPackages.mkDriver {
  version = "620.73.04";
  sha256_64bit = "sha256-tfLi1dqENbMlOTBAFbib9+si/grsjNaQW3puip+bjxs=";
  sha256_aarch64 = "sha256-45QZFS3Hs9hN4tKRrfmripADVpZQqksB7pAEZaS+XkA=";
  openSha256 = "sha256-+GPU2bXC/QWZTt0eH3dTvI0bMAta1GCdU2WFI4E4LWE=";
  settingsSha256 = "sha256-Wrv0F7Eo9X/0Xv5DclI9aIe3FcRtbu9okQJuWBjL8es=";
  persistencedSha256 = "sha256-QOndl1q7veD5aB6AfEe0/K2QHR8+ftLsei/aQrUCN3Q=";
}
