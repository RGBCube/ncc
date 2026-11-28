{ self, lib, ... }:
let
  inherit (lib.lists) singleton;
in
{
  flake.dns.software.hate.host.laputa = {
    SYSTEM.type = "nixos";
    SYSTEM.module = { config, ... }: {
      imports = singleton self.nixosModules.portable;

      # TODO: Derive from hardware keys instead of regenerating on every boot.
      #
      # ssh.mod.nix will auto-generate this, so this is a funny way to configure & not good.
      age.identityPaths = singleton "/etc/ssh/id";

      disko.imageBuilder = {
        imageFormat = "raw";

        kernelPackages =
          let
            inherit (config.disko.imageBuilder.pkgs)
              aggregateModules
              linuxPackagesFor
              linuxPackages_latest
              ;
            inherit (linuxPackages_latest) bcachefs kernel;
          in
          linuxPackagesFor
          <|
            kernel
            // {
              modules = aggregateModules [
                kernel.modules
                bcachefs
              ];
            };
        extraRootModules = [
          "bcachefs"
          "vfat"
        ];
      };

      users.users.root.initialHashedPassword = "";
      security.pam.services.vlock.rootOK = true;

      services.sessiond = {
        enable = true;
        user = "root";
      };

      nixpkgs.hostPlatform = "x86_64-linux";
      system.stateVersion = "26.11";
    };
  };
}
