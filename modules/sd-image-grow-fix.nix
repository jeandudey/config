# nixpkgs' first-boot grow script reads the partition number from
# `lsblk -o MAJ:MIN`, which util-linux 2.42 pads with spaces ("179:2  "),
# so sfdisk fails with "failed to parse partition number: '2  '" and the
# root filesystem stays at its 3.5 GiB image size. Same script, with the
# whitespace stripped. Drop this once nixpkgs fixes it upstream.
{ lib, pkgs, ... }:

{
  systemd.services.expand-root-partition.script = lib.mkForce ''
    set -e
    rootPart=$(${pkgs.util-linux}/bin/findmnt -n -o SOURCE /)
    bootDevice=$(${pkgs.util-linux}/bin/lsblk -npo PKNAME "$rootPart" | tr -d '[:space:]')
    partNum=$(${pkgs.util-linux}/bin/lsblk -npo MAJ:MIN "$rootPart" | ${pkgs.gawk}/bin/awk -F: '{print $2}' | tr -d '[:space:]')

    echo ",+," | ${pkgs.util-linux}/bin/sfdisk -N"$partNum" --no-reread "$bootDevice"
    ${pkgs.util-linux}/bin/partx -u "$bootDevice"
    ${pkgs.e2fsprogs}/bin/resize2fs "$rootPart"
  '';
}
