{
  description = "NixOS configurations for my machines";

  inputs = {
    # Rolling branch. It only advances after Hydra's NixOS tests pass, but
    # options can be renamed at any update: read the evaluation warnings after
    # `nix flake update`.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # Deployment tool: `nix run .#colmena -- apply`.
    colmena = {
      url = "github:nix-community/colmena/v0.6.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      colmena,
      ...
    }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "x86_64-linux"
        "aarch64-linux"
      ];
    in
    {
      # Machines deployed with Colmena. Each node's modules are the same ones
      # nixosConfigurations uses below; the node only adds where/how to deploy.
      colmenaHive = colmena.lib.makeHive {
        meta = {
          nixpkgs = import nixpkgs { system = "x86_64-linux"; };
          # Evaluate the board with native aarch64 nixpkgs so it uses the
          # binary cache (aarch64 builds run under QEMU) instead of
          # cross-compiling everything from source.
          nodeNixpkgs = {
            rockpro64 = import nixpkgs { system = "aarch64-linux"; };
            rpi4 = import nixpkgs { system = "aarch64-linux"; };
          };
        };

        rockpro64 = {
          imports = [ ./hosts/rockpro64 ];
          deployment = {
            # The "rockpro64" entry in ~/.ssh/config (IP, user, ML-DSA key).
            targetHost = "rockpro64";
            targetUser = "jeandudey";
            # Build on this PC (fast, emulated) rather than on the board.
            buildOnTarget = false;
            tags = [ "arm" ];
          };
        };

        rpi4 = {
          imports = [ ./hosts/rpi4 ];
          deployment = {
            # The "rpi4" entry in ~/.ssh/config (IP, user, ML-DSA key).
            targetHost = "rpi4";
            targetUser = "jeandudey";
            buildOnTarget = false;
            tags = [ "arm" ];
          };
        };
      };

      nixosConfigurations.rockpro64 = nixpkgs.lib.nixosSystem {
        system = "aarch64-linux";
        modules = [ ./hosts/rockpro64 ];
      };

      nixosConfigurations.rpi4 = nixpkgs.lib.nixosSystem {
        system = "aarch64-linux";
        modules = [ ./hosts/rpi4 ];
      };

      # Flashable disk images (zstd-compressed), built with e.g.
      # `nix build .#rockpro64-image`:
      #   rockpro64-image: eMMC image with U-Boot embedded
      #   rpi4-image:      microSD image with Pi firmware + U-Boot in the FAT partition
      # The image is an aarch64 build, so the machine building it needs an
      # aarch64 builder or qemu binfmt emulation (see README.md).
      packages = forAllSystems (system: {
        rockpro64-image = self.nixosConfigurations.rockpro64.config.system.build.sdImage;
        rpi4-image = self.nixosConfigurations.rpi4.config.system.build.sdImage;
        colmena = colmena.packages.${system}.colmena;
      });

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);
    };
}
