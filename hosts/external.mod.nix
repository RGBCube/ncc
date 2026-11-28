{
  lib,
  ...
}:
let
  inherit (lib.lists) singleton;
  inherit (lib.types.dns) name;
in
{
  flake.dns.be.rgbcu =
    { config, ... }:
    {
      BUILDER = {
        protocol = "ssh-ng";
        sshUser = "root";
        hostName = "${name.render config.FQDN}:${toString config.SSH.Port}";
        publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUJVc01WNTkxLzlWcXpqQmlNcWR4SklkMEM3UGxaVElYUUJ5SEVJTFdNd2M=";
        systems = singleton "x86_64-linux";
        supportedFeatures = [
          "big-parallel"
          "kvm"
        ];
        maxJobs = 20;
      };

      SSH = {
        User = "root";
        Port = 2222;
        UserKnownHostsFile = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBUsMV591/9VqzjBiMqdxJId0C7PlZTIXQByHEILWMwc the@best";
      };

      mail1.SSH = {
        User = "root";
        Port = 2222;
        UserKnownHostsFile = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIItpYQ3Pz6zFifKXvFX7xAC8aby9RW/m5PkW8T9SOee4 floppy@disk";
      };
    };

  flake.dns.ink.typing =
    { config, ... }:
    {
      BUILDER = {
        protocol = "ssh-ng";
        sshUser = "nix-ssh";
        hostName = "${name.render config.FQDN}:${toString config.SSH.Port}";
        publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUJnSWNVWllIeXpjZzRZU0w2RFdzcWhSRG5qcmkzNUtQT3BGNlY0MndsdnEgbHlyYWUK";
        systems = singleton "aarch64-linux";
        supportedFeatures = [
          "big-parallel"
          "kvm"
        ];
        maxJobs = 20;
      };

      SSH = {
        User = "nix-ssh";
        Port = 2222;
        UserKnownHostsFile = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBgIcUZYHyzcg4YSL6DWsqhRDnjri35KPOpF6V42wlvq lyrae";
      };
    };
}
