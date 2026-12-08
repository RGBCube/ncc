{
  self,
  inputs,
  lib,
  ...
}:
let
  inherit (lib.dns) concatMapTree;
  inherit (lib.modules) evalModules mkDefault;
  inherit (lib.options) mkOption mkSubmoduleOption;
  inherit (lib.types) nullOr submodule;
  inherit (lib.types.dns) name;

  buildMachineOptions =
    (evalModules {
      modules = [
        "${inputs.nixpkgs}/nixos/modules/config/nix-remote-build.nix"
        { _module.check = false; }
      ];
    }).options.nix.buildMachines.type.nestedTypes.elemType.getSubModules;
in
{
  options.flake.dns = mkSubmoduleOption { } (
    { config, ... }:
    {
      options.BUILDER = mkOption {
        type =
          nullOr
          <| submodule {
            imports = buildMachineOptions;

            hostName = mkDefault (config.FQDN |> name.render);
          };
        default = null;
        description = "Configuration for using this node as a Nix remote builder.";
      };
    }
  );

  config.flake.overlays.nix = _: prev: {
    nix = self.packages.${prev.stdenv.hostPlatform.system}.nix;
  };

  config.perSystem =
    { inputs', lib, ... }:
    let
      inherit (lib.attrsets) optionalAttrs;
      inherit (lib.lists) filter;
      inherit (lib.strings) hasPrefix;

      pkgs = inputs'.nixpkgs.legacyPackages;
      extended = pkgs.extend inputs.determinate-nix.overlays.internal;
    in
    {
      _module.args.pkgs = pkgs.extend self.overlays.nix;

      packages.nix =
        (extended.nixComponents2.nix-everything.overrideScope (
          _: prev:
          {
            opentelemetry-cpp = pkgs.emptyDirectory;
            sentry-native = pkgs.emptyDirectory;
            wasmtime = null;

            nix-store = (prev.nix-store.override { enableWasm = false; }).overrideAttrs {
              mesonBuildDir = "meson-build-dir";
            };
            nix-expr = prev.nix-expr.override { enableWasm = false; };

            nix-cli = prev.nix-cli.overrideAttrs (prevAttrs: {
              buildInputs = prevAttrs.buildInputs |> filter (package: package != pkgs.emptyDirectory);

              mesonFlags =
                filter (
                  flag:
                  !(hasPrefix "-Dsentry=" flag)
                  && !(hasPrefix "-Dotel=" flag)
                  && !(hasPrefix "-Dcrashpad-handler=" flag)
                ) prevAttrs.mesonFlags
                ++ [
                  "-Dsentry=disabled"
                  "-Dotel=disabled"
                ];
            });
          }
          // optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
            # TODO: Remove once libgit2's `checkout::icase::overwrites_links_for_folders_when_forced` test passes on APFS.
            libgit2 = extended.nixDependencies2.libgit2.overrideAttrs { doCheck = false; };
          }
        )).overrideAttrs
          {
            doCheck = false;
          };
    };

  config.commonModules.nix =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      inherit (lib.attrsets)
        attrNames
        filterAttrs
        mapAttrs
        mapAttrsToList
        optionalAttrs
        ;
      inherit (lib.lists) optional singleton;
      inherit (lib.strings) toJSON;
      inherit (lib.trivial) const flip;
      inherit (lib.types) isType;
    in
    {
      nixpkgs.overlays = singleton self.overlays.nix;

      environment.systemPackages = [
        pkgs.dix
        pkgs.nix-output-monitor
      ];

      system = optionalAttrs config.nixpkgs.hostPlatform.isLinux {
        disableInstallerTools = true;
      };

      nix.settings =
        (import <| self + /flake.nix).nixConfig
        |> flip removeAttrs (optional config.nixpkgs.hostPlatform.isDarwin "use-cgroups");

      nix.distributedBuilds = config.nix.buildMachines != [ ];
      nix.buildMachines =
        self.dns |> concatMapTree ({ BUILDER, ... }: optional (BUILDER != null) BUILDER);

      nix.channel.enable = false;

      nix.optimise.automatic = true;

      nix.gc.automatic = true;
      nix.gc.options = "--delete-older-than 3d";

      nix.registry =
        filterAttrs (const <| isType "flake") inputs // { default = inputs.nixpkgs; }
        |> mapAttrs (_: flake: { inherit flake; });

      nix.nixPath = config.nix.registry |> mapAttrsToList (name: const "${name}=flake:${name}");

      home.extraModules = singleton {
        xdg.config.files."nushell/config.nu".text = "source ${
          pkgs.writeText "nix-run-shortcuts.nu" /* nu */ ''
            def >? []: string -> string {
              if ($in | str contains "#") or ($in | str contains ":") {
                $in
              } else if $in in ${toJSON <| attrNames self.packages.${config.nixpkgs.hostPlatform.system}} {
                "path:${self}#" + $in
              } else {
                "path:${inputs.nixpkgs}#" + $in
              }
            }

            def --wrapped * [program: string = "", ...arguments] {
              nix run ($program | >?) -- ...$arguments
            }

            def --wrapped > [...arguments: string] {
              nix shell ...($arguments | each { >? })
            }
          ''
        }";
      };
    };

  config.flake.nixosModules.default = self.nixosModules.nix;
  config.flake.nixosModules.nix =
    { lib, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      persist.mountpoints = singleton "/nix";

      nix.gc = {
        dates = "weekly";
        persistent = true;
      };
    };

  config.flake.darwinModules.default = self.darwinModules.nix;
  config.flake.darwinModules.nix =
    { lib, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      nix.gc.interval = singleton {
        Hour = 3;
        Minute = 15;
        Weekday = 7;
      };
    };
}
