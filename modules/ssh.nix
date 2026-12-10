# Hardened OpenSSH server that only negotiates post-quantum key exchange and
# prefers post-quantum (hybrid ML-DSA-44 + Ed25519) host and user keys.
#
# Needs OpenSSH >= 10.6 on both ends for the ML-DSA keys (nixpkgs ships
# 10.6p2). OpenSSH >= 9.9 is enough for the ML-KEM key exchange.
{ lib, ... }:

{
  services.openssh = {
    enable = true;
    openFirewall = true;

    # Host keys are generated on first boot, so they are unique to the board
    # and never stored in the image or in this repository.
    hostKeys = [
      {
        # Hybrid post-quantum signature key (ML-DSA-44 + Ed25519).
        type = "mldsa44-ed25519";
        path = "/etc/ssh/ssh_host_mldsa44_ed25519_key";
      }
      {
        # Classical fallback so clients older than OpenSSH 10.6 can still
        # verify the host. Remove once every client is on >= 10.6.
        type = "ed25519";
        path = "/etc/ssh/ssh_host_ed25519_key";
      }
    ];

    settings = {
      # Keys only: no passwords, no keyboard-interactive, no root.
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
      AuthenticationMethods = "publickey";

      # Key exchange: post-quantum hybrids only. A recorded session cannot be
      # decrypted later by a quantum computer ("harvest now, decrypt later").
      KexAlgorithms = [
        "mlkem768x25519-sha256" # ML-KEM-768 + X25519, OpenSSH >= 9.9
        "sntrup761x25519-sha512" # Streamlined NTRU Prime + X25519, OpenSSH >= 9.0
        "sntrup761x25519-sha512@openssh.com"
      ];

      # Signatures: hybrid post-quantum first, Ed25519 as the fallback.
      HostKeyAlgorithms = lib.concatStringsSep "," [
        "ssh-mldsa44-ed25519"
        "ssh-ed25519"
      ];
      PubkeyAcceptedAlgorithms = lib.concatStringsSep "," [
        "ssh-mldsa44-ed25519"
        "ssh-ed25519"
        "sk-ssh-ed25519@openssh.com" # FIDO2 hardware keys
      ];

      Ciphers = [
        "chacha20-poly1305@openssh.com"
        "aes256-gcm@openssh.com"
        "aes128-gcm@openssh.com"
      ];
      Macs = [
        "hmac-sha2-512-etm@openssh.com"
        "hmac-sha2-256-etm@openssh.com"
      ];

      X11Forwarding = false;
      MaxAuthTries = 3;
      LoginGraceTime = 30;
      ClientAliveInterval = 300;
      ClientAliveCountMax = 2;
    };
  };
}
