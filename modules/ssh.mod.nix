{
  self,
  lib,
  options,
  ...
}:
let
  inherit (lib) toFile;
  inherit (lib.attrsets) unionOfDisjoint;
  inherit (lib.lists) singleton;
  inherit (lib.meta) getExe';
  inherit (lib.modules) mkIf;
  inherit (lib.options) getChildOptions mkOption mkSubmoduleOption;
  inherit (lib.strings) match;
  inherit (lib.trivial)
    const
    id
    importJSON
    throwIfNot
    ;
  inherit (lib.types)
    nullOr
    port
    str
    submodule
    ;
  inherit (lib.types.dns) name;
in
{
  options.flake.dns = mkSubmoduleOption { } (
    { config, ... }:
    {
      options.SSH = mkOption {
        type =
          nullOr
          <| submodule {
            options.User = mkOption {
              type = nullOr str;
              default = null;
              description = "The user to log in as.";
            };

            options.Port = mkOption {
              type = nullOr port;
              default = null;
              description = "The port number to connect on the remote host.";
            };

            options.UserKnownHostsFile =
              mkOption {
                type = nullOr str;
                default = null;
                description = "The host public key in OpenSSH format.";
              }
              |> unionOfDisjoint {
                _apply =
                  { FQDN, SSH, ... }:
                  key:
                  throwIfNot (match "[^\n]+" key != null)
                    "SSH.UserKnownHostsFile for `${name.render FQDN}` must be a public key without a trailing newline."
                  <| toFile (FQDN ++ singleton "known-hosts" |> name.render) ''
                    ${
                      # OpenSSH does not check [example.com.]:22 even if it's explicitly configured to use port 22.
                      # Terrific, really. So we have to hard code this for port 22 too.
                      if SSH.Port == null || SSH.Port == 22 then
                        name.render FQDN
                      else
                        "[${name.render FQDN}]:${toString SSH.Port}"
                    } ${key}
                  '';
              };
          };
        default = null;
        description = "SSH client settings for this node.";
      };

      config.SSHFP = mkIf (config.SSH != null && config.SSH.UserKnownHostsFile != null) (
        { pkgs, ... }:
        importJSON
        <| pkgs.stdenvNoCC.mkDerivation {
          name = config.FQDN ++ singleton "sshfp" |> name.render;

          publicKey = config.SSH.UserKnownHostsFile;
          passAsFile = singleton "publicKey";

          args = [ ];
          realBuilder = pkgs.writers.writeNu "sshfp.nu" /* nu */ ''
            ^${getExe' pkgs.openssh "ssh-keygen"} -r host -f $env.publicKeyPath
            | lines
            | parse "{owner} {class} SSHFP {algorithm} {fingerprintType} {fingerprint}"
            | into int algorithm fingerprintType
            | where fingerprintType == 2
            | select algorithm fingerprintType fingerprint
            | to json
            | save $env.out
          '';
        }
      );
    }
  );

  config.flake.homeModules.default = self.homeModules.ssh-client;
  config.flake.homeModules.ssh-client =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (lib.attrsets) filterAttrs mapAttrs;
      inherit (lib.dns) concatMapTree;
      inherit (lib.generators) toSSHConfig;
      inherit (lib.lists) foldl' optional singleton;

      dnsSsh = getChildOptions (getChildOptions (getChildOptions options.flake).dns).SSH;
    in
    {
      packages = singleton pkgs.openssh;

      xdg.cache.files."ssh".type = "directory";

      xdg.config.files."ssh/config".generator = toSSHConfig;
      xdg.config.files."ssh/config".value.Host =
        self.dns
        |> concatMapTree (
          { FQDN, SSH, ... }@node:
          optional (SSH != null) {
            ${FQDN |> name.render} =
              SSH
              |> filterAttrs (_: value: value != null)
              |> mapAttrs (name: dnsSsh.${name}._apply or (const id) <| node);
          }
        )
        |> foldl' unionOfDisjoint {
          "*" = {
            VerifyHostKeyDNS = true;

            SetEnv = "COLORTERM=truecolor TERM=xterm-256color";

            ControlMaster = "auto";
            ControlPersist = "60m";
            ControlPath = "${config.xdg.cache.directory}/ssh/%r@%n:%p";
          };
        };
    };

  config.flake.homeModules.desktop = self.homeModules.ssh-client-desktop;
  config.flake.homeModules.ssh-client-desktop =
    { pkgs, lib, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      packages = singleton pkgs.mosh;

      xdg.config.files."nushell/aliases.nu".value.mosh = "mosh --no-init";
    };

  config.flake.nixosModules.default.imports = [
    self.nixosModules.ssh-server
    self.nixosModules.ssh-agent
  ];

  config.flake.nixosModules.ssh-server =
    {
      config,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
    in
    {
      programs.mosh.enable = true;

      services.openssh = {
        enable = true;
        ports = singleton 2222;

        hostKeys =
          config.age.identityPaths
          |> map (path: {
            type = "ed25519";
            inherit path;
          });

        settings = {
          KbdInteractiveAuthentication = false;
          PasswordAuthentication = false;

          AcceptEnv = [
            "SHELLS"
            "COLORTERM"
          ];
        };
      };

      users.users.root.openssh.authorizedKeys.keys = self.ssh-keys-admin;
    };

  config.flake.nixosModules.server = self.nixosModules.endlessh-go;
  config.flake.nixosModules.endlessh-go =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.magic) ula;
    in
    {
      networking.interfaces.lo.ipv6.addresses = singleton {
        address = config.system.services.endlessh-go.endlessh-go.settings.prometheus_host;
        prefixLength = 128;
      };

      systemd.services.endlessh-go = {
        after = singleton "network-addresses-lo.service";
        bindsTo = singleton "network-addresses-lo.service";
      };

      networking.firewall.allowedTCPPorts = config.system.services.endlessh-go.endlessh-go.settings.port;

      system.services.endlessh-go = {
        imports = singleton self.serviceModules.endlessh-go;

        endlessh-go = {
          # TODO: Stop overriding when go >= 1.27.
          package = pkgs.endlessh-go.override {
            buildGoModule = pkgs.buildGoModule.override { go = pkgs.go_1_27; };
          };

          settings = {
            host = "::";
            port = singleton 22;

            enable_prometheus = true;
            prometheus_host = "${ula "endlessh-go/prometheus"}::1";
            prometheus_port = 80;

            geoip_supplier = "max-mind-db";
            max_mind_db = "${pkgs.dbip-country-lite}/share/dbip/dbip-country-lite.mmdb";

            alsologtostderr = true;
          };
        };
      };
    };

  config.commonModules.ssh-agent =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (lib.lists) singleton;
      inherit (lib.attrsets) getAttr;
    in
    {
      system.services.ssh-agent = {
        imports = singleton self.serviceModules.ssh-agent;

        ssh-agent = {
          inherit (pkgs.writers) writeNu;
          inherit (pkgs) uutils-coreutils-noprefix;

          package = pkgs.openssh.overrideAttrs (old: {
            postPatch = (old.postPatch or "") + /* sh */ ''
              sed -i '0,/prev_mask = umask(0177);/s//prev_mask = umask(0007);/' ssh-agent.c
              substituteInPlace ssh-agent.c \
                --replace-fail \
                'if ((euid != 0) && (getuid() != euid)) {' \
                'if (false && (euid != 0) && (getuid() != euid)) {'
            '';
          });
        };
      };

      nix.envVars.SSH_AUTH_SOCK = getAttr config.nixpkgs.hostPlatform.parsed.kernel.name {
        darwin = "/var/run/ssh-agent/socket";
        linux = "/run/ssh-agent/socket";
      };
    };

  config.flake.nixosModules.ssh-agent =
    { config, lib, ... }:
    let
      inherit (lib.attrsets) attrNames filterAttrs getAttr;
      inherit (lib.trivial) const;
    in
    {
      environment.sessionVariables.SSH_AUTH_SOCK = config.nix.envVars.SSH_AUTH_SOCK;

      users.users.ssh-agent = {
        uid = 550;
        isSystemUser = true;
        group = "ssh-agent";
      };

      users.groups.ssh-agent = {
        gid = 550;
        members = config.users.users |> filterAttrs (const <| getAttr "isNormalUser") |> attrNames;
      };
    };

  config.flake.darwinModules.default = self.darwinModules.ssh-agent;
  config.flake.darwinModules.ssh-agent =
    { config, lib, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      users.knownGroups = singleton "ssh-agent";
      users.groups.ssh-agent = {
        gid = 550;
        members = singleton config.system.primaryUser;
      };

      launchd.user.envVariables.SSH_AUTH_SOCK = config.nix.envVars.SSH_AUTH_SOCK;
    };
}
