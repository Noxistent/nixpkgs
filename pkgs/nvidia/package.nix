# NVIDIA open-драйвер 590.48.01 + патч совместимости с kernel 7.x
# (of_get_named_gpio убран из <linux/of_gpio.h> в ядрах 7.x).
#
# ВАЖНО: модуль ядра имеет смысл только для ТОГО ядра, под которое собран.
# По умолчанию берётся linuxPackages репозитория (nixpkgs-unstable).
# Для системного ядра передавай его наборы пакетов:
#
#   pkgs.callPackage ./package.nix {
#     kernelPackagesOverride = config.boot.kernelPackages;
#   }
#
# См. также modules/nvidia/ — готовый NixOS-модуль, привязывающий драйвер
# к boot.kernelPackages и включающий modesetting/powerManagement.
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
  version = "590.48.01";
  sha256_64bit = "sha256-ueL4BpN4FDHMh/TNKRCeEz3Oy1ClDWto1LO/LWlr1ok=";
  sha256_aarch64 = "sha256-FOz7f6pW1NGM2f74kbP6LbNijxKj5ZtZ08bm0aC+/YA=";
  openSha256 = "sha256-hECHfguzwduEfPo5pCDjWE/MjtRDhINVr4b1awFdP44=";
  settingsSha256 = "sha256-NWsqUciPa4f1ZX6f0By3yScz3pqKJV1ei9GvOF8qIEE=";
  persistencedSha256 = "sha256-wsNeuw7IaY6Qc/i/AzT/4N82lPjkwfrhxidKWUtcwW8=";
  patchesOpen = [ ./nvidia-590-kernel72.patch ];
}