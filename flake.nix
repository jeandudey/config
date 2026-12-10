{
  description = "NixOS configurations for my machines";

  inputs = {
    # Rolling branch. It only advances after Hydra's NixOS tests pass, but
    # options can be renamed at any update: read the evaluation warnings after
    # `nix flake update`.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs, ... }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      nixosConfigurations.rockpro64 = nixpkgs.lib.nixosSystem {
        system = "aarch64-linux";
        modules = [ ./hosts/rockpro64 ];
      };

      # Flashable eMMC image (raw disk image with U-Boot embedded, zstd-compressed).
      # Build with: nix build .#rockpro64-image
      # The image is an aarch64 build, so the machine building it needs an
      # aarch64 builder or qemu binfmt emulation (see README.md).
      packages = forAllSystems (_: {
        rockpro64-image = self.nixosConfigurations.rockpro64.config.system.build.sdImage;
      });

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);
    };
}
