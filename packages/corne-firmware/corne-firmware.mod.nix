{ inputs, lib, ... }:
let
  inherit (lib.attrsets) hasAttr;
  inherit (lib.types.dns) name;
in
{
  flake.dns.software.hate.corne =
    { config, ... }:
    let
      ifSupported =
        fn:
        { pkgs, system, ... }@args:
        if hasAttr system inputs.zmk-nix.packages then fn args else pkgs.emptyDirectory;
    in
    {
      PACKAGE = ifSupported (
        { system, ... }:
        inputs.zmk-nix.legacyPackages.${system}.buildSplitKeyboard {
          name = name.render config.FQDN;

          src = ./.;

          board = "nice_nano@2.0.0//zmk";
          shield = "corne_%PART% nice_view_adapter nice_view";

          enableZmkStudio = true;
          extraCmakeFlags = [
            "-DCONFIG_ZMK_MOUSE=y"
            "-DCONFIG_ZMK_STUDIO_TRANSPORT_UART=y"
            "-DCONFIG_ZMK_STUDIO_TRANSPORT_BLE=y"
          ];

          zephyrDepsHash = "sha256-7IDDbW+FtQPDJdkpy3ty5GtK+9dcAuYO8WJ5SSd4sIc=";

          meta = {
            description = "ZMK firmware";
            license = lib.licenses.mit;
            platforms = lib.platforms.all;
          };
        }
      );

      settings-reset.PACKAGE = ifSupported (
        { system, ... }:
        inputs.zmk-nix.legacyPackages.${system}.buildKeyboard {
          name = name.render config.settings-reset.FQDN;

          src = ./.;

          board = "nice_nano@2.0.0//zmk";
          shield = "settings_reset";

          zephyrDepsHash = "sha256-7IDDbW+FtQPDJdkpy3ty5GtK+9dcAuYO8WJ5SSd4sIc=";

          meta = {
            description = "ZMK settings-reset firmware";
            license = lib.licenses.mit;
            platforms = lib.platforms.all;
          };
        }
      );

      flash.PACKAGE = ifSupported (
        { system, ... }@args:
        inputs.zmk-nix.packages.${system}.flash.override {
          firmware = config.PACKAGE args;
        }
      );

      update.PACKAGE = ifSupported ({ system, ... }: inputs.zmk-nix.packages.${system}.update);

      SHELL = ifSupported ({ system, ... }: inputs.zmk-nix.devShells.${system}.default);
    };
}
