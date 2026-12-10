# config

NixOS configurations, as a flake.

| Host        | Board                                         | Config                                   |
| ----------- | --------------------------------------------- | ---------------------------------------- |
| `rockpro64` | Pine64 RockPro64, see [its README](hosts/rockpro64/README.md) | [hosts/rockpro64](hosts/rockpro64/default.nix) |

```
flake.nix                 entry point (nixpkgs nixos-unstable)
hosts/rockpro64/          board description, hardware support, system config
modules/ssh.nix           SSH server: post-quantum key exchange and keys
keys/*.pub                SSH public keys allowed to log in
```

## 1. Make a post-quantum SSH key

OpenSSH 10.6 added hybrid **ML-DSA-44 + Ed25519** keys (`ssh-mldsa44-ed25519`).
Older clients can't create or use them. Ubuntu 26.04 ships OpenSSH 10.2, so use
the OpenSSH from nixpkgs:

```sh
nix profile add nixpkgs/nixos-unstable#openssh # puts ssh >= 10.6 first in PATH
ssh -V                                         # should say OpenSSH_10.6
ssh-keygen -t mldsa44-ed25519 -a 100 -f ~/.ssh/id_mldsa44_ed25519 -C rockpro64
cp ~/.ssh/id_mldsa44_ed25519.pub keys/
git add keys/id_mldsa44_ed25519.pub
```

Notes:

- Use a passphrase. `-a 100` makes guessing it slow.
- If ssh complains about `Bad owner or permissions on ~/.ssh/config`, run
  `chmod 600 ~/.ssh/config`. Upstream OpenSSH is stricter about this than
  Ubuntu's patched build.
- Key exchange (ML-KEM-768 / sntrup761 hybrids) protects the session itself and
  works with any OpenSSH ≥ 9.9 client, including Ubuntu's.

Add to `~/.ssh/config`:

```
Host rockpro64
    HostName rockpro64.local
    User jeandudey
    IdentityFile ~/.ssh/id_mldsa44_ed25519
    IdentitiesOnly yes
    KexAlgorithms mlkem768x25519-sha256,sntrup761x25519-sha512
    HostKeyAlgorithms ssh-mldsa44-ed25519
```

## 2. Build the eMMC image

The image is built for aarch64. On this x86_64 machine, let Nix run aarch64
binaries through QEMU. Almost everything comes prebuilt from the binary cache,
so only the image and a few small pieces are actually built.

One-time setup (Ubuntu + Determinate Nix):

```sh
sudo apt install qemu-user-static binfmt-support
echo 'extra-platforms = aarch64-linux' | sudo tee -a /etc/nix/nix.custom.conf
sudo systemctl restart nix-daemon
```

Then:

```sh
nix build .#rockpro64-image
ls result/sd-image/   # nixos-rockpro64-*.img.zst
```

## 3. Flash it to the eMMC

**Option A: USB eMMC adapter** (Pine64 sells one). Take the module off the board,
plug it into your PC, and find its device with `lsblk`:

```sh
zstdcat result/sd-image/nixos-rockpro64-*.img.zst | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress
```

**Option B: from the board itself.** Boot any Linux from microSD with the eMMC
still empty, copy the image over, and write it to `/dev/mmcblk0` (the eMMC;
check with `lsblk`) with the same command.

Double-check the target device. `dd` overwrites it without asking.

Then put the module back, remove any SD card, make sure the SPI flash is empty
(see the [board README](hosts/rockpro64/README.md#boot-chain)), and power on.
After about a minute:

```sh
ssh rockpro64
```

On first connection, check the host key fingerprint over serial
(`ssh-keygen -lf /etc/ssh/ssh_host_mldsa44_ed25519_key.pub`) if you want to be
strict.

## 4. Updating afterwards

Deploy from this repo instead of reflashing:

```sh
nix flake update                       # pull new nixpkgs
nixos-rebuild switch --flake .#rockpro64 --target-host jeandudey@rockpro64.local --sudo
```

If an update breaks booting, pick the previous generation in the U-Boot menu
(serial console) or run `sudo nixos-rebuild switch --rollback` over SSH.
