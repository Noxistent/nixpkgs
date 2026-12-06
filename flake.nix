{
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixpkgs-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      # allowUnfree — как в /etc/nixos: нужен для NVIDIA-драйвера (pkgs/nvidia).
      # Влияет только на сборку из этого репо; overlay использует конфиг потребителя.
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };
      pkgNames = builtins.attrNames (builtins.readDir ./pkgs);

      mkPackages = scope: pkgs.lib.listToAttrs (map (name: {
        inherit name;
        value = scope.callPackage (./pkgs + "/${name}/package.nix") { };
      }) pkgNames);

    in {
      packages.${system} = mkPackages pkgs;
      overlays.default = final: prev: mkPackages final;
    };
}
