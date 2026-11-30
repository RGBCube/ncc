{
  inputs,
  lib,
  ...
}:
let
  inherit (lib.attrsets) attrNames;
  inherit (lib.lists)
    init
    last
    optional
    singleton
    ;
  inherit (lib.meta) getExe getExe';
  inherit (lib.modules) mkIf;
  inherit (lib.options) mkOption mkSubmoduleOption;
  inherit (lib.strings) toJSON;
  inherit (lib.trivial) const mapNullable;
  inherit (lib.types)
    deferredModule
    enum
    nullOr
    submodule
    ;
  inherit (lib.types.dns) name;

  prelude =
    {
      config,
      pkgs,
    }:
    pkgs.writeText ((config.FQDN ++ singleton "deployment-helpers" |> name.render) + "nu") /* nu */ ''
      export const system = "/nix/var/nix/profiles/system" | path parse

      export def is-local [] {
        sys host | get hostname | $in == ${toJSON config.SYSTEM.config.networking.hostName}
      }

      export def run-target [command: list<string>, --escalate, --interactive] {
        let transport = match { local: (is-local), interactive: $interactive } {
          { local: true } => []
          { local: false, interactive: true } => [${toJSON <| getExe pkgs.openssh} -tt ${toJSON (name.render config.FQDN)}]
          { local: false, interactive: false } => [${toJSON <| getExe pkgs.openssh} ${toJSON (name.render config.FQDN)}]
        }

        let escalation = if $escalate {
          let user = match { local: (is-local), ssh_user: ${toJSON config.SSH.User or null} } {
            { local: true } => (whoami)
            { ssh_user: null } => (run-target [whoami] | str trim)
            { ssh_user: $user } => $user
          }

          match { user: $user, class: ${toJSON config.SYSTEM.class} } {
            { user: "root" } => []
            { class: "nixos" } => [run0]
            { class: "darwin" } => [sudo]
          }
        } else {
          []
        }

        run-external ...[...$transport ...$escalation ...$command]
      }

      export def validate-action [action: string] {
        let valid = match ${toJSON config.SYSTEM.class} {
          "nixos" => [switch boot test dry]
          "darwin" => [switch dry]
        }

        if $action not-in $valid {
          error make { msg: $"Unsupported action '($action)' for ${config.SYSTEM.class}; expected one of ($valid | str join ', ')" }
        }
      }

      export def dix-against [toplevel: string] {
        run-target --interactive [$"($toplevel)/sw/bin/dix" diff --full /run/current-system $toplevel]
      }

      export def activate [toplevel: string, action: string] {
        run-target --escalate --interactive (match { class: ${toJSON config.SYSTEM.class}, action: $action } {
          { class: "nixos", action: $action } => [$"($toplevel)/bin/switch-to-configuration" $action]
          { class: "darwin", action: "switch" } => [$"($toplevel)/activate"]
        })
      }
    '';
in
{
  options.flake.dns = mkSubmoduleOption { } (
    { config, options, ... }:
    {
      options.SYSTEM =
        let
          builders = {
            nixos =
              module:
              lib.nixosSystem {
                modules = singleton module;
              };
            darwin =
              module:
              inputs.nix-darwin.lib.darwinSystem {
                inherit lib;
                modules = singleton module;
              };
          };
        in
        mkOption {
          type =
            nullOr
            <| submodule {
              options.type = mkOption {
                type = enum <| attrNames builders;
                description = "The system's type.";
              };

              options.module = mkOption {
                type = deferredModule;
                default = { };
                description = "The system's modules.";
              };
            };
          default = null;
          apply = mapNullable (
            { type, module }:
            builders.${type} {
              imports =
                singleton module
                ++ optional (type == "nixos") inputs.self.nixosModules.default
                ++ optional (type == "darwin") inputs.self.darwinModules.default;

              networking = {
                hostName = last config.FQDN;
                domain = config.FQDN |> init |> name.render;
              };
            }
          );
        };

      config.PACKAGE = mkIf (options.SYSTEM.value != null) (
        const config.SYSTEM.config.system.build.toplevel
      );

      config.deploy = mkIf (options.SYSTEM.value != null) {
        PACKAGE =
          { pkgs, ... }:
          pkgs.writers.writeNuBin (config.deploy.FQDN |> name.render) /* nu */ ''
            use ${prelude { inherit config pkgs; }} *

            def main [--action: string = "switch"] {
              validate-action $action

              let toplevel = "${config.SYSTEM.config.system.build.toplevel}"

              if not (is-local) {
                ^${getExe pkgs.nix} copy --substitute-on-destination --no-check-sigs --to ${toJSON "ssh-ng://${name.render config.FQDN}"} $toplevel
              }

              dix-against $toplevel

              if $action == "dry" {
                return
              }

              if $action != "test" {
                run-target --escalate --interactive [$"($toplevel)/sw/bin/nix" build --offline --no-link --profile ($system | path join) $toplevel]
              }

              activate $toplevel $action
            }
          '';
      };

      config.rollback = mkIf (options.SYSTEM.value != null) {
        PACKAGE =
          { pkgs, ... }:
          pkgs.writers.writeNuBin (config.rollback.FQDN |> name.render) /* nu */ ''
            use ${prelude { inherit config pkgs; }} *

            def input-version [] {
              let current = run-target [readlink ($system | path join)]
              | str trim
              | parse $"($system.stem)-{version}-link"
              | get 0.version
              | into int

              let generations = run-target [/run/current-system/sw/bin/nix profile history --profile ($system | path join)]
              | ansi strip
              | lines
              | parse --regex '^Version (?P<version>\d+) \((?P<date>[^)]+)\)'
              | into int version
              | into datetime date
              | sort-by version --reverse

              if ($generations | is-empty) {
                error make { msg: "No system generations" }
              }

              $generations
              | insert date-absolute { $in.date | format date "%Y-%m-%dT%H-%M" }
              | insert current { $in.version == $current }
              | input list
              | get --optional version
            }

            def main [
              version?: int
              --action: string = "switch"
            ] {
              validate-action $action

              let version = if $version != null {
                $version
              } else {
                input-version
              }
              if $version == null {
                return
              }

              let toplevel = $system
              | update stem { $"($in)-($version)-link" }
              | path join

              dix-against $toplevel

              if $action == "dry" {
                return
              }

              if $action != "test" {
                run-target --escalate --interactive [$"($toplevel)/sw/bin/nix" profile rollback --profile ($system | path join) --to ($version | into string)]
              }

              activate $toplevel $action
            }
          '';
      };

      config.install = mkIf (options.SYSTEM.value != null && options.SYSTEM.value.class == "nixos") {
        PACKAGE =
          { pkgs, ... }:
          pkgs.writers.writeNuBin (config.install.FQDN |> name.render) /* nu */ ''
            def main [] {
              let mountpoint = "/mnt"

              mkdir $mountpoint
              # bcachefs format refuses unless the mount-point parent is 0755.
              ^${getExe' pkgs.uutils-coreutils-noprefix "chmod"} 755 $mountpoint

              DISKO_SKIP_SWAP=1 ^${config.SYSTEM.config.system.build.diskoScript}

              (^${getExe pkgs.nix} copy
                --no-check-sigs
                --to $"local?root=($mountpoint)"
                ${config.SYSTEM.config.system.build.toplevel})

              (exec ${getExe pkgs.nixos-install}
                --no-channel-copy
                --no-root-password
                --system ${config.SYSTEM.config.system.build.toplevel}
                --root $mountpoint)
            }
          '';
      };
    }
  );
}
