{ self, config, lib, pkgs, ... }: let
  inherit (lib) enabled mkIf filterAttrs attrNames mapAttrs head remove;

  controlPath = "~/.ssh/control";

  hosts = self.nixosConfigurations
    |> filterAttrs (_: value: value.config.services.openssh.enable)
    |> mapAttrs (_: value: {
      User = value.config.users.users
        |> filterAttrs (_: value: value.isNormalUser)
        |> attrNames
        |> remove "backup"
        |> remove "build"
        |> remove "root"
        |> head;

      HostName = value.config.networking.ipv4.address;
      Port     = head value.config.services.openssh.ports;
    });
in {
  secrets.sshConfig = {
    file = ./config.age;
    mode = "444";
  };

  home-manager.sharedModules = [(homeArgs: let
    lib' = homeArgs.lib;

    inherit (lib'.hm.dag) entryAfter;
  in {
    home.activation.createControlPath = entryAfter [ "writeBoundary" ] /* bash */ ''
      mkdir --parents ${controlPath}
    '';

    programs.ssh = enabled {
      includes = [ config.secrets.sshConfig.path ];

      enableDefaultConfig = false; # Deprecated.

      settings = hosts // {
        "*" = {
          ControlMaster       = "auto";
          ControlPath         = "${controlPath}/%r@%n:%p";
          ControlPersist      = "60m";
          ServerAliveCountMax = 2;
          ServerAliveInterval = 60;

          SetEnv.COLORTERM = "truecolor";
          SetEnv.TERM      = "xterm-256color";

          IdentityFile = "~/.ssh/id";
        };
      };
    };
  })];

  environment = mkIf config.isDesktop {
    systemPackages    = [ pkgs.mosh ];
    shellAliases.mosh = "mosh --no-init";
  };
}
