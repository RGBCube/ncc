{ self, config, lib, ... }: let
  inherit (config.networking) domain;
  inherit (lib) const enabled genAttrs head mkDefault mkForce;

  fqdn = "mail1.${domain}";
in {
  imports = [(self + /modules/acme)];

  secrets.mailPassword.file = ./password.hash.age;
  secrets.mailSupercellPassword.file = ./password-supercell.hash.age;

  services.prometheus.exporters.postfix = enabled {
    listenAddress = "[::]";
  };

  # Use Knot for host DNS instead of the shared systemd-resolved setup.
  services.resolved.enable = mkForce false;

  services.restic.backups = genAttrs config.services.restic.hosts <| const {
    paths = [ config.mailserver.dkim.keyDirectory config.mailserver.storage.path ];
  };

  security.acme.users = [ "mail" ];

  mailserver = enabled {
    inherit fqdn;

    domains           = mkDefault [ domain ];
    x509.useACMEHost = head config.mailserver.domains;

    localDnsResolver = true;

    hierarchySeparator = "/";
    dkim.keyDirectory  = "/var/lib/dkim";

    storage = {
      directoryLayout = "fs";
      path            = "/var/lib/mail";
      owner           = "mail";
      group           = "mail";
    };

    # The mailserver at <turkiye.gov> malfunctions.
    # dmarcReporting = enabled {
    #   domain = head config.mailserver.domains;

    #   organizationName = "Doofemshmirtz Evil Inc.";
    # };

    fullTextSearch = enabled;

    accounts."contact@${head config.mailserver.domains}" = {
      aliases = [ "@${head config.mailserver.domains}" ];

      hashedPasswordFile = config.secrets.mailPassword.path;
    };

    accounts."labubu@${head config.mailserver.domains}" = {
      aliases = [ "linuxcom-labubu@${head config.mailserver.domains}" ];

      hashedPasswordFile = config.secrets.mailPassword.path;
    };

    accounts."supercell@${head config.mailserver.domains}" = {
      hashedPasswordFile = config.secrets.mailSupercellPassword.path;
    };

    stateVersion = 3;
  };
}
