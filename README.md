# config

My NixOS machines, deployed with [Colmena](https://github.com/nix-community/colmena).

| Host        | Hardware                                             |
| ----------- | ---------------------------------------------------- |
| `rockpro64` | [Pine64 RockPro64](hosts/rockpro64/README.md), eMMC  |

## Deploy

```sh
nix flake update
nix run .#colmena -- apply
```

## Fresh install (rockpro64)

```sh
nix build .#rockpro64-image
zstdcat result/sd-image/*.img.zst | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress
```

Builds need aarch64 emulation (`qemu-user-binfmt`, `extra-platforms = aarch64-linux`).
SSH login uses an `ssh-mldsa44-ed25519` key from `keys/` (OpenSSH ≥ 10.6).
